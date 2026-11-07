#!/usr/bin/env python3
"""Trim transparent padding and install rendered 3D icons into Resources/web/icons."""
import os
import sys
from PIL import Image

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = "/tmp/cleanmydevice_icons/objects"
DST = os.path.join(ROOT, "Resources/web/icons")
os.makedirs(DST, exist_ok=True)

names = ["smart", "junk", "largeFiles", "duplicates", "applications", "privacy",
         "malware", "diskHealth", "phone", "recovery", "settings"]
for name in names:
    src = os.path.join(SRC, name + ".png")
    if not os.path.exists(src):
        print("skip", name)
        continue
    image = Image.open(src).convert("RGBA")
    bbox = image.getbbox()
    if bbox:
        image = image.crop(bbox)
    w, h = image.size
    side = max(w, h)
    margin = int(side * 0.10)
    canvas = Image.new("RGBA", (side + margin * 2, side + margin * 2), (255, 255, 255, 0))
    canvas.alpha_composite(image, ((canvas.width - w) // 2, (canvas.height - h) // 2))
    canvas.resize((256, 256), Image.LANCZOS).save(os.path.join(DST, name + ".png"), optimize=True)
    print("installed", name)
