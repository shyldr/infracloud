# Automated Deployment of Flask Applications (week 8, deel 1: venv)

Twee Flask-applicaties worden vanaf de LABVM automatisch vanuit GitHub gedeployed op de
Linux-server **ubuntu-te** in het CML-lab, elk in een eigen Python virtual environment.

| App | Interne poort | Extern via router-1 (Static PAT) | Functionaliteit |
|---|---|---|---|
| `flask_app` | 5050 (HTTP) | `http://10.10.20.1:50505` | IP-gateway van de client, datum en tijd, landkaart (Leaflet/OSM), weerbericht (Open-Meteo) |
| `flask_app_login` | 5555 (HTTPS, self-signed) | `https://10.10.20.1:5555` | signup/login (API v1 plaintext, v2 salted PBKDF2-hash), account, wachtwoord wijzigen |

Poort 5050 is in CML gereserveerd, daarom gebruikt flask_app extern **50505**.

## Netwerk

```
LABVM ── External Connector ── router-1 E0/0 10.10.20.1 (nat outside)
                                router-1 E0/1 10.123.0.1  (nat inside)
                                     └── SW2 ── ubuntu-te 10.123.0.254
```

| Extern | Intern | Doel |
|---|---|---|
| 10.10.20.1:2222 | 10.123.0.254:22 | SSH (deployment) |
| 10.10.20.1:50505 | 10.123.0.254:5050 | flask_app |
| 10.10.20.1:5555 | 10.123.0.254:5555 | flask_app_login |

Configuratie: [`network/router-1_nat.ios`](network/router-1_nat.ios). Dynamic NAT (PAT/overload)
geeft het netwerk 10.123.0.0/24 internettoegang (apt, pip, git, weer-API).

## Structuur

```
.
├── flask_app/            flask_app.py, templates/, static/, requirements.txt
├── flask_app_login/      flask_app_login.py, templates/, static/, requirements.txt, testscripts
├── scripts/
│   ├── deploy_venv.sh    LABVM: SSH naar de server en voert remote_deploy.sh uit
│   ├── remote_deploy.sh  server: git clone/pull -> prep_venv.sh -> start_apps.sh
│   ├── prep_venv.sh      server: software controleren, folders, venv's, pip install -r
│   ├── start_apps.sh     server: oude versie stoppen, beide apps starten (nohup) + health check
│   ├── stop_apps.sh      server: apps stoppen via .pid-bestanden
│   └── test_e2e.sh       client: 13 end-to-end tests (intern of extern)
└── network/router-1_nat.ios
```

Op de server (alles buiten de repository, niets daarvan gaat naar GitHub):

```
~/flask_deploy/
├── repo/        git clone van deze repository
├── venvs/       flask_app/, flask_app_login/   (Python virtual environments)
├── logs/        <app>.log
├── run/         <app>.pid
├── data/        user.db   (login-database, chmod 700)
└── secret.env   SECRET_KEY (chmod 600)
```

## Installatie en deployment

### 0. Eenmalig: toegang van de server tot deze privé-repository
De repository is **privé**. De server haalt hem op met een read-only **deploy key**:
```bash
# op ubuntu-te
ssh-keygen -t ed25519 -N "" -f ~/.ssh/github_deploy -C ubuntu-te-deploy
cat ~/.ssh/github_deploy.pub
```
Plak de publieke sleutel in GitHub: *Repository → Settings → Deploy keys → Add deploy key*
(laat "Allow write access" uit). De private sleutel blijft op de server.

### 1. Eenmalig op de LABVM: SSH-sleutel naar de server
```bash
ssh-copy-id -p 2222 cisco@10.10.20.1
```

### 2. Deployen (elke nieuwe versie)
```bash
git clone git@github.com:naskobx/flask-deployment.git
cd flask-deployment
bash scripts/deploy_venv.sh
```
Andere server of repo: `SERVER=… SSH_PORT=… REPO_URL=… bash scripts/deploy_venv.sh`

### 3. Testen
```bash
bash scripts/test_e2e.sh 10.123.0.254               # intern (bv. vanaf client-1)
bash scripts/test_e2e.sh 10.10.20.1 50505 5555     # extern via Static PAT
```
Text-browser op client-1 (Alpine): `sudo apk add lynx curl` en dan `lynx http://10.123.0.254:5050`.

### Handmatig (zelfde stappen als het script)
```bash
python3 -m venv ~/flask_deploy/venvs/flask_app
~/flask_deploy/venvs/flask_app/bin/pip install -r flask_app/requirements.txt
cd flask_app && nohup ~/flask_deploy/venvs/flask_app/bin/python flask_app.py > ~/flask_deploy/logs/flask_app.log 2>&1 &
ss -lntp | grep 5050
```

### Stoppen
```bash
bash ~/flask_deploy/repo/scripts/stop_apps.sh
```

## Security
- Geen geheimen in Git: `.gitignore` sluit `*.db`, `data/`, `.env`, `secret*`, sleutels, logs en venv's uit.
- `SECRET_KEY` wordt op de server aangemaakt (`secret.env`, chmod 600); de database staat in `~/flask_deploy/data` (chmod 700).
- Privé-repository plus read-only deploy key: de server kan enkel lezen.
- Wachtwoorden (v2): random salt per gebruiker + PBKDF2-HMAC-SHA256; SQL met placeholders (geen SQL-injectie).
- Flask development server: geschikt voor het lab, niet voor productie.

## Verschil met het voorbeeldscript uit de les
Het voorbeeld (`deploy_sample_app.sh`) doet `git clone` en faalt bij een tweede uitvoering.
Dit script is **herhaalbaar**: `git fetch` + `reset --hard` bij een bestaande clone, venv's worden
hergebruikt, de oude processen worden via hun PID gestopt, en een health check bevestigt de start.
