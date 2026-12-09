# Docker image voor flask_app (microweb app)
# Bouwen:  docker build -t flask_app:latest .      (mind the dot)
# Starten: docker run -d -p 5050:5050 --name flask_app flask_app:latest
FROM python:3.12-slim

ENV PYTHONUNBUFFERED=1
WORKDIR /home/microweb_app

# Eerst requirements: deze laag wordt gecachet zolang requirements.txt niet wijzigt
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY ./static    ./static/
COPY ./templates ./templates/
COPY ./flask_app.py ./VERSION ./

# Niet als root draaien (security)
RUN useradd --create-home appuser
USER appuser

EXPOSE 5050
HEALTHCHECK CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:5050/health')" || exit 1
CMD ["python", "flask_app.py"]
