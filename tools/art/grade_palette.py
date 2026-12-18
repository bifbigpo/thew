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


def neon(rgb):
    """Neon cyberpunk: every hue is pulled to one of two poles, electric
    blue/cyan or hot pink/magenta. Cool hues (green to violet) go blue, warm
    hues (red to yellow) go pink. Shadows sink to deep indigo, saturation is
    pushed up, and bright light glows toward cyan or pink-white."""
    r, g, b = [x / 255 for x in rgb]
    h, s, v = colorsys.rgb_to_hsv(r, g, b)
    hd = h * 360
    warm = hd < 75 or hd > 300
    pole, pull = 205, min(1, 0.45 + s)  # cool hues -> electric blue
    if warm:
        if 12 < hd < 75 and v > 0.55:  # skin and lit warm surfaces: soft rose
            pole, pull = 352, 0.8
            s *= 0.8
        elif 12 < hd < 75:  # wood, cork, dark browns: plum
            pole, pull = 300, 0.9
        else:  # reds: hot pink
            pole, pull = 328, 1.0
    d = (pole - hd + 540) % 360 - 180
    hd += d * pull
    # greys pick up the tint too: dark ones blue-indigo, light ones lavender
    if s < 0.15:
        hd = 235 if v < 0.55 else 270
        s = 0.18 + 0.25 * (1 - v)
    else:
        s = min(1, s * 1.3 + 0.08)
    c = np.array(colorsys.hsv_to_rgb((hd % 360) / 360, s, v))
    shadow = np.array([0.07, 0.03, 0.16])  # indigo shadows
    k = (1 - v) ** 2 * 0.55
    c = c * (1 - k) + shadow * k
    return tuple(int(round(min(1, max(0, x)) * 255)) for x in c)


GRADES = {"grime": grime, "neon": neon}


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
