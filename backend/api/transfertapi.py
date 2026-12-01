"""
Routes HTTP et WebSocket de l'API de transfert de fichiers.

La logique métier est dans `service/transfertservice.py`. Ce module :
- expose les endpoints REST
- vérifie l'authentification (token de pairing)
- gère les connexions WebSocket et notifie les clients en temps réel
"""

import io
import os
import socket as pysocket
from functools import wraps
from typing import Optional

import eventlet
import qrcode
from flask import Blueprint, after_this_request, jsonify, request, send_file
from flask_socketio import SocketIO, disconnect, emit

from service.transfertservice import BASE_DIR, get_local_ip, transfert_service

transfert_bp = Blueprint("transfert", __name__, url_prefix="/api")

socketio = SocketIO()
WS_NAMESPACE = "/api/ws"

# Port réel du serveur (fixé par main.py au démarrage).
SERVER_PORT = 8443
SERVER_SCHEME = "http"

NETWORK_CHECK_INTERVAL_SECONDS = 5


def broadcast(event: str, payload: dict) -> None:
    """Envoie un événement à tous les clients connectés."""
    socketio.emit(event, {"event": event, "data": payload}, namespace=WS_NAMESPACE)


def broadcast_files() -> None:
    broadcast("files:updated", {"files": transfert_service.list_files()})


def broadcast_devices() -> None:
    broadcast("devices:updated", {"devices": transfert_service.list_devices()})


def _network_watch_loop():
    """Régénère le token si le réseau change, et prévient les clients."""
    while True:
        eventlet.sleep(NETWORK_CHECK_INTERVAL_SECONDS)
        try:
            if transfert_service.check_network_or_invalidate():
                broadcast("session:expired", {"reason": "network-changed"})
        except Exception:
            pass


def start_network_watch():
    eventlet.spawn(_network_watch_loop)


def pairing_url() -> Optional[str]:
    """URL encodée dans le QR code (toujours l'IP du réseau local)."""
    token = transfert_service.current_token()
    ip = get_local_ip()
    if not token or not ip:
        return None
    return f"{SERVER_SCHEME}://{ip}:{SERVER_PORT}/app/?token={token}"


# ---------- Authentification ----------

def _request_token() -> Optional[str]:
    """Token depuis l'en-tête Authorization, ou ?token= (liens de téléchargement)."""
    authorization = request.headers.get("Authorization", "")
    if authorization.startswith("Bearer "):
        return authorization.removeprefix("Bearer ").strip()
    return request.args.get("token") or None


def require_valid_token(f):
    @wraps(f)
    def decorated(*args, **kwargs):
        token = _request_token()
        if not token:
            return jsonify({"detail": "Token manquant"}), 401
        if not transfert_service.is_token_valid(token):
            return jsonify({"detail": "Session expirée. Scannez à nouveau le QR code."}), 401
        return f(*args, **kwargs)

    return decorated


def _is_local_request() -> bool:
    return request.remote_addr in ("127.0.0.1", "::1")


# ---------- Routes REST ----------

@transfert_bp.route("/ping", methods=["GET"])
def ping():
    return jsonify({"status": "ok", "app": "fts"})


@transfert_bp.route("/pair", methods=["POST"])
def pair():
    data = request.get_json(silent=True) or {}
    token = data.get("token")
    if not token or not transfert_service.is_token_valid(token):
        return jsonify({"detail": "Code expiré. Scannez à nouveau le QR code affiché sur le PC."}), 401
    return jsonify({"status": "paired", "host": pysocket.gethostname()})


@transfert_bp.route("/session", methods=["GET"])
def session():
    """Token courant (auto-appairage de l'interface PC et saisie manuelle)."""
    token = transfert_service.current_token()
    if not token:
        return jsonify({"detail": "Aucune session active"}), 404
    return jsonify({"token": token})


@transfert_bp.route("/info", methods=["GET"])
def info():
    """État du serveur pour l'application de bureau (appel local uniquement)."""
    if not _is_local_request():
        return jsonify({"detail": "Accès refusé"}), 403
    return jsonify({
        "app": "fts",
        "base_dir": str(BASE_DIR),
        "hostname": pysocket.gethostname(),
        "ip": get_local_ip(),
        "port": SERVER_PORT,
        "token": transfert_service.current_token(),
        "pairing_url": pairing_url(),
        "devices": transfert_service.list_devices(),
    })


@transfert_bp.route("/session/regenerate", methods=["POST"])
def regenerate():
    """Nouveau code de connexion (bouton « Nouveau code » de l'app de bureau)."""
    if not _is_local_request():
        return jsonify({"detail": "Accès refusé"}), 403
    transfert_service.generate_token()
    broadcast("session:expired", {"reason": "regenerated"})
    return jsonify({"token": transfert_service.current_token(), "pairing_url": pairing_url()})


@transfert_bp.route("/qrcode", methods=["GET"])
def qrcode_image():
    """QR code de pairing en PNG, généré localement."""
    url = pairing_url()
    if not url:
        return jsonify({"detail": "Aucune session active"}), 404
    qr = qrcode.QRCode(border=2, box_size=8)
    qr.add_data(url)
    qr.make(fit=True)
    img = qr.make_image(fill_color="black", back_color="white")
    buffer = io.BytesIO()
    img.save(buffer, format="PNG")
    buffer.seek(0)
    response = send_file(buffer, mimetype="image/png")
    response.headers["Cache-Control"] = "no-store"
    return response


@transfert_bp.route("/upload", methods=["POST"])
@require_valid_token
def upload_file():
    """Reçoit un ou plusieurs fichiers (champ `file`) et les stocke en flux."""
    uploads = [f for f in request.files.getlist("file") if f and f.filename]
    if not uploads:
        return jsonify({"detail": "Aucun fichier fourni"}), 400

    direction = request.form.get("direction", "mobile-to-pc")
    source = request.form.get("source", "")
    saved = []
    for up in uploads:
        meta = transfert_service.save_stream(
            filename=up.filename,
            stream=up.stream,
            mime_type=up.mimetype or "application/octet-stream",
            direction=direction,
            source=source,
        )
        saved.append(meta.to_dict())
        broadcast("transfer:complete", meta.to_dict())

    broadcast_files()
    # Réponse compatible : le premier fichier à la racine + la liste complète.
    return jsonify({**saved[0], "files": saved})


@transfert_bp.route("/files", methods=["GET"])
@require_valid_token
def list_files():
    return jsonify({"files": transfert_service.list_files()})


@transfert_bp.route("/download/<file_id>", methods=["GET"])
@require_valid_token
def download_file(file_id):
    """
    Télécharge un fichier. `?inline=1` l'affiche dans le navigateur
    (aperçu) au lieu de forcer le téléchargement. Les requêtes partielles
    (Range) sont gérées : une vidéo peut être lue et parcourue en flux.
    """
    path = transfert_service.get_file_path(file_id)
    metadata = transfert_service.get_metadata(file_id)
    if not path or not metadata:
        return jsonify({"detail": "Fichier introuvable"}), 404

    inline = request.args.get("inline") == "1"
    return send_file(
        path,
        as_attachment=not inline,
        download_name=metadata.name,
        mimetype=metadata.mime_type,
        conditional=True,
        max_age=0,
    )


@transfert_bp.route("/download-all", methods=["GET"])
@require_valid_token
def download_all():
    """
    « Tout télécharger » : renvoie une archive ZIP.
    - `?ids=a,b,c` : seulement ces fichiers
    - `?direction=pc-to-mobile` : seulement les fichiers dans ce sens
    - sinon : tous les fichiers de la session
    """
    ids_param = request.args.get("ids", "").strip()
    direction = request.args.get("direction", "").strip()
    files = transfert_service.list_files()
    if ids_param:
        wanted = set(ids_param.split(","))
        ids = [f["id"] for f in files if f["id"] in wanted]
    elif direction:
        ids = [f["id"] for f in files if f["direction"] == direction]
    else:
        ids = [f["id"] for f in files]

    zip_path = transfert_service.build_zip(ids)
    if not zip_path:
        return jsonify({"detail": "Aucun fichier à télécharger"}), 404

    @after_this_request
    def _cleanup(response):
        response.call_on_close(lambda: os.path.exists(zip_path) and os.remove(zip_path))
        return response

    return send_file(
        zip_path,
        as_attachment=True,
        download_name="FTS_fichiers.zip",
        mimetype="application/zip",
        max_age=0,
    )


@transfert_bp.route("/files/<file_id>", methods=["DELETE"])
@require_valid_token
def delete_file(file_id):
    if not transfert_service.delete_file(file_id):
        return jsonify({"detail": "Fichier introuvable"}), 404
    broadcast_files()
    return jsonify({"status": "deleted"})


# ---------- WebSocket ----------

@socketio.on("connect", namespace=WS_NAMESPACE)
def websocket_connect(auth):
    auth = auth or {}
    token = auth.get("token") or request.args.get("token")
    if not transfert_service.is_token_valid(token):
        disconnect()
        return False
    transfert_service.add_device(request.sid, auth.get("device", ""), auth.get("kind", "web"))
    emit("connected", {"status": "ok"})
    broadcast_devices()


@socketio.on("disconnect", namespace=WS_NAMESPACE)
def websocket_disconnect(*_args):
    transfert_service.remove_device(request.sid)
    broadcast_devices()


def init_socketio(app, port: int, scheme: str):
    global SERVER_PORT, SERVER_SCHEME
    SERVER_PORT = port
    SERVER_SCHEME = scheme
    socketio.init_app(app, cors_allowed_origins="*", async_mode="eventlet",
                      max_http_buffer_size=1_000_000)
    return socketio
