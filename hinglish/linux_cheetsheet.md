# Linux aur Termux Shell Commands Cheatsheet

Yeh quick reference aapke **Musivan** (`FreeSongs`), **Nginx**, **Gunicorn**, **Cloudflared** aur **MuxPilot** setup mein istemal hue Linux commands, shell builtins aur redirection operators ko samjhati hai.

---

## 1. Files aur directories manage karna

| Command | Setup ka example | Kaam |
| :--- | :--- | :--- |
| `mkdir -p` | `mkdir -p ~/hostings/FreeSongs ~/logs` | Zaroorat padne par parent folders ke saath directories banata hai. Pehle se maujood folders par error nahi deta. |
| `cd` | `cd "$APP_DIR" \|\| exit 1` | Current directory badalta hai. `\|\| exit 1` hone par folder missing ho to script ruk jaati hai. |
| `ls` | `ls` | Current directory ke files aur subdirectories dikhata hai. |
| `cat` | `cat nginx.conf` / `cat << 'EOF' > file` | File ka content dikhata hai; heredoc `<< 'EOF'` ke saath multi-line text file mein likh sakta hai. |
| `rm -f` | `rm -f "$PID_FILE"` | File ko force se hataata hai; file missing ho to prompt ya error nahi deta. |
| `chmod` | `chmod +x script.sh` / `chmod 600 freesongs.token` | Permissions badalta hai: `+x` script ko executable banata hai; `600` file ko sirf owner ke read/write ke liye rakhta hai. |

---

## 2. Processes aur services manage karna

| Command | Setup ka example | Kaam |
| :--- | :--- | :--- |
| `pgrep` | `pgrep -f '[g]unicorn.*FreeSongs.wsgi'` | Matching process dhoondh kar uske Process ID (PID) print karta hai. `-f` full command line match karta hai; `-a` command name bhi dikhata hai. |
| `pkill` | `pkill -x nginx` / `pkill -f '[c]loudflared tunnel'` | Naam (`-x` exact match) ya full command (`-f`) se matching processes ko signal bhejta hai. |
| `kill` | `kill -TERM "$pid"` / `kill -0 "$CF_PID"` | Kisi PID ko signal deta hai: `-TERM` process ko gracefully band hone ko kehta hai; `-0` process ko band kiye bina check karta hai ki woh chal raha hai ya nahi. |
| `nohup` | `nohup ... >> "$LOG_FILE" 2>&1 &` | Command ko hangup (`SIGHUP`) signal se bachata hai, taaki terminal band hone ke baad bhi woh chal sake. |
| `sleep` | `sleep 2` | Script ko diye gaye seconds ke liye rokta hai. |
| `wait` | `wait "$CF_PID" 2>/dev/null` | Background child process ke khatam hone ka wait karta hai aur uska exit status collect karta hai. |

> **Tip (`[g]unicorn` trick):** Pehle character ko brackets mein likhne se `pgrep -f` / `pkill -f` chal rahe `gunicorn` ko match karta hai, lekin search command khud apne literal pattern se match nahi hoti.

---

## 3. Networking, web aur diagnostics

| Command | Setup ka example | Kaam |
| :--- | :--- | :--- |
| `ping` | `ping -c 1 -W 2 1.1.1.1` | Network reachability test karta hai: `-c 1` ek ICMP packet bhejta hai aur `-W 2` 2-second timeout rakhta hai. |
| `curl` | `curl -sS -o /dev/null -w "%{http_code}\n" http://127.0.0.1:8000/` | HTTP request bhejta hai. `-sS` chupchaap chalta hai par errors dikhata hai; `-o /dev/null` response body discard karta hai; `-w` output format karta hai; `-H` header bhejta hai; `--max-time 5` timeout rakhta hai. |
| `nginx` | `nginx` / `nginx -t` / `nginx -s reload` | Nginx start karta hai, `nginx.conf` syntax test karta hai (`-t`) ya config gracefully reload karta hai (`-s reload`). |
| `cloudflared` | `cloudflared tunnel --protocol http2 run --token "$TOKEN"` | Tunnel token ke saath HTTP/2 transport se Cloudflare Tunnel chalata hai. |

---

## 4. Text processing, output aur logs dekhna

| Command | Setup ka example | Kaam |
| :--- | :--- | :--- |
| `echo` | `echo "starting gunicorn"` | Text ya variables print karta hai. |
| `printf` | `printf '%s' 'TOKEN' > freesongs.token` | Formatted text print karta hai aur apne aap newline nahi jodta; token files ke liye upyogi hai. |
| `tr` | `tr -d "\r\n" < "$TOKEN_FILE"` | Characters translate ya delete karta hai (`-d`); yahan Windows (`\r`) aur Unix (`\n`) line breaks hataata hai. |
| `tail` | `tail -n 30 ~/logs/gunicorn.log` | Ek ya zyada log files ki aakhri 30 lines dikhata hai. |
| `tee` | `script.sh \| tee -a ~/logs/musivan.log` | Input ko terminal par dikhate hue file mein bhi likhta hai; `-a` purana content mitaane ke bajay append karta hai. |
| `date` | `date "+%Y-%m-%d %H:%M:%S"` | Current date/time ko `YYYY-MM-DD HH:MM:SS` format mein deta hai. |

---

## 5. Python virtual environments aur packages

| Command | Setup ka example | Kaam |
| :--- | :--- | :--- |
| `python3 -m venv` | `python3 -m venv .venv` | `.venv` folder mein isolated Python virtual environment banata hai. |
| `pip install` | `.venv/bin/pip install --upgrade pip gunicorn` | Virtual environment mein packages install/upgrade karta hai, system packages ko chhede bina. |

---

## 6. Shell builtins, operators aur redirection

| Construct | Setup ka example | Kaam |
| :--- | :--- | :--- |
| `#!/.../sh` | `#!/data/data/com.termux/files/usr/bin/sh` | **Shebang:** OS ko batata hai ki script kis shell interpreter mein chalani hai. |
| `export` | `export PATH="/data/data/com.termux/files/usr/bin:$PATH"` | Environment variable set karta hai aur script ke child processes ko bhi deta hai. |
| `.` (source) | `[ -f "$PREFIX/etc/profile" ] && . "$PREFIX/etc/profile"` | File ke commands ko current shell environment mein read aur execute karta hai. |
| `exit` | `exit 0` / `exit 1` | Script ko exit code ke saath band karta hai (`0` = success, `1` = error). |
| `[ ... ]` | `[ -z "$PIDS" ]` / `[ -f "$PID_FILE" ]` / `[ -n "$VAR" ]` | Conditional test: `-z` empty string, `-n` non-empty string aur `-f` existing file check karta hai. |
| `while` / `for` | `while true; do ... done` / `for pid in $PIDS; do ... done` | Loop chalata hai—`while true` lagataar, `for ... in` har item ke liye. |
| `&&` aur `\|\|` | `cmd1 && cmd2` / `cmd1 \|\| true` | **Logical operators:** `&&` doosri command tab chalata hai jab pehli successful ho; `\|\|` pehli fail ho tab doosri chalata hai. |
| `>` aur `>>` | `> file` / `>> "$LOG_FILE"` | **Output redirection:** `>` file overwrite karta hai; `>>` end mein append karta hai. |
| `2>&1` / `2>/dev/null` | `>> "$LOG_FILE" 2>&1` / `2>/dev/null` | **Stderr redirection:** `2>&1` errors (`fd 2`) ko output (`fd 1`) ke saath bhejta hai; `2>/dev/null` errors chhupa deta hai. |
| `&` (end mein) | `nohup ... &` | Command ko background mein asynchronously chalata hai. |
| `$( ... )` | `TOKEN="$(tr -d "\r\n" < "$TOKEN_FILE")"` | **Command substitution:** Command chala kar uska output variable ya string mein capture karta hai. |
