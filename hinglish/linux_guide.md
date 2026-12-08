# Learning Guide: Termux Hosting Shell Scripts

Yeh paanch scripts Termux ke `/data/data/com.termux/files/usr/bin/sh` shell mein chalti hain. Yeh milkar aapki **Musivan** (`FreeSongs`) app ko start, check, stop aur network drop ke baad recover karti hain. Inhe alag workers samjhein, jinhe ek supervisor (`script.sh`) manage karta hai.

---

## Quick Overview: Kaunsi script kya karti hai?

| Script | Role | Kaam |
| --- | --- | --- |
| `start-gunicorn.sh` | **App server starter** | Purane Gunicorn workers band karke `127.0.0.1:8000` par Django/Gunicorn instance start karti hai. |
| `status-gunicorn.sh` | **Health checker** | `127.0.0.1:8000/` par HTTP request bhej kar status code dikhati hai. |
| `stop-gunicorn.sh` | **Graceful stopper** | Gunicorn PIDs dhoondhti hai, `SIGTERM` bhejti hai, 2 seconds wait karti hai aur verify karti hai ki process band hua ya nahi. |
| `start-cloudflared.sh` | **Tunnel aur network watchdog** | Token padhti hai, internet ka wait karti hai, `cloudflared` chalati hai aur network drop hone par restart karti hai. |
| `script.sh` | **Master orchestrator** | Termux `PATH`/profile set karke Gunicorn chalati hai, status check karti hai, Nginx start/reload karti hai aur Cloudflare Tunnel launch karti hai. |

---

## 1. `start-gunicorn.sh` — Python app server start karna

### Saar

Server start karne se pehle script purane `FreeSongs` Gunicorn processes hataati hai, project folder mein jaati hai, phir Gunicorn ko background mein chala kar output `gunicorn.log` mein likhti hai.

### Step-by-step

- **Shebang aur paths:** `/data/data/com.termux/files/usr/bin/sh` use hota hai. `APP_DIR` project folder aur `LOG_FILE` log file ka path batate hain.
- **`pkill -f '[g]unicorn.*FreeSongs.wsgi'`:** `FreeSongs.wsgi` ke purane Gunicorn process rokta hai, taaki workers/ports clash na karein. `[g]` pattern search command ko khud match hone se bachata hai.
- **`sleep 1` aur `cd "$APP_DIR" || exit 1`:** Socket ko release hone ke liye waqt deta hai, phir project folder mein jaata hai. Folder na mile to script safely exit hoti hai.
- **`nohup ... &`:** `.venv/bin/gunicorn` ke `FreeSongs.wsgi:application` ko localhost ke port `8000` par do workers aur 60-second timeout ke saath chalata hai. `nohup` aur `&` se command background mein rehti hai.
- **`>> "$LOG_FILE" 2>&1`:** Standard output ko append karta hai aur standard error ko bhi `gunicorn.log` mein bhejta hai.

---

## 2. `status-gunicorn.sh` — Gunicorn response check karna

### Saar

Sirf process list dekhne ke bajay, yeh script local HTTP endpoint ko request bhejti hai aur status code dikhati hai.

### Step-by-step

- **`curl -sS -o /dev/null`:** Chupchaap request karta hai (`-s`), error aaye to dikhata hai (`-S`) aur response body discard karta hai (`-o /dev/null`).
- **`-w "Gunicorn HTTP %{http_code}\n"`:** `Gunicorn HTTP 200` jaisi ek line print karta hai. Django mein issue ho to `500` ya doosra status aa sakta hai.
- **`--max-time 5`:** Server freeze ho to check ko anishchit samay tak latakne se rokta hai.
- **`-H "Host: localhost" http://127.0.0.1:8000/`:** Local Gunicorn address ko `localhost` Host header ke saath check karta hai.

---

## 3. `stop-gunicorn.sh` — Gunicorn ko cleanly rokna

### Saar

Script `FreeSongs.wsgi` ke Gunicorn processes dhoondh kar unhe gracefully band hone ka signal (`SIGTERM`) deti hai. Thoda wait karke check karti hai ki woh sach mein band hue ya nahi.

### Step-by-step

- **`APP_PATTERN="[g]unicorn.*FreeSongs.wsgi"` aur `pgrep -f "$APP_PATTERN"`:** Full command line mein matching processes dhoondhta hai. `|| true` isliye hai kyunki koi match na milne par `pgrep` non-zero exit karta hai.
- **Empty check (`[ -z "$PIDS" ]`):** Koi process na ho to `Gunicorn is not active` print karke exit code `0` ke saath rukta hai.
- **Loop aur `kill -TERM "$pid"`:** Har matching PID ko graceful shutdown ka signal bhejta hai, taaki active requests finish ho saken.
- **`sleep 2` aur `REMAINS` check:** Do second baad phir se process check karta hai. Sab band hon to success batata hai; kuch ab bhi chal rahe hon to unke PIDs print karke exit code `1` deta hai.

---

## 4. `start-cloudflared.sh` — Cloudflare Tunnel ko chalu rakhna

### Saar

Mobile/cellular connection drop aur reconnect ho sakta hai. Yeh script internet ka wait karti hai, tunnel token padhti hai, `cloudflared` start karti hai aur connectivity tootne par tunnel ko restart karti hai.

### Step-by-step

- **Cleanup aur background wrapper:** Pehle se chal rahe `cloudflared tunnel` process ko rok kar ek second wait karti hai. Phir inner `sh -c '...'` loop ko `nohup` ke saath background mein chalati hai aur output log karti hai.
- **Internet wait loop:** `1.1.1.1` aur `8.8.8.8` ko ping karti hai. Dono fail hon to `[net-wait]` log karke 5 seconds baad dobara try karti hai.
- **Token clean aur validate karna:** `TOKEN="$(tr -d "\r\n" < "$TOKEN_FILE")"` token file ke accidental line breaks hataata hai. Token khaali ho ya placeholder `"abcde"` ho to `[error]` log hota hai aur script 10 seconds ruk kar retry karti hai.
- **Tunnel chalana aur monitor karna:** `cloudflared tunnel --protocol http2 run --token "$TOKEN" &` tunnel start karta hai aur PID `CF_PID` mein rakhta hai. Tunnel active rehte har 10 seconds mein internet check hota hai; network na mile to process stop karke reconnect loop shuru hota hai.

---

## 5. `script.sh` — Master startup sequence

### Saar

`~/termux-utils/Musivan/script.sh` stack ko ek hi jagah se sahi order mein start karti hai: pehle Gunicorn, phir Nginx, aur aakhir mein Cloudflare Tunnel.

### Step-by-step

- **Environment bootstrap:** Termux ka `/data/data/com.termux/files/usr/bin` `PATH` mein add karti hai. `$PREFIX/etc/profile` ho to source karti hai. Boot/non-interactive context mein yeh environment set karne mein madad karta hai.
- **Gunicorn start aur verify:** `"$APP/start-gunicorn.sh"` chalati hai, 2 seconds wait karti hai, phir `"$APP/status-gunicorn.sh"` se port `8000` check karti hai.
- **Nginx start ya reload:** `PID_FILE` check karti hai. File mein live PID ho to `nginx -s reload` se config reload hoti hai. Warna stale PID file hata kar stray Nginx process clear kiya jaata hai aur naya Nginx start hota hai.
- **`cloudflared` start:** Do seconds baad `"$APP/start-cloudflared.sh"` chalati hai, taaki local backend aur reverse proxy pehle ready hon.

---

## In scripts mein istemal hue core shell concepts

- **`#!/data/data/com.termux/files/usr/bin/sh`:** Termux ka shell interpreter explicitly batata hai; root path par `/bin/sh` hoga yeh assume nahi karta.
- **`nohup <cmd> >> log 2>&1 &`:** Background daemon chalane ka common pattern. `nohup` hangup signal ignore karta hai, `>> log` output append karta hai, `2>&1` errors ko bhi usi log mein bhejta hai aur `&` command ko background mein chalata hai.
- **`|| true` aur `|| exit 1`:** `|| true` expected non-zero result (jaise `pgrep` ko koi process na milna) ko handle karta hai. `|| exit 1` critical step fail ho—jaise `cd "$APP_DIR"`—to script rokta hai.
- **Process/PID checks (`pgrep -f`, `kill -TERM`, `kill -0`):** `pgrep -f` full command line match karta hai; `kill -TERM` clean shutdown maangta hai; `kill -0 "$PID"` signal bheje bina process existence test karta hai.
