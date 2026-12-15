# Automated Deployment of Flask Applications (venv + Docker + persistente login-database)

Twee Flask-apps worden vanuit GitHub automatisch op een Linux-server in een Cisco CML-netwerk
gezet: eerst met **Python venv** (voormiddag), daarna met **Docker** (namiddag). Alles wordt
gestart vanaf de **LABVM** via **SSH**. De login-database blijft bewaard bij elke nieuwe deployment.

| App | Wat doet ze? | Poort server | Extern (router) |
|---|---|---|---|
| `flask_app` | Microweb app: IP van de client, datum/tijd, kaart, weer (Open-Meteo), **versienummer** | 5050 | 50505 |
| `flask_app_login` | Signup/login met SQLite: API `/signup/v1` `/login/v1` (klare tekst, onveilig), `/signup/v2` `/login/v2` (salted hash), webapp `/signup` `/login` `/account` `/password` | 5051 | 50506 |

Gebaseerd op de cursusvoorbeelden van [yroosel/sample_app](https://github.com/yroosel/sample_app)
en [yroosel/PythonExperiments/flask_app](https://github.com/yroosel/PythonExperiments/tree/main/flask_app).

## Mappenstructuur

```
devnet/
├── flask_app/                  app 1
│   ├── flask_app.py              Flask-code (VERSIE = "Versie 1")
│   ├── templates/  static/       HTML en CSS
│   ├── requirements.txt          vaste versies (flask, requests)
│   ├── Dockerfile  .dockerignore
├── flask_app_login/            app 2
│   ├── flask_app_login.py        Flask-code + SQLite (DATABASE_PATH, SECRET_KEY)
│   ├── templates/  static/
│   ├── requirements.txt          vaste versies (flask, cryptography)
│   ├── Dockerfile  .dockerignore
│   └── test_script_flask_app_login.sh / test_client_flask_app_login.py   (cursus-testscripts)
├── labvm/                      scripts die op de LABVM draaien (sturen alles via SSH)
│   ├── config.sh                 ALLE instellingen: server-IP, gebruiker, repo, branch, poorten
│   ├── setup_ssh.sh              eenmalig: ssh-keygen + ssh-copy-id + sudo zonder wachtwoord
│   ├── deploy_venv.sh            DEEL 1: deployment met venv
│   ├── deploy_docker.sh          DEEL 2: deployment met Docker
│   ├── status.sh                 alles in één oogopslag
│   ├── show_db.sh                gebruikers in de database (venv + Docker)
│   └── test_apps.sh              end-to-end test (intern of extern)
├── server/                     scripts die op de CML-server draaien
│   ├── prep_venv.sh              software + mappen + venvs + pip
│   ├── prep_docker.sh            Docker installeren/controleren
│   ├── start_venv.sh <app>       één app starten met nohup (PID in app.pid)
│   └── stop_venv.sh  <app>       één app stoppen via app.pid
├── router/router-1_nat.txt     Cisco IOS: NAT/PAT + controlecommando's
└── docs/
    ├── UITLEG.md                 uitleg van alles + 5 reflectievragen + 31 evaluatievragen
    ├── TESTRESULTATEN.md         alle tests met resultaat
    └── DEMO_SPIEKBRIEF.md        wat klaarzetten en volgorde voor de demo
```

## Installatie met venv (manueel, bv. op LABVM)

```bash
git clone https://github.com/shyldr/infracloud.git
cd infracloud/devnet/flask_app
python3 -m venv ~/venvs/flask_app              # venv maken (buiten de repo)
source ~/venvs/flask_app/bin/activate          # activeren
python -m pip install -r requirements.txt      # pakketten installeren
python flask_app.py                            # http://<ip>:5050   (Ctrl+C = stop)
deactivate
```
```bash
cd ../flask_app_login
python3 -m venv ~/venvs/flask_app_login && source ~/venvs/flask_app_login/bin/activate
python -m pip install -r requirements.txt
DATABASE_PATH=~/flask_data/login/users.db SECRET_KEY=iets-geheims python flask_app_login.py   # http://<ip>:5051
```

## Installatie met Docker (manueel)

```bash
cd infracloud/devnet/flask_app
sudo docker build -t flask-app-image .
sudo docker run -d --restart unless-stopped --name flask-app -p 5050:5050 flask-app-image

cd ../flask_app_login
sudo docker build -t flask-app-login-image .
sudo docker run -d --restart unless-stopped --name flask-app-login -p 5051:5051 \
  -v flask_login_data:/app/data -e DATABASE_PATH=/app/data/users.db \
  --env-file ~/flask_data/secret.env flask-app-login-image
```

## Automatisch (vanaf LABVM)

```bash
cd infracloud/devnet
nano labvm/config.sh             # SERVER_IP, SERVER_USER, BRANCH controleren
bash labvm/setup_ssh.sh          # eenmalig (vraagt 1x het serverwachtwoord)
bash labvm/deploy_venv.sh        # deel 1: venv
bash labvm/deploy_docker.sh      # deel 2: Docker (stopt de venv-apps)
bash labvm/status.sh             # overzicht
bash labvm/test_apps.sh 10.123.0.254               # test intern
bash labvm/test_apps.sh <router-extern-IP> 50505 50506   # test extern
```

## Persistente data (login-database)

| Methode | Waar staat `users.db`? | Waarom blijft het bewaard? |
|---|---|---|
| venv | `~/flask_data/login/users.db` op de server | buiten de repo-map: `git pull` of een nieuwe clone raakt het niet |
| Docker | named volume `flask_login_data`, in de container `/app/data/users.db` | het volume leeft los van de container: `docker rm` wist het niet |

Het geheim `SECRET_KEY` staat in `~/flask_data/secret.env` op de server (chmod 600), nooit in git.
Elke deployment maakt eerst een backup in `~/flask_backups/`.
`.gitignore` en `.dockerignore` houden `*.db`, `data/`, `venv/`, `.env`, logs en PID-bestanden buiten git en buiten het image.

## Poorten en netwerk

```
externe client ──> router-1 Eth0/0 (<extern-IP>:50505) ──Static PAT──> 10.123.0.254:5050 ──(-p 5050:5050)──> container:5050 ──> Flask
                                    (<extern-IP>:50506) ──Static PAT──> 10.123.0.254:5051 ──(-p 5051:5051)──> container:5051 ──> Flask
```
Routerconfiguratie: [router/router-1_nat.txt](router/router-1_nat.txt). Meer uitleg: [docs/UITLEG.md](docs/UITLEG.md).
