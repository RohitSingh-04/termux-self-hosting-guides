# Linux & Termux Shell Commands Cheatsheet

A quick-reference cheatsheet of every Linux command, shell builtin, and redirection operator used across your **Musivan** (`FreeSongs`), **Nginx**, **Gunicorn**, **Cloudflared**, and **MuxPilot** setup.

---

## 1. File & Directory Management

| Command | Example from Setup | What It Does |
| :--- | :--- | :--- |
| `mkdir -p` | `mkdir -p ~/hostings/FreeSongs ~/logs` | Creates directories along with any missing parent folders (`-p`), without throwing errors if they already exist. |
| `cd` | `cd "$APP_DIR" \|\| exit 1` | Changes the current working directory. Paired with `\|\| exit 1` so the script stops if the folder is missing. |
| `ls` | `ls` | Lists files and subdirectories in the current directory. |
| `cat` | `cat nginx.conf` / `cat << 'EOF' > file` | Displays file contents, or (with a heredoc `<< 'EOF'`) writes multi-line text directly into a file. |
| `rm -f` | `rm -f "$PID_FILE"` | Forcefully removes a file (`-f`) without prompting or failing if the file does not exist. |
| `chmod` | `chmod +x script.sh` / `chmod 600 freesongs.token` | Changes file permissions: `+x` makes a script executable; `600` restricts read/write access strictly to the file owner. |

---

## 2. Process & Service Management

| Command | Example from Setup | What It Does |
| :--- | :--- | :--- |
| `pgrep` | `pgrep -f '[g]unicorn.*FreeSongs.wsgi'` | Searches running processes and prints matching Process IDs (PIDs). `-f` matches against the full command line; `-a` also shows the command name. |
| `pkill` | `pkill -x nginx` / `pkill -f '[c]loudflared tunnel'` | Sends a signal (default `SIGTERM`) to processes matching a name (`-x` exact match) or full command (`-f`). |
| `kill` | `kill -TERM "$pid"` / `kill -0 "$CF_PID"` | Sends a signal to a specific PID: `-TERM` asks a process to shut down gracefully; `-0` checks if the PID is still alive without killing it. |
| `nohup` | `nohup ... >> "$LOG_FILE" 2>&1 &` | Runs a command immune to hangup (`SIGHUP`) signals so it stays alive after the terminal session closes. |
| `sleep` | `sleep 2` | Pauses script execution for the specified number of seconds. |
| `wait` | `wait "$CF_PID" 2>/dev/null` | Waits for a background child process to finish and cleans up its exit status so it doesn't become a zombie process. |

> **Pro Tip (`[g]unicorn` trick):** Wrapping the first character in brackets (`[g]unicorn`) lets `pgrep -f` / `pkill -f` match `gunicorn` while preventing the search command itself from matching its own literal pattern.

---

## 3. Networking, Web & Diagnostics

| Command | Example from Setup | What It Does |
| :--- | :--- | :--- |
| `ping` | `ping -c 1 -W 2 1.1.1.1` | Tests network reachability by sending `1` ICMP packet (`-c 1`) with a `2`-second timeout (`-W 2`). |
| `curl` | `curl -sS -o /dev/null -w "%{http_code}\n" http://127.0.0.1:8000/` | Makes an HTTP request: `-sS` runs silently while still showing errors, `-o /dev/null` discards body output, `-w` formats output (HTTP status code), `-H` sets a header, and `--max-time 5` sets a timeout. |
| `nginx` | `nginx` / `nginx -t` / `nginx -s reload` | Controls Nginx: starts the server, tests `nginx.conf` syntax (`-t`), or gracefully reloads configuration (`-s reload`). |
| `cloudflared` | `cloudflared tunnel --protocol http2 run --token "$TOKEN"` | Runs a Cloudflare Tunnel using HTTP/2 transport authenticated via your tunnel token. |

---

## 4. Text Processing, Output & Log Viewing

| Command | Example from Setup | What It Does |
| :--- | :--- | :--- |
| `echo` | `echo "starting gunicorn"` | Prints text or variables to standard output. |
| `printf` | `printf '%s' 'TOKEN' > freesongs.token` | Prints formatted text without automatically appending a trailing newline (ideal for token files). |
| `tr` | `tr -d "\r\n" < "$TOKEN_FILE"` | Translates or deletes characters (`-d`)—here stripping Windows (`\r`) and Unix (`\n`) line breaks from the token file. |
| `tail` | `tail -n 30 ~/logs/gunicorn.log` | Displays the last `30` lines (`-n 30`) of one or more log files. |
| `tee` | `script.sh \| tee -a ~/logs/musivan.log` | Reads standard input and writes it simultaneously to the terminal screen and a file (`-a` appends instead of overwriting). |
| `date` | `date "+%Y-%m-%d %H:%M:%S"` | Outputs the current date and time formatted as `YYYY-MM-DD HH:MM:SS` for log timestamps. |

---

## 5. Python Virtual Environments & Packages

| Command | Example from Setup | What It Does |
| :--- | :--- | :--- |
| `python3 -m venv` | `python3 -m venv .venv` | Creates an isolated Python virtual environment inside `.venv`. |
| `pip install` | `.venv/bin/pip install --upgrade pip gunicorn` | Installs and upgrades Python packages inside the virtual environment without touching system packages. |

---

## 6. Shell Builtins, Operators & Redirection

| Construct | Example from Setup | What It Does |
| :--- | :--- | :--- |
| `#!/.../sh` | `#!/data/data/com.termux/files/usr/bin/sh` | **Shebang:** Tells the OS which shell interpreter should execute the script. |
| `export` | `export PATH="/data/data/com.termux/files/usr/bin:$PATH"` | Sets an environment variable and exports it to all child processes started by the script. |
| `.` (source) | `[ -f "$PREFIX/etc/profile" ] && . "$PREFIX/etc/profile"` | Reads and executes commands from a file inside the *current* shell environment. |
| `exit` | `exit 0` / `exit 1` | Terminates the script with an exit code (`0` = success, `1` = error). |
| `[ ... ]` | `[ -z "$PIDS" ]` / `[ -f "$PID_FILE" ]` / `[ -n "$VAR" ]` | Conditional test expression: `-z` true if string is empty; `-n` true if string is non-empty; `-f` true if file exists. |
| `while` / `for` | `while true; do ... done` / `for pid in $PIDS; do ... done` | Loops continuously (`while true`) or iterates over each item in a list (`for ... in`). |
| `&&` and `\|\|` | `cmd1 && cmd2` / `cmd1 \|\| true` | **Logical operators:** `&&` runs `cmd2` only if `cmd1` succeeds; `\|\|` runs `cmd2` only if `cmd1` fails. |
| `>` and `>>` | `> file` / `>> "$LOG_FILE"` | **Output redirection:** `>` overwrites a file; `>>` appends to the end of a file. |
| `2>&1` / `2>/dev/null` | `>> "$LOG_FILE" 2>&1` / `2>/dev/null` | **Stderr redirection:** `2>&1` merges standard error (`fd 2`) into standard output (`fd 1`); `2>/dev/null` silences error messages. |
| `&` (trailing) | `nohup ... &` | Runs the preceding command asynchronously in the background. |
| `$( ... )` | `TOKEN="$(tr -d "\r\n" < "$TOKEN_FILE")"` | **Command substitution:** Runs a command and captures its output into a variable or string. |