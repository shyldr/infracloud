#!/usr/bin/env bash
# Deel 1 - stap 5: geautomatiseerde deployment (Python venv) op ubuntu-te.
#  1. laatste versie ophalen uit GitHub
#  2. prep-script uitvoeren (mappen, venv, requirements)
#  3. beide Flask-apps starten in hun venv (nohup, log + pid)
# Uitvoeren als gewone gebruiker (cisco), NIET met sudo:  bash deploy_venv.sh
set -euo pipefail
cd "$(dirname "$0")"; source ./common.sh

mkdir -p "$BASE"
fetch_repo
echo ">> Prep-script uitvoeren"
sudo BASE="$BASE" bash ./prep_venv.sh
secret_env

for APP in flask_app flask_app_login; do
  PIDF="$BASE/run/$APP.pid"; LOG="$BASE/logs/$APP.log"
  if [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF")" 2>/dev/null; then
    echo ">> Vorige $APP stoppen (PID $(cat "$PIDF"))"; kill "$(cat "$PIDF")"; sleep 1
  fi
  echo ">> $APP starten in venv $BASE/venvs/$APP"
  cd "$REPO_DIR/$APP"
  set -a; source "$BASE/.env"; set +a
  DB_PATH="$BASE/data/login.db" nohup "$BASE/venvs/$APP/bin/python" "$APP.py" > "$LOG" 2>&1 &
  echo $! > "$PIDF"
done

sleep 3
echo ">> Controle"
for APP in flask_app flask_app_login; do
  kill -0 "$(cat "$BASE/run/$APP.pid")" 2>/dev/null && echo "   $APP draait (PID $(cat "$BASE/run/$APP.pid"))" || { echo "   $APP FOUT, zie $BASE/logs/$APP.log"; tail -5 "$BASE/logs/$APP.log"; }
done
ss -lntp | grep -E ':(5050|5555) ' || true
echo ">> Deployment (venv) klaar: http://10.123.0.254:5050  https://10.123.0.254:5555"
