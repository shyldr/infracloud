# Dockerfile voor flask_app (microweb app: datum/tijd, kaart, weer, versienummer)
# Waar: wordt gebouwd op de CML-server (of LABVM) door labvm/deploy_docker.sh
# Manueel bouwen : sudo docker build -t flask-app-image .        (let op het puntje = deze map)
# Manueel starten: sudo docker run -d --name flask-app -p 5050:5050 flask-app-image

# Basis-image: Debian "slim" met Python 3.12 al geïnstalleerd (klein, geen compiler, geen sqlite3-tool)
FROM python:3.12-slim

# Werkmap in de container; alle volgende COPY/RUN/CMD gebeuren in /app
WORKDIR /app

# Eerst ALLEEN requirements.txt kopiëren ...
COPY requirements.txt .
# ... en de pakketten installeren. Deze laag wordt gecachet: zolang requirements.txt
# niet wijzigt, hergebruikt Docker ze en is een nieuwe build (bv. Versie 2) veel sneller.
# --no-cache-dir: pip bewaart geen downloads => kleiner image
RUN pip install --no-cache-dir -r requirements.txt

# Daarna de rest van de code (app, templates, static). Wijzigt vaak => laatste laag.
# .dockerignore houdt venv/, *.db, .env, logs ... hierbuiten.
COPY . .

# Python schrijft print/log-regels meteen weg (geen buffer) => direct zichtbaar in "docker logs"
ENV PYTHONUNBUFFERED=1

# Documentatie: de app luistert in de container op poort 5050.
# EXPOSE opent zelf NIETS naar buiten; dat doet pas "docker run -p 5050:5050".
EXPOSE 5050

# Commando dat start wanneer de container start (niet tijdens het bouwen)
# "docker stop" stuurt standaard SIGTERM; Python als PID 1 negeert dat => na 10 s SIGKILL (exitcode 137).
# SIGINT (= Ctrl+C) stopt Flask meteen en netjes (exitcode 0).
STOPSIGNAL SIGINT

CMD ["python", "flask_app.py"]
