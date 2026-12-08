# Termux Self-Hosting aur MuxPilot Server Setup Guide

Yeh step-by-step reference rooted Android device par **Termux** (`onclite` / Redmi Y3) mein **Gunicorn**, **Nginx**, **Cloudflare Tunnel (`cloudflared`)** aur **MuxPilot** setup karne ke liye hai. Examples aapke Musivan (`FreeSongs` → `musivan.rohiyaa.tech`) setup par based hain.

---

## Architecture aur file layout

Traffic internet se Cloudflare Tunnel, phir Nginx aur aakhir mein Gunicorn tak jaata hai. Nginx static files serve karta hai aur dynamic requests forward karta hai:

`Internet` → `Cloudflare Tunnel (cloudflared)` → `Nginx (127.0.0.1:8080)` → `Gunicorn (127.0.0.1:8000)`

Files ko in Termux locations par rakhein:

- **App aur Gunicorn/Cloudflared scripts:** `/data/data/com.termux/files/home/hostings/FreeSongs/` (`start-gunicorn.sh`, `stop-gunicorn.sh`, `status-gunicorn.sh`, `start-cloudflared.sh`, `.venv/`)
- **Cloudflare Tunnel token:** `/data/data/com.termux/files/home/.cloudflared/freesongs.token`
- **Nginx config:** `/data/data/com.termux/files/usr/etc/nginx/nginx.conf`
- **MuxPilot config aur wrapper scripts:** `/data/data/com.termux/files/home/termux-utils/config.yaml` aur `/data/data/com.termux/files/home/termux-utils/<UtilityName>/script.sh`
- **Logs folder:** `/data/data/com.termux/files/home/logs/` (`gunicorn.log`, `cloudflared.log`, `nginx-access.log`, `nginx-error.log`, aur app logs jaise `musivan.log`)

> **Permissions aur logs:** Termux commands normal Termux user ke roop mein chalayein; `su` shell mein rehne se `$HOME/logs` ya `$HOME/termux-utils` mein root-owned files ban sakti hain. Directories par sahi `rwx` permissions (`700` ya `755`) rakhein, taaki `cd` par `Permission denied` na aaye.

---

## Step 1: Directories aur Python virtual environment taiyaar karein

Zaroori folders banayein:

```bash
mkdir -p /data/data/com.termux/files/home/hostings/FreeSongs \
         /data/data/com.termux/files/home/.cloudflared \
         /data/data/com.termux/files/home/termux-utils/Musivan \
         /data/data/com.termux/files/home/logs \
         /data/data/com.termux/files/usr/tmp
```

Project virtual environment banayein aur `gunicorn` install karein:

```bash
cd /data/data/com.termux/files/home/hostings/FreeSongs && python3 -m venv .venv && .venv/bin/pip install --upgrade pip gunicorn
```

---

## Step 2: Gunicorn start, stop aur status scripts banayein

Teenon scripts `/data/data/com.termux/files/home/hostings/FreeSongs/` mein rakhein.

### `start-gunicorn.sh`

```bash
cat << 'EOF' > /data/data/com.termux/files/home/hostings/FreeSongs/start-gunicorn.sh
#!/data/data/com.termux/files/usr/bin/sh

APP_DIR="/data/data/com.termux/files/home/hostings/FreeSongs"
LOG_FILE="/data/data/com.termux/files/home/logs/gunicorn.log"

pkill -f '[g]unicorn.*FreeSongs.wsgi' 2>/dev/null

sleep 1

cd "$APP_DIR" || exit 1

nohup "$APP_DIR/.venv/bin/gunicorn" FreeSongs.wsgi:application \
	--bind 127.0.0.1:8000 \
	--workers 2 \
	--timeout 60 \
	--access-logfile "$LOG_FILE" \
	--error-logfile "$LOG_FILE" >> "$LOG_FILE" 2>&1 &
EOF
```

### `status-gunicorn.sh`

```bash
cat << 'EOF' > /data/data/com.termux/files/home/hostings/FreeSongs/status-gunicorn.sh
#!/data/data/com.termux/files/usr/bin/sh
curl -sS -o /dev/null \
	-w "Gunicorn HTTP %{http_code}\n" \
	--max-time 5 \
	-H "Host: localhost" \
	http://127.0.0.1:8000/
EOF
```

### `stop-gunicorn.sh`

```bash
cat << 'EOF' > /data/data/com.termux/files/home/hostings/FreeSongs/stop-gunicorn.sh
#!/data/data/com.termux/files/usr/bin/sh

APP_PATTERN="[g]unicorn.*FreeSongs.wsgi"
echo "Stopping Freesongs Gunicorn"

PIDS=$(pgrep -f "$APP_PATTERN" || true)

if [ -z "$PIDS" ]; then
	echo "Gunicorn is not active"
	exit 0
fi

for pid in $PIDS; do
	echo "Sending SIGTERM to PID:$pid"
	if kill -TERM "$pid" 2>/dev/null; then
		echo "SIGNAL SENT TO PID: $pid"
	else
		echo "failed stopping pid: $pid"
	fi
done

sleep 2

REMAINS=$(pgrep -f "$APP_PATTERN" || true)
if [ -z "$REMAINS" ]; then
	echo "stopped: gunicorn"
else
	echo "Gunicorn Process Still Up"
	echo"$REMAINS"
	exit 1
fi
EOF
```

Scripts executable banayein:

```bash
chmod +x /data/data/com.termux/files/home/hostings/FreeSongs/start-gunicorn.sh \
         /data/data/com.termux/files/home/hostings/FreeSongs/status-gunicorn.sh \
         /data/data/com.termux/files/home/hostings/FreeSongs/stop-gunicorn.sh
```

---

## Step 3: Nginx configure karein (`127.0.0.1:8080` → `127.0.0.1:8000`)

`/data/data/com.termux/files/usr/etc/nginx/nginx.conf` ko is configuration se set karein. Yeh logs ko `~/logs/` mein rakhta hai, `/static/` ko seedha static folder se serve karta hai aur `/` ko Gunicorn par proxy karta hai:

```bash
cat << 'EOF' > /data/data/com.termux/files/usr/etc/nginx/nginx.conf
worker_processes  1;

events {
    worker_connections  1024;
}

http {
    include       mime.types;
    default_type  application/octet-stream;

    sendfile        on;
    keepalive_timeout  65;

    access_log /data/data/com.termux/files/home/logs/nginx-access.log;
    error_log /data/data/com.termux/files/home/logs/nginx-error.log;

    server {
        listen 127.0.0.1:8080;
        server_name  musivan.rohiyaa.tech localhost;

        location /static/ {
            alias /data/data/com.termux/files/home/hostings/FreeSongs/static/;
            expires 7d;
            add_header Cache-Control "public, no-transform";
        }

        location / {
            proxy_pass http://127.0.0.1:8000;
            proxy_set_header Host $http_host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto https;
            proxy_set_header X-Forwarded-Host $http_host;
            proxy_redirect off;
        }
    }
}
EOF
```

Start ya reload karne se pehle syntax test karein:

```bash
nginx -t
```

---

## Step 4: Cloudflare token save karein aur `start-cloudflared.sh` configure karein

1. Tunnel token ko `/data/data/com.termux/files/home/.cloudflared/freesongs.token` mein rakhein aur file permissions restricted karein:

```bash
printf '%s' 'YOUR_CLOUDFLARED_TUNNEL_TOKEN' > /data/data/com.termux/files/home/.cloudflared/freesongs.token && chmod 600 /data/data/com.termux/files/home/.cloudflared/freesongs.token
```

2. `/data/data/com.termux/files/home/hostings/FreeSongs/start-cloudflared.sh` banayein. Script internet (`1.1.1.1` / `8.8.8.8`) ka wait karegi, token validate karegi, `cloudflared tunnel --protocol http2 run --token "$TOKEN"` chalayegi aur network drop par restart karegi:

```bash
cat << 'EOF' > /data/data/com.termux/files/home/hostings/FreeSongs/start-cloudflared.sh
#!/data/data/com.termux/files/usr/bin/sh
TOKEN_FILE="/data/data/com.termux/files/home/.cloudflared/freesongs.token"
LOG_FILE="/data/data/com.termux/files/home/logs/cloudflared.log"

pkill -f '[c]loudflared tunnel' 2>/dev/null
sleep 1

nohup sh -c '
  TOKEN_FILE="/data/data/com.termux/files/home/.cloudflared/freesongs.token"
  LOG_FILE="/data/data/com.termux/files/home/logs/cloudflared.log"

  while true; do
    while ! ping -c 1 -W 2 1.1.1.1 >/dev/null 2>&1 && ! ping -c 1 -W 2 8.8.8.8 >/dev/null 2>&1; do
      echo "$(date "+%Y-%m-%d %H:%M:%S") [net-wait] No internet yet, retrying in 5s..."
      sleep 5
    done

    TOKEN="$(tr -d "\r\n" < "$TOKEN_FILE")"
    if [ -z "$TOKEN" ] || [ "$TOKEN" = "abcde" ]; then
      echo "$(date "+%Y-%m-%d %H:%M:%S") [error] Missing or placeholder token in $TOKEN_FILE"
      sleep 10
      continue
    fi

    echo "$(date "+%Y-%m-%d %H:%M:%S") [tunnel] Starting cloudflared..."
    cloudflared tunnel --protocol http2 run --token "$TOKEN" &
    CF_PID=$!

    while kill -0 "$CF_PID" 2>/dev/null; do
      if ! ping -c 1 -W 3 1.1.1.1 >/dev/null 2>&1 && ! ping -c 1 -W 3 8.8.8.8 >/dev/null 2>&1; then
        echo "$(date "+%Y-%m-%d %H:%M:%S") [net-drop] Internet interrupted, restarting cloudflared..."
        kill "$CF_PID" 2>/dev/null
        wait "$CF_PID" 2>/dev/null
        break
      fi
      sleep 10
    done

    sleep 3
  done
' >>"$LOG_FILE" 2>&1 &
EOF
```

Script executable banayein:

```bash
chmod +x /data/data/com.termux/files/home/hostings/FreeSongs/start-cloudflared.sh
```

---

## Step 5: MuxPilot (`mux-pilot`) aur service wrapper (`script.sh`) setup karein

**[MuxPilot](https://github.com/RohitSingh-04/mux-pilot)** Termux utility scripts aur boot persistence manage karta hai. Config path `/data/data/com.termux/files/home/termux-utils/config.yaml` hai. Schema aur multiple apps ke baare mein [official configuration guide](https://github.com/RohitSingh-04/mux-pilot/blob/main/docs/config-yaml-setup.md) dekhein.

### 1. `config.yaml` configure karein

Har utility config mein list item (`-`) aur chaar keys hoti hain:

- `utility name`: `~/termux-utils/` ke andar subfolder ka naam, jaise `Musivan`.
- `script`: Us subfolder mein chalne wali executable script, jaise `script.sh`.
- `boot_persistent`: `true` ya `false`; boot par automatic run control karta hai.
- `logs`: Log file ka path.

Config file likhein:

```bash
cat << 'EOF' > /data/data/com.termux/files/home/termux-utils/config.yaml
- utility name: Musivan
  script: script.sh
  boot_persistent: true
  logs: /data/data/com.termux/files/home/logs/musivan.log
EOF
```

### 2. `Musivan` ke liye `script.sh` banayein

Yeh wrapper Gunicorn start karta hai, `127.0.0.1:8000` par uska HTTP status check karta hai, `/data/data/com.termux/files/usr/tmp/nginx.pid` use karke Nginx reload ya start karta hai, aur `start-cloudflared.sh` launch karta hai:

```bash
cat << 'EOF' > /data/data/com.termux/files/home/termux-utils/Musivan/script.sh
#!/data/data/com.termux/files/usr/bin/sh
export PATH="/data/data/com.termux/files/usr/bin:$PATH"
[ -f "$PREFIX/etc/profile" ] && . "$PREFIX/etc/profile"

echo "starting musivan service"
echo "------------------------"
echo "starting gunicorn"

APP="/data/data/com.termux/files/home/hostings/FreeSongs"
"$APP/start-gunicorn.sh"
sleep 2
echo "------------------------"
echo "checking gunicorn status"
"$APP/status-gunicorn.sh"
echo "------------------------"
sleep 2
echo "loading nginx"

PID_FILE="/data/data/com.termux/files/usr/tmp/nginx.pid"
if [ -f "$PID_FILE" ] && [ -n "$(cat "$PID_FILE" 2>/dev/null)" ] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
	nginx -s reload
else
	rm -f "$PID_FILE"
	pkill -x nginx 2>/dev/null || true
	nginx
fi

sleep 2
echo "------------------------"
echo "cloudflare running..."
"$APP/start-cloudflared.sh"
echo "------------------------"
echo "script completed"
EOF
```

`script.sh` executable banayein:

```bash
chmod +x /data/data/com.termux/files/home/termux-utils/Musivan/script.sh
```

---

## Step 6: Run, verify aur reboot ke baad chalu rakhein

Wrapper script chalayein aur output ko `config.yaml` wale `/data/data/com.termux/files/home/logs/musivan.log` mein bhi append karein:

```bash
/data/data/com.termux/files/home/termux-utils/Musivan/script.sh | tee -a /data/data/com.termux/files/home/logs/musivan.log
```

Gunicorn, Nginx aur `cloudflared` chal rahe hain ya nahi check karein:

```bash
/data/data/com.termux/files/home/hostings/FreeSongs/status-gunicorn.sh && pgrep -af 'nginx|cloudflared|gunicorn'
```

Zaroorat par logs dekhein:

```bash
tail -n 30 /data/data/com.termux/files/home/logs/gunicorn.log /data/data/com.termux/files/home/logs/cloudflared.log /data/data/com.termux/files/home/logs/nginx-error.log
```

Reboot persistence ke liye:

- `config.yaml` mein `boot_persistent: true` rakhein aur device startup par MuxPilot boot runner chalayein. Isse `boot_persistent: true` entries automatically execute hongi.
- Boot flow mein `termux-wake-lock` use karte hain to device ko charger ya stable power par rakhein, taaki Termux aur network daemons active reh saken.

---

## Saath mein istemal ki ja sakne wali Termux utilities

- **[Battery Manager (`RohitSingh-04/Battery-Manager`)](https://github.com/RohitSingh-04/Battery-Manager):** Device ki battery setup aur charging manage karne ki utility.
- **[SSH Manager (`RohitSingh-04/SSH-Manager`)](https://github.com/RohitSingh-04/SSH-Manager):** OpenSSH setup aur management ke liye single-click utility.

---

**Credits:**

- [github.com/RohitSingh-04](https://github.com/RohitSingh-04)
- [rohiyaa.tech](https://rohiyaa.tech)
