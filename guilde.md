# Termux Self-Hosting & MuxPilot Server Setup Guide

This step-by-step reference guide covers setting up **Gunicorn**, **Nginx**, **Cloudflare Tunnel (`cloudflared`)**, and **MuxPilot** on a rooted Android device running **Termux** (`onclite` / Redmi Y3), built around your live **Musivan** (`FreeSongs` → `musivan.rohiyaa.tech`) configuration.

---

## Architecture & File Layout

Traffic flows from the internet through Cloudflare Tunnel into Nginx, which serves static assets and proxies dynamic traffic to Gunicorn:

`Internet` → `Cloudflare Tunnel (cloudflared)` → `Nginx (127.0.0.1:8080)` → `Gunicorn (127.0.0.1:8000)`

Keep your files in these exact Termux locations:

* **App & Gunicorn/Cloudflared scripts:** `/data/data/com.termux/files/home/hostings/FreeSongs/` (`start-gunicorn.sh`, `stop-gunicorn.sh`, `status-gunicorn.sh`, `start-cloudflared.sh`, `.venv/`)


* **Cloudflare Tunnel token:** `/data/data/com.termux/files/home/.cloudflared/freesongs.token`


* **Nginx config:** `/data/data/com.termux/files/usr/etc/nginx/nginx.conf`


* **MuxPilot config & wrapper scripts:** `/data/data/com.termux/files/home/termux-utils/config.yaml` and `/data/data/com.termux/files/home/termux-utils/<UtilityName>/script.sh`


* **Logs directory:** `/data/data/com.termux/files/home/logs/` (`gunicorn.log`, `cloudflared.log`, `nginx-access.log`, `nginx-error.log`, and per-app logs such as `musivan.log`)



> **Note on permissions & logs:** Run Termux commands as your normal Termux user rather than leaving root (`su`) shells creating root-owned files inside `$HOME/logs` or `$HOME/termux-utils`, and make sure directories have `rwx` (`700` or `755`) permissions so `cd` never fails with `Permission denied`.

---

## Step 1: Prepare Directories & Python Virtual Environment

Create the required directories and set up your project virtual environment with `gunicorn` installed via `pip`:

```bash
mkdir -p /data/data/com.termux/files/home/hostings/FreeSongs \
         /data/data/com.termux/files/home/.cloudflared \
         /data/data/com.termux/files/home/termux-utils/Musivan \
         /data/data/com.termux/files/home/logs \
         /data/data/com.termux/files/usr/tmp

```

```bash
cd /data/data/com.termux/files/home/hostings/FreeSongs && python3 -m venv .venv && .venv/bin/pip install --upgrade pip gunicorn

```

---

## Step 2: Set Up Gunicorn (`start`, `stop`, `status`)

Create the three Gunicorn lifecycle scripts inside `/data/data/com.termux/files/home/hostings/FreeSongs/`.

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



Make the Gunicorn scripts executable:

```bash
chmod +x /data/data/com.termux/files/home/hostings/FreeSongs/start-gunicorn.sh \
         /data/data/com.termux/files/home/hostings/FreeSongs/status-gunicorn.sh \
         /data/data/com.termux/files/home/hostings/FreeSongs/stop-gunicorn.sh

```

---

## Step 3: Configure Nginx (`127.0.0.1:8080` → `127.0.0.1:8000`)

Edit `/data/data/com.termux/files/usr/etc/nginx/nginx.conf` so Nginx writes logs to `/data/data/com.termux/files/home/logs/`, serves `/static/` directly from `/data/data/com.termux/files/home/hostings/FreeSongs/static/`, and proxies `/` to `[http://127.0.0.1:8000](http://127.0.0.1:8000)` with forwarded headers:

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



Test the Nginx syntax before starting or reloading:

```bash
nginx -t

```

---

## Step 4: Store Cloudflare Token & Configure `start-cloudflared.sh`

1. Store your Cloudflare Tunnel token in `/data/data/com.termux/files/home/.cloudflared/freesongs.token` (with no trailing newline issues) and restrict file permissions:



```bash
printf '%s' 'YOUR_CLOUDFLARED_TUNNEL_TOKEN' > /data/data/com.termux/files/home/.cloudflared/freesongs.token && chmod 600 /data/data/com.termux/files/home/.cloudflared/freesongs.token

```

2. Create `/data/data/com.termux/files/home/hostings/FreeSongs/start-cloudflared.sh`, which waits for internet reachability (`1.1.1.1` / `8.8.8.8`), validates the token file, runs `cloudflared tunnel --protocol http2 run --token "$TOKEN"`, and restarts automatically on network drops:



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



Make `start-cloudflared.sh` executable:

```bash
chmod +x /data/data/com.termux/files/home/hostings/FreeSongs/start-cloudflared.sh

```

---

## Step 5: Set Up MuxPilot (`mux-pilot`) & Service Wrapper (`script.sh`)

**[MuxPilot](https://github.com/RohitSingh-04/mux-pilot)** orchestrates Termux utility scripts and boot persistence using `/data/data/com.termux/files/home/termux-utils/config.yaml`. See the official configuration documentation at **[`docs/config-yaml-setup.md`](https://github.com/RohitSingh-04/mux-pilot/blob/main/docs/config-yaml-setup.md)** for full details on schema options and multi-app setups.

### 1. Configure `config.yaml`

In `/data/data/com.termux/files/home/termux-utils/config.yaml`, each utility is a list item (`-`) with four keys:

* `utility name`: Subfolder name inside `~/termux-utils/` (e.g., `Musivan`)


* `script`: Executable script filename inside that subfolder (e.g., `script.sh`)


* `boot_persistent`: Boolean (`true` or `false`) controlling whether it runs automatically on boot


* `logs`: Log file path (e.g., `/data/data/com.termux/files/home/logs/musivan.log`)



Write `/data/data/com.termux/files/home/termux-utils/config.yaml`:

```bash
cat << 'EOF' > /data/data/com.termux/files/home/termux-utils/config.yaml
- utility name: Musivan
  script: script.sh
  boot_persistent: true
  logs: /data/data/com.termux/files/home/logs/musivan.log
EOF

```



### 2. Create `script.sh` for `Musivan`

Create `/data/data/com.termux/files/home/termux-utils/Musivan/script.sh` to start Gunicorn, check its HTTP status on `127.0.0.1:8000`, reload or start Nginx cleanly using `/data/data/com.termux/files/usr/tmp/nginx.pid`, and launch `start-cloudflared.sh`:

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



Make `script.sh` executable:

```bash
chmod +x /data/data/com.termux/files/home/termux-utils/Musivan/script.sh

```

---

## Step 6: Run, Verify, and Keep Live After Reboot

Run the wrapper script and log its output to `/data/data/com.termux/files/home/logs/musivan.log` (matching `config.yaml`):

```bash
/data/data/com.termux/files/home/termux-utils/Musivan/script.sh | tee -a /data/data/com.termux/files/home/logs/musivan.log

```

Verify Gunicorn, Nginx, and `cloudflared` are up and inspect logs if needed:

```bash
/data/data/com.termux/files/home/hostings/FreeSongs/status-gunicorn.sh && pgrep -af 'nginx|cloudflared|gunicorn'

```

```bash
tail -n 30 /data/data/com.termux/files/home/logs/gunicorn.log /data/data/com.termux/files/home/logs/cloudflared.log /data/data/com.termux/files/home/logs/nginx-error.log

```

For reboot persistence:

* Set `boot_persistent: true` in `config.yaml` and run your **MuxPilot** (`[github.com/RohitSingh-04/mux-pilot](https://github.com/RohitSingh-04/mux-pilot)`) boot runner on device startup so entries with `boot_persistent: true` execute automatically.


* If you also use `termux-wake-lock` in your boot flow, keep the device plugged in or on a stable charger so Termux and network daemons stay awake across reboots.

---

## Companion Termux Utilities

* **[Battery Manager (`RohitSingh-04/Battery-Manager`)](https://github.com/RohitSingh-04/Battery-Manager):** Utility for battery setup and charging management on your device.
* **[SSH Manager (`RohitSingh-04/SSH-Manager`)](https://github.com/RohitSingh-04/SSH-Manager):** Single-click utility for OpenSSH setup and management.

---

**Credits:**

* [github.com/RohitSingh-04](https://github.com/RohitSingh-04)
* [https://rohiyaa.tech](https://rohiyaa.tech)