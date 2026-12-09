# Week 8 — Flask-applicaties: VENV, CML en Docker

Twee Flask-applicaties die in drie omgevingen gedeployed worden.

| App | Poort | Functionaliteit |
|-----|-------|-----------------|
| [flask_app](flask_app/app.py) | 5000 | basis, datum/tijd, landkaart, actueel weerbericht |
| [flask_app_login](flask_app_login/app.py) | 5001 | registratie (signup), authenticatie (login), dashboard |

De twee apps gebruiken **verschillende poorten**, zodat ze tegelijk kunnen draaien
en allebei tijdens de evaluatie bereikbaar zijn.

---

## 1. Ontwikkeling en functionaliteit

### flask_app

| Route | Wat het doet | Bron |
|-------|--------------|------|
| `/` | Startpagina met links naar de drie functies | — |
| `/datumtijd` | Huidige datum en tijd in de tijdzone `Europe/Brussels` | `datetime` + `zoneinfo` |
| `/kaart` | Interactieve landkaart met marker op Aalst | Leaflet + OpenStreetMap-tiles |
| `/weer?stad=...` | Actueel weer: temperatuur, luchtvochtigheid, windsnelheid | Open-Meteo API (geen API-sleutel nodig) |

De weerpagina doet twee API-calls: eerst de geocoding-API om de coördinaten van
de stad op te zoeken, daarna de forecast-API voor het actuele weer.

### flask_app_login

Registratie en login met een SQLite-databank (`users.db`). Wachtwoorden worden
nooit in klare tekst bewaard: `werkzeug.security.generate_password_hash` maakt
er een hash van, `check_password_hash` vergelijkt bij het inloggen.
De ingelogde gebruiker wordt bijgehouden in een Flask-`session` (cookie,
ondertekend met `app.secret_key`). `/dashboard` is enkel bereikbaar na login.

---

## 2. Deployment

### A. Python VENV (op de LABVM)

Een **virtual environment** is een aparte map met een eigen Python-interpreter en
eigen `site-packages`. Zo staan de packages van dit project los van de
systeem-Python en van andere projecten: geen versieconflicten, en je kunt de
omgeving altijd weggooien en opnieuw opbouwen uit `requirements.txt`.

#### Eenmalig: systeempakketten

```bash
sudo apt update
sudo apt install -y python3-venv python3-pip git
```

#### flask_app starten

```bash
cd ~/infracloud2627/Week8/flask_app
python3 -m venv venv                  # venv aanmaken
source venv/bin/activate              # venv activeren -> prompt toont (venv)
pip install -r requirements.txt       # Flask, requests, tzdata
python3 app.py                        # draait op 0.0.0.0:5000
```

#### flask_app_login starten (tweede terminal)

```bash
cd ~/infracloud2627/Week8/flask_app_login
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt       # Flask, Werkzeug
python3 app.py                        # draait op 0.0.0.0:5001
```

Deactiveren doe je met `deactivate`.

#### Controleren dat de venv gebruikt wordt

```bash
which python3        # -> .../flask_app/venv/bin/python3
pip list             # enkel Flask en zijn dependencies, niets van het systeem
```

#### Bereikbaarheid testen

Lokaal in de LABVM:

```bash
curl -I http://localhost:5000/
curl http://localhost:5000/datumtijd
curl "http://localhost:5000/weer?stad=Aalst"
curl -I http://localhost:5001/login
curl -I http://localhost:5001/signup
```

Vanaf je eigen machine — IP van de LABVM opvragen met `ip a`, daarna in de browser:

* `http://<IP-LABVM>:5000/` — basis, datum/tijd, kaart, weer
* `http://<IP-LABVM>:5001/signup` — account aanmaken
* `http://<IP-LABVM>:5001/login` — inloggen

`app.run(host="0.0.0.0")` is hier essentieel: met de standaard `127.0.0.1` zou de
app enkel vanuit de VM zelf bereikbaar zijn, niet van buitenaf.

Staat er een firewall aan in de LABVM, open dan de twee poorten:

```bash
sudo ufw allow 5000/tcp
sudo ufw allow 5001/tcp
sudo ufw status
```

#### Secret key en databank

`flask_app_login` ondertekent de session-cookie met `app.secret_key`. Die sleutel
staat **niet** in de code: wie hem kent, kan zelf een geldige cookie maken en als
eender welke gebruiker inloggen. Hij wordt uit de omgeving gelezen:

```bash
export FLASK_SECRET_KEY="$(python3 -c 'import secrets; print(secrets.token_hex(32))')"
python3 app.py
```

Zonder die variabele kiest de app bij elke start een willekeurige sleutel. Veilig,
maar dan ben je na een herstart uitgelogd. Zet hem dus vast wanneer je demonstreert.

De databank `users.db` staat bewust niet in de repository. `init_db()` maakt de
tabel `users` automatisch aan bij het starten, dus elke omgeving (VENV, CML,
Docker) bouwt zijn eigen databank op. Je maakt er per omgeving opnieuw een
account aan via `/signup`.

---

#### requirements.txt

| App | Package | Waarom |
|-----|---------|--------|
| flask_app | `Flask` | webframework |
| flask_app | `requests` | HTTP-calls naar de Open-Meteo API |
| flask_app | `tzdata` | tijdzonedatabank voor `ZoneInfo("Europe/Brussels")` — nodig op Windows en op slanke Linux-images die geen systeem-tzdata hebben |
| flask_app_login | `Flask` | webframework |
| flask_app_login | `Werkzeug` | `generate_password_hash` / `check_password_hash` |

---

### B. CML — geautomatiseerde deployment op een Linux-server

De deployment is geautomatiseerd met drie bash-scripts in [deploy/](deploy/),
opgezet volgens de aanpak uit de les: de code komt uit GitHub, de virtual
environments staan buiten de repository, en de applicaties draaien in de
achtergrond met `nohup` en een PID-bestand.

| Script | Draait op | Doet |
|--------|-----------|------|
| [prep_server.sh](deploy/prep_server.sh) | CML-server | pakketten installeren, mappen aanmaken, per app een venv met de dependencies uit `requirements.txt` |
| [deploy_flask_apps.sh](deploy/deploy_flask_apps.sh) | CML-server | vorige versie stoppen, laatste versie ophalen, prep uitvoeren, beide apps starten en controleren |
| [remote_deploy.sh](deploy/remote_deploy.sh) | **LABVM** | voert de deployment via SSH uit op de CML-server |

#### Mappenstructuur op de server

```
~/flaskdeploy/
├── infracloud2627/       de clone uit GitHub (git pull bij elke deployment)
├── venvs/
│   ├── flask_app/        virtual environment van flask_app
│   └── flask_app_login/  virtual environment van flask_app_login
├── data/users.db         SQLite-databank
├── logs/                 flask_app.log en flask_app_login.log
├── run/                  flask_app.pid en flask_app_login.pid
└── flask_secret.env      secret key, rechten 600
```

De venvs, de databank en de logs staan buiten de clone. Zo blijven ze bestaan
als je de repository opnieuw kloont, en blijft de werkmap van git schoon.

#### Deployen vanuit de LABVM

```bash
cd ~/infracloud2627/Week8/deploy
./remote_deploy.sh cisco@10.123.0.254
```

Zonder argument gebruikt het script `cisco@10.123.0.254`. Het logt via SSH in,
haalt de laatste versie uit GitHub, voert de deployment uit en test daarna de
bereikbaarheid vanuit de LABVM.

Zit de LABVM buiten het CML-netwerk, dan geraak je bij de server via de Static
PAT-regel voor SSH (intern 22, extern 2222). Geef dan het externe IP van de
router mee plus de poort:

```bash
./remote_deploy.sh cisco@<extern-IP-router> 2222
```

Rechtstreeks op de server kan ook:

```bash
~/flaskdeploy/infracloud2627/Week8/deploy/deploy_flask_apps.sh
```

Het script mag je zo vaak uitvoeren als je wil: het stopt eerst de draaiende
versie. Zo demonstreer je punt 6 van de opdracht — een nieuwe versie naar GitHub
pushen en het deploymentproces opnieuw uitvoeren.

Stoppen:

```bash
kill $(cat ~/flaskdeploy/run/flask_app.pid)
kill $(cat ~/flaskdeploy/run/flask_app_login.pid)
```

#### De CML-topologie

De lab uit de opdracht (`ThousandEyes-Splunk | Flask App 001`) bevat zes nodes:

| Node | Type | Adres |
|------|------|-------|
| `ext-conn-1` | external connector | system bridge |
| `router-1` | IOL-XE | `Et0/0` extern via DHCP, `Et0/1` intern 10.123.0.1/24 |
| `SW2` | IOL-L2-XE | VLAN1 10.123.0.251/24 |
| `ubuntu-te` | Ubuntu | `ens2` 10.123.0.254/24 — **hier draaien de apps** |
| `client-1` | Alpine | `eth0` 10.123.0.253/24 — om vanbinnen te testen |
| `server-1` | Tiny Core | 10.123.0.252/24 |

Inloggen op `router-1` en `ubuntu-te`: gebruiker `cisco`, wachtwoord `cisco`.
De Ubuntu-node krijgt zijn adres via cloud-init (`network-config`), niet via DHCP.

#### Wat de router al doet

De lab komt met een werkende NAT-configuratie. Dit staat er al in:

```
interface Ethernet0/0           ! extern
 ip address dhcp
 ip nat outside
!
interface Ethernet0/1           ! intern
 ip address 10.123.0.1 255.255.255.0
 ip nat inside
!
ip access-list standard NAT_INSIDE
 10 permit 10.123.0.0 0.0.0.255
!
ip nat inside source list NAT_INSIDE interface Ethernet0/0 overload
ip route 0.0.0.0 0.0.0.0 dhcp
```

Dat is de **Dynamic NAT (PAT)** waarmee de interne hosts op het internet geraken —
nodig voor `apt`, `pip` en de Open-Meteo API. De default route komt via DHCP van
de external connector.

Daarnaast staan er al vier **Static PAT**-regels:

| Intern (10.123.0.254) | Extern | Waarvoor |
|---|---|---|
| 22 | 2222 | SSH |
| 80 | 8080 | HTTP |
| 443 | 8443 | HTTPS |
| 5050 | 50505 | het voorbeeld uit de les |

#### Wat je zelf toevoegt

Onze twee apps draaien op 5000 en 5001, en daarvoor is nog geen doorverwijzing.
Op de console van `router-1`:

```
enable
configure terminal
ip nat inside source static tcp 10.123.0.254 5000 interface Ethernet0/0 50000
ip nat inside source static tcp 10.123.0.254 5001 interface Ethernet0/0 50001
end
write memory
```

Controleren:

```
show ip nat translations
show ip nat statistics
show ip interface brief
```

Dat laatste commando geeft je het externe IP-adres van `Ethernet0/0`. Dat adres
komt van DHCP en kan dus veranderen — je hebt het nodig om van buiten te testen.

#### Testen

Op de CML-server zelf:

```bash
curl -s -o /dev/null -w "%{http_code}\n" http://localhost:5000/
curl -s -o /dev/null -w "%{http_code}\n" http://localhost:5001/login
ss -tlnp | grep -E "5000|5001"
```

Binnen het CML-netwerk, vanaf de Alpine-client `client-1` (10.123.0.253):

```bash
lynx http://10.123.0.254:5000/
lynx http://10.123.0.254:5001/login
```

Staat `lynx` er nog niet op (Alpine):

```bash
sudo apk update && sudo apk add lynx curl
```

Van buiten het CML-netwerk, via Static PAT. Het externe IP haal je op de router
met `show ip interface brief` (interface `Ethernet0/0`):

```bash
curl http://<extern-IP-router>:50000/
curl http://<extern-IP-router>:50001/login
```

Werkt dit niet terwijl het binnen het CML-netwerk wel lukt, dan ligt het aan de
Static PAT-regels en niet aan de applicatie.

Gaat er iets mis, dan staat de reden in het logbestand:

```bash
cat ~/flaskdeploy/logs/flask_app.log
cat ~/flaskdeploy/logs/flask_app_login.log
```

#### Securityconfiguratie

| Maatregel | Waarom |
|-----------|--------|
| `debug` staat standaard uit | de Werkzeug-debugger laat willekeurige code uitvoeren; met Static PAT is de app van buiten bereikbaar |
| secret key uit `FLASK_SECRET_KEY` | staat niet in de publieke repository; wie hem kent kan een session-cookie vervalsen |
| `flask_secret.env` met rechten 600 | enkel leesbaar voor de eigenaar |
| wachtwoorden als scrypt-hash | `generate_password_hash` uit Werkzeug; de databank bevat geen leesbare wachtwoorden |
| enkel poort 5000 en 5001 doorgestuurd | de router laat niets anders van buiten binnen; SSH blijft intern |
| `users.db` niet in de repository | geen gebruikersgegevens op een publieke GitHub-repo |

#### Getest

De volledige keten is getest op Ubuntu 24.04 met Python 3.12:

| Test | Resultaat |
|------|-----------|
| eerste deployment op een verse server | beide apps gestart |
| `/`, `/datumtijd`, `/kaart`, `/weer` | 200, datum/tijd correct, weer opgehaald via de API |
| signup, login, dashboard | alle drie correct |
| `users.db` komt in `data/`, niet in de clone | bevestigd |
| tweede deployment na elkaar | vorige versie gestopt, nieuwe gestart |
| account na herdeployment | blijft bestaan |

`remote_deploy.sh` en de routerconfiguratie zijn niet getest — die hebben de
CML-omgeving nodig.
