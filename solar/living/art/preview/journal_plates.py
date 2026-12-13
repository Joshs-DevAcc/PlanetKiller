"""Turn raw journal renders into ink-and-wash field plates.

    python3 solar/living/art/preview/journal_plates.py <render_dir> <out_dir>

Reads journal-W-S.png and journal-W-S.json from tests/living_art_gallery.gd
"journal:W:S" shots and writes <out_dir>/<world>_<species>.png (1024x576):
warm survey paper, a sepia wash for the form, ink contours, hatching in the
shadows, a faint survey grid and a 1 m scale bar. No text, so the journal UI
can caption the plate in any language.
"""
import json
import os
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageOps

KEYS = [
    ["vesper_0", "vesper_1"], ["rime_0", "rime_1"], ["cinder_0", "cinder_1"],
    ["verdance_0", "verdance_1"], ["aurelia_0", "aurelia_1"], ["ferrum_0", "ferrum_1"],
    ["canopy_0", "canopy_1"], ["obsidia_0", "obsidia_1"], ["ilyra_0", "ilyra_1"],
]
PAPER = (236, 225, 200)
INK = (52, 38, 30)
WASH = (150, 96, 60)
W, H = 1024, 576


def paper(seed):
    rnd = random.Random(seed)
    base = Image.new("RGB", (W, H), PAPER)
    noise = Image.effect_noise((W // 4, H // 4), 28).resize((W, H), Image.BICUBIC)
    base = Image.blend(base, ImageOps.colorize(noise, (214, 200, 170), (246, 238, 218)), 0.45)
    d = ImageDraw.Draw(base)
    for x in range(0, W, 48):
        d.line([(x, 0), (x, H)], fill=(222, 208, 180), width=1)
    for y in range(0, H, 48):
        d.line([(0, y), (W, y)], fill=(222, 208, 180), width=1)
    # Foxing: a few soft stains.
    stains = Image.new("L", (W, H), 0)
    sd = ImageDraw.Draw(stains)
    for _ in range(6):
        cx, cy, r = rnd.randrange(W), rnd.randrange(H), rnd.randrange(20, 90)
        sd.ellipse([cx - r, cy - r, cx + r, cy + r], fill=rnd.randrange(10, 26))
    stains = stains.filter(ImageFilter.GaussianBlur(30))
    base = Image.composite(Image.new("RGB", (W, H), (196, 170, 130)), base, stains)
    # Vignette.
    v = Image.new("L", (W, H), 0)
    ImageDraw.Draw(v).ellipse([-W * 0.15, -H * 0.2, W * 1.15, H * 1.2], fill=255)
    v = v.filter(ImageFilter.GaussianBlur(80))
    return Image.composite(base, Image.new("RGB", (W, H), (205, 186, 150)), v)


def plate(src, meta, seed):
    raw = Image.open(src).convert("RGB")
    # Fit the 1280x720 render into the plate.
    raw = raw.resize((W, H), Image.LANCZOS)
    gray = ImageOps.grayscale(raw)
    # The background renders pure white; anything darker is the animal.
    mask = gray.point(lambda v: 255 if v < 247 else 0).filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))
    shade = ImageOps.autocontrast(gray, cutoff=2)
    out = paper(seed)
    # Wash: tone from the render, pulled toward sepia, kept light.
    wash = ImageOps.colorize(shade, INK, (238, 214, 176))
    wash = Image.blend(wash, Image.new("RGB", (W, H), WASH), 0.18)
    soft = mask.filter(ImageFilter.GaussianBlur(1.2))
    out = Image.composite(wash, out, soft.point(lambda v: int(v * 0.88)))
    # Hatching in the darker half of the form.
    hatch = Image.new("L", (W, H), 0)
    hd = ImageDraw.Draw(hatch)
    for k in range(-H, W, 7):
        hd.line([(k, H), (k + H, 0)], fill=255, width=1)
    dark = shade.point(lambda v: 255 if v < 110 else 0)
    hatch = ImageChops.multiply(hatch, ImageChops.multiply(dark, mask))
    out = Image.composite(Image.new("RGB", (W, H), INK), out, hatch.point(lambda v: int(v * 0.45)))
    # Contours: silhouette and internal tone breaks.
    edge = mask.filter(ImageFilter.FIND_EDGES).filter(ImageFilter.MaxFilter(3))
    inner = shade.filter(ImageFilter.FIND_EDGES).point(lambda v: 255 if v > 38 else 0)
    inner = ImageChops.multiply(inner, mask)
    lines = ImageChops.lighter(edge, inner.point(lambda v: int(v * 0.55)))
    out = Image.composite(Image.new("RGB", (W, H), INK), out, lines.filter(ImageFilter.GaussianBlur(0.6)))
    # Scale bar: 1 m (or 10 cm for small animals, 5 m for giants).
    mpp = meta["metres_per_pixel"] * 720.0 / H
    for metres, ticks in ((5.0, 5), (1.0, 10), (0.1, 10)):
        px = metres / mpp
        if 60 <= px <= W * 0.45:
            break
    d = ImageDraw.Draw(out)
    x0, y0 = 48, H - 44
    d.line([(x0, y0), (x0 + px, y0)], fill=INK, width=3)
    for t in range(ticks + 1):
        x = x0 + px * t / ticks
        h = 10 if t in (0, ticks) else 5
        d.line([(x, y0 - h), (x, y0)], fill=INK, width=2 if h == 10 else 1)
    for t in range(0, ticks, 2):
        d.rectangle([x0 + px * t / ticks, y0 + 2, x0 + px * (t + 1) / ticks, y0 + 6], fill=INK)
    d.rectangle([10, 10, W - 11, H - 11], outline=(120, 92, 66), width=2)
    d.rectangle([16, 16, W - 17, H - 17], outline=(170, 140, 104), width=1)
    return out, metres


def main():
    src, dst = sys.argv[1], sys.argv[2]
    os.makedirs(dst, exist_ok=True)
    scales = {}
    for w in range(9):
        for s in range(2):
            png = os.path.join(src, "journal-%d-%d.png" % (w, s))
            if not os.path.exists(png):
                continue
            with open(os.path.join(src, "journal-%d-%d.json" % (w, s))) as f:
                meta = json.load(f)
            img, metres = plate(png, meta, w * 2 + s)
            name = KEYS[w][s] + ".png"
            img.save(os.path.join(dst, name), optimize=True)
            scales[name] = metres
            print("wrote", name, "scale bar", metres, "m")
    with open(os.path.join(dst, "scale_bars.json"), "w") as f:
        json.dump(scales, f, indent=1, sort_keys=True)


if __name__ == "__main__":
    main()
