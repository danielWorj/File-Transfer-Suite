"""
Service de gestion des transferts de fichiers.

Contient toute la logique métier :
- génération et validation du token de pairing (connexion PC <-> mobile)
- stockage des fichiers reçus sur le disque (écriture en flux, sans tout
  charger en mémoire)
- métadonnées des fichiers (liste, suppression)
- création d'une archive ZIP « tout télécharger »
- suivi des appareils connectés (WebSocket)

Aucune route HTTP ici : c'est le rôle de `api/transfertapi.py`.
"""

import re
import shutil
import secrets
import socket
import sys
import tempfile
import threading
import uuid
import zipfile
from dataclasses import dataclass, asdict
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import IO, Iterable, Optional

# Répertoire de base (compatible PyInstaller et mode normal)
if getattr(sys, "frozen", False):
    BASE_DIR = Path(sys.executable).resolve().parent
else:
    BASE_DIR = Path(__file__).resolve().parent.parent

STORAGE_DIR = BASE_DIR / "storage"
STORAGE_DIR.mkdir(exist_ok=True)

# Le token reste valide tant qu'il est utilisé : chaque requête authentifiée
# repousse l'expiration. Il n'expire qu'après cette durée d'inactivité.
TOKEN_IDLE_TTL = timedelta(minutes=30)

COPY_CHUNK = 1024 * 1024  # 1 Mo


def get_local_ip() -> Optional[str]:
    """
    IP locale de la machine sur le réseau WiFi/Ethernet (connexion UDP « à
    blanc », aucun trafic réel). None si aucune interface n'est disponible.
    """
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        sock.connect(("8.8.8.8", 80))
        return sock.getsockname()[0]
    except OSError:
        return None
    finally:
        sock.close()


def _now() -> datetime:
    return datetime.now(timezone.utc)


_UNSAFE = re.compile(r'[\\/:*?"<>|\x00-\x1f]')


def safe_filename(name: str) -> str:
    """Nettoie un nom de fichier : pas de chemin, pas de caractères interdits."""
    name = (name or "").replace("\\", "/").split("/")[-1].strip()
    name = _UNSAFE.sub("_", name).strip(". ")
    return name[:200] or "fichier_sans_nom"


@dataclass
class FileMetadata:
    """Métadonnées associées à un fichier transféré."""

    id: str
    name: str
    size: int
    mime_type: str
    uploaded_at: str
    direction: str  # "pc-to-mobile" ou "mobile-to-pc"
    source: str = ""  # nom de l'appareil d'origine

    def to_dict(self) -> dict:
        return asdict(self)


@dataclass
class Device:
    sid: str
    name: str
    kind: str  # "android", "web", "desktop"
    connected_at: str

    def to_dict(self) -> dict:
        return {"name": self.name, "kind": self.kind, "connected_at": self.connected_at}


class TransfertService:
    """Service central partagé par toute l'application."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._token: Optional[str] = None
        self._token_expires_at: Optional[datetime] = None
        self._token_ip: Optional[str] = None
        self._files: dict[str, FileMetadata] = {}
        self._devices: dict[str, Device] = {}

    # ---------- Pairing / token ----------

    def generate_token(self) -> str:
        """Génère un nouveau token de pairing (l'ancien devient invalide)."""
        self._token = secrets.token_urlsafe(24)
        self._token_expires_at = _now() + TOKEN_IDLE_TTL
        self._token_ip = get_local_ip()
        return self._token

    def is_token_valid(self, token: Optional[str]) -> bool:
        """Vérifie le token et prolonge sa validité s'il est correct."""
        if not token or not self._token or not self._token_expires_at:
            return False
        if not secrets.compare_digest(token, self._token):
            return False
        if _now() > self._token_expires_at and not self._devices:
            return False
        self._token_expires_at = _now() + TOKEN_IDLE_TTL
        return True

    def current_token(self) -> Optional[str]:
        if (self._token and self._token_expires_at and not self._devices
                and _now() > self._token_expires_at):
            # Expiré par inactivité : on en génère un nouveau pour que le
            # QR code affiché reste toujours utilisable.
            self.generate_token()
        return self._token

    def token_expires_at(self) -> Optional[str]:
        return self._token_expires_at.isoformat() if self._token_expires_at else None

    def check_network_or_invalidate(self) -> bool:
        """
        Régénère le token si l'IP locale a changé (WiFi coupé / autre
        réseau). Retourne True si un changement a été détecté.
        """
        if not self._token:
            return False
        if get_local_ip() != self._token_ip:
            self.generate_token()
            return True
        return False

    # ---------- Appareils connectés ----------

    def add_device(self, sid: str, name: str, kind: str) -> None:
        with self._lock:
            self._devices[sid] = Device(
                sid=sid,
                name=(name or "Appareil")[:60],
                kind=kind or "web",
                connected_at=_now().isoformat(),
            )

    def remove_device(self, sid: str) -> None:
        with self._lock:
            self._devices.pop(sid, None)

    def clear_devices(self) -> None:
        with self._lock:
            self._devices.clear()

    def list_devices(self) -> list[dict]:
        """Appareils distants connectés (le PC lui-même est exclu)."""
        with self._lock:
            return [d.to_dict() for d in self._devices.values() if d.kind != "desktop"]

    # ---------- Fichiers ----------

    def save_stream(
        self,
        filename: str,
        stream: IO[bytes],
        mime_type: str,
        direction: str,
        source: str = "",
    ) -> FileMetadata:
        """Écrit le fichier sur disque par blocs, sans le charger en mémoire."""
        file_id = str(uuid.uuid4())
        name = safe_filename(filename)
        destination = STORAGE_DIR / f"{file_id}_{name}"
        size = 0
        with destination.open("wb") as out:
            while True:
                chunk = stream.read(COPY_CHUNK)
                if not chunk:
                    break
                out.write(chunk)
                size += len(chunk)

        metadata = FileMetadata(
            id=file_id,
            name=name,
            size=size,
            mime_type=mime_type or "application/octet-stream",
            uploaded_at=_now().isoformat(),
            direction=direction if direction in ("pc-to-mobile", "mobile-to-pc") else "mobile-to-pc",
            source=(source or "")[:60],
        )
        with self._lock:
            self._files[file_id] = metadata
        return metadata

    def list_files(self) -> list[dict]:
        """Fichiers de la session, du plus récent au plus ancien."""
        with self._lock:
            files = sorted(self._files.values(), key=lambda f: f.uploaded_at, reverse=True)
        return [f.to_dict() for f in files]

    def get_file_path(self, file_id: str) -> Optional[Path]:
        metadata = self._files.get(file_id)
        if not metadata:
            return None
        path = STORAGE_DIR / f"{file_id}_{metadata.name}"
        return path if path.exists() else None

    def get_metadata(self, file_id: str) -> Optional[FileMetadata]:
        return self._files.get(file_id)

    def delete_file(self, file_id: str) -> bool:
        with self._lock:
            metadata = self._files.pop(file_id, None)
        if not metadata:
            return False
        path = STORAGE_DIR / f"{file_id}_{metadata.name}"
        if path.exists():
            path.unlink()
        return True

    def build_zip(self, file_ids: Iterable[str]) -> Optional[Path]:
        """
        Regroupe les fichiers demandés dans une archive ZIP temporaire (sans
        compression : rapide, et les photos/vidéos sont déjà compressées).
        Retourne le chemin de l'archive, ou None si aucun fichier valide.
        """
        entries = []
        for fid in file_ids:
            path = self.get_file_path(fid)
            meta = self.get_metadata(fid)
            if path and meta:
                entries.append((path, meta.name))
        if not entries:
            return None

        fd, tmp = tempfile.mkstemp(prefix="fts_", suffix=".zip")
        used: set[str] = set()
        with open(fd, "wb") as raw, zipfile.ZipFile(raw, "w", zipfile.ZIP_STORED, allowZip64=True) as zf:
            for path, name in entries:
                arcname = name
                stem, dot, ext = name.rpartition(".")
                n = 1
                while arcname in used:
                    arcname = f"{stem}_{n}.{ext}" if dot else f"{name}_{n}"
                    n += 1
                used.add(arcname)
                zf.write(path, arcname)
        return Path(tmp)

    def clear_all(self) -> None:
        """Vide entièrement le stockage (au démarrage du serveur)."""
        with self._lock:
            self._files.clear()
        if STORAGE_DIR.exists():
            shutil.rmtree(STORAGE_DIR, ignore_errors=True)
        STORAGE_DIR.mkdir(exist_ok=True)


# Instance unique partagée par toute l'application
transfert_service = TransfertService()
