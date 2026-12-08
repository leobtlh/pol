"""Détoure les rendus de l'avatar Pol (fond retiré, PNG RGBA recadré).

Usage :
    python tools/detourage.py assets/avatar/sources assets/avatar/detoure

Chaque image `<nom>.jpeg|.jpg|.png` du dossier source donne `<nom>.png`
dans le dossier de sortie. Modèle : BiRefNet via rembg (téléchargé au
premier lancement, ~1 Go).
"""

import argparse
from pathlib import Path

from PIL import Image
from rembg import new_session, remove

MARGIN = 24
ALPHA_MIN = 5
EXTENSIONS = {".jpeg", ".jpg", ".png"}


def cut(image: Image.Image, session) -> Image.Image:
    out = remove(
        image,
        session=session,
        alpha_matting=True,
        alpha_matting_foreground_threshold=235,
        alpha_matting_background_threshold=20,
        alpha_matting_erode_size=8,
    )
    x0, y0, x1, y1 = out.getchannel("A").point(lambda a: 255 if a > ALPHA_MIN else 0).getbbox()
    return out.crop((
        max(x0 - MARGIN, 0),
        max(y0 - MARGIN, 0),
        min(x1 + MARGIN, image.width),
        min(y1 + MARGIN, image.height),
    ))


def images(source: Path) -> list[Path]:
    return sorted(p for p in source.iterdir() if p.suffix.lower() in EXTENSIONS)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    parser.add_argument("--model", default="birefnet-general")
    args = parser.parse_args()

    args.destination.mkdir(parents=True, exist_ok=True)
    session = new_session(args.model)
    for path in images(args.source):
        result = cut(Image.open(path).convert("RGB"), session)
        target = args.destination / f"{path.stem}.png"
        result.save(target, optimize=True)
        print(f"{path.name} -> {target} {result.size}", flush=True)


if __name__ == "__main__":
    main()
