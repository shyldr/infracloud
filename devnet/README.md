# Week 8 – Automated Deployment of Flask Applications

Twee Flask-apps automatisch vanuit een **privé** GitHub-repository deployen op `ubuntu-te` in CML:
deel 1 met een **Python venv**, deel 2 met **Docker**.

| App | Poort intern | Extern via router-1 (Static PAT) | Functionaliteit |
|---|---|---|---|
| `flask_app` | 5050 (HTTP) | `http://10.10.20.1:50505` | IP-gateway, datum/tijd, landkaart, weer. Toont **versie** (bestand `flask_app/VERSION`) |
| `flask_app_login` | 5555 (HTTPS, self-signed) | `https://10.10.20.1:5555` | API signup/login v1 (plaintext) en v2 (salted hash), webapp met account |
| SSH ubuntu-te | 22 | `ssh -p 2222 cisco@10.10.20.1` | beheer / deployment |

Poort 5050 is in CML gereserveerd, daarom extern **50505**.

## Topologie

```
LABVM ── External Connector ── router-1 E0/0 10.10.20.1  (ip nat outside)
                                router-1 E0/1 10.123.0.1/24 (ip nat inside)
                                   └─ SW2 10.123.0.251
                                        ├─ server-1  10.123.0.252
                                        ├─ client-1  10.123.0.253 (Alpine, curl/lynx)
                                        └─ ubuntu-te 10.123.0.254 (Flask / Docker)
```

## Structuur

```
.
├── flask_app/            flask_app.py, VERSION, templates/, static/, requirements.txt, Dockerfile, .dockerignore
├── flask_app_login/      flask_app_login.py, templates/, static/, requirements.txt, Dockerfile, .dockerignore, testscripts
├── scripts/              (draaien op ubuntu-te)
│   ├── common.sh          instellingen + repo ophalen met deploy key + SECRET_KEY
│   ├── prep_venv.sh       deel 1: pakketten, mappen, venv per app, requirements
│   ├── deploy_venv.sh     deel 1: GitHub → prep → apps starten in venv (nohup, log, pid)
│   ├── stop_venv.sh       venv-apps stoppen
│   ├── prep_docker.sh     deel 2: mappen, Docker installeren/activeren/controleren
│   ├── deploy_docker.sh   deel 2: prep → GitHub → build → oude containers weg → run -p
│   ├── run_venv_local.sh  apps lokaal in een venv draaien (LABVM-test)
│   └── test_e2e.sh        13 end-to-end tests (intern of extern)
├── labvm/deploy.sh       ALLES vanaf de LABVM: venv | docker | test (via SSH 2222)
├── network/router_config.ios   router-1: Dynamic NAT (PAT) + Static PAT
├── network/server_netplan.yaml statisch IP ubuntu-te
└── docker-compose.yml    alternatief voor deploy_docker.sh
```

Op de server komt alles in `~/deploy/` (`repo/`, `venvs/`, `logs/`, `run/`, `data/`, `.env`).
De venv's staan **buiten** de repository.

---

## Deel 1 – venv

### 1. Voorbereiden en testen in LABVM
```bash
bash scripts/run_venv_local.sh            # beide apps in een venv; stoppen met Ctrl+C
bash scripts/test_e2e.sh 127.0.0.1        # in een tweede terminal
```
Handmatig (uit te leggen bij de evaluatie):
```bash
cd flask_app
python3 -m venv venv && source venv/bin/activate
pip install -r requirements.txt
python flask_app.py                        # http://localhost:5050
deactivate
```

### 2. GitHub-repository (privé)
```bash
# op de LABVM, in deze map
git init -b main && git add . && git commit -m "Week 8: Flask deployment"
git remote add origin git@github.com:naskobx/flask-deployment.git
git push -u origin main
```
`.gitignore` houdt venv's, logs, pid-bestanden, `*.db`/`login.db`, `.env` en sleutels uit GitHub.

**Toegang vanaf de server:** de repo is privé, dus `deploy_*.sh` maakt bij de eerste run een
**read-only deploy key** op ubuntu-te (`~/.ssh/github_deploy`) en toont de publieke sleutel.
Voeg die toe in GitHub → repo → *Settings → Deploy keys* (niet "write access" aanvinken) en start opnieuw.
De private sleutel blijft op de server en komt nooit in GitHub.

### 3. Preparation script
`scripts/prep_venv.sh` (met sudo): installeert git/python3/venv/pip indien nodig, maakt `~/deploy/...`,
maakt per app een venv in `~/deploy/venvs/<app>` en installeert `requirements.txt`, en toont daarna de versies als controle.

### 4. Netwerk: Dynamic NAT en Static PAT
Via SSH op router-1 (`ssh cisco@10.10.20.1`) de regels uit [network/router_config.ios](network/router_config.ios):
```
ip access-list standard NAT_INSIDE
 10 permit 10.123.0.0 0.0.0.255
ip nat inside source list NAT_INSIDE interface Ethernet0/0 overload        ! Dynamic NAT (PAT)
ip nat inside source static tcp 10.123.0.254 5050 interface Ethernet0/0 50505  ! Static PAT
ip nat inside source static tcp 10.123.0.254 5555 interface Ethernet0/0 5555
```
Controle: `show ip nat translations`, en op ubuntu-te `ping 8.8.8.8`, `curl -I https://github.com`.

### 5. Deployment automatiseren (vanaf LABVM)
```bash
bash labvm/deploy.sh venv
```
Het script kopieert de scripts naar `ubuntu-te:~/deploy/bin` en voert `deploy_venv.sh` uit:
**GitHub ophalen → prep-script → beide apps starten in hun venv** (`nohup … > log 2>&1 &`, PID in `~/deploy/run`).
Een tweede run werkt ook: de repo wordt bijgewerkt (`git fetch` + `reset --hard`) en de oude processen worden eerst gestopt.

### 6. End-to-end testing
```bash
bash labvm/deploy.sh test                              # intern (op ubuntu-te) + extern (LABVM → 10.10.20.1)
```
Vanaf client-1 (Alpine): `curl http://10.123.0.254:5050` of `lynx http://10.123.0.254:5050`.
Op de server: `ss -lntp | grep -E '5050|5555'`, `tail ~/deploy/logs/flask_app.log`.

---

## Deel 2 – Docker (namiddag, nog NIET uitgevoerd)

> Voorbereid, maar nog niet getest in het lab. Eerst deel 1 afwerken.

### 1. Docker in LABVM
```bash
cd flask_app       && docker build -t flask_app:latest .       && docker run -d --name flask_app -p 5050:5050 flask_app:latest
cd ../flask_app_login && docker build -t flask_app_login:latest . && \
  docker run -d --name flask_app_login -p 5555:5555 -e SECRET_KEY=test flask_app_login:latest
docker ps ; bash ../scripts/test_e2e.sh 127.0.0.1
```
De Dockerfiles gebruiken `python:3.12-slim`, installeren eerst `requirements.txt` (cache-laag),
draaien als niet-root `appuser` en hebben een `HEALTHCHECK`. `.dockerignore` houdt venv, data en `.git` uit het image.

### 2. GitHub-repository aanpassen
Dockerfiles, `.dockerignore` en `docker-compose.yml` staan in dezelfde repo: `git add . && git commit && git push`.

### 3. Preparation script
`scripts/prep_docker.sh`: mappen aanmaken, Docker installeren indien nodig, `systemctl enable --now docker`,
werking controleren met `docker info` en `docker run --rm hello-world`.

### 4. Netwerk
Dynamic NAT en Static PAT blijven ongewijzigd. Nieuw is de **port mapping** host → container:
`-p 5050:5050` en `-p 5555:5555`. Keten: `10.10.20.1:50505` → (Static PAT) → `10.123.0.254:5050` → (Docker) → container `:5050`.

### 5. Deployment automatiseren (vanaf LABVM)
```bash
bash labvm/deploy.sh docker
```
`deploy_docker.sh`: **prep-script → GitHub ophalen → images bouwen (tag `latest` + commit-hash) →
oude containers stoppen en verwijderen → nieuwe containers starten met port mapping**.
De venv-apps van deel 1 worden eerst gestopt (zelfde poorten). De login-database staat in het volume `login_data`.

### 6. End-to-end testing + wijziging opnieuw deployen
```bash
bash labvm/deploy.sh test
echo "1.1" > flask_app/VERSION                 # zichtbare wijziging (versie in de menubalk en /health)
git commit -am "flask_app versie 1.1" && git push
bash labvm/deploy.sh docker
curl http://10.10.20.1:50505/health           # {"status":"ok","version":"1.1"}
```

Beheer: `sudo docker ps`, `sudo docker logs -f flask_app`, `sudo docker container port flask_app`, `sudo docker image ls`.

---

## Security-maatregelen

| Laag | Maatregel |
|---|---|
| Router | NAT verbergt het interne netwerk; alleen de Static PAT-poorten 2222, 50505 en 5555 zijn van buitenaf bereikbaar; beheer via SSH |
| Server | apps draaien als gewone gebruiker `cisco` (niet root); `SECRET_KEY` in `~/deploy/.env` (chmod 600); privé repo, gelezen met een read-only deploy key |
| Docker | containers draaien als `appuser` (niet root); slim base image; healthchecks. **Let op:** Docker schrijft eigen iptables-regels, waardoor gepubliceerde poorten **ufw omzeilen**. De router (NAT) is dus de echte buitengrens. |
| App | HTTPS (TLS) voor de login-app; v2-wachtwoorden met een **random salt per gebruiker + PBKDF2-HMAC-SHA256 (200 000 iteraties)**; constant-time vergelijking (`hmac.compare_digest`); **geparametriseerde SQL-queries**; HttpOnly- en SameSite-cookies; `SECRET_KEY` buiten de code |

### Vraag uit de les: is deze code veilig tegen SQL-injectie?

De versie op de slide bouwt de query met `.format()`:
```python
"INSERT INTO USER_PLAIN (USERNAME, PASSWORD) VALUES ('{0}' , '{1}')".format(username, password)
```
Die is **niet veilig**: de invoer wordt rechtstreeks in de SQL-tekst geplakt. Een username zoals `x', 'y'); DROP TABLE USER_PLAIN; --` verandert de query. Bij een login-query lukt het inloggen zonder wachtwoord met `' OR '1'='1`.

Deze code gebruikt overal **placeholders** (`?`) met een aparte parametertuple. SQLite behandelt de invoer dan altijd als data, nooit als SQL, en is dus veilig.

### Waarom salt en niet enkel SHA-256 (v2 van de docent)?

- Met gewone SHA-256 krijgen gelijke wachtwoorden dezelfde hash, en die zijn op te zoeken in rainbow tables.
- Een random salt per gebruiker maakt elke hash uniek.
- PBKDF2 met veel iteraties maakt brute force traag.
- Bij elke wachtwoordwijziging wordt een nieuwe salt gegenereerd.

---

## Reflectievragen

**1. Wat zijn de verschillen tussen een virtual environment en een container?**
Een venv isoleert enkel de **Python-pakketten**. Het OS, de Python-interpreter (een symlink naar de interpreter van de host), systeembibliotheken, het netwerk en het bestandssysteem worden gedeeld met de host.
Een container isoleert een **volledige userspace** via Linux-**namespaces** (pid, net, mnt, uts, ipc, user) en beperkt resources via **cgroups**. Hij heeft een eigen bestandssysteem (UnionFS-lagen), een eigen Python-versie en systeembibliotheken, en een eigen IP-adres. Alleen de kernel wordt gedeeld met de host.
Kort gezegd: "Python virtual environments are incomplete, no system libraries" (S. Hykes). Een venv werkt alleen voor Python, een container werkt voor elke stack.

**2. Welke voordelen biedt Docker voor een reproduceerbare deployment?**
- Het image bevat alles (OS-laag, interpreter, dependencies, code): bouw één keer en draai het overal (portable).
- Het Dockerfile en docker-compose.yml beschrijven de infrastructuur als code, onder versiebeheer in GitHub.
- Images zijn versieerbaar (tags), te delen via een registry (Docker Hub), en terugrollen is eenvoudig. Een image is immutable.
- Er zijn geen conflicten tussen apps op dezelfde host (isolatie).
- Snel opstarten, lightweight (gedeelde kernel), eenvoudig te schalen, en dezelfde omgeving voor dev, test en productie.
- De build-cache hergebruikt ongewijzigde lagen, wat snelle rebuilds geeft.

**3. Welke software moet op de Linux-server geïnstalleerd zijn?**
- venv-aanpak: `git`, `python3`, `python3-venv`, `python3-pip` en `openssh-server`. Flask, requests en cryptography komen in de venv.
- Docker-aanpak: `git` en de **Docker engine** (op ubuntu-te al via cloud-init: `docker-ce`); optioneel docker compose. Python en Flask zitten in het image en zijn niet nodig op de host.

**4. Hoe verloopt het netwerkverkeer van een externe client tot de Flask-applicatie in een container?**
1. De client stuurt een request naar `http://10.10.20.1:50505`.
2. router-1 (Ethernet0/0, `ip nat outside`) vindt de Static PAT-regel en vertaalt het doel `10.10.20.1:50505` naar `10.123.0.254:5050`.
3. Het pakket gaat via de switch naar de Ubuntu-server.
4. Op de server (iptables/nftables) vertaalt de **Docker DNAT-regel** `host:5050` naar `172.17.x.x:5050` op de `docker0`-bridge.
5. Via een veth-paar komt het pakket aan in de **net namespace** van de container.
6. Flask luistert in de container op `0.0.0.0:5050` en verwerkt het request.
7. Het antwoord gaat dezelfde weg terug: MASQUERADE op de host en NAT terugvertaald op de router.

In de app is dit zichtbaar via `request.remote_addr` ("Called via IP Gateway").

**5. Welke deploymentmethode is het meest geschikt om meerdere applicaties op verschillende servers te deployen?**
**Containers (Docker)**, gecombineerd met automatisering. Images worden één keer gebouwd en naar een registry gepusht, en elke server doet een `docker pull` en `run`.
- Op één host beheert **Docker Compose** meerdere containers, netwerken en volumes declaratief.
- Over meerdere servers gebruik je een orchestrator zoals **Kubernetes** (of Docker Swarm) voor scheduling, scaling, load balancing en self-healing.
- Daarbij komt een CI/CD-pipeline (bv. GitHub Actions) en/of Ansible.

Venv-deployments zijn minder geschikt, omdat elke server dan dezelfde OS- en Python-versie moet hebben en afzonderlijk geconfigureerd moet worden.
