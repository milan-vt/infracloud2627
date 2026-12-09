import os

from flask import Flask, render_template, request
from datetime import datetime
from zoneinfo import ZoneInfo
import requests


app = Flask(__name__)


@app.route("/")
def index():
    return render_template("index.html")


@app.route("/datumtijd")
def datumtijd():
    nu = datetime.now(ZoneInfo("Europe/Brussels"))
    return render_template("datumtijd.html",
                           datum=nu.strftime("%d/%m/%Y"),
                           tijd=nu.strftime("%H:%M:%S"))


@app.route("/kaart")
def kaart():
    # coördinaten van Aalst
    return render_template("kaart.html", lat=50.9378, lon=4.0403, naam="Aalst")


@app.route("/weer")
def weer():
    stad = request.args.get("stad", "Aalst")

    # 1) coördinaten van de stad opzoeken
    geo = requests.get("https://geocoding-api.open-meteo.com/v1/search",
                       params={"name": stad, "count": 1, "language": "nl"}).json()
    if "results" not in geo:
        return render_template("weer.html", stad=stad, fout="Stad niet gevonden")
    plaats = geo["results"][0]

    # 2) actueel weer ophalen
    data = requests.get("https://api.open-meteo.com/v1/forecast",
                        params={"latitude": plaats["latitude"],
                                "longitude": plaats["longitude"],
                                "current": "temperature_2m,relative_humidity_2m,wind_speed_10m",
                                "timezone": "Europe/Brussels"}).json()
    huidig = data["current"]

    return render_template("weer.html", stad=plaats["name"],
                           temp=huidig["temperature_2m"],
                           vocht=huidig["relative_humidity_2m"],
                           wind=huidig["wind_speed_10m"],
                           tijd=huidig["time"].replace("T", " "))



if __name__ == "__main__":
    # Debugmodus staat standaard UIT. De Werkzeug-debugger toont bij een
    # fout een console waarin willekeurige Python-code uitgevoerd kan
    # worden - levensgevaarlijk op een server die via Static PAT van
    # buiten het netwerk bereikbaar is. Lokaal aanzetten met FLASK_DEBUG=1.
    debug = os.environ.get("FLASK_DEBUG", "0") == "1"
    app.run(host="0.0.0.0", port=5000, debug=debug)