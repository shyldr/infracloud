#!/usr/bin/env bash
# Stopt de Flask-apps die met start_apps.sh gestart werden (via .pid-bestanden).
set -uo pipefail
BASE="${BASE:-$HOME/flask_deploy}"
for APP in flask_app flask_app_login; do
  PIDF="$BASE/run/$APP.pid"
  if [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF")" 2>/dev/null; then
    echo "== Stoppen: $APP (PID $(cat "$PIDF"))"
    kill "$(cat "$PIDF")"; sleep 1
  fi
  rm -f "$PIDF"
done
