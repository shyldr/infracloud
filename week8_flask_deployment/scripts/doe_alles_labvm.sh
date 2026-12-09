#!/usr/bin/env bash
# =====================================================================
# ALLES-IN-EEN voor week 8 deel 1 - uitvoeren OP DE LABVM, in de map
# week8_flask_deployment:      bash scripts/doe_alles_labvm.sh
#
#   1. privé GitHub-repository naskobx/flask-deployment aanmaken + pushen
#   2. SSH-sleutel van de LABVM naar ubuntu-te (eenmalig)
#   3. read-only deploy key op ubuntu-te aanmaken en in GitHub zetten
#   4. router-1: Static PAT 5555 toevoegen + NAT controleren
#   5. geautomatiseerde deployment (deploy_venv.sh)
#   6. end-to-end tests: op de server, intern en extern
# Alle uitvoer komt in resultaten/ (voor de screenshots in het portfolio).
#
# Wachtwoorden typ je zelf wanneer erom gevraagd wordt (labwachtwoord
# 'cisco' voor ubuntu-te en router-1). Het script bewaart geen wachtwoorden.
# =====================================================================
set -uo pipefail

GH_USER="${GH_USER:-naskobx}"
REPO_NAME="${REPO_NAME:-flask-deployment}"
ROUTER="${ROUTER:-10.10.20.1}"          # router-1 outside (SSH naar de router zelf: poort 22)
SERVER="${SERVER:-10.10.20.1}"          # ubuntu-te via Static PAT
SSH_PORT="${SSH_PORT:-2222}"
SSH_USER="${SSH_USER:-cisco}"
REPO_URL="git@github.com:$GH_USER/$REPO_NAME.git"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/resultaten"; mkdir -p "$OUT"
SRV=(ssh -p "$SSH_PORT" -o StrictHostKeyChecking=accept-new "$SSH_USER@$SERVER")
cd "$ROOT"

stap() { echo; echo "=================== $* ==================="; }
ja()   { [ "${ASSUME_YES:-0}" = 1 ] && return 0; read -r -p "$1 [j/n] " a; [[ "$a" =~ ^[jJyY] ]]; }
log()  { tee "$OUT/$1"; }   # uitvoer tonen en bewaren

# ---------------------------------------------------------------- 1
stap "1. GitHub: privé-repository $GH_USER/$REPO_NAME"
if [ ! -d .git ]; then git init -q -b main && git add -A && git commit -qm "Week 8: Flask venv-deployment"; fi
echo "Controle: geen geheimen in de repository"
git ls-files | grep -Ei '\.db$|secret|\.env$|\.pem$|\.key$|id_' && { echo "STOP: geheim bestand in git!"; exit 1; } || echo "OK - geen geheimen"
if command -v gh >/dev/null && gh auth status >/dev/null 2>&1; then
  gh repo view "$GH_USER/$REPO_NAME" >/dev/null 2>&1 \
    || gh repo create "$GH_USER/$REPO_NAME" --private --description "Week 8 - Automated deployment of Flask apps"
  git remote get-url origin >/dev/null 2>&1 || git remote add origin "https://github.com/$GH_USER/$REPO_NAME.git"
  git push -u origin main
  gh repo view "$GH_USER/$REPO_NAME" --json name,visibility,url | log 01_github_repo.txt
else
  echo "GitHub CLI (gh) niet aangemeld. Doe dit handmatig:"
  echo "  a) github.com -> New repository -> naam '$REPO_NAME' -> Private -> Create (zonder README)"
  echo "  b) git remote add origin https://github.com/$GH_USER/$REPO_NAME.git && git push -u origin main"
  ja "Klaar met de repository aanmaken en pushen?" || exit 1
fi
git log --oneline -3 | log 01_git_log.txt

# ---------------------------------------------------------------- 2
stap "2. SSH-sleutel LABVM -> ubuntu-te ($SERVER:$SSH_PORT)"
[ -f ~/.ssh/id_ed25519 ] || ssh-keygen -q -t ed25519 -N "" -f ~/.ssh/id_ed25519
"${SRV[@]}" -o BatchMode=yes true 2>/dev/null \
  && echo "Sleutel werkt al." \
  || ssh-copy-id -p "$SSH_PORT" -o StrictHostKeyChecking=accept-new "$SSH_USER@$SERVER"
"${SRV[@]}" 'hostname; hostname -I; ip route | head -3' | log 02_ssh_server.txt

# ---------------------------------------------------------------- 3
stap "3. Deploy key (read-only) op ubuntu-te"
"${SRV[@]}" '[ -f ~/.ssh/github_deploy ] || ssh-keygen -q -t ed25519 -N "" -f ~/.ssh/github_deploy -C ubuntu-te-deploy'
PUB="$("${SRV[@]}" 'cat ~/.ssh/github_deploy.pub')"
echo "$PUB"
if command -v gh >/dev/null && gh auth status >/dev/null 2>&1; then
  gh api "repos/$GH_USER/$REPO_NAME/keys" --jq '.[].key' | grep -qF "${PUB% *}" \
    && echo "Deploy key staat al in GitHub." \
    || gh api "repos/$GH_USER/$REPO_NAME/keys" -f title=ubuntu-te -f key="$PUB" -F read_only=true --jq '"Toegevoegd: \(.title) read_only=\(.read_only)"'
else
  echo "Plak de sleutel hierboven in GitHub: repo -> Settings -> Deploy keys -> Add (write access UIT)."
  ja "Deploy key toegevoegd?" || exit 1
fi
"${SRV[@]}" 'ssh -i ~/.ssh/github_deploy -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -T git@github.com 2>&1 | head -1' | log 03_deploy_key_test.txt

# ---------------------------------------------------------------- 4
stap "4. router-1: Dynamic NAT (PAT) en Static PAT"
if ja "router-1 nu configureren via SSH ($SSH_USER@$ROUTER:22)?"; then
  ssh -tt -o StrictHostKeyChecking=accept-new "$SSH_USER@$ROUTER" <<'IOS' 2>&1 | tr -d '\r' | log 04_router_config.txt
terminal length 0
configure terminal
ip nat inside source static tcp 10.123.0.254 5555 interface Ethernet0/0 5555
end
write memory
show running-config | include ip nat
show ip interface brief
exit
IOS
else
  echo "Plak dan zelf op router-1 (zie network/router-1_nat.ios):"
  grep -E '^ip nat|^ip access|^ 10 permit' network/router-1_nat.ios
fi

# ---------------------------------------------------------------- 5
stap "5. Geautomatiseerde deployment"
REPO_URL="$REPO_URL" SERVER="$SERVER" SSH_PORT="$SSH_PORT" SSH_USER="$SSH_USER" \
  bash scripts/deploy_venv.sh 2>&1 | log 05_deploy.txt

# ---------------------------------------------------------------- 6
stap "6. End-to-end testen"
echo "--- 6a. Op de server"
"${SRV[@]}" 'ss -lntp | grep -E ":(5050|5555)\b"; curl -s http://localhost:5050/health; echo; curl -sk https://localhost:5555/health; echo' | log 06a_server.txt
echo "--- 6b. Intern netwerk (vanaf ubuntu-te naar 10.123.0.254)"
"${SRV[@]}" 'bash ~/flask_deploy/repo/scripts/test_e2e.sh 10.123.0.254' 2>&1 | log 06b_intern.txt
echo "--- 6c. Extern (vanaf de LABVM via Static PAT)"
bash scripts/test_e2e.sh "$SERVER" 50505 5555 2>&1 | log 06c_extern.txt
if ja "NAT-vertalingen op router-1 tonen (voor screenshot 4b)?"; then
  ssh -tt "$SSH_USER@$ROUTER" <<'IOS' 2>&1 | tr -d '\r' | log 06d_nat_translations.txt
terminal length 0
show ip nat translations
exit
IOS
fi

stap "KLAAR"
echo "Uitvoer voor het portfolio staat in: $OUT"
ls -1 "$OUT"
echo
echo "Nog handmatig (screenshots):"
echo " - client-1 (Alpine): sudo apk add lynx && lynx http://10.123.0.254:5050"
echo " - browser op de LABVM: http://$SERVER:50505  en  https://$SERVER:5555"
