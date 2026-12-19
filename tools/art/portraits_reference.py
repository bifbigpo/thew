"""Realistic 96x96 pixel portraits, lit from a height field.
generate(seed, role, **traits) -> PIL.Image
"""
import random, colorsys, math
import numpy as np
from PIL import Image

S = 96
YY, XX = np.mgrid[0:S, 0:S].astype(np.float32)


def hx(s):
    return np.array([int(s[i:i + 2], 16) for i in (1, 3, 5)], np.float32)


def ramp(base, n=8, dark=0.16, light=1.28, hue_dark=-0.035, hue_light=0.02, sat_dark=1.05):
    """n tones from deep shadow to highlight, HSV-based with hue shift."""
    r, g, b = hx(base) / 255
    h, sv, v = colorsys.rgb_to_hsv(r, g, b)
    out = []
    for i in range(n):
        t = i / (n - 1)
        k = dark + (light - dark) * t
        vv = min(1, v * k)
        over = max(0, v * k - 1)               # past white: desaturate
        hh = (h + (hue_dark * (1 - t) if t < 0.6 else hue_light * (t - 0.6) / 0.4)) % 1
        ss = sv * (1 + (sat_dark - 1) * (1 - t)) * (1 - min(0.7, over * 2.5)) * (1 - 0.25 * max(0, t - 0.7))
        out.append(np.array(colorsys.hsv_to_rgb(hh, min(1, ss), vv)) * 255)
    return np.array(out, np.float32)


def gauss(cx, cy, sx, sy=None, amp=1.0):
    sy = sy or sx
    return amp * np.exp(-(((XX - cx) / sx) ** 2 + ((YY - cy) / sy) ** 2) / 2)


def shade_height(h, mask, L=(-0.65, -0.6, 0.48)):
    gy, gx = np.gradient(h)
    n = np.stack([-gx * 6, -gy * 6, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    L = np.array(L, np.float32); L /= np.linalg.norm(L)
    d = np.clip((n * L).sum(-1), 0, 1)
    rim = np.clip(n[..., 0], 0, 1) ** 3 * 0.25   # cool rim from right
    return d, rim


BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]], np.float32) / 16 - 0.5
DITH = np.tile(BAYER, (S // 4, S // 4))


def quantize(val, pal, rng, noise=0.04, dither=0.5):
    n = len(pal)
    v = np.clip(val, 0, 1) * (n - 1) + DITH * dither + rng.normal(0, noise * n, val.shape)
    idx = np.clip(np.round(v), 0, n - 1).astype(int)
    return pal[idx]


SKINS = ["#f0c8a8", "#dfae8a", "#c99068", "#a87150", "#8a5a3e", "#66402c", "#4e3022"]
HAIR = ["#16110f", "#2a1c14", "#45301f", "#6e4a2c", "#a07a4a", "#cdb07a", "#7a2e18"]
GREY = ["#8a8580", "#bdb8b0"]
CLOTH = ["#2c3a52", "#4a5236", "#6a2c2a", "#3a3a40", "#1c1c22", "#7a6a52", "#2a5560", "#523a5e", "#8a8f9a", "#a48a5a"]


def generate(seed, role="suspect", **tr):
    R = random.Random(seed)
    rng = np.random.default_rng(seed)
    pick = lambda k, opts: tr.get(k, R.choice(opts))
    sex = pick("sex", ["m", "m", "m", "f"])
    age = pick("age", ["young", "young", "adult", "adult", "old"])
    mood = tr.get("mood", "normal")
    flaws = tr.get("flaws", [])
    skin_hex = pick("skin", SKINS)
    hair_hex = pick("hair_color", GREY if age == "old" else HAIR[:6] + (["#7a2e18"] if skin_hex in SKINS[:2] else []))
    if sex == "m":
        style = pick("hair", ["short", "short", "buzz", "bald", "afro", "cornrows", "messy", "slick"])
        facial = pick("facial", ["none", "none", "stubble", "stubble", "beard", "goatee", "moustache"])
    else:
        style = pick("hair", ["long", "long", "bun", "afro", "ponytail", "braids"])
        facial = "none"
    if age == "young" and facial == "beard": facial = "stubble"
    outfit = pick("outfit", ["shirt_tie", "shirt_tie", "jacket", "shirt"] if role == "staff"
                  else ["hoodie", "tee", "jacket", "tee", "hoodie", "tracktop"])
    cloth_hex = pick("cloth", CLOTH)
    hat = tr.get("hat", R.choice(["none"] * 5 + ["beanie", "cap"]) if role == "suspect" else "none")
    if style in ("afro", "bun") and hat != "none": hat = "none"
    glasses = tr.get("glasses", R.random() < (0.22 if role == "staff" else 0.08))
    scar = tr.get("scar", role == "suspect" and R.random() < 0.25)
    chain = tr.get("chain", role == "suspect" and outfit != "hoodie" and R.random() < 0.4)
    earring = tr.get("earring", R.random() < 0.2)

    skin = ramp(skin_hex, 7, dark=0.3 if skin_hex in SKINS[:4] else 0.4, light=1.12 if skin_hex in SKINS[:4] else 1.4, hue_dark=-0.025, hue_light=0.01, sat_dark=1.1)
    if "alcoholic" in flaws:
        flush = ramp("#c0605a", 7)
    hair = ramp(hair_hex, 7, dark=0.25, light=1.6 if hair_hex not in GREY else 1.2)
    cloth = ramp(cloth_hex, 6, dark=0.3, light=1.5)

    # ---------------- geometry ----------------
    yaw = R.uniform(-0.22, 0.22)            # head turn: + = face turned to viewer's right
    cx = 48 + R.uniform(-1, 1)
    top = R.uniform(18, 21)
    chin = R.uniform(70, 73) if sex == "m" else R.uniform(68, 71)
    rx = R.uniform(17.0, 19.5) if sex == "m" else R.uniform(16.0, 17.8)
    jaw = R.uniform(0.72, 0.88) if sex == "m" else R.uniform(0.62, 0.74)   # jaw width fraction at chin-8
    cheek_y = 48.0
    fx = cx + yaw * rx * 0.55               # facial centre line shifted by turn
    eye_y = R.uniform(43.5, 45.5)
    eye_sp = R.uniform(7.2, 8.4)
    nose_y = eye_y + R.uniform(12.0, 14.0)
    nose_w = R.uniform(3.4, 4.6) + (0.8 if skin_hex in SKINS[4:] else 0)
    mouth_y = nose_y + R.uniform(4.8, 5.8)
    mouth_w = R.uniform(4.5, 6.2)
    lip_full = R.uniform(0.7, 1.3) + (0.3 if skin_hex in SKINS[4:] else 0) + (0.2 if sex == "f" else 0)

    # head half-width per row
    def hw_row(y):
        y = np.asarray(y, np.float32)
        up = rx * np.clip(1 - np.clip((cheek_y - y) / (cheek_y - top), 0, 1) ** 2.15, 0, 1) ** (1 / 2.15)
        t = np.clip((y - cheek_y) / (chin - cheek_y), 0, 1)
        low = rx * (1 - (1 - jaw) * t ** 1.4)
        low = np.where(t > 0.66, low * np.clip(1 - ((t - 0.66) / 0.34) ** 2, 0, 1) ** 0.38, low)
        return np.where(y < cheek_y, up, low)

    hwr = hw_row(YY[:, 0])
    # asymmetric width from yaw: near side wider
    left_w = hwr * (1 - yaw * 0.25)
    right_w = hwr * (1 + yaw * 0.25)
    dx = XX - cx
    face_mask = ((dx < 0) & (-dx <= left_w[:, None])) | ((dx >= 0) & (dx <= right_w[:, None]))
    face_mask &= (YY >= top) & (YY <= chin)
    wrow = np.where(dx < 0, left_w[:, None], right_w[:, None]) + 1e-3
    nx = np.clip(dx / wrow, -1, 1)
    vy = np.clip((YY - (top + chin) / 2) / ((chin - top) / 2), -1, 1)
    h = np.sqrt(np.clip(1 - nx ** 2, 0, 1)) * 1.0 * np.sqrt(np.clip(1 - vy ** 2 * 0.6, 0, 1))

    # ---------------- features in the height field ----------------
    sp = eye_sp
    eL = fx - sp * (1 - yaw * 0.25); eR = fx + sp * (1 + yaw * 0.25)
    h += gauss(fx, eye_y - 4.5, 11, 2.2, 0.14)                       # brow ridge
    h -= gauss(eL, eye_y + 0.5, 3.8, 2.8, 0.26)                       # sockets
    h -= gauss(eR, eye_y + 0.5, 3.8, 2.8, 0.26)
    h += gauss(eL - 3, eye_y + 7, 4.5, 3.2, 0.12) + gauss(eR + 3, eye_y + 7, 4.5, 3.2, 0.12)  # cheekbones
    # nose: ridge + tip + wings
    ridge = np.exp(-((XX - fx - yaw * 2) / 1.6) ** 2) * np.clip((YY - eye_y) / (nose_y - eye_y), 0, 1) ** 0.8
    ridge *= (YY < nose_y + 1)
    h += ridge * 0.42
    h += gauss(fx + yaw * 2.5, nose_y - 1.4, nose_w * 0.7, 2.2, 0.30)
    h += gauss(fx - nose_w * 0.85, nose_y - 0.3, 1.7, 1.5, 0.14) + gauss(fx + nose_w * 0.85, nose_y - 0.3, 1.7, 1.5, 0.14)
    h -= gauss(fx, nose_y + 2.3, 1.2, 1.2, 0.06)                     # philtrum
    # mouth
    h += gauss(fx, mouth_y - 0.8, mouth_w * 0.8, 1.0 * lip_full, 0.05)
    h += gauss(fx, mouth_y + 1.6, mouth_w * 0.7, 1.4 * lip_full, 0.09)
    h -= gauss(fx, mouth_y + 3.8, 3.5, 1.0, 0.05)                    # under-lip dip
    h += gauss(fx, chin - 4, 4.5, 3.0, 0.08)                         # chin
    # nasolabial folds (deeper with age)
    fold = 0.03 + (0.05 if age == "old" else 0.0) + (0.02 if mood == "tired" else 0)
    for side in (-1, 1):
        h -= gauss(fx + side * (nose_w + 2.5), nose_y + 2.5, 1.0, 3.5, fold)
    # temples
    h -= gauss(cx - rx + 2, eye_y - 3, 2.5, 4, 0.04) + gauss(cx + rx - 2, eye_y - 3, 2.5, 4, 0.04)
    h = np.where(face_mask, h, 0)

    diff, rim = shade_height(h, face_mask)
    light = 0.08 + np.clip(diff, 0, 1) ** 1.35 * 1.0
    light -= gauss(eL, eye_y - 1, 4.2, 2.4, 0.22) + gauss(eR, eye_y - 1, 4.2, 2.4, 0.28)   # socket occlusion
    for side, e in ((-1, eL), (1, eR)):
        light -= gauss(e + side * 3.5, eye_y + 12, 2.6, 2.0, 0.07)    # hollow under cheekbone
    light -= gauss(fx + nose_w * 0.6 + 0.8, nose_y - 4, 1.3, 5, 0.2)        # shadow side of nose
    light -= np.clip((XX - cx) / rx, 0, 1) ** 2 * 0.12               # turn away from light
    # occlusion: under brow/nose/lip/jaw
    light -= gauss(fx + 2.2, nose_y + 1.8, 3.2, 1.4, 0.42)          # nose cast shadow
    light -= gauss(fx + 0.8, mouth_y + 3.6, 3.4, 1.1, 0.22)
    light -= np.clip((YY - (chin - 4)) / 4, 0, 1) * 0.32
    light += rim * 0.6
    # top-of-face falloff where hair will shade forehead
    face_rgb = quantize(light, skin, rng, noise=0.006, dither=0.18)
    if "alcoholic" in flaws:
        fl = (gauss(eL - 2, eye_y + 6, 3.5, 2.5) + gauss(eR + 2, eye_y + 6, 3.5, 2.5) +
              gauss(fx + yaw * 2.5, nose_y - 1.5, 2.6, 2.6) * 1.4)
        fr = quantize(light, flush, rng, noise=0.006, dither=0.18)
        a = np.clip(fl * 0.75, 0, 0.8)[..., None]
        face_rgb = face_rgb * (1 - a) + fr * a

    # ---------------- canvas layers ----------------
    img = np.zeros((S, S, 3), np.float32)
    # background
    if role == "staff":
        bg = np.array([14, 22, 40], np.float32); bg2 = np.array([28, 44, 74], np.float32)
        v = np.clip(1 - np.hypot(XX - 44, YY - 40) / 70, 0, 1)[..., None]
        img[:] = bg * (1 - v) + bg2 * v
    else:
        base = np.array([52, 60, 78], np.float32)
        v = np.clip(1 - np.hypot(XX - 48, YY - 40) / 80, 0, 1)[..., None]
        img[:] = base * (0.7 + 0.5 * v)
        for yl in range(6, S, 10):
            img[yl, :] = img[yl, :] * 0.6 + np.array([150, 160, 185]) * 0.4
            img[yl, :6] = [190, 198, 220]
    occ = np.zeros((S, S), bool)

    def paint(mask, rgb):
        nonlocal img
        m = mask[..., None]
        img = np.where(m, rgb if np.ndim(rgb) > 1 else np.broadcast_to(rgb, img.shape), img)
        occ[mask] = True

    # ---------------- back hair (long styles) ----------------
    def hair_tex(mask, cxh, cyh, rr, strand_dir="down", curl=False):
        ax = (XX - cxh) / rr; ay = (YY - cyh) / rr
        hz = np.sqrt(np.clip(1 - ax ** 2 - (ay * 0.8) ** 2, 0.02, 1))
        if curl:
            # coily clumps: bumps around random seeds (nearest-seed dome)
            n = 220
            px_ = rng.uniform(cxh - rr - 4, cxh + rr + 4, n); py_ = rng.uniform(cyh - rr - 4, cyh + rr + 4, n)
            r_ = rng.uniform(1.8, 3.0, n)
            d = np.sqrt((XX[..., None] - px_) ** 2 + (YY[..., None] - py_) ** 2) / r_
            bump = np.clip(1 - d.min(-1), 0, 1) ** 0.5
            hh = hz * 2.2 + bump * 0.9
        else:
            # flowing locks: ridges across the strand direction, wavy, per-lock phase
            ang = np.arctan2(XX - cxh, (YY - cyh + rr * 1.2))       # radial from crown
            lock = ang * rr * 1.1 / 3.2 + 0.6 * np.sin(YY * 0.18 + XX * 0.05)
            k = np.floor(lock)
            frac = lock - k
            jitter = (np.sin(k * 12.9898) * 43758.5453) % 1
            hh = hz * 2.2 + np.sin(frac * np.pi) * (0.45 + 0.3 * jitter)
        dsh, rimh = shade_height(hh, mask)
        val = 0.06 + dsh ** 1.2 * 1.0 + rimh * 0.35
        # sheen band
        val += 0.12 * np.exp(-((YY - (cyh - rr * 0.45)) / 3) ** 2) * (ax < 0.2)
        return quantize(val, hair, rng, noise=0.008, dither=0.25)

    if style in ("long", "braids"):
        m = np.zeros((S, S), bool)
        for y in range(int(top) - 4, 92 if style == "long" else 94):
            t_ = np.clip((cheek_y - y) / (cheek_y - top + 4), 0, 1)
            w = (rx + 5) * (1 - t_ ** 2.6) ** (1 / 2.6) + max(0, (y - 62) * 0.25)
            if y > 82: w -= (y - 82) * 1.0
            m[y, int(cx - w):int(cx + w) + 1] = True
        tex = hair_tex(m, cx, 50, 40)
        if style == "braids":
            br = ((XX.astype(int) // 3) % 2 == 0)
            tex = np.where(br[..., None], tex * 0.75, tex)
        paint(m, tex)

    if style == "afro":
        ar = rx + 8.5
        m = (((XX - cx) / ar) ** 2 + ((YY - (top + 11)) / (ar * 0.95)) ** 2) < 1
        m &= ~((rng.random((S, S)) < 0.25) & ((((XX - cx) / ar) ** 2 + ((YY - (top + 11)) / (ar * 0.95)) ** 2) > 0.85))
        paint(m, hair_tex(m, cx, top + 11, ar, curl=True))

    # ---------------- neck + shoulders + clothes ----------------
    neck_w = 7.5 if sex == "m" else 5.8
    neck = (np.abs(XX - cx - yaw * 2) < neck_w) & (YY > chin - 10) & (YY < 88)
    nl = 0.55 - (XX - cx) / neck_w * 0.25
    nl -= np.clip(1 - (YY - chin) / 6, 0, 1) * 0.35 * (YY > chin - 2)   # jaw cast shadow
    nl = np.where(YY <= chin, 0.35, nl)
    paint(neck, quantize(nl, skin, rng, 0.006, 0.2))

    sh_y = 80 + (1 if sex == "f" else 0)
    shoulder_w = 30 if sex == "m" else 25
    body = np.zeros((S, S), bool)
    prof = np.zeros(S)
    for y in range(sh_y - 4, S):
        t = (y - (sh_y - 4)) / 12
        w = neck_w + 4 + (shoulder_w + 12 - neck_w - 4) * min(1, t) ** 0.55
        prof[y] = w
        body[y, max(0, int(cx - w)):int(cx + w) + 1] = True
    bx = (XX - cx) / (prof[YY.astype(int)][..., None][..., 0] + 1e-3)
    bh = np.sqrt(np.clip(1 - bx ** 2, 0, 1)) * 1.2 + 0.012 * np.sin(XX * 0.35 + YY * 0.15)
    bh += np.clip((sh_y + 2 - YY) / 6, 0, 1) * 0.6   # top of shoulders rounded
    d, rb = shade_height(bh * 1.6, body)
    bodyval = 0.15 + d * 0.8 + rb * 0.3
    body_rgb = quantize(bodyval, cloth, rng, 0.004, 0.2)
    paint(body, body_rgb)

    def poly_mask(pts):
        from PIL import ImageDraw
        im = Image.new("L", (S, S), 0)
        ImageDraw.Draw(im).polygon([(float(x), float(y)) for x, y in pts], fill=1)
        return np.array(im, bool)

    if outfit in ("shirt_tie", "shirt", "jacket"):
        shirt = ramp("#dcdfe6", 6, 0.35, 1.15) if outfit != "shirt" else ramp(R.choice(["#d8dce4", "#9ab0cc", "#c8b89a"]), 6, 0.35, 1.2)
        v = poly_mask([(cx - 9, sh_y - 5), (cx + 9, sh_y - 5), (cx + 2, S), (cx - 2, S)]) if outfit == "shirt_tie" else \
            poly_mask([(cx - 9, sh_y - 5), (cx + 9, sh_y - 5), (cx + 4, S), (cx - 4, S)])
        if outfit == "shirt":
            v = body
        sv = 0.55 - (XX - cx) / 30 + np.clip((sh_y - YY) / 6, 0, 1) * 0.2
        paint(v & body | (v & neck & (YY > chin + 4)), quantize(sv, shirt, rng, 0.02, 0.6))
        # collar
        for side in (-1, 1):
            cm = poly_mask([(cx + side * 1, sh_y - 1), (cx + side * 8, sh_y - 7), (cx + side * 10, sh_y - 3), (cx + side * 4, sh_y + 4)])
            paint(cm, quantize(np.full((S, S), 0.75 if side < 0 else 0.45), shirt, rng, 0.02, 0.5))
        if outfit == "shirt_tie":
            tie = ramp(R.choice(["#7a1e2c", "#1e3270", "#2a4a34", "#5a4020", "#3a3a3a"]), 5, 0.4, 1.3)
            loose = mood == "tired" or "alcoholic" in flaws
            off = 1.5 if loose else 0
            knot = poly_mask([(cx - 2.5 + off, sh_y - 2), (cx + 2.5 + off, sh_y - 2), (cx + 1.5 + off, sh_y + 2), (cx - 1.5 + off, sh_y + 2)])
            blade = poly_mask([(cx - 1.5 + off, sh_y + 2), (cx + 1.5 + off, sh_y + 2), (cx + 3.5 + off, S), (cx - 3.5 + off, S)])
            paint(knot | blade, quantize(0.55 - (XX - cx - off) / 8, tie, rng, 0.02, 0.6))
            if loose:
                paint(poly_mask([(cx - 2, sh_y - 5), (cx + 1, sh_y - 5), (cx, sh_y - 1)]), skin[3])
    elif outfit == "hoodie":
        hood = np.zeros((S, S), bool)
        for y in range(sh_y - 9, sh_y + 6):
            w = neck_w + 9 - max(0, y - sh_y) * 0.3
            hood[y, int(cx - w):int(cx + w) + 1] = True
        hood &= ~(np.abs(XX - cx) < neck_w + 0.5) | (YY > sh_y + 1)
        hv = 0.45 - (XX - cx) / 40 + 0.15 * np.sin((XX - cx) * 0.6)
        paint(hood, quantize(hv, cloth, rng, 0.02, 0.6))
        for s_ in (-4, 4):
            m = (np.abs(XX - cx - s_) < 0.6) & (YY > sh_y + 4) & (YY < sh_y + 14 + abs(s_) % 3)
            paint(m, cloth[-1])
    elif outfit == "tee":
        m = (np.hypot((XX - cx) / (neck_w + 2.5), (YY - (sh_y - 4)) / 4) < 1.15) & (np.hypot((XX - cx) / (neck_w + 2.5), (YY - (sh_y - 4)) / 4) > 0.8) & (YY > sh_y - 4)
        paint(m & body, cloth[1])
    elif outfit == "tracktop":
        zip_ = (np.abs(XX - cx) < 0.6) & (YY > sh_y - 4)
        stripe = body & (np.abs(np.abs(XX - cx) - (prof[np.clip(YY.astype(int), 0, S - 1)] - 4)) < 1.2) & (YY > sh_y)
        paint(stripe, np.array([225, 225, 232], np.float32)); paint(zip_, np.array([170, 170, 180], np.float32))
        collar = (np.abs(XX - cx) < neck_w + 2) & (YY > sh_y - 7) & (YY < sh_y - 2) & ~(np.abs(XX - cx) < 1)
        paint(collar, quantize(0.5 - (XX - cx) / 20, cloth, rng, 0.02, 0.5))
    if outfit == "jacket":
        for side in (-1, 1):
            lap = poly_mask([(cx + side * 3, sh_y + 3), (cx + side * 11, sh_y - 3), (cx + side * 20, S), (cx + side * 7, S)])
            paint(lap & body, quantize(np.full((S, S), 0.6 if side < 0 else 0.3), cloth, rng, 0.03, 0.6))
    if chain:
        gold = ramp("#d8a838", 5, 0.4, 1.4)
        for t in np.linspace(-1, 1, 40):
            x = cx + t * (neck_w + 3); y = sh_y - 3 + (1 - t * t) * 7
            img[int(y), int(x)] = gold[3 if t < 0 else 1] if int(x * 2) % 2 else gold[2]
            occ[int(y), int(x)] = True
        img[int(sh_y + 5):int(sh_y + 7), int(cx) - 1:int(cx) + 1] = gold[4]

    # ---------------- ears ----------------
    for side in (-1, 1):
        w = (left_w if side < 0 else right_w)[int(eye_y + 4)]
        ex = cx + side * (w + 0.5)
        if (side < 0 and yaw > 0.15) or (side > 0 and yaw < -0.15):
            continue
        em = (np.abs((XX - ex) / 2.6) ** 2 + ((YY - (eye_y + 5)) / 5.5) ** 2 < 1) & ~face_mask
        ev = 0.45 - side * 0.1 - gauss(ex, eye_y + 5, 1, 2, 0.25)
        paint(em, quantize(ev, skin, rng, 0.01, 0.5))
        if earring and side < 0:
            img[int(eye_y + 10), int(ex)] = [255, 225, 130]; img[int(eye_y + 11), int(ex)] = [190, 150, 60]

    # ---------------- face ----------------
    paint(face_mask, face_rgb)

    # stubble / beard tint over face
    def jaw_region(y0):
        m = face_mask & (YY > y0)
        m &= ~((np.abs(XX - fx) < nose_w + 3.5) & (YY < mouth_y - 1.5))
        return m
    if facial in ("stubble", "beard", "goatee", "moustache"):
        hc = hair[1]
        if facial == "stubble":
            m = jaw_region(nose_y + 1) & ~((np.abs(XX - fx) < mouth_w + 0.5) & (np.abs(YY - mouth_y - 0.8) < 1.6))
            m |= face_mask & (np.abs(XX - fx) < mouth_w + 1) & (np.abs(YY - mouth_y + 1.8) < 0.8)
            a = (rng.random((S, S)) < 0.5) & m
            img[a] = img[a] * 0.6 + hair[1] * 0.4
        if facial == "beard":
            m = jaw_region(nose_y - 1) | (face_mask & (np.abs(XX - fx) < mouth_w + 1.5) & (np.abs(YY - mouth_y + 1.8) < 1.2))
            m &= ~((np.abs(XX - fx) < mouth_w - 0.5) & (np.abs(YY - mouth_y - 0.8) < 1.3))
            chinext = (np.abs(XX - fx) < hw_row(np.clip(YY, 0, chin))[..., 0:1].squeeze() * 0.0 + rx * jaw * 0.9) & (YY > chin) & (YY < chin + 3) & (np.abs(XX - fx) < 8)
            m |= chinext
            paint(m, hair_tex(m, fx, mouth_y, 18, curl=True))
        if facial in ("goatee", "moustache"):
            mt = np.clip(np.abs(XX - fx) / (mouth_w + 0.5), 0, 1)
            mm = face_mask & (mt < 1) & (YY > mouth_y - 3 + mt * 1.2) & (YY < mouth_y - 0.3 + mt * 1.5)
            mv = 0.4 - (XX - fx) / 14 + rng.normal(0, 0.06, (S, S))
            paint(mm, quantize(mv, hair, rng, 0.02, 0.5))
            if facial == "goatee":
                gw = 3.2 - np.clip((YY - mouth_y - 2.5) / 12, 0, 1) * 1.2
                gm = face_mask & (np.abs(XX - fx) < gw) & (YY > mouth_y + 2.5)
                gm |= (np.abs(XX - fx) < 2) & (YY >= chin) & (YY < chin + 1.5)
                gv = 0.35 - (XX - fx) / 12 + rng.normal(0, 0.06, (S, S))
                paint(gm, quantize(gv, hair, rng, 0.02, 0.5))

    # ---------------- nose details ----------------
    nx_ = fx + yaw * 2.5
    ny_ = int(round(nose_y))
    for side in (-1, 1):
        # nostrils
        xn = int(round(nx_ + side * nose_w * 0.5))
        img[ny_ + 1, xn] = skin[0] * 0.9
        img[ny_ + 1, xn + side] = skin[1]
        # wing crease (curved line around the alar)
        for k in range(4):
            xc = int(round(nx_ + side * (nose_w * 0.95 + 0.6 - abs(k - 1.5) * 0.35)))
            yc = ny_ - 2 + k
            img[yc, xc] = img[yc, xc] * 0.72
    # underside of the tip
    for x in range(int(round(nx_ - nose_w * 0.4)), int(round(nx_ + nose_w * 0.4)) + 1):
        img[ny_ + 1, x] = img[ny_ + 1, x] * 0.82
    # bridge: lit edge on the left, shadow line on the right
    for y in range(int(eye_y + 2), ny_ - 1):
        tt = (y - eye_y) / (nose_y - eye_y)
        xl = int(round(nx_ - 0.8 - tt * 0.6)); xr = int(round(nx_ + 1.2 + tt * nose_w * 0.35))
        img[y, xl] = img[y, xl] * 0.8 + skin[-2] * 0.2
        img[y, xr] = img[y, xr] * 0.82
    # tip highlight
    img[ny_ - 2, int(round(nx_ - 0.6))] = skin[-1]
    img[ny_ - 1, int(round(nx_ - 0.6))] = skin[-2]
    img[ny_ - 1, int(round(nx_ + 0.4))] = skin[-2]

    # ---------------- eyes ----------------
    dark_eyes = ["#4a2a18", "#5e3a1e", "#2e1a10", "#6a4824"]
    light_eyes = ["#3a78c8", "#5a96d0", "#4a8a4a", "#6a9a5a", "#8a7a3a", "#a0782e", "#7a8a9c", "#5a7a8a"]
    pool = dark_eyes * 3 + light_eyes if skin_hex in SKINS[:3] else dark_eyes * 6 + light_eyes[4:6]
    iris = ramp(tr.get("eyes", R.choice(pool)), 4, 0.5, 1.45)
    white = np.array([224, 218, 206], np.float32) if "alcoholic" not in flaws else np.array([228, 196, 186], np.float32)
    lid = 0.6 if (mood == "tired" or "alcoholic" in flaws) else 0.0
    for i, ex in enumerate((eL, eR)):
        far = (i == 0 and yaw > 0) or (i == 1 and yaw < 0)
        ew = 3.9 * (1 - abs(yaw) * 0.5 if far else 1)
        eh = 2.1 if sex == "m" else 2.4
        em = (((XX + .5 - ex) / ew) ** 2 + ((YY + .5 - eye_y) / eh) ** 2) < 1
        wsh = np.clip((YY + .5 - (eye_y - eh)) / (2 * eh), 0, 1)[em]   # top of eyeball shadowed by lid
        img[em] = white[None, :] * (0.62 + 0.3 * wsh[:, None]) + img[em] * 0.08
        img[em & (XX + .5 > ex + ew * 0.55)] *= 0.85
        ix = ex + yaw * 1.5
        im = (((XX + .5 - ix) / 1.7) ** 2 + ((YY + .5 - eye_y - 0.2) / 2.0) ** 2 < 1) & em
        img[im] = iris[1]
        img[im & (YY + .5 > eye_y + 0.3)] = iris[2]
        img[im & (YY + .5 > eye_y + 1.0) & (XX + .5 < ix)] = iris[3]
        pm = (((XX + .5 - ix) / 0.8) ** 2 + ((YY + .5 - eye_y) / 0.9) ** 2 < 1) & em
        img[pm] = np.array([12, 8, 8], np.float32)
        # upper lid / lash line
        for x in range(int(ex - ew - 0.5), int(ex + ew + 1.5)):
            t = (x + .5 - ex) / (ew + 0.5)
            if abs(t) > 1: continue
            y = eye_y - eh * math.sqrt(max(0, 1 - t * t)) + lid * (1 - abs(t))
            img[int(round(y)), x] = skin[0] * 0.55
            if abs(t) < 0.75: img[int(round(y)) - 1, x] = skin[0] * 0.8      # thick lash line
            if lid:
                img[int(round(y)) + 1, x] = skin[3]
            # lid crease
            img[int(round(y)) - 3, x] = img[int(round(y)) - 3, x] * 0.82
        img[int(round(eye_y - 0.8)), int(round(ix - 0.8))] = [250, 250, 245]   # catchlight
        # lower lid / bags
        for x in range(int(ex - ew + 0.5), int(ex + ew + 0.5)):
            yb = int(round(eye_y + eh + 0.4))
            img[yb, x] = img[yb, x] * 0.9
            if mood == "tired":
                img[yb + 1, x] = img[yb + 1, x] * 0.72 + np.array([60, 40, 70]) * 0.1
                img[yb + 2, x] = img[yb + 2, x] * 0.86
        # brows
        bh_ = 1.6 if sex == "m" else 1.0
        bc = hair[0] if hair_hex not in GREY else hair[2]
        side = -1 if i == 0 else 1
        for k in range(10):
            t = k / 9                       # 0 inner .. 1 outer
            x = ex - side * 3.5 + side * t * 8
            y = eye_y - 4.2 - math.sin(t * math.pi * 0.9) * 1.6
            if mood == "angry": y += (1 - t) * 2.2 - 0.6
            if mood == "tired": y -= (1 - t) * 1.2 - 0.6
            if mood == "smug" and side > 0: y -= 1.2
            thick = bh_ * (1.2 - t * 0.6)
            for dy in range(int(math.ceil(thick))):
                xi, yi = int(round(x)), int(round(y + dy))
                img[yi, xi] = img[yi, xi] * 0.35 + bc * 0.65

    # ---------------- mouth ----------------
    lip_base = ramp(skin_hex, 7)[3] * 0.62 + np.array([168, 70, 78]) * (0.38 if sex == "f" else 0.22)
    lipR = ramp("#%02x%02x%02x" % tuple(int(c) for c in lip_base), 5, 0.45, 1.35)
    up_h = 1.0 + 0.6 * lip_full       # upper lip thickness
    lo_h = 1.4 + 0.9 * lip_full       # lower lip thickness
    for x in range(int(fx - mouth_w) - 1, int(fx + mouth_w) + 2):
        t = (x + .5 - fx) / mouth_w
        if abs(t) > 1.15: continue
        dy = 0.0
        if mood in ("angry", "tired"): dy = abs(t) ** 2 * 1.3
        if mood == "smug": dy = -max(0, t) ** 2 * 1.4
        yl = mouth_y + dy                                   # lip line
        taper = max(0.0, 1 - abs(t) ** 2.2)
        # upper lip with cupid's bow (dip at centre, peaks either side)
        bow = 0.5 * math.exp(-((abs(t) - 0.28) / 0.16) ** 2) - 0.35 * math.exp(-(t / 0.12) ** 2)
        utop = yl - up_h * taper - bow * taper
        for y in range(int(math.floor(utop)), int(round(yl))):
            shade = 1 if t < 0.35 else 0                    # light from left
            img[y, x] = lipR[shade + (0 if y > utop + 0.8 else 0)]
        if taper > 0.2:
            img[int(math.floor(utop)) - 1, x] = img[int(math.floor(utop)) - 1, x] * 0.9 + 12   # lip edge catch
        # lower lip, fuller, with highlight
        lbot = yl + lo_h * taper
        for y in range(int(round(yl)) + 1, int(math.ceil(lbot)) + 1):
            k = 3 if t < 0.3 else 2
            if y == int(round(yl)) + 1: k -= 1
            img[y, x] = lipR[max(0, min(4, k))]
        if -0.55 < t < 0.05 and lo_h * taper > 1.6:
            img[int(round(yl)) + 2, x] = lipR[4]               # wet highlight
        # shadow under lower lip
        yb = int(math.ceil(lbot)) + 1
        if taper > 0.1:
            img[yb, x] = img[yb, x] * 0.8
        # mouth line
        img[int(round(yl)), x] = lipR[0] * 0.6 if abs(t) < 1.0 else img[int(round(yl)), x] * 0.7
    for side in (-1, 1):                                    # corners
        xc = int(round(fx + side * (mouth_w + 1)))
        yc = int(round(mouth_y + (1.3 if mood in ("angry", "tired") else (-1.4 if mood == "smug" and side > 0 else 0))))
        img[yc, xc] = img[yc, xc] * 0.6

    # ---------------- top hair ----------------
    hairline = top + R.uniform(6.5, 9.5)
    def dome(y, extra, lift):
        t0 = top - lift
        yy = np.clip(y, t0, None)
        t = np.clip((cheek_y - yy) / (cheek_y - t0), 0, 1)
        return (rx + extra) * np.clip(1 - t ** 2.6, 0, 1) ** (1 / 2.6)
    if style in ("short", "messy", "slick", "long", "bun", "ponytail", "braids"):
        lift = 5 if style == "messy" else 4
        dm = dome(YY, 2.2, lift)
        m = (np.abs(XX - cx) <= dm) & (YY >= top - lift) & (YY <= hairline + 2 * np.abs(XX - cx) / rx)
        # side hair down to ears for short; to jaw for long
        side_lo = eye_y + (2 if style in ("short", "slick", "messy") else 30)
        if style in ("short", "slick", "messy"):
            sides = (np.abs(XX - cx) > hw_row(YY) - 2.0) & (np.abs(XX - cx) <= dome(YY, 2.5, lift)) & (YY < side_lo) & (YY > top)
        else:   # long hair frames the face: only a sliver over the temples, never over eyes/cheeks
            inset = np.where(YY < eye_y - 3, 1.5, 0.0)
            sides = (np.abs(XX - cx) > hw_row(YY) - inset) & (np.abs(XX - cx) <= dome(YY, 3.0, lift)) & (YY < min(side_lo, chin - 6)) & (YY > top)
        m |= sides
        if style == "messy":
            m &= ~((rng.random((S, S)) < 0.35) & (YY < top - 2))
        if style in ("long", "braids"):   # part + forehead curtain
            part = fx - 3
            curtain = (YY < min(hairline + 3, eye_y - 5) - np.abs(XX - part) * 0.5) & (np.abs(XX - cx) <= dm) & (YY >= top - lift)
            m |= curtain & (np.abs(XX - part) > 2.5)
        paint(m, hair_tex(m, cx - 4, top + 8, rx + 6))
        if style == "bun":
            bm = (((XX - cx) / 6.5) ** 2 + ((YY - (top - 5)) / 5) ** 2) < 1
            paint(bm, hair_tex(bm, cx - 2, top - 6, 7, curl=True))
        if style == "ponytail":
            pm = poly_mask([(cx + rx, top + 6), (cx + rx + 4, top + 8), (cx + rx + 3, top + 36), (cx + rx, top + 30)])
            paint(pm, hair_tex(pm, cx + rx, top + 18, 12))
    elif style in ("buzz", "cornrows"):
        dm = dome(YY, 0.8, 1)
        m = (np.abs(XX - cx) <= dm) & (YY >= top - 1) & (YY <= hairline - 1 + 1.5 * np.abs(XX - cx) / rx)
        m |= (np.abs(XX - cx) > hw_row(YY) - 1.5) & (np.abs(XX - cx) <= dm) & (YY < eye_y) & (YY > top)
        tex = hair_tex(m, cx - 4, top + 8, rx + 4)
        if style == "buzz":
            a = (rng.random((S, S)) < 0.55)[..., None]
            tex = np.where(a, tex, img * 0.55 + tex * 0.45)
        else:
            rows = (np.abs(((XX - cx) % 4) - 2) < 0.8)[..., None]
            tex = np.where(rows, tex * 0.55, tex * 1.08)
        paint(m, np.clip(tex, 0, 255))
    elif style == "afro":
        dm = dome(YY, 2, 2)
        m = (np.abs(XX - cx) <= dm) & (YY >= top - 2) & (YY <= hairline - 1 + 1.2 * np.abs(XX - cx) / rx)
        paint(m, hair_tex(m, cx, top + 11, rx + 8.5, curl=True))
    elif style == "bald":
        hl = gauss(cx - 6, top + 5, 3, 2, 1) > 0.5
        img[hl & face_mask] = img[hl & face_mask] * 0.6 + skin[-1] * 0.4

    # hair shadow on forehead
    if style not in ("bald",):
        fsh = face_mask & ~occ_hair_mask(img) if False else face_mask
        band = fsh & (YY > hairline - 1) & (YY < hairline + 2.5)
        img[band] *= 0.88

    # ---------------- hats ----------------
    if hat == "beanie":
        hc = ramp(R.choice(["#2a2a30", "#6a1a1a", "#1a3a5a", "#3a4a2a", "#4a4a4a"]), 6, 0.3, 1.4)
        m = (np.abs(XX - cx) <= dome(YY, 3.2, 7)) & (YY >= top - 7) & (YY <= hairline + 1)
        hv = 0.25 + shade_height(np.sqrt(np.clip(1 - ((XX - cx) / (rx + 3)) ** 2, 0.01, 1)) * 2.5, m)[0] * 0.8
        hv += 0.08 * np.sin(XX * 1.6) * (YY > hairline - 4)
        paint(m, quantize(hv, hc, rng, 0.02, 0.6))
    elif hat == "cap":
        hc = ramp(R.choice(["#1a1a20", "#8a1c1c", "#1c3a7a", "#d0d0d0", "#2a4a2a"]), 6, 0.3, 1.3)
        m = (np.abs(XX - cx) <= dome(YY, 2.5, 4)) & (YY >= top - 4) & (YY <= hairline)
        hv = 0.25 + shade_height(np.sqrt(np.clip(1 - ((XX - cx) / (rx + 3)) ** 2, 0.01, 1)) * 2.5, m)[0] * 0.8
        paint(m, quantize(hv, hc, rng, 0.02, 0.6))
        bt = np.clip((XX - fx) / (rx + 2), -1, 1)
        by = hairline - 2 + 2.5 * (1 - bt ** 2)
        brim = (np.abs(XX - fx) < rx + 2) & (YY >= by - 1.5) & (YY < by + 1.5)
        paint(brim, quantize(0.35 - (XX - fx) / 60, hc, rng, 0.02, 0.5))
        sh = face_mask & (YY >= hairline + 2) & (YY < hairline + 6)
        img[sh] *= 0.72

    # ---------------- glasses ----------------
    if glasses:
        fr = np.array(R.choice([[20, 20, 26], [90, 60, 30], [160, 160, 170]]), np.float32)
        for i, ex in enumerate((eL, eR)):
            for x in range(int(ex - 4.5), int(ex + 4.5) + 1):
                img[int(eye_y - 3), x] = fr; img[int(eye_y + 3), x] = fr
            for y in range(int(eye_y - 3), int(eye_y + 4)):
                img[y, int(ex - 4.5)] = fr; img[y, int(ex + 4.5)] = fr
            glint = (np.abs((XX - (ex - 2)) + (YY - eye_y)) < 0.7) & (np.abs(XX - ex + 2) < 1.6)
            img[glint] = img[glint] * 0.5 + 120
        for x in range(int(eL + 4.5), int(eR - 4.5) + 1):
            img[int(eye_y - 2), x] = fr

    # ---------------- scar ----------------
    if scar:
        side = R.choice((-1, 1)); sx = (eL if side < 0 else eR)
        for k in range(9):
            x = int(round(sx + side * (1 + k * 0.35))); y = int(round(eye_y - 6 + k * 1.3)) + (3 if k > 4 else 0)
            img[y, x] = img[y, x] * 0.4 + np.array([235, 180, 175]) * 0.6
            img[y, x + side] = img[y, x + side] * 0.85

    # ---------------- frame / vignette ----------------
    vig = np.clip(np.hypot(XX - 48, YY - 46) / 72, 0, 1)[..., None] ** 2
    img = img * (1 - vig * 0.45)
    img[0, :] = img[-1, :] = img[:, 0] = img[:, -1] = [10, 8, 18]
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
