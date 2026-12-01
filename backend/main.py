"""
Point d'entrée du serveur SenIci (Flask + Socket.IO).

Lancé en arrière-plan par l'application de bureau, sans fenêtre de console.
- Sert l'API (`/api/...`) et la page web ouverte par le QR code (`/app/`).
- Les messages sont écrits dans `logs/fts.log` (pas de terminal).

Options :
  --port 8443          port d'écoute
  --console            affiche aussi le QR code dans le terminal (développement)
  --parent-pid PID     s'arrête quand l'application de bureau se ferme
  --https              HTTPS avec certs/cert.pem + certs/key.pem
"""

import os
import sys
from pathlib import Path

# Sans console (EXE fenêtré), sys.stdout / sys.stderr valent None : on les
# redirige vers un fichier de log AVANT tout autre import qui pourrait écrire.
if getattr(sys, "frozen", False):
    BASE_DIR = Path(sys.executable).resolve().parent
else:
    BASE_DIR = Path(__file__).resolve().parent

LOG_DIR = BASE_DIR / "logs"
LOG_DIR.mkdir(exist_ok=True)
if sys.stdout is None or sys.stderr is None:
    _log = open(LOG_DIR / "fts.log", "a", encoding="utf-8", buffering=1)
    sys.stdout = sys.stdout or _log
    sys.stderr = sys.stderr or _log

import eventlet  # noqa: E402
eventlet.monkey_patch()

import argparse  # noqa: E402
import logging  # noqa: E402

import qrcode  # noqa: E402
from flask import Flask, jsonify, redirect, request, send_file, send_from_directory  # noqa: E402
from flask_cors import CORS  # noqa: E402

from api.transfertapi import (  # noqa: E402
    init_socketio,
    pairing_url,
    start_network_watch,
    transfert_bp,
)
from service.transfertservice import get_local_ip, transfert_service  # noqa: E402

HOST = "0.0.0.0"
DEFAULT_PORT = 8443

CERT_DIR = BASE_DIR / "certs"
CERT_FILE = CERT_DIR / "cert.pem"
KEY_FILE = CERT_DIR / "key.pem"

# En EXE PyInstaller, le dossier static est embarqué dans le bundle (_MEIPASS) ;
# un dossier static placé à côté de l'EXE a priorité (mise à jour facile).
_BUNDLE_DIR = Path(getattr(sys, "_MEIPASS", BASE_DIR))
STATIC_DIR = BASE_DIR / "static" if (BASE_DIR / "static").exists() else _BUNDLE_DIR / "static"

# Application Android distribuée par le PC (page web > « Télécharger »).
MOBILE_DIR = BASE_DIR / "mobile"


def find_apk():
    """APK fourni avec l'installation : mobile/SenIci.apk (ou le premier .apk trouvé)."""
    preferred = MOBILE_DIR / "SenIci.apk"
    if preferred.exists():
        return preferred
    found = sorted(MOBILE_DIR.glob("*.apk")) if MOBILE_DIR.exists() else []
    return found[0] if found else None


# Anciennes pages, remplacées par la page unique index.html.
LEGACY_PAGES = {"reception.html", "envoi.html", "historique.html"}

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(message)s",
    handlers=[logging.FileHandler(LOG_DIR / "fts.log", encoding="utf-8")],
)


def create_app(port: int, scheme: str):
    app = Flask(__name__, static_folder=None)
    app.config["MAX_CONTENT_LENGTH"] = None  # pas de limite de taille

    CORS(app, resources={r"/api/*": {"origins": "*"}})

    # Stockage vide à chaque démarrage : les fichiers ne persistent pas.
    transfert_service.clear_all()
    transfert_service.clear_devices()
    if transfert_service.current_token() is None:
        transfert_service.generate_token()

    app.register_blueprint(transfert_bp)
    socketio = init_socketio(app, port, scheme)
    start_network_watch()

    @app.route("/")
    def root():
        qs = request.query_string.decode()
        return redirect("/app/" + (f"?{qs}" if qs else ""))

    @app.route("/api/apk")
    def apk_info():
        apk = find_apk()
        return jsonify({"available": bool(apk), "size": apk.stat().st_size if apk else 0})

    @app.route("/download/SenIci.apk")
    def apk_download():
        apk = find_apk()
        if not apk:
            return jsonify({"detail": "Application mobile non disponible"}), 404
        return send_file(
            apk,
            as_attachment=True,
            download_name="SenIci.apk",
            mimetype="application/vnd.android.package-archive",
            max_age=0,
        )

    @app.route("/app/")
    @app.route("/app/<path:path>")
    def serve_static(path: str = "index.html"):
        if path in LEGACY_PAGES:
            qs = request.query_string.decode()
            return redirect("/app/" + (f"?{qs}" if qs else ""))
        response = send_from_directory(STATIC_DIR, path)
        if path.endswith(".html"):
            response.headers["Cache-Control"] = "no-store"
        return response

    return app, socketio


def _parent_alive(pid: int) -> bool:
    """Vrai tant que le processus `pid` (l'application de bureau) tourne."""
    if os.name == "nt":
        import ctypes

        kernel32 = ctypes.windll.kernel32
        SYNCHRONIZE = 0x00100000
        handle = kernel32.OpenProcess(SYNCHRONIZE, False, pid)
        if not handle:
            return False
        try:
            WAIT_TIMEOUT = 0x102
            return kernel32.WaitForSingleObject(handle, 0) == WAIT_TIMEOUT
        finally:
            kernel32.CloseHandle(handle)
    try:
        os.kill(pid, 0)
        return True
    except OSError:
        return False


def _watch_parent(pid: int) -> None:
    """Arrête le serveur quand l'application de bureau est fermée."""
    while True:
        eventlet.sleep(2)
        if not _parent_alive(pid):
            logging.info("Application de bureau fermée : arrêt du serveur.")
            transfert_service.clear_all()
            os._exit(0)


def main():
    parser = argparse.ArgumentParser(description="Serveur SenIci")
    parser.add_argument("--port", type=int, default=DEFAULT_PORT)
    parser.add_argument("--console", action="store_true")
    parser.add_argument("--https", action="store_true", help="HTTPS avec certs/cert.pem et certs/key.pem")
    parser.add_argument("--parent-pid", type=int, default=0,
                        help="S'arrête automatiquement quand ce processus se termine")
    args = parser.parse_args()

    if args.parent_pid:
        eventlet.spawn(_watch_parent, args.parent_pid)

    ssl_kwargs = {}
    scheme = "http"
    if args.https and CERT_FILE.exists() and KEY_FILE.exists():
        ssl_kwargs = {"certfile": str(CERT_FILE), "keyfile": str(KEY_FILE)}
        scheme = "https"

    app, socketio = create_app(args.port, scheme)

    url = pairing_url()
    logging.info("Serveur SenIci démarré sur %s:%s (IP locale %s)", HOST, args.port, get_local_ip())
    if args.console and url:
        qr = qrcode.QRCode(border=1)
        qr.add_data(url)
        qr.make()
        qr.print_ascii(invert=True)
        print(f"\nURL de connexion : {url}\n")

    socketio.run(
        app,
        host=HOST,
        port=args.port,
        debug=False,
        log_output=False,
        **ssl_kwargs,
    )


if __name__ == "__main__":
    main()
