#!/usr/bin/env bash
# =====================================================================
# Start beide Flask-apps in hun venv op de server (nohup, achtergrond).
# Stopt eerst een eventueel draaiende vorige versie (via het .pid-bestand).
#   flask_app        -> http://<server>:5050
#   flask_app_login  -> https://<server>:5555  (self-signed / adhoc TLS)
# =====================================================================
set -euo pipefail

BASE="${BASE:-$HOME/flask_deploy}"
APP_ROOT="${APP_ROOT:-$BASE/repo/devnet}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

bash "$SCRIPT_DIR/stop_apps.sh"

# SECRET_KEY inlezen (staat niet in GitHub)
set -a; . "$BASE/secret.env"; set +a
export DB_PATH="$BASE/data/user.db"

start() {   # $1 = app, $2 = poort
  local APP=$1 PORT=$2
  echo "== Starten: $APP op poort $PORT"
  cd "$APP_ROOT/$APP"
  PORT=$PORT nohup "$BASE/venvs/$APP/bin/python" "$APP.py" \
      > "$BASE/logs/$APP.log" 2>&1 &
  echo $! > "$BASE/run/$APP.pid"
  echo "   PID $(cat "$BASE/run/$APP.pid"), log: $BASE/logs/$APP.log"
}

start flask_app 5050
start flask_app_login 5555

echo "== Wachten tot de apps antwoorden (health check)"
ok=0
for i in $(seq 1 20); do
  a=$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:5050/health || true)
  b=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:5555/health || true)
  if [ "$a" = 200 ] && [ "$b" = 200 ]; then ok=1; break; fi
  sleep 1
done
ss -lntp 2>/dev/null | grep -E ':(5050|5555)\b' || true
if [ $ok = 1 ]; then echo "== Beide apps zijn actief."; else
  echo "== FOUT: apps antwoorden niet. Laatste logregels:"; tail -n 20 "$BASE"/logs/*.log; exit 1; fi
