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
