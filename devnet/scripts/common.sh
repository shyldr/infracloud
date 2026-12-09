#!/usr/bin/env bash
# Gedeelde instellingen + "laatste versie ophalen uit GitHub" (privé repo via deploy key).
APP_USER="$(id -un)"
BASE="${BASE:-$HOME/deploy}"
REPO_DIR="$BASE/repo"
REPO_URL="${REPO_URL:-git@github.com:naskobx/flask-deployment.git}"
BRANCH="${BRANCH:-main}"
DEPLOY_KEY="$HOME/.ssh/github_deploy"

fetch_repo() {
  # Privé repo: de server leest met een read-only deploy key (staat NIET in GitHub).
  if [ ! -f "$DEPLOY_KEY" ]; then
    mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
    ssh-keygen -t ed25519 -N "" -C "ubuntu-te deploy key" -f "$DEPLOY_KEY" >/dev/null
    echo "!! Nieuwe deploy key aangemaakt. Voeg deze PUBLIEKE sleutel toe in GitHub:"
    echo "   repo -> Settings -> Deploy keys -> Add deploy key (read-only)"
    cat "$DEPLOY_KEY.pub"
    echo "   Voer daarna het deployscript opnieuw uit."
    exit 2
  fi
  export GIT_SSH_COMMAND="ssh -i $DEPLOY_KEY -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new"
  echo ">> Laatste versie ophalen: $REPO_URL ($BRANCH)"
  if [ -d "$REPO_DIR/.git" ]; then
    git -C "$REPO_DIR" fetch --quiet origin "$BRANCH"
    git -C "$REPO_DIR" reset --quiet --hard "origin/$BRANCH"
  else
    git clone --quiet --branch "$BRANCH" "$REPO_URL" "$REPO_DIR"
  fi
  echo "   commit: $(git -C "$REPO_DIR" log -1 --format='%h %s')"
}

secret_env() {
  # SECRET_KEY eenmalig genereren, enkel op de server (chmod 600), nooit in GitHub
  if [ ! -f "$BASE/.env" ]; then
    echo "SECRET_KEY=$(python3 -c 'import secrets; print(secrets.token_hex(32))')" > "$BASE/.env"
    chmod 600 "$BASE/.env"
  fi
}
