"""Builds the game's shared 128-colour palette from the current art.

Pins the UI and accent colours, then fills the rest with k-means (in Lab) over
the office background and a large batch of generated portraits, weighting
rare colours up so small details (eyes, neon, lips) keep their own entries.

  python3 tools/art/build_palette.py office_bg.png portraits_sheet.png [more.png ...]

Writes assets/palette/wiretap128.png (16x8 swatch) and .hex.
"""
import sys, os
import numpy as np
from PIL import Image

N = 128
PINNED = [  # UI (office/ui_style.gd) and accents that must stay exact
    "07091c", "10163a", "1c2860", "2e3f8a", "9ec2ff", "3ff0ff", "e0ecff", "a6b8e8",
    "04040c", "3fe07a", "ffb03a", "ff3b4e", "9e1430", "f4f8ff", "0b1024", "0e142c",
    "ff3fb4", "ffb0e6", "ffcf4a", "c48a1a", "fff0b0", "0a0814", "fafaf5", "0c0808",
]


def to_lab(rgb):
    c = rgb / 255.0
    c = np.where(c > 0.04045, ((c + 0.055) / 1.055) ** 2.4, c / 12.92)
    m = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]])
    xyz = c @ m.T / np.array([0.95047, 1.0, 1.08883])
    f = np.where(xyz > 0.008856, np.cbrt(xyz), 7.787 * xyz + 16 / 116)
    return np.stack([116 * f[:, 1] - 16, 500 * (f[:, 0] - f[:, 1]), 200 * (f[:, 1] - f[:, 2])], 1)


def main(paths):
    pix = np.concatenate([np.array(Image.open(p).convert("RGB")).reshape(-1, 3) for p in paths])
    cols, counts = np.unique(pix, axis=0, return_counts=True)
    w = np.sqrt(counts).astype(np.float64)
    lab = to_lab(cols.astype(np.float64))
    pinned = np.array([[int(h[i:i + 2], 16) for i in (0, 2, 4)] for h in PINNED], np.float64)
    plab = to_lab(pinned)
    k = N - len(PINNED)
    rng = np.random.default_rng(1)
    cent = lab[rng.choice(len(lab), k, replace=False, p=w / w.sum())]
    for _ in range(40):
        allc = np.concatenate([plab, cent])
        d = ((lab[:, None, :] - allc[None, :, :]) ** 2).sum(-1)
        a = d.argmin(1)
        for j in range(k):
            m = a == len(PINNED) + j
            if m.any():
                cent[j] = (lab[m] * w[m, None]).sum(0) / w[m].sum()
    # back to RGB: the most weighted real colour nearest each centre
    out = [tuple(int(x) for x in c) for c in pinned]
    for c in cent:
        j = ((lab - c) ** 2).sum(1).argmin()
        out.append(tuple(int(x) for x in cols[j]))
    out = list(dict.fromkeys(out))
    while len(out) < N:  # fill any duplicates with greys
        g = int(255 * len(out) / N); out.append((g, g, g))
    out = out[:N]
    # sort by lightness within hue bands for a readable swatch
    import colorsys
    out.sort(key=lambda c: (round(colorsys.rgb_to_hsv(*[x / 255 for x in c])[0] * 8) if colorsys.rgb_to_hsv(*[x / 255 for x in c])[1] > 0.12 else -1,
                            colorsys.rgb_to_hsv(*[x / 255 for x in c])[2]))
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "palette")
    sw = Image.new("RGB", (16, 8))
    for i, c in enumerate(out):
        sw.putpixel((i % 16, i // 16), c)
    sw.save(os.path.join(root, "wiretap128.png"))
    open(os.path.join(root, "wiretap128.hex"), "w").write("\n".join("%02x%02x%02x" % c for c in out) + "\n")
    print(len(out), "colours")


if __name__ == "__main__":
    main(sys.argv[1:])
