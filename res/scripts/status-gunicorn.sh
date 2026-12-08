#!/data/data/com.termux/files/usr/bin/sh
curl -sS -o /dev/null \
	-w "Gunicorn HTTP %{http_code}\n" \
	--max-time 5 \
	-H "Host: localhost" \
	http://127.0.0.1:8000/
