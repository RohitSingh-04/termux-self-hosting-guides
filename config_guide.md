## 1. Nginx Configuration (`/data/data/com.termux/files/usr/etc/nginx/nginx.conf`)

Nginx acts as the reverse proxy and static-file server in front of Gunicorn.

```nginx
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

```

### What Each Nginx Setting Means

* `worker_processes 1;` and `worker_connections 1024;`: Runs one Nginx worker process capable of handling up to `1024` concurrent connections—lightweight and well-suited to a phone/Termux environment.


* `include mime.types;` and `default_type application/octet-stream;`: Maps file extensions (like `.css`, `.js`, `.png`) to proper `Content-Type` headers, falling back to binary stream when unknown.


* `sendfile on;` and `keepalive_timeout 65;`: Transfers files efficiently at the kernel level and keeps client connections open for up to `65` seconds to reduce connection overhead.


* `access_log` and `error_log`: Writes request logs and Nginx error logs directly into `/data/data/com.termux/files/home/logs/` so everything is centralized.


* `listen 127.0.0.1:8080;`: Binds Nginx strictly to localhost (`127.0.0.1`) on port `8080`, so external traffic reaches it through Cloudflare Tunnel rather than exposing a raw open port.


* `server_name musivan.rohiyaa.tech localhost;`: Matches requests targeting your domain or local loopback checks.


* `location /static/ ... alias ...`: Serves static assets directly from `/data/data/com.termux/files/home/hostings/FreeSongs/static/` with a `7`-day browser cache (`expires 7d` and `Cache-Control`), bypassing Django/Gunicorn for static files.


* `location / ... proxy_pass [http://127.0.0.1:8000](http://127.0.0.1:8000);`: Forwards all other requests to Gunicorn on port `8000`.


* `proxy_set_header ...` and `proxy_redirect off;`: Passes the original `Host`, client IP (`X-Real-IP`, `X-Forwarded-For`), original `Host` (`X-Forwarded-Host`), and `X-Forwarded-Proto https` (crucial for Django `CSRF_TRUSTED_ORIGINS` and HTTPS awareness behind Cloudflare), while leaving redirect URLs untouched.



---

## 2. Gunicorn Configuration (`start-gunicorn.sh`)

Gunicorn does not use a separate `.conf` file here; its runtime configuration is passed as CLI flags inside `/data/data/com.termux/files/home/hostings/FreeSongs/start-gunicorn.sh`.

```sh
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

```

### What Each Gunicorn Setting Means

* `.venv/bin/gunicorn FreeSongs.wsgi:application`: Uses Gunicorn from your project virtual environment and points to the `application` WSGI callable inside `FreeSongs/wsgi.py`.


* `--bind 127.0.0.1:8000`: Listens only on local interface `127.0.0.1` port `8000`, where Nginx proxies requests.


* `--workers 2`: Spawns `2` worker processes to handle concurrent Django requests without starving phone RAM/CPU.


* `--timeout 60`: Kills and restarts a silent worker if a request takes longer than `60` seconds.


* `--access-logfile` & `--error-logfile` (`>> "$LOG_FILE" 2>&1`): Sends Gunicorn access logs, error logs, and `nohup` output to `/data/data/com.termux/files/home/logs/gunicorn.log`.



---

## 3. Cloudflare Tunnel Configuration (Token File + `start-cloudflared.sh`)

Instead of a local `config.yml` tunnel file, your setup uses a **Cloudflare Tunnel token file** (`/data/data/com.termux/files/home/.cloudflared/freesongs.token`) paired with `start-cloudflared.sh` (while public hostname routing—such as `musivan.rohiyaa.tech` to `[http://127.0.0.1:8080](http://127.0.0.1:8080)`—is managed on your Cloudflare Tunnel).

### Token File (`/data/data/com.termux/files/home/.cloudflared/freesongs.token`)

```text
<your-cloudflare-tunnel-token>

```

### Runner Script (`/data/data/com.termux/files/home/hostings/FreeSongs/start-cloudflared.sh`)

```sh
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

```

### What Each Cloudflare Setting Means

* `TOKEN_FILE` (`~/.cloudflared/freesongs.token`): Keeps the tunnel credential separate from the script so you can rotate/update the token without editing script logic.


* `tr -d "\r\n" < "$TOKEN_FILE"`: Strips carriage returns (`\r`) and newlines (`\n`) so whitespace from text editors or copy-paste never breaks authentication.


* `[ -z "$TOKEN" ] || [ "$TOKEN" = "abcde" ]`: Guard check that stops `cloudflared` from launching with an empty or unreplaced placeholder token.


* `ping -c 1 -W 2 1.1.1.1` / `8.8.8.8`: Waits until outbound internet is up before starting the tunnel, and detects drops every `10` seconds while running so a stuck tunnel after network switching gets restarted.


* `cloudflared tunnel --protocol http2 run --token "$TOKEN"`: Runs the remotely configured tunnel over `http2`, which is often more reliable than `quic` on restricted mobile/carrier networks.



---

## 4. MuxPilot Configuration (`/data/data/com.termux/files/home/termux-utils/config.yaml`)

`config.yaml` defines which Termux utility scripts exist, whether they run automatically on boot, and where their logs live.

```yaml
- utility name: Musivan
  script: script.sh
  boot_persistent: true
  logs: /data/data/com.termux/files/home/logs/musivan.log

```

### What Each MuxPilot Key Means

* `- utility name: Musivan`: A YAML list entry naming the utility; maps to the subfolder `/data/data/com.termux/files/home/termux-utils/Musivan/`.


* `script: script.sh`: The executable script inside that utility subfolder that MuxPilot runs (`~/termux-utils/Musivan/script.sh`).


* `boot_persistent: true`: Marks the utility to run automatically on boot (`false` disables auto-start on boot while keeping it in `config.yaml`).


* `logs: /data/data/com.termux/files/home/logs/musivan.log`: Specifies the log file path associated with this utility entry.