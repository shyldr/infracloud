#!/usr/bin/env bash
# Stopt de venv-apps (nodig voor Docker: poorten 5050/5555 vrijmaken)
BASE="${BASE:-$HOME/deploy}"
for APP in flask_app flask_app_login; do
  PIDF="$BASE/run/$APP.pid"
  [ -f "$PIDF" ] && kill "$(cat "$PIDF")" 2>/dev/null && echo "$APP gestopt"; rm -f "$PIDF"
done
pkill -f "venvs/flask_app" 2>/dev/null || true
