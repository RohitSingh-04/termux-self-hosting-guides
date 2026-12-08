# Configuration Guide: Nginx, Gunicorn, Cloudflare Tunnel aur MuxPilot

Yeh guide aapke Termux-based hosting setup ke configuration ko samjhati hai. Examples **Musivan** (`FreeSongs`) setup ke paths aur values par based hain. Apne domain, project aur paths ke hisaab se values badlein.

---

## 1. Nginx Configuration (`/data/data/com.termux/files/usr/etc/nginx/nginx.conf`)

Nginx, Gunicorn ke aage reverse proxy aur static-file server ki tarah kaam karta hai.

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

### Nginx ke settings ka matlab

- `worker_processes 1;` aur `worker_connections 1024;`: Ek Nginx worker chalta hai, jo ek waqt mein 1024 tak connections handle kar sakta hai. Phone/Termux ke liye yeh halka setup hai.
- `include mime.types;` aur `default_type application/octet-stream;`: `.css`, `.js`, `.png` jaise extensions ke liye sahi `Content-Type` set karta hai. Unknown type ke liye binary stream use hoti hai.
- `sendfile on;` aur `keepalive_timeout 65;`: Files ko kernel-level par efficiently bhejta hai aur client connection ko 65 seconds tak khula rakh sakta hai.
- `access_log` aur `error_log`: Request aur error logs ko `/data/data/com.termux/files/home/logs/` mein rakhta hai.
- `listen 127.0.0.1:8080;`: Nginx sirf localhost ke port `8080` par sunta hai. Public traffic Cloudflare Tunnel se aata hai; raw port internet par expose nahi hota.
- `server_name musivan.rohiyaa.tech localhost;`: Aapke domain ya local loopback checks ke requests match karta hai.
- `location /static/ ... alias ...`: Static files ko seedha specified folder se serve karta hai aur 7 din ke liye browser cache set karta hai. Isse static requests Django/Gunicorn tak nahi jaati.
- `location / ... proxy_pass http://127.0.0.1:8000;`: Baaki requests ko port `8000` par Gunicorn tak forward karta hai.
- `proxy_set_header ...` aur `proxy_redirect off;`: Original `Host`, client IP aur forwarded host/protocol headers bhejta hai. Cloudflare ke peeche HTTPS samajhne aur Django `CSRF_TRUSTED_ORIGINS` jaise setup ke liye `X-Forwarded-Proto https` kaam aata hai. Redirect URLs ko Nginx rewrite nahi karta.

---

## 2. Gunicorn Configuration (`start-gunicorn.sh`)

Yahan alag Gunicorn `.conf` file nahi hai. Runtime settings `/data/data/com.termux/files/home/hostings/FreeSongs/start-gunicorn.sh` ke command-line flags mein diye gaye hain.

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

### Gunicorn settings ka matlab

- `.venv/bin/gunicorn FreeSongs.wsgi:application`: Project ke virtual environment wala Gunicorn chalata hai aur `FreeSongs/wsgi.py` ke `application` callable ko use karta hai.
- `--bind 127.0.0.1:8000`: Sirf local interface ke port `8000` par sunta hai; Nginx yahin requests forward karta hai.
- `--workers 2`: Django requests ko handle karne ke liye do worker processes chalata hai.
- `--timeout 60`: 60 seconds tak response na dene wale worker ko restart karta hai.
- `--access-logfile`, `--error-logfile` aur `>> "$LOG_FILE" 2>&1`: Access/error logs aur `nohup` output ko `gunicorn.log` mein likhte hain.

---

## 3. Cloudflare Tunnel Configuration (Token file + `start-cloudflared.sh`)

Is setup mein local tunnel `config.yml` ke bajay token file (`/data/data/com.termux/files/home/.cloudflared/freesongs.token`) use hoti hai. `start-cloudflared.sh` tunnel chalata hai. Public hostname routing—jaise `musivan.rohiyaa.tech` ko `http://127.0.0.1:8080` par bhejna—Cloudflare Tunnel dashboard mein configure hoti hai.

### Token file

`/data/data/com.termux/files/home/.cloudflared/freesongs.token` mein apna asli tunnel token rakhein:

```text
<your-cloudflare-tunnel-token>
```

### Runner script

`/data/data/com.termux/files/home/hostings/FreeSongs/start-cloudflared.sh`:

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

### Cloudflare settings ka matlab

- `TOKEN_FILE`: Tunnel credential ko script se alag rakhta hai, taaki token badalne par script edit na karni pade.
- `tr -d "\r\n" < "$TOKEN_FILE"`: Text editor ya copy-paste se aaye carriage return/newline hataata hai.
- `[ -z "$TOKEN" ] || [ "$TOKEN" = "abcde" ]`: Empty ya placeholder token hone par tunnel ko chalne se rokta hai.
- `ping -c 1 -W 2 1.1.1.1` / `8.8.8.8`: Internet available hone tak wait karta hai. Chalti tunnel ke dauran har 10 seconds mein connection check hota hai.
- `cloudflared tunnel --protocol http2 run --token "$TOKEN"`: Token ke saath HTTP/2 transport use karke tunnel chalata hai; restricted mobile/carrier networks par yeh QUIC se zyada reliable ho sakta hai.

---

## 4. MuxPilot Configuration (`config.yaml`)

`config.yaml` batata hai ki kaunse Termux utility scripts maujood hain, boot par chalne chahiye ya nahi, aur unke logs kahan honge.

`/data/data/com.termux/files/home/termux-utils/config.yaml`:

```yaml
- utility name: Musivan
  script: script.sh
  boot_persistent: true
  logs: /data/data/com.termux/files/home/logs/musivan.log
```

### MuxPilot keys ka matlab

- `utility name: Musivan`: Utility ka naam; yeh `~/termux-utils/Musivan/` subfolder se juda hai.
- `script: script.sh`: Us utility folder ke andar chalne wali script (`~/termux-utils/Musivan/script.sh`).
- `boot_persistent: true`: Boot par utility ko automatically chalata hai. `false` karne par config entry rahegi, lekin boot autostart band hoga.
- `logs`: Is utility ke log file ka path.
