#!/usr/bin/env bash
# =====================================================================
# setup_ssh.sh — EENMALIG: inloggen op de server zonder wachtwoord
# Waar : LABVM
# Start: bash labvm/setup_ssh.sh
# Wat  : 1) maakt een SSH-sleutelpaar (ssh-keygen) als je er nog geen hebt
#        2) zet de publieke sleutel op de server (ssh-copy-id) => vraagt 1x het wachtwoord
#        3) laat de serveruser sudo gebruiken zonder wachtwoord => vraagt evt. 1x het wachtwoord
#        Daarna kunnen de deploy-scripts alles automatisch, zonder tussenkomst.
# =====================================================================
set -e   # stop bij de eerste fout (een commando dat niet 0 teruggeeft)

source "$(dirname "$0")/config.sh"

# 1) Sleutelpaar maken (alleen als het nog niet bestaat => tweede keer = niets)
if [ ! -f ~/.ssh/id_ed25519 ]; then
  echo ">> Nieuw SSH-sleutelpaar maken (~/.ssh/id_ed25519)"
  ssh-keygen -t ed25519 -N "" -f ~/.ssh/id_ed25519
else
  echo ">> SSH-sleutel bestaat al: ~/.ssh/id_ed25519"
fi

# 2) Publieke sleutel op de server zetten (in ~/.ssh/authorized_keys van $SERVER_USER)
if op_server true 2>/dev/null; then
  echo ">> SSH zonder wachtwoord werkt al"
else
  echo ">> Publieke sleutel naar de server kopiëren (typ 1x het wachtwoord van $SERVER_USER)"
  ssh-copy-id -o StrictHostKeyChecking=accept-new -i ~/.ssh/id_ed25519.pub "$SERVER"
fi

# 3) sudo zonder wachtwoord (nodig voor apt-get en docker in een script zonder terminal)
if op_server "sudo -n true" 2>/dev/null; then
  echo ">> sudo zonder wachtwoord werkt al"
else
  echo ">> sudo zonder wachtwoord instellen (typ evt. 1x het wachtwoord van $SERVER_USER)"
  ssh -t "$SERVER" "echo '$SERVER_USER ALL=(ALL) NOPASSWD:ALL' | sudo tee /etc/sudoers.d/$SERVER_USER-nopasswd >/dev/null && sudo chmod 440 /etc/sudoers.d/$SERVER_USER-nopasswd"
fi

echo ">> Controle:"
op_server 'echo "  ingelogd als $(whoami) op $(hostname)"; sudo -n true && echo "  sudo zonder wachtwoord: OK"'
