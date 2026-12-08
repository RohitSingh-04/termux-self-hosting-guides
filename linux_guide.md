# Learning Guide: Termux Hosting Shell Scripts

All five scripts use Termux's `/data/data/com.termux/files/usr/bin/sh` shell and work together to run, check, stop, and auto-recover your **Musivan** (`FreeSongs`) app. Think of them as **individual workers** managed by **one supervisor (`script.sh`)**.

---

## Quick Overview: Which Script Does What?

| Script | Role | Key Action |
| --- | --- | --- |
| `start-gunicorn.sh` | **App Server Starter** | Kills old Gunicorn workers and launches a fresh Django/Gunicorn instance on `127.0.0.1:8000`.

 |
| `status-gunicorn.sh` | **Health Checker** | Sends a quick HTTP request to `127.0.0.1:8000/` and prints the HTTP status code.

 |
| `stop-gunicorn.sh` | **Graceful Stopper** | Finds matching Gunicorn PIDs, sends `SIGTERM`, waits 2 seconds, and verifies they exited.

 |
| `start-cloudflared.sh` | **Tunnel & Net Watchdog** | Reads the tunnel token, waits for internet (`1.1.1.1` / `8.8.8.8`), runs `cloudflared`, and restarts on drops.

 |
| `script.sh` | **Master Orchestrator** | Sets up Termux `PATH`/profile, then runs Gunicorn, checks status, starts/reloads Nginx, and starts `cloudflared`.

 |

---

## 1. `start-gunicorn.sh` — Starting the Python App Server

### Summary

Before starting the app server, this script clears out any old `FreeSongs` Gunicorn processes so ports and workers don't clash, moves into the project folder, and starts Gunicorn in the background while logging output to `gunicorn.log`.

### Step-by-Step Breakdown

* **Shebang & Paths:** Uses `/data/data/com.termux/files/usr/bin/sh`, points `APP_DIR` to `/data/data/com.termux/files/home/hostings/FreeSongs`, and sets `LOG_FILE` to `/data/data/com.termux/files/home/logs/gunicorn.log`.


* **`pkill -f '[g]unicorn.*FreeSongs.wsgi'`:** Stops any existing Gunicorn process for `FreeSongs.wsgi`. Wrapping the first letter `g` in brackets `[g]` is a neat shell trick so `pkill -f` matches the running process command without accidentally matching its own search pattern.
* **`sleep 1` & `cd "$APP_DIR" || exit 1`:** Gives sockets a moment to release, then switches to the app directory—exiting safely if the folder isn't there.


* **`nohup ... &`:** Runs Gunicorn from `.venv/bin/gunicorn` (`FreeSongs.wsgi:application`) bound locally to `127.0.0.1:8000` with `2` workers and a `60`-second timeout. `nohup` plus trailing `&` detaches it so it keeps running in the background after the shell command finishes.


* **`>> "$LOG_FILE" 2>&1`:** Appends (`>>`) standard output and merges (`2>&1`) standard error into `gunicorn.log` alongside Gunicorn's own access/error logs.



---

## 2. `status-gunicorn.sh` — Checking If Gunicorn Responds

### Summary

Instead of just guessing from a process list whether Gunicorn is alive, this script actually pokes the local HTTP endpoint and prints the HTTP status code.

### Step-by-Step Breakdown

* **`curl -sS -o /dev/null`:** Makes an HTTP request quietly (`-s`), still showing errors if something fails (`-S`), and throws away the response body (`-o /dev/null`) because you only care about the status.


* **`-w "Gunicorn HTTP %{http_code}\n"`:** Prints a clean one-line result like `Gunicorn HTTP 200` (or `502`/`500` if Django is unhappy).


* **`--max-time 5`:** Prevents the check from hanging if the server freezes.


* **`-H "Host: localhost" [http://127.0.0.1:8000/](http://127.0.0.1:8000/)`:** Hits the local Gunicorn bind address with a `localhost` `Host` header.



---

## 3. `stop-gunicorn.sh` — Stopping Gunicorn Cleanly

### Summary

This script looks up any running Gunicorn processes for `FreeSongs.wsgi`, asks them to shut down politely (`SIGTERM`), waits briefly, and reports whether they actually stopped.

### Step-by-Step Breakdown

* **`APP_PATTERN="[g]unicorn.*FreeSongs.wsgi"` & `pgrep -f "$APP_PATTERN"`:** Searches active processes for matching Gunicorn instances (`|| true` prevents `pgrep`'s non-zero exit when nothing matches from tripping up the script).


* **Empty check (`[ -z "$PIDS" ]`):** If nothing is running, prints `Gunicorn is not active` and exits `0` cleanly.


* **Loop & `kill -TERM "$pid"`:** Iterates over each matching PID and sends `SIGTERM` so Gunicorn can finish active requests and shut down gracefully.


* **`sleep 2` & verification (`REMAINS`):** Waits two seconds, checks `pgrep` again, prints `stopped: gunicorn` if clear, or prints the remaining PIDs and exits with status `1` if any process is still stuck.



---

## 4. `start-cloudflared.sh` — Keeping the Cloudflare Tunnel Alive

### Summary

Mobile and cellular connections drop and reconnect. This script wraps `cloudflared` in a self-healing loop that waits for internet access, reads your tunnel token cleanly, starts the tunnel, and restarts it if connectivity drops.

### Step-by-Step Breakdown

* **Cleanup & background wrapper:** Kills any existing `cloudflared tunnel` process, waits `1` second, and launches an inner `sh -c '...'` loop under `nohup ... >>"$LOG_FILE" 2>&1 &`.


* **Internet wait loop:** Pings `1.1.1.1` and `8.8.8.8` (`-c 1 -W 2`); while both fail, logs `[net-wait]` and sleeps `5` seconds before retrying.


* **Token sanitization & check:** `TOKEN="$(tr -d "\r\n" < "$TOKEN_FILE")"` strips accidental carriage returns or newlines from `freesongs.token`. If the token is empty or still the placeholder `"abcde"`, it logs `[error]` and waits `10` seconds instead of crashing immediately.


* **Tunnel execution & health monitor:** Starts `cloudflared tunnel --protocol http2 run --token "$TOKEN" &` and saves its PID (`CF_PID=$!`). While `kill -0 "$CF_PID"` shows the tunnel is alive, it checks internet reachability every `10` seconds—if pings fail, it logs `[net-drop]`, kills and waits on `CF_PID`, and loops back to reconnect.



---

## 5. `script.sh` — The Master Startup Sequence

### Summary

Located under `~/termux-utils/Musivan/script.sh`, this script is the single entry point that brings the full stack up in order: Gunicorn first, then Nginx, then Cloudflare Tunnel.

### Step-by-Step Breakdown

* **Environment bootstrap:** Exports `/data/data/com.termux/files/usr/bin` into `PATH` and sources `$PREFIX/etc/profile` if present—crucial when run from non-interactive or boot contexts where Termux environment variables might otherwise be minimal.


* **Start & verify Gunicorn:** Calls `"$APP/start-gunicorn.sh"`, waits `2` seconds, and runs `"$APP/status-gunicorn.sh"` to confirm Gunicorn is answering on port `8000`.


* **Start or reload Nginx:** Checks `PID_FILE="/data/data/com.termux/files/usr/tmp/nginx.pid"`. If the PID file exists, is non-empty, and points to a live process (`kill -0`), it runs `nginx -s reload` to apply config changes without dropping connections. Otherwise, it removes any stale PID file, clears stray `nginx` processes (`pkill -x nginx`), and starts a fresh `nginx` instance listening on `127.0.0.1:8080`.


* **Start `cloudflared`:** Waits `2` seconds and runs `"$APP/start-cloudflared.sh"` last so the public tunnel comes up once the local backend and reverse proxy are ready.



---

## Core Shell Concepts Used Across These Scripts

* **`#!/data/data/com.termux/files/usr/bin/sh`:** Explicitly names the Termux Bourne/POSIX shell interpreter instead of assuming `/bin/sh` exists at the root path.


* **`nohup <cmd> >> log 2>&1 &`:** The standard formula for background daemons—`nohup` ignores hangup signals, `>> log` appends stdout, `2>&1` sends stderr (`fd 2`) to the same place as stdout (`fd 1`), and `&` puts the job in the background.


* **`|| true` vs. `|| exit 1`:** `|| true` absorbs expected non-zero exit codes (like `pgrep` finding 0 matches), while `|| exit 1` aborts immediately when a critical step like `cd "$APP_DIR"` fails.


* **Process & PID checks (`pgrep -f`, `kill -TERM`, `kill -0`):** `pgrep -f` matches full command lines, `kill -TERM` requests clean shutdown, and `kill -0 "$PID"` tests whether a process ID still exists without sending a kill signal.