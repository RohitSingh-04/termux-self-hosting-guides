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
