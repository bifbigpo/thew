"""Snaps images to the shared palette (nearest colour in Lab, no dithering).
Transparent pixels stay transparent.
  python3 tools/art/apply_palette.py in.png [out.png]   (out defaults to in)"""
import os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_palette import to_lab

HEX = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "palette", "wiretap128.hex")


def palette():
    return np.array([[int(h[i:i + 2], 16) for i in (0, 2, 4)] for h in open(HEX).read().split()], np.float64)


def snap(img):
    pal = palette(); plab = to_lab(pal)
    a = np.array(img.convert("RGBA"))
    rgb = a[..., :3].reshape(-1, 3)
    cols, inv = np.unique(rgb, axis=0, return_inverse=True)
    idx = ((to_lab(cols.astype(np.float64))[:, None, :] - plab[None]) ** 2).sum(-1).argmin(1)
    a[..., :3] = pal[idx][inv.reshape(-1)].reshape(a.shape[0], a.shape[1], 3).astype(np.uint8)
    return Image.fromarray(a, "RGBA" if img.mode == "RGBA" else "RGBA").convert(img.mode if img.mode in ("RGB", "RGBA") else "RGBA")


if __name__ == "__main__":
    src = sys.argv[1]; dst = sys.argv[2] if len(sys.argv) > 2 else src
    snap(Image.open(src)).save(dst)
