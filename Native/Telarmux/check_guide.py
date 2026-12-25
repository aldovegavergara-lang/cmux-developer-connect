"""Validate the source guide or the copy inside a mounted local package."""
import re
import sys
from pathlib import Path
from urllib.parse import unquote


def check_language(root, folder, documents):
    links = 0
    for name in documents:
        doc = root / name
        for url in re.findall(r'(?:\]\(|<img src=")([^)"]+)', doc.read_text(encoding="utf-8")):
            if url.startswith("https://"):
                continue
            name, _, slug = unquote(url).partition("#")
            target = (root / name if name else doc).resolve()
            if root not in target.parents or not target.is_file():
                raise ValueError(f"{doc.name}: {url}")
            if slug:
                titles = re.findall(r"^#+ (.*)", target.read_text(encoding="utf-8"), re.M)
                anchors = {re.sub(r"[^\w -]", "", t.lower()).replace(" ", "-") for t in titles}
                if slug not in anchors:
                    raise ValueError(f"{doc.name}: {url}")
            links += 1
    gallery = root / folder
    html = (gallery / "index.html").read_text(encoding="utf-8")
    slides = re.findall(r'\["([^"]+\.png)"', html)
    files = {f.name for f in gallery.glob("*.png")}
    if not slides or len(slides) != len(files) or set(slides) != files:
        raise ValueError("Gallery needs one slide per screenshot")
    for name in slides:
        if not (gallery / name).read_bytes().startswith(b"\x89PNG\r\n\x1a\n"):
            raise ValueError(name)
    print(f"PASS {folder}: {links} links and {len(files)} screenshots")


def check(root):
    if (root / "guide").is_dir():
        check_language(root, "guide", ["README.md", "REFERENCE.md", "SECURITY.md", "BENCHMARKS.md"])
    if (root / "guia").is_dir() or not (root / "guide").is_dir():
        guide = next((f for f in ("README.es.md", "Guia.md") if (root / f).is_file()), "README.md")
        check_language(root, "guia", [guide, "REFERENCIA.md", "SEGURIDAD.md", "MEDICIONES.md"])


if __name__ == "__main__":
    check(Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parent)
