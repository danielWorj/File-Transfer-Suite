FROM python:3.13-slim

ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 DATA_DIR=/data
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt \
 && useradd --system --uid 1000 --home /app senici \
 && mkdir -p /data /incoming && chown senici /data /incoming
COPY . .
USER senici
VOLUME ["/data"]
EXPOSE 8000
# API JSON. Un seul processus (compteur d'essais de connexion en mémoire),
# plusieurs fils pour servir les téléchargements en parallèle.
CMD ["gunicorn", "--bind", "0.0.0.0:8000", "--workers", "1", "--threads", "16", "--timeout", "600", "app:app"]
