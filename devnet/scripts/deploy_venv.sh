#!/usr/bin/env bash
# Voormiddag - Geautomatiseerde deployment (venv + systemd) vanuit GitHub
# op de CML Linux-server.
# Vereist: sudo bash prepare_server.sh
# Gebruik:  sudo bash deploy_venv.sh
#           (andere repo: sudo REPO_URL=https://github.com/<account>/<repo>.git SUBDIR=<map> bash deploy_venv.sh)
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Voer uit met sudo."; exit 1; }
REPO_URL="${REPO_URL:-https://github.com/shyldr/infracloud.git}"
BRANCH="${BRANCH:-main}"
SUBDIR="${SUBDIR:-devnet}"          # map in de repo waarin de apps staan
REPO_DIR=/opt/infracloud
DEST="$REPO_DIR/$SUBDIR"

echo ">> Code ophalen uit $REPO_URL ($BRANCH)"
if [ -d "$REPO_DIR/.git" ]; then
  git -C "$REPO_DIR" fetch --all && git -C "$REPO_DIR" reset --hard "origin/$BRANCH"
else
  git clone --branch "$BRANCH" "$REPO_URL" "$REPO_DIR"
fi

# Secret key eenmalig genereren en veilig bewaren
ENV_FILE=/etc/flaskapps.env
if [ ! -f "$ENV_FILE" ]; then
  echo "SECRET_KEY=$(python3 -c 'import secrets; print(secrets.token_hex(32))')" > "$ENV_FILE"
  echo "DB_PATH=$DEST/flask_app_login/data/user.db" >> "$ENV_FILE"
  chmod 600 "$ENV_FILE"
fi

for APP in flask_app flask_app_login; do
  echo ">> venv + dependencies voor $APP"
  python3 -m venv "$DEST/$APP/venv"
  "$DEST/$APP/venv/bin/python" -m pip install --quiet --upgrade pip
  "$DEST/$APP/venv/bin/python" -m pip install --quiet -r "$DEST/$APP/requirements.txt"
  mkdir -p "$DEST/$APP/data"

  echo ">> systemd-service voor $APP"
  cat > "/etc/systemd/system/$APP.service" <<EOF
[Unit]
Description=$APP (Flask, Python venv)
After=network-online.target

[Service]
User=flask
Group=flask
WorkingDirectory=$DEST/$APP
EnvironmentFile=$ENV_FILE
ExecStart=$DEST/$APP/venv/bin/python $DEST/$APP/$APP.py
Restart=always
NoNewPrivileges=true
ProtectSystem=full
PrivateTmp=true

[Install]
WantedBy=multi-user.target
EOF
done

chown -R flask:flask "$DEST"
systemctl daemon-reload
systemctl enable flask_app flask_app_login
systemctl restart flask_app flask_app_login

sleep 3
systemctl --no-pager status flask_app flask_app_login | grep -E "●|Active"
IP=$(hostname -I | awk '{print $1}')
echo ">> Deployment klaar: http://$IP:5050  en  https://$IP:5555"
