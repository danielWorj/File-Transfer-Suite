"""
API SenIci (Flask) : gestion des fichiers .apk et .exe proposés sur le site.
Le site vitrine et le backoffice sont en React (dossier frontend/).

Public (servi aussi sur senici.smallapp.org par le proxy) :
  GET    /api/releases                  version proposée de chaque plateforme
  GET    /download/<android|windows>    télécharge la version proposée (compteur)

Administration (senici-back.smallapp.org uniquement) :
  POST   /api/auth/login                {username, password}
  POST   /api/auth/logout
  GET    /api/auth/me
  GET    /api/admin/releases            toutes les versions
  POST   /api/admin/releases            envoi multipart : platform, version, current, file
  POST   /api/admin/releases/<id>/current
  DELETE /api/admin/releases/<id>

Sécurité : cookie de session signé (HttpOnly, Secure, SameSite=Strict) et, pour
toute requête qui modifie quelque chose, en-tête obligatoire « X-SenIci: 1 »
(un autre site ne peut pas l'envoyer sans autorisation CORS, jamais accordée).

Configuration : ADMIN_USER, ADMIN_PASSWORD (obligatoires), SECRET_KEY (sinon
générée dans DATA_DIR), DATA_DIR (/data), MAX_UPLOAD_MB (600).
"""
from __future__ import annotations

import hashlib
import hmac
import os
import re
import secrets
import shutil
import sqlite3
import tempfile
import time
from contextlib import closing
from datetime import datetime, timezone
from functools import wraps
from pathlib import Path

from flask import Flask, g, jsonify, request, send_file, session
from werkzeug.exceptions import HTTPException

DATA_DIR = Path(os.environ.get("DATA_DIR", "/data"))
FILES_DIR = DATA_DIR / "releases"
DB_PATH = DATA_DIR / "senici.db"

PLATFORMS = {
    "android": {"label": "Android", "ext": ".apk", "mime": "application/vnd.android.package-archive",
                "name": "SenIci-{v}.apk"},
    "windows": {"label": "Windows", "ext": ".exe", "mime": "application/vnd.microsoft.portable-executable",
                "name": "SenIci-Setup-{v}.exe"},
}
VERSION_RE = re.compile(r"^[0-9A-Za-z][0-9A-Za-z.+_-]{0,39}$")


class ApiError(Exception):
    def __init__(self, message: str, status: int = 400):
        super().__init__(message)
        self.message, self.status = message, status


# ---------------------------------------------------------------- Base de données

SCHEMA = """
CREATE TABLE IF NOT EXISTS releases (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    platform    TEXT NOT NULL,
    version     TEXT NOT NULL,
    filename    TEXT NOT NULL,
    size        INTEGER NOT NULL,
    sha256      TEXT NOT NULL,
    source      TEXT NOT NULL DEFAULT 'manuel',
    uploaded_at TEXT NOT NULL,
    is_current  INTEGER NOT NULL DEFAULT 0,
    downloads   INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS releases_platform ON releases(platform);
"""


def connect() -> sqlite3.Connection:
    db = sqlite3.connect(DB_PATH, timeout=10)
    db.row_factory = sqlite3.Row
    return db


def init_storage() -> None:
    FILES_DIR.mkdir(parents=True, exist_ok=True)
    with closing(connect()) as db:
        db.executescript(SCHEMA)
        db.commit()


def get_db() -> sqlite3.Connection:
    if "db" not in g:
        g.db = connect()
    return g.db


def release_json(r: sqlite3.Row) -> dict:
    return {
        "id": r["id"], "platform": r["platform"], "version": r["version"], "size": r["size"],
        "sha256": r["sha256"], "source": r["source"], "date": r["uploaded_at"],
        "current": bool(r["is_current"]), "downloads": r["downloads"],
    }


def add_release(platform: str, version: str, src: Path, source: str, make_current: bool) -> int:
    """Copie le fichier dans le stockage et l'enregistre. Utilisé aussi par la CI (manage.py)."""
    if platform not in PLATFORMS:
        raise ValueError("Plateforme inconnue.")
    if not VERSION_RE.match(version):
        raise ValueError("Version invalide (lettres, chiffres, . + _ -).")
    size = src.stat().st_size
    if size == 0:
        raise ValueError("Fichier vide.")
    digest = hashlib.sha256()
    with src.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            digest.update(chunk)
    stored = f"{platform}-{int(time.time())}-{secrets.token_hex(4)}{PLATFORMS[platform]['ext']}"
    shutil.copyfile(src, FILES_DIR / stored)
    now = datetime.now(timezone.utc).isoformat(timespec="seconds")
    with closing(connect()) as db:
        cur = db.execute(
            "INSERT INTO releases (platform, version, filename, size, sha256, source, uploaded_at) VALUES (?,?,?,?,?,?,?)",
            (platform, version, stored, size, digest.hexdigest(), source, now),
        )
        rid = cur.lastrowid
        if make_current:
            db.execute("UPDATE releases SET is_current = (id = ?) WHERE platform = ?", (rid, platform))
        db.commit()
    return rid


# ---------------------------------------------------------------- Application

def _secret_key() -> str:
    key = os.environ.get("SECRET_KEY", "").strip()
    if key:
        return key
    path = DATA_DIR / "secret_key"
    if not path.exists():
        path.write_text(secrets.token_hex(32))
    return path.read_text().strip()


def create_app() -> Flask:
    app = Flask(__name__)
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    init_storage()
    app.config.update(
        SECRET_KEY=_secret_key(),
        MAX_CONTENT_LENGTH=int(os.environ.get("MAX_UPLOAD_MB", "600")) * 1024 * 1024,
        SESSION_COOKIE_NAME="senici_admin",
        SESSION_COOKIE_SECURE=True,
        SESSION_COOKIE_HTTPONLY=True,
        SESSION_COOKIE_SAMESITE="Strict",
        PERMANENT_SESSION_LIFETIME=12 * 3600,
        JSON_SORT_KEYS=False,
    )
    admin_user = os.environ.get("ADMIN_USER", "")
    admin_password = os.environ.get("ADMIN_PASSWORD", "")

    @app.teardown_appcontext
    def _close_db(_exc):
        db = g.pop("db", None)
        if db is not None:
            db.close()

    @app.errorhandler(ApiError)
    def _api_error(e: ApiError):
        return jsonify({"error": e.message}), e.status

    @app.errorhandler(HTTPException)
    def _http_error(e: HTTPException):
        messages = {404: "Introuvable.", 405: "Méthode non autorisée.", 413: "Fichier trop volumineux."}
        return jsonify({"error": messages.get(e.code, e.description)}), e.code

    @app.after_request
    def _headers(resp):
        resp.headers.setdefault("X-Content-Type-Options", "nosniff")
        if request.path.startswith("/api/admin") or request.path.startswith("/api/auth"):
            resp.headers["Cache-Control"] = "no-store"
        return resp

    # ------------------------------------------------------------ Sécurité

    def client_ip() -> str:
        # Derrière Cloudflare puis nginx : IP réelle transmise par le proxy.
        return request.headers.get("X-Real-IP") or request.remote_addr or "?"

    failures: dict[str, list[float]] = {}

    def too_many_attempts(ip: str) -> bool:
        now = time.time()
        for key in (ip, "*"):
            failures[key] = [t for t in failures.get(key, []) if now - t < 900]
        return len(failures[ip]) >= 5 or len(failures["*"]) >= 30

    def record_failure(ip: str) -> None:
        now = time.time()
        failures.setdefault(ip, []).append(now)
        failures.setdefault("*", []).append(now)

    def check_origin() -> None:
        if request.headers.get("X-SenIci") != "1":
            raise ApiError("Requête refusée.", 403)

    def admin_required(view):
        @wraps(view)
        def wrapper(*args, **kwargs):
            if not session.get("admin"):
                raise ApiError("Connexion requise.", 401)
            if request.method != "GET":
                check_origin()
            return view(*args, **kwargs)
        return wrapper

    # ------------------------------------------------------------ Public

    def current(platform: str):
        return get_db().execute(
            "SELECT * FROM releases WHERE platform = ? AND is_current = 1", (platform,)
        ).fetchone()

    @app.get("/api/releases")
    def public_releases():
        out = {}
        for p in PLATFORMS:
            r = current(p)
            out[p] = None if r is None else {
                "version": r["version"], "size": r["size"], "date": r["uploaded_at"], "sha256": r["sha256"],
            }
        resp = jsonify(out)
        resp.headers["Cache-Control"] = "public, max-age=60"
        return resp

    @app.get("/download/<platform>")
    def download(platform: str):
        if platform not in PLATFORMS:
            raise ApiError("Plateforme inconnue.", 404)
        r = current(platform)
        if r is None or not (FILES_DIR / r["filename"]).exists():
            raise ApiError("Aucune version disponible pour le moment.", 404)
        # Une reprise de téléchargement (Range) ne compte pas comme un nouveau téléchargement.
        rng = request.headers.get("Range", "")
        if not rng or rng.startswith("bytes=0-"):
            db = get_db()
            db.execute("UPDATE releases SET downloads = downloads + 1 WHERE id = ?", (r["id"],))
            db.commit()
        info = PLATFORMS[platform]
        return send_file(
            FILES_DIR / r["filename"],
            mimetype=info["mime"],
            as_attachment=True,
            download_name=info["name"].format(v=r["version"]),
            conditional=True,
            max_age=0,
        )

    @app.get("/healthz")
    def healthz():
        return {"status": "ok"}

    # ------------------------------------------------------------ Connexion

    @app.post("/api/auth/login")
    def login():
        check_origin()
        ip = client_ip()
        if too_many_attempts(ip):
            raise ApiError("Trop de tentatives. Réessayez dans 15 minutes.", 429)
        if not admin_user or not admin_password:
            raise ApiError("Compte administrateur non configuré (ADMIN_USER / ADMIN_PASSWORD).", 503)
        body = request.get_json(silent=True) or {}
        ok_user = hmac.compare_digest(str(body.get("username", "")), admin_user)
        ok_pass = hmac.compare_digest(str(body.get("password", "")), admin_password)
        if not (ok_user and ok_pass):
            record_failure(ip)
            raise ApiError("Identifiant ou mot de passe incorrect.", 401)
        session.clear()
        session.permanent = True
        session["admin"] = True
        return {"authenticated": True, "user": admin_user}

    @app.post("/api/auth/logout")
    def logout():
        check_origin()
        session.clear()
        return {"authenticated": False}

    @app.get("/api/auth/me")
    def me():
        ok = bool(session.get("admin"))
        return {"authenticated": ok, "user": admin_user if ok else None}

    # ------------------------------------------------------------ Gestion des fichiers

    @app.get("/api/admin/releases")
    @admin_required
    def list_releases():
        rows = get_db().execute("SELECT * FROM releases ORDER BY id DESC").fetchall()
        return {
            "platforms": {k: {"label": v["label"], "ext": v["ext"]} for k, v in PLATFORMS.items()},
            "releases": [release_json(r) for r in rows],
        }

    @app.post("/api/admin/releases")
    @admin_required
    def upload():
        platform = request.form.get("platform", "")
        version = request.form.get("version", "").strip()
        file = request.files.get("file")
        if platform not in PLATFORMS:
            raise ApiError("Plateforme inconnue.")
        info = PLATFORMS[platform]
        if not file or not file.filename:
            raise ApiError("Choisissez un fichier.")
        if not file.filename.lower().endswith(info["ext"]):
            raise ApiError(f"Pour {info['label']}, envoyez un fichier {info['ext']}.")
        if not VERSION_RE.match(version):
            raise ApiError("Version invalide (ex. 1.0.2).")
        with tempfile.NamedTemporaryFile(dir=DATA_DIR, delete=False) as tmp:
            file.save(tmp)
            tmp_path = Path(tmp.name)
        try:
            rid = add_release(platform, version, tmp_path, "manuel", request.form.get("current") == "1")
        except ValueError as e:
            raise ApiError(str(e)) from e
        finally:
            tmp_path.unlink(missing_ok=True)
        r = get_db().execute("SELECT * FROM releases WHERE id = ?", (rid,)).fetchone()
        return {"message": f"{info['label']} {version} ajoutée.", "release": release_json(r)}, 201

    def find(rid: int) -> sqlite3.Row:
        r = get_db().execute("SELECT * FROM releases WHERE id = ?", (rid,)).fetchone()
        if r is None:
            raise ApiError("Version introuvable.", 404)
        return r

    @app.post("/api/admin/releases/<int:rid>/current")
    @admin_required
    def make_current(rid: int):
        r = find(rid)
        db = get_db()
        db.execute("UPDATE releases SET is_current = (id = ?) WHERE platform = ?", (rid, r["platform"]))
        db.commit()
        return {"message": f"{PLATFORMS[r['platform']]['label']} {r['version']} est maintenant proposée sur le site."}

    @app.delete("/api/admin/releases/<int:rid>")
    @admin_required
    def delete(rid: int):
        r = find(rid)
        db = get_db()
        db.execute("DELETE FROM releases WHERE id = ?", (rid,))
        label = PLATFORMS[r["platform"]]["label"]
        msg = f"{label} {r['version']} supprimée."
        if r["is_current"]:
            # La version la plus récente qui reste prend le relais sur le site.
            nxt = db.execute("SELECT * FROM releases WHERE platform = ? ORDER BY id DESC LIMIT 1",
                             (r["platform"],)).fetchone()
            if nxt is not None:
                db.execute("UPDATE releases SET is_current = 1 WHERE id = ?", (nxt["id"],))
                msg += f" Le site propose maintenant la version {nxt['version']}."
            else:
                msg += f" Plus aucune version {label} n'est proposée sur le site."
        db.commit()
        (FILES_DIR / r["filename"]).unlink(missing_ok=True)
        return {"message": msg}

    return app


app = create_app()
