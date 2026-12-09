# Infrastructure & Cloud: Automated Deployment of Flask Applications

Gebaseerd op het lesmateriaal *CCNA Network Automation Workshop: Python VENV & Docker* en de code van
[yroosel/PythonExperiments/flask_app](https://github.com/yroosel/PythonExperiments/tree/main/flask_app).

| App | Poort | Functionaliteit |
|---|---|---|
| `flask_app` (Lab 6.2.7) | 5050 (HTTP) | IP-gateway van de client, huidige datum en tijd (live klok), landkaart (Leaflet/OpenStreetMap), actueel weerbericht (Open-Meteo API). Pagina's: `/`, `/time`, `/map`, `/weather` |
| `flask_app_login` (Lab 6.5.10) | 5555 (HTTPS, self-signed) | API `/signup/v1` en `/login/v1` (plaintext), `/signup/v2` en `/login/v2` (salted hash), `/delete/all`. Webapp: `/signup`, `/login`, `/account` (account_created, last_login, num_logins), `/password` (wachtwoord wijzigen), `/logout` |

```
.
├── flask_app/
│   ├── flask_app.py, static/style.css, templates/, requirements.txt, Dockerfile
├── flask_app_login/
│   ├── flask_app_login.py, static/, templates/, requirements.txt, Dockerfile
│   ├── test_script_flask_app_login.sh     curl-testscript (zoals in de les)
│   └── test_client_flask_app_login.py     hetzelfde script in Python (requests)
├── docker-compose.yml
├── scripts/
│   ├── run_venv_local.sh    A: venv op de LABVM
│   ├── prepare_server.sh    preparation script (software + firewall)
│   ├── deploy_venv.sh       B: GitHub → venv + systemd op de CML-server
│   ├── deploy_docker.sh     C: GitHub → Docker-containers op de CML-server
│   └── test_e2e.sh          end-to-end tests vanaf een client
└── network/
    ├── router_config.ios    CML-router: NAT, port forwarding, ACL, SSH
    └── server_netplan.yaml  statisch IP voor de Ubuntu-server
```

---

## Stap 1: Voorbereiding deployment met LABVM (A: Python venv)

Automatisch:
```bash
bash scripts/run_venv_local.sh
```
Handmatig (om uit te leggen bij de evaluatie):
```bash
cd flask_app
python3 -m venv venv              # virtual environment aanmaken
source venv/bin/activate          # activeren (source = in de huidige shell)
pip install -r requirements.txt   # dependencies installeren
python flask_app.py               # http://<ip>:5050
deactivate
```
```bash
cd flask_app_login
python3 -m venv venv && source venv/bin/activate
pip install -r requirements.txt
python flask_app_login.py         # https://<ip>:5555
```
Testen terwijl de app draait:
```bash
bash flask_app_login/test_script_flask_app_login.sh          # curl
python flask_app_login/test_client_flask_app_login.py        # Python requests
```
`pip freeze > requirements.txt` legt de exacte versies vast. Op het doelsysteem installeer je ze met `pip install -r requirements.txt`.

## Stap 2: GitHub-repository

De code staat in de map `devnet/` van
**https://github.com/shyldr/infracloud**.
```bash
git clone https://github.com/shyldr/infracloud.git
cd infracloud/devnet
```
De repo moet **public** zijn, zodat de server kan clonen zonder wachtwoord. `.gitignore` houdt `venv/`, `*.db` en `.env` uit de repository.

## Stap 3: Preparation script

```bash
# Op de CML-server
curl -O https://raw.githubusercontent.com/shyldr/infracloud/main/devnet/scripts/prepare_server.sh
curl -O https://raw.githubusercontent.com/shyldr/infracloud/main/devnet/scripts/deploy_venv.sh
curl -O https://raw.githubusercontent.com/shyldr/infracloud/main/devnet/scripts/deploy_docker.sh
sudo bash prepare_server.sh            # voormiddag (venv)
sudo bash prepare_server.sh --docker   # namiddag (Docker)
```
Dit script installeert git, python3-venv, ufw en ssh (en optioneel docker en docker compose), maakt de service-gebruiker `flask` aan en zet de firewall op: 22, 5050 en 5555 zijn toegelaten, al het andere inkomende verkeer wordt geweigerd.

## Stap 4: Netwerkinfrastructuur in CML

1. Importeer het CML-lab, of bouw: External Connector → Router → Switch → Ubuntu-server (+ eventueel een client).
2. Router: plak [network/router_config.ios](network/router_config.ios) en pas de interfacenamen en IP-adressen aan het lab aan.
3. Server: statisch IP met [network/server_netplan.yaml](network/server_netplan.yaml) → `sudo netplan apply`.
4. Controle vanaf de server: `ping 8.8.8.8` en `curl -I https://github.com`.

## Stap 5a: Deployment automatiseren (voormiddag: venv + systemd)

```bash
sudo bash deploy_venv.sh
```
Wat dit script doet:
- de repo clonen of updaten in `/opt/infracloud` (de apps staan in `/opt/infracloud/devnet`)
- per app een venv aanmaken
- elke app draaien als **systemd-service** onder de niet-root gebruiker `flask`, zodat ze automatisch herstart, ook na een reboot
- `SECRET_KEY` bewaren in `/etc/flaskapps.env` (chmod 600)

Controleren: `systemctl status flask_app flask_app_login` en `journalctl -u flask_app_login -f`.

## Stap 5b: Deployment automatiseren (namiddag: Docker)

```bash
sudo bash deploy_docker.sh
```
Wat dit script doet:
- de venv-services stoppen
- de repo clonen in `/opt/infracloud-docker` en naar de map `devnet` gaan
- `docker compose up -d --build` uitvoeren, wat twee images bouwt en twee containers start

Handmatig, zoals in de les:
```bash
cd flask_app
docker build -t flask_app:latest .                   # mind the dot
docker run -d -p 5050:5050 --name flask_app flask_app:latest
docker image history flask_app:latest                 # lagen van het image
docker container ls ; docker logs flask_app ; docker exec -it flask_app sh
```
De login-database staat in het volume `login_data`, zodat ze blijft bestaan als de container opnieuw wordt aangemaakt.

## Stap 6: End-to-end testing

Vanaf de LABVM of een client in CML:
```bash
bash scripts/test_e2e.sh <IP-server-of-outside-IP-router>
python flask_app_login/test_client_flask_app_login.py <IP>
```
`test_e2e.sh` test:
- `flask_app`: bereikbaarheid, datum/tijd, weer en kaart
- de API: v1 en v2 signup en login, en een fout wachtwoord
- de webapp: signup, login met het account (num_logins), het wachtwoord wijzigen en toegang zonder login

Test ook in de browser vanaf een laptop of gsm. Bij `https://<ip>:5555` verschijnt een certificaatwaarschuwing (self-signed); die mag je accepteren.

---

## Security-maatregelen

| Laag | Maatregel |
|---|---|
| Router | ACL `OUTSIDE-IN`: enkel 5050, 5555, SSH en antwoordverkeer; NAT verbergt het interne netwerk; SSH v2 in plaats van telnet |
| Server | ufw default deny incoming; apps draaien als niet-root gebruiker `flask`; systemd-hardening |
| Docker | containers draaien als `appuser` (niet root); slim base image; healthchecks. **Let op:** Docker schrijft eigen iptables-regels, waardoor gepubliceerde poorten **ufw omzeilen**. De router-ACL is dus de echte buitengrens. |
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
- venv-aanpak: `git`, `python3`, `python3-venv`, `python3-pip`. Flask, requests en cryptography komen in de venv. Daarnaast `ufw` en `openssh-server`; systemd is standaard aanwezig.
- Docker-aanpak: `git`, de **Docker engine** (`docker.io`) en **docker compose**. Python en Flask zitten in het image en zijn niet nodig op de host.

**4. Hoe verloopt het netwerkverkeer van een externe client tot de Flask-applicatie in een container?**
1. De client stuurt een request naar `https://<outside-IP-router>:5555`.
2. De router controleert de ACL `OUTSIDE-IN` (5555 is toegelaten). Static NAT/PAT vertaalt het doeladres naar `192.168.10.10:5555`.
3. Het pakket gaat via de switch naar de Ubuntu-server.
4. Op de server (iptables/nftables) vertaalt de **Docker DNAT-regel** `host:5555` naar `172.17.x.x:5555` op de `docker0`-bridge.
5. Via een veth-paar komt het pakket aan in de **net namespace** van de container.
6. Flask luistert op `0.0.0.0:5555`, voert de TLS-handshake uit en verwerkt het request.
7. Het antwoord gaat dezelfde weg terug: MASQUERADE op de host en NAT terugvertaald op de router.

In de app is dit zichtbaar via `request.remote_addr` ("Called via IP Gateway").

**5. Welke deploymentmethode is het meest geschikt om meerdere applicaties op verschillende servers te deployen?**
**Containers (Docker)**, gecombineerd met automatisering. Images worden één keer gebouwd en naar een registry gepusht, en elke server doet een `docker pull` en `run`.
- Op één host beheert **Docker Compose** meerdere containers, netwerken en volumes declaratief.
- Over meerdere servers gebruik je een orchestrator zoals **Kubernetes** (of Docker Swarm) voor scheduling, scaling, load balancing en self-healing.
- Daarbij komt een CI/CD-pipeline (bv. GitHub Actions) en/of Ansible.

Venv-deployments zijn minder geschikt, omdat elke server dan dezelfde OS- en Python-versie moet hebben en afzonderlijk geconfigureerd moet worden.
