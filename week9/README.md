# Week 9 — Flask-applicaties met Docker

Dezelfde twee applicaties als in week 8, maar nu uitgerold als Docker-containers
in plaats van in een virtual environment.

| Applicatie | Image | Container | Poort | Extern |
|---|---|---|---|---|
| `flask_app` | `flask-app:latest` | `flask-app` | 5000 | 50000 |
| `flask_app_login` | `flask-app-login:latest` | `flask-app-login` | 5001 | 50001 |

## 1. Wat er verandert en wat niet

De applicatiecode is **ongewijzigd** overgenomen uit week 8. Dat is het hele punt
van deze oefening: alleen de deploymentmethode verandert.

| | Week 8 (venv) | Week 9 (Docker) |
|---|---|---|
| Afhankelijkheden | `pip install` in een venv op de server | ingebakken in de image |
| Python-versie | die van de server | die van de image (3.12) |
| Starten | `nohup python app.py &` | `docker run -d` |
| Na een herstart | weg, opnieuw deployen | komt vanzelf terug |
| Opruimen | processen zoeken en killen | `docker rm -f` |
| Databank | map op de server | volume op de server |

Het verschil dat je het snelst merkt: de venv-versie overleefde geen herstart van
de node, de containers wel. Dat komt door `--restart unless-stopped`.

## 2. Bestanden

```
week9/
├── README.md
├── deploy/
│   ├── prep_docker.sh        installeert Docker (eenmalig)
│   └── deploy_docker.sh      bouwt de images en start de containers
├── flask_app/
│   ├── Dockerfile
│   ├── .dockerignore
│   ├── app.py
│   ├── requirements.txt
│   └── templates/
└── flask_app_login/
    └── ... idem
```

## 3. De Dockerfile

Beide Dockerfiles zijn identiek op de poort na. De volgorde van de instructies is
geen toeval:

```dockerfile
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
```

Docker bewaart elke instructie als een laag en hergebruikt die zolang de invoer
niet wijzigt. Door `requirements.txt` apart te kopiëren blijft de laag met de
geïnstalleerde pakketten geldig bij elke codewijziging. Zou `COPY . .` erboven
staan, dan maakte elke komma in `app.py` die laag ongeldig en werd alles opnieuw
gedownload.

De `tzdata` in `flask_app/requirements.txt` is hier extra belangrijk: het
`python:3.12-slim`-image bevat geen tijdzonedatabank, en zonder dat pakket crasht
`/datumtijd` op `ZoneInfoNotFoundError`.

## 4. Eenmalig: Docker installeren

Op de Linux-server in CML. De repository staat er al sinds week 8, dus een `git
pull` volstaat. Waar de kloon precies staat maakt niet uit: de scripts bepalen hun
eigen locatie.

```bash
bash ~/flaskdeploy/infracloud2627/week9/deploy/prep_docker.sh
```

Staat Docker er al, dan slaat het script de installatie over. Na de eerste keer
moet je opnieuw inloggen of `newgrp docker` draaien, anders werkt `docker` alleen
met `sudo`.

**Let op de schijfruimte.** De rootpartitie van de CML-node is maar 4 GB. Zet de
opslag van Docker op het aparte volume `/data` vóór je images bouwt:

```bash
sudo mkdir -p /data/docker
echo '{"data-root": "/data/docker"}' | sudo tee /etc/docker/daemon.json
sudo systemctl restart docker
```

## 5. Deployen

```bash
bash ~/flaskdeploy/infracloud2627/week9/deploy/deploy_docker.sh
```

Het script doet zes dingen:

1. Controleert of Docker er staat en of de daemon antwoordt. Zo niet, dan stopt
   het meteen, nog voor er iets afgebroken is.
2. Maakt de datamap en eenmalig een geheime sleutel aan.
3. Bouwt beide images.
4. Stopt pas daarna de venv-versie uit week 8 en verwijdert bestaande
   containers. Twee processen kunnen niet dezelfde poort gebruiken.
5. Start beide containers met port mapping, volume en omgevingsvariabelen.
6. Controleert met `curl` of beide antwoorden.

Die volgorde is bewust gekozen: er wordt pas afgebroken wat werkt als vaststaat
dat er een werkende image klaarstaat. Mislukt de build, dan blijft de vorige
versie gewoon draaien.

## 6. Netwerk

```
buitenwereld            router-1              ubuntu-te            container
192.168.248.129:50000 ──PAT──> 10.123.0.254:5000 ──-p──> 5000
192.168.248.129:50001 ──PAT──> 10.123.0.254:5001 ──-p──> 5001
```

Er komt één laag bij ten opzichte van week 8: `-p 5000:5000` koppelt poort 5000
van de server aan poort 5000 in de container. Omdat de containers op dezelfde
serverpoorten publiceren als de venv-versie, **blijven de bestaande Static
PAT-regels op de router ongewijzigd werken**:

```
ip nat inside source static tcp 10.123.0.254 5000 interface Ethernet0/0 50000
ip nat inside source static tcp 10.123.0.254 5001 interface Ethernet0/0 50001
```

De applicaties luisteren binnen de container op `0.0.0.0`. Dat moet ook: op
`127.0.0.1` zou Docker er niet bij kunnen.

## 7. De databank

Een container is wegwerpbaar. Zou `users.db` erin staan, dan waren alle accounts
weg bij de eerste herbouw. Daarom:

```
-v ~/dockerdeploy/data:/data    de map leeft op de server
-e FLASK_DB=/data/users.db      de applicatie schrijft erheen
```

`--user "$(id -u):$(id -g)"` zorgt dat de container schrijft als jouw eigen
gebruiker, zodat het bestand op de host van jou blijft.

`.dockerignore` sluit `*.db` uit, zodat er nooit per ongeluk een databank in een
image belandt.

## 8. Veiligheid

| Maatregel | Waar |
|---|---|
| Niet als root draaien | `USER flask` in de Dockerfile |
| Geen debugger op de server | `FLASK_DEBUG` staat standaard uit |
| Sleutel niet in de repository | `FLASK_SECRET_KEY` uit `flask_secret.env`, rechten 600 |
| Geen databank in de image | `*.db` in `.dockerignore` |
| Klein aanvalsoppervlak | `python:3.12-slim` in plaats van het volledige image |
| Alleen de nodige poorten extern | twee PAT-regels, de rest dicht |

## 9. Testen

Vanaf de server:

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:5000/
curl -s http://localhost:5001/login | head -5
```

Van buiten CML:

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://192.168.248.129:50000/
```

In de browser, de volledige ronde:

1. `http://192.168.248.129:50000/` → datum/tijd, kaart en weerbericht
2. `http://192.168.248.129:50001/signup` → account aanmaken
3. afmelden en opnieuw aanmelden
4. `deploy_docker.sh` opnieuw draaien → het account moet er nog zijn

## 10. Een wijziging uitrollen

```bash
git -C ~/flaskdeploy/infracloud2627 pull
bash ~/flaskdeploy/infracloud2627/week9/deploy/deploy_docker.sh
```

## 11. Handige commando's

```bash
docker ps                      # wat draait er
docker logs -f flask-app       # live meekijken
docker images                  # welke images staan er
docker exec -it flask-app sh   # shell in de container
docker system df               # hoeveel schijfruimte
docker system prune -a         # oude images opruimen
```

## 12. Getest

**Nog niet getest.** Op 15/12/2026 leek de deployment te werken, maar bij
controle op 16/12 bleek dat de venv-versie van week 8 poort 5000 en 5001
vasthield, niet de containers: `docker ps -a` was leeg en `docker images`
bevatte alleen `hello-world`. De HTTP-tests van 15/12 golden dus week 8.

Controle waarmee je dit zelf vaststelt:

```bash
sudo ss -lntp | grep -E '5000|5001'
```

Staat daar `python`, dan draait de venv-versie. Staat er `docker-proxy`, dan
draait de container.

| Test | Status |
|---|---|
| Docker geïnstalleerd en werkend op de server | ok, `hello-world` draait |
| Images bouwen op de server | nog te doen |
| Beide containers draaien en serveren | nog te doen |
| Bereikbaar via 50000 en 50001 vanuit de containers | nog te doen |
| Account overleeft een herdeployment | nog te doen |
| Containers komen terug na herstart van de node | nog te doen |
