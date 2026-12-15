# Basisimage: Python 3.12 op een uitgeklede Debian. De "slim"-variant
# bevat geen compilers en geen documentatie en is daardoor fors kleiner
# dan het volledige python-image. Minder software in de image betekent
# ook minder dat kwetsbaar kan zijn.
FROM python:3.12-slim

# Vanaf hier speelt alles zich af in /app binnen de container.
WORKDIR /app

# PYTHONUNBUFFERED: zonder deze instelling houdt Python zijn uitvoer vast
# in een buffer en zie je niets in "docker logs" tot die buffer vol is.
# PYTHONDONTWRITEBYTECODE: geen .pyc-bestanden, die zijn in een
# wegwerpbare container alleen maar ballast.
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1

# Eerst alleen requirements.txt kopieren en installeren, pas daarna de
# code. Docker bewaart elke instructie als een aparte laag en hergebruikt
# die zolang de invoer niet wijzigt. Staat de code hierboven, dan maakt
# elke kleine codewijziging de laag met de pakketten ongeldig en wordt
# alles opnieuw gedownload. Nu gebeurt dat alleen als requirements.txt
# zelf verandert.
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Dan pas de applicatiecode.
COPY . .

# Een proces in een container draait standaard als root. Dat is voor een
# webapplicatie nergens voor nodig: wie via de applicatie binnenraakt,
# staat dan meteen als root in de container. We maken een gewone
# gebruiker aan en schakelen daarnaar over.
RUN useradd --create-home --uid 1000 flask
USER flask

# Dit documenteert welke poort de applicatie binnen de container gebruikt.
# Het publiceert niets naar buiten: dat doet "docker run -p".
EXPOSE 5000

CMD ["python", "app.py"]
