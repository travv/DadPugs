"""One-time: download the Method.gg boss images and convert them to 64x64 TGA.

    python3 -I tools/fetch_icons.py

WoW can't load JPG, so each image is center-cropped to a square, resized to 64x64
(power of two) and written as an uncompressed 32-bit TGA in DadPugs/media/bosses/.
These are only the fallback; the addon shows the in-game Encounter Journal portrait
when the client has one. Images are Method.gg's, credited in README.md.

Downloads go to a fresh tools/raw/ (gitignored) and are treated as untrusted data.
"""
import re
import shutil
import struct
import subprocess
import sys
import urllib.request
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
RAW = REPO / "tools" / "raw"
OUT = REPO / "DadPugs" / "media" / "bosses"
BASE = "https://www.method.gg"
PAGE = BASE + "/wow-forever/raids/the-barrow-deeps/chillhowl"  # every page links all boss images
UA = {"User-Agent": "Mozilla/5.0 (addon icon fetch)"}

# boss key in data.lua -> Method's image slug
BOSSES = {
    "chillhowl": "chillhowl",
    "tangleclaw": "elder-tangleclaw",
    "khalith": "khalith-the-dreadspinner",
    "wellofsorrow": "well-of-sorrow",
    "amethrax": "amethrax",
    "dellynar": "dellynar-songwood",
    "ravus": "ravus-and-darlissa",
    "sonya": "sonya-darkhallow",
}
SIZE = 64


def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=30) as r:
        return r.read()


def jpg_to_bmp(src, dst):
    """Center-crop to a square and resize with sips, output BMP (simple to read back)."""
    w, h = (int(x) for x in re.findall(r"pixel(?:Width|Height): (\d+)",
                                       subprocess.run(["sips", "-g", "pixelWidth", "-g", "pixelHeight", str(src)],
                                                      capture_output=True, text=True, check=True).stdout))
    side = min(w, h)
    subprocess.run(["sips", "-c", str(side), str(side), str(src), "--out", str(dst.with_suffix(".sq.jpg"))],
                   capture_output=True, check=True)
    subprocess.run(["sips", "-z", str(SIZE), str(SIZE), "-s", "format", "bmp",
                    str(dst.with_suffix(".sq.jpg")), "--out", str(dst)], capture_output=True, check=True)


def bmp_pixels(path):
    """Read a 24- or 32-bit uncompressed BMP into rows of (b, g, r) bottom-up, as BMP stores them."""
    d = path.read_bytes()
    assert d[:2] == b"BM", "not a BMP"
    off = struct.unpack_from("<I", d, 10)[0]
    w, h = struct.unpack_from("<ii", d, 18)
    bpp = struct.unpack_from("<H", d, 28)[0]
    comp = struct.unpack_from("<I", d, 30)[0]
    assert bpp in (24, 32) and comp in (0, 3), f"unexpected BMP bpp={bpp} comp={comp}"
    step = bpp // 8
    stride = (w * step + 3) & ~3
    rows = []
    for y in range(abs(h)):
        row = d[off + y * stride: off + y * stride + w * step]
        rows.append([row[i:i + 3] for i in range(0, w * step, step)])
    if h < 0:  # top-down BMP: flip to bottom-up
        rows.reverse()
    return w, abs(h), rows


def write_tga(path, w, h, rows_bottom_up):
    """Uncompressed 32-bit BGRA TGA, bottom-left origin, opaque."""
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8)
    body = b"".join(px + b"\xff" for row in rows_bottom_up for px in row)
    path.write_bytes(header + body)


def main():
    if RAW.exists():
        shutil.rmtree(RAW)
    RAW.mkdir(parents=True)
    OUT.mkdir(parents=True, exist_ok=True)
    html = get(PAGE).decode("utf-8", "replace")
    urls = set(re.findall(r"/images/guides/bosses/[\w\-]+\.jpg", html))
    for key, slug in BOSSES.items():
        match = [u for u in urls if u.lower().endswith("-" + slug + ".jpg")]
        if len(match) != 1:
            print(f"STOP: {slug}: found {match}")
            return 1
        jpg = RAW / f"{key}.jpg"
        jpg.write_bytes(get(BASE + match[0]))
        bmp = RAW / f"{key}.bmp"
        jpg_to_bmp(jpg, bmp)
        w, h, rows = bmp_pixels(bmp)
        assert (w, h) == (SIZE, SIZE), (key, w, h)
        write_tga(OUT / f"{key}.tga", w, h, rows)
        print(f"{key}: {match[0]} -> media/bosses/{key}.tga")
    return 0


if __name__ == "__main__":
    sys.exit(main())
