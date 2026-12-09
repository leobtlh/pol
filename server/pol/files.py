"""Retrouver des fichiers et des projets sur l'ordinateur, dans les dossiers autorisés."""

import os
from pathlib import Path

SKIP = {"node_modules", ".venv", "venv", "dist", "build", "__pycache__", ".git"}
# Borne la recherche : un dossier personnel peut compter des millions d'entrées.
MAX_ENTRIES = 200_000


def roots() -> list[Path]:
    """Dossiers ouverts à Pol (POL_ROOTS, séparés par « : »), Documents et Bureau par défaut."""
    raw = os.environ.get("POL_ROOTS")
    if raw:
        candidates = [Path(p).expanduser() for p in raw.split(os.pathsep) if p]
    else:
        home = Path.home()
        candidates = [home / "Documents", home / "Desktop", home / "Bureau"]
    return [p for p in candidates if p.is_dir()]


def walk(base: Path):
    seen = 0
    for dirpath, dirnames, filenames in os.walk(base):
        dirnames[:] = [d for d in dirnames if d not in SKIP and not d.startswith(".")]
        for name in dirnames + filenames:
            seen += 1
            if seen > MAX_ENTRIES:
                return
            yield Path(dirpath) / name


def search(query: str, bases: list[Path], limit: int = 20) -> list[Path]:
    """Fichiers et dossiers dont le nom contient tous les mots de la requête."""
    words = query.lower().split()
    found = []
    for base in bases:
        for path in walk(base):
            if all(w in path.name.lower() for w in words):
                found.append(path)
                if len(found) == limit:
                    return found
    return found


def find_project(name: str, bases: list[Path]) -> Path | None:
    """Un chemin existant, ou le dossier le plus court dont le nom correspond."""
    direct = Path(name).expanduser()
    if direct.is_absolute() and direct.is_dir():
        return direct
    dirs = [p for p in search(name, bases, limit=50) if p.is_dir()]
    return min(dirs, key=lambda p: len(p.parts), default=None)
