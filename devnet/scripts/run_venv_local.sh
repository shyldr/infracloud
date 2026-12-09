#!/usr/bin/env bash
# Deel A - Python VENV op de LABVM: beide apps in een eigen venv starten.
# Gebruik:  bash scripts/run_venv_local.sh        (stoppen: Ctrl+C)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export SECRET_KEY="${SECRET_KEY:-$(python3 -c 'import secrets; print(secrets.token_hex(32))')}"

for APP in flask_app flask_app_login; do
  cd "$ROOT/$APP"
  if [ ! -d venv ]; then
    echo ">> venv aanmaken voor $APP"
    python3 -m venv venv
  fi
  ./venv/bin/python -m pip install --quiet --upgrade pip
  ./venv/bin/python -m pip install --quiet -r requirements.txt
done

IP=$(hostname -I | awk '{print $1}')
echo ">> flask_app        -> http://$IP:5050"
echo ">> flask_app_login  -> https://$IP:5555   (self-signed certificaat)"

cd "$ROOT/flask_app"       && ./venv/bin/python flask_app.py &
PID1=$!
cd "$ROOT/flask_app_login" && ./venv/bin/python flask_app_login.py &
PID2=$!
trap 'kill $PID1 $PID2 2>/dev/null' INT TERM EXIT
wait
