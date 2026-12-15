#!/bin/bash
#
# prep_docker.sh - installeert Docker op de Linux-server en controleert of
# de daemon draait. Veilig om meermaals uit te voeren: staat Docker er al,
# dan slaat het script de installatie over.

set -e

if command -v docker > /dev/null 2>&1; then
    echo "Docker staat er al: $(docker --version)"
else
    echo "--- Docker installeren ---"
    # Een repository van derden die onbereikbaar of niet ondertekend is, laat
    # apt-get update met een foutcode eindigen. Dat mag de installatie niet
    # tegenhouden, want de pakketten hieronder komen uit de gewone Ubuntu-
    # repositories. Zonder "|| echo" zou "set -e" hier afbreken.
    sudo apt-get update -qq || echo "  waarschuwing: apt-get update meldde fouten, we gaan verder"
    sudo apt-get install -y -qq ca-certificates curl gnupg

    # De publieke sleutel van Docker. Zonder die sleutel weigert apt de
    # pakketten met NO_PUBKEY: hij kan dan niet nagaan of ze echt van Docker
    # komen en niet onderweg gewijzigd zijn.
    sudo install -m 0755 -d /usr/share/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
        | sudo gpg --dearmor --yes -o /usr/share/keyrings/docker-archive-keyring.gpg
    sudo chmod a+r /usr/share/keyrings/docker-archive-keyring.gpg

    echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
        | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

    sudo apt-get update -qq
    sudo apt-get install -y -qq docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi

echo "--- Daemon starten en bij elke boot laten starten ---"
sudo systemctl enable --now docker

# Zonder lidmaatschap van de groep docker moet elk commando met sudo.
if ! id -nG "$USER" | grep -qw docker; then
    echo "--- $USER toevoegen aan de groep docker ---"
    sudo usermod -aG docker "$USER"
    echo "  LET OP: log opnieuw in (of draai 'newgrp docker') voor dit werkt."
fi

echo "--- Controle ---"
sudo docker run --rm hello-world > /dev/null && echo "Docker werkt."
