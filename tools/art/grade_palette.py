"""Makes a graded copy of the shared palette, entry for entry, so any art
already snapped to wiretap128 can be swapped to the new look by index.

  python3 tools/art/grade_palette.py grime

Writes assets/palette/wiretap128_<grade>.png and .hex in the same order as
wiretap128. GamePalette.VARIANT picks which one the game shows.
"""
import colorsys, os, sys
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "palette")


def grime(rgb):
    """Dirty, nicotine-stained city. Cold blues are pulled toward murky teal
    and slate green, warm colours toward rust and tobacco brown, light
    surfaces go yellowed, and shadows sink into a dark olive-brown. Neon keeps
    most of its colour so the signs still read through the dirt."""
    r, g, b = [x / 255 for x in rgb]
    h, s, v = colorsys.rgb_to_hsv(r, g, b)
    neon = s > 0.6 and v > 0.7
    # hue drift: blue/violet -> teal, reds/oranges -> rust
    if 0.5 < h < 0.78:
        h -= (h - 0.5) * (0.25 if neon else 0.45)
    elif h < 0.12 or h > 0.92:
        h = (h + 0.025) % 1.0
    s *= 0.85 if neon else 0.68
    r, g, b = colorsys.hsv_to_rgb(h, s, v)
    c = np.array([r, g, b])
    stain = np.array([1.0, 0.93, 0.68])  # yellow-brown film, strongest on lights
    k = 0.15 + 0.4 * v * v
    c = c * (1 - k) + c * stain * k
    c = np.clip((c - 0.5) * 1.08 + 0.5, 0, 1) * 0.92  # a little contrast, dull top end
    floor = np.array([0.055, 0.05, 0.035])  # shadows sit in dark olive-brown
    c = floor + c * (1 - floor)
    return tuple(int(round(min(1, max(0, x)) * 255)) for x in c)


GRADES = {"grime": grime}


def main(name):
    src = [tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) for h in open(os.path.join(ROOT, "wiretap128.hex")).read().split()]
    out = [GRADES[name](c) for c in src]
    sw = Image.new("RGB", (16, 8))
    for i, c in enumerate(out):
        sw.putpixel((i % 16, i // 16), c)
    sw.save(os.path.join(ROOT, "wiretap128_%s.png" % name))
    open(os.path.join(ROOT, "wiretap128_%s.hex" % name), "w").write("\n".join("%02x%02x%02x" % c for c in out) + "\n")
    print(len(set(out)), "distinct colours")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "grime")
