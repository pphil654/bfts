#!/bin/bash
# Waits for the database to accept connections, then starts the app.
# Prints the host and port it is using, which makes connection problems easy to diagnose in the Railway logs.

HOST="${MYSQLHOST:-localhost}"
PORT="${MYSQLPORT:-3306}"

echo "[start] Database target: ${HOST}:${PORT}"

if [ -n "${SPRING_DATASOURCE_URL}" ]; then
  echo "[start] SPRING_DATASOURCE_URL is set, skipping wait"
else
  for i in $(seq 1 45); do
    if timeout 3 bash -c "echo > /dev/tcp/${HOST}/${PORT}" 2>/dev/null; then
      echo "[start] Database is reachable (attempt ${i})"
      break
    fi
    echo "[start] Waiting for database at ${HOST}:${PORT} (attempt ${i}/45)"
    sleep 2
  done
fi

exec java -jar /app/app.jar
