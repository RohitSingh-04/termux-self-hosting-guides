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
