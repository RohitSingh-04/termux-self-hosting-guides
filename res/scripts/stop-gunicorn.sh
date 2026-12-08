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
