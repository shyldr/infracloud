# flask_app - Microweb app (Lab 6.2.7), uitgebreid met:
#   1. huidige datum en tijd
#   2. landkaart (OpenStreetMap / Leaflet)
#   3. actueel weerbericht (Open-Meteo API, geen API-key nodig)
# Gebaseerd op: https://github.com/yroosel/PythonExperiments/tree/main/flask_app
import datetime
import os

import requests
from flask import Flask, render_template, request

microweb_app = Flask(__name__)

# Versie van de app (bestand VERSION). Wordt gebruikt om een nieuwe deployment
# zichtbaar te maken: VERSION wijzigen -> push naar GitHub -> opnieuw deployen.
_VERSION_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "VERSION")
APP_VERSION = open(_VERSION_FILE).read().strip() if os.path.exists(_VERSION_FILE) else "dev"


@microweb_app.context_processor
def inject_version():
    return {"app_version": APP_VERSION}

# Standaardlocatie: Brussel (aan te passen via ?city=..&lat=..&lon=..)
DEFAULT_CITY = os.environ.get("CITY", "Brussel")
DEFAULT_LAT = float(os.environ.get("LAT", "50.8503"))
DEFAULT_LON = float(os.environ.get("LON", "4.3517"))

WEATHER_CODES = {
    0: "Helder", 1: "Overwegend helder", 2: "Half bewolkt", 3: "Bewolkt",
    45: "Mist", 48: "Rijpmist", 51: "Lichte motregen", 53: "Motregen",
    55: "Zware motregen", 61: "Lichte regen", 63: "Regen", 65: "Zware regen",
    71: "Lichte sneeuw", 73: "Sneeuw", 75: "Zware sneeuw", 80: "Regenbuien",
    81: "Hevige regenbuien", 82: "Zeer hevige regenbuien", 95: "Onweer",
    96: "Onweer met hagel", 99: "Zwaar onweer met hagel",
}


def get_weather(lat, lon):
    """Client API-request naar Open-Meteo (REST, JSON)."""
    try:
        r = requests.get(
            "https://api.open-meteo.com/v1/forecast",
            params={
                "latitude": lat,
                "longitude": lon,
                "current": "temperature_2m,relative_humidity_2m,wind_speed_10m,weather_code",
                "timezone": "Europe/Brussels",
            },
            timeout=5,
        )
        r.raise_for_status()
        cur = r.json()["current"]
        return {
            "temperature": cur["temperature_2m"],
            "humidity": cur["relative_humidity_2m"],
            "wind": cur["wind_speed_10m"],
            "description": WEATHER_CODES.get(cur["weather_code"], "Onbekend"),
        }
    except Exception as exc:  # geen internet, timeout, ...
        microweb_app.logger.warning("Weer ophalen mislukt: %s", exc)
        return None


def location():
    return (
        request.args.get("city", DEFAULT_CITY),
        request.args.get("lat", DEFAULT_LAT, type=float),
        request.args.get("lon", DEFAULT_LON, type=float),
    )


@microweb_app.route("/")
def main():
    city, lat, lon = location()
    return render_template(
        "index.html",
        datetime_now=datetime.datetime.now().strftime("%d/%m/%Y %H:%M:%S"),
        city=city, lat=lat, lon=lon,
        weather=get_weather(lat, lon),
    )


@microweb_app.route("/time")
def time():
    return render_template("time.html")


@microweb_app.route("/map")
def map():
    city, lat, lon = location()
    return render_template("map.html", city=city, lat=lat, lon=lon)


@microweb_app.route("/weather")
def weather():
    city, lat, lon = location()
    return render_template("weather.html", city=city, lat=lat, lon=lon,
                           weather=get_weather(lat, lon))


@microweb_app.route("/health")
def health():
    return {"status": "ok", "version": APP_VERSION}


if __name__ == "__main__":
    microweb_app.run(host="0.0.0.0", port=int(os.environ.get("PORT", 5050)))
