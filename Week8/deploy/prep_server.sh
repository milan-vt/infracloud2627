#!/bin/bash
#
# prep_server.sh - bereidt de Linux-server voor:
# pakketten installeren, mappen aanmaken, per app een venv met dependencies.

set -e

BASE_DIR="$HOME/flaskdeploy"
APP_ROOT="$BASE_DIR/infracloud2627/Week8"

echo "--- Linux-pakketten ---"
# Een repository van derden die onbereikbaar of niet ondertekend is (bijvoorbeeld
# die van Docker) laat apt-get update met een foutcode eindigen. Dat mag de
# deployment niet tegenhouden: de pakketten die wij nodig hebben komen uit de
# gewone Ubuntu-repositories. Zonder "|| true" zou "set -e" hier afbreken.
sudo apt-get update -qq || echo "  waarschuwing: apt-get update meldde fouten, we gaan verder met de bestaande pakketlijsten"
sudo apt-get install -y -qq git python3 python3-pip python3-venv curl

echo "--- Mappen ---"
mkdir -p "$BASE_DIR"/{venvs,logs,run,data}

for app in flask_app flask_app_login; do
    echo "--- Virtual environment voor $app ---"
    python3 -m venv "$BASE_DIR/venvs/$app"
    "$BASE_DIR/venvs/$app/bin/pip" install -q -r "$APP_ROOT/$app/requirements.txt"
done

echo "Server is voorbereid."
