"""Draws the evidence pictures: 62x32 pixel art, one PNG per picture, in the
shared palette. Flat colours, two or three tones each, light from the upper
left, no dithering. EvidencePictures (office/evidence_pictures.gd) picks one.
  python3 tools/art/evidence.py [sheet.png]   (writes assets/evidence/*.png,
  and optionally a 4x sheet of them all to look at)"""
import math, os, random, sys
from PIL import Image, ImageDraw
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from apply_palette import snap

W, H = 62, 32
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "evidence")
INK = "#0b1024"


def layer():
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im)


def mat():
    """The lab's photo mat, with a scale along the bottom."""
    im = Image.new("RGBA", (W, H), "#5c6f9a")
    d = ImageDraw.Draw(im)
    for x in range(6, W, 10):
        d.line([(x, 0), (x, H)], fill="#555d70")
    for y in (8, 18):
        d.line([(0, y), (W, y)], fill="#555d70")
    d.rectangle([0, 28, W, H], fill="#ede6d2")
    for x in range(1, W, 3):
        d.line([(x, 28), (x, 30 if x % 5 == 1 else 29)], fill=INK)
    return im


def stick(base, sprite, shadow="#2f3646", outline=INK):
    """Puts a sprite on a background with a 1px outline and a drop shadow."""
    a = sprite.getchannel("A").load()
    on = lambda x, y: 0 <= x < W and 0 <= y < H and a[x, y] > 0
    edge = [(x, y) for y in range(H) for x in range(W) if not on(x, y)
            and (on(x - 1, y) or on(x + 1, y) or on(x, y - 1) or on(x, y + 1))]
    out = base.copy()
    px = out.load()
    solid = set(edge) | {(x, y) for y in range(H) for x in range(W) if on(x, y)}
    for x, y in solid:
        for q in ((x + 1, y + 1), (x + 1, y + 2)):
            if q not in solid and q[0] < W and q[1] < H:
                px[q] = tuple(int(shadow[i:i + 2], 16) for i in (1, 3, 5)) + (255,)
    for q in edge:
        px[q] = tuple(int(outline[i:i + 2], 16) for i in (1, 3, 5)) + (255,)
    out.alpha_composite(sprite)
    return out


# ---------------------------------------------------------------- guns
# All semi-automatics, side on, muzzle to the left: revolvers don't leave casings.
BLACK = ("#969ba8", "#4b5263", "#343338", "#1a1f28")     # shine, light, mid, dark
STEEL = ("#f4f8ff", "#b8b9bf", "#969ba8", "#656971")
TAN = ("#dfb48e", "#ad9158", "#826852", "#564332")
WOOD = ("#b87250", "#8b5f42", "#6b312c", "#392118")
GOLD = ("#fff0b0", "#ffcf4a", "#c48a1a", "#7c5430")


def gun(slide, frame, grip, x0=9, length=37, slide_h=6, grip_len=11, barrel_out=0, ext_mag=0):
    im, d = layer()
    x1, top = x0 + length, 5                      # back and top of the slide
    fr = top + slide_h                            # top of the frame
    # the grip, leaning back
    gx, gy = x1 - 11, fr + 3
    for i in range(grip_len):
        lean = i // 3
        d.line([(gx + lean, gy + i), (gx + lean + 9, gy + i)], fill=grip[1])
        d.line([(gx + lean + 7, gy + i), (gx + lean + 9, gy + i)], fill=grip[2])
        d.point((gx + lean, gy + i), fill=grip[0])
        if 2 <= i < grip_len - 2:                 # checkering
            for q in range(2 + i % 2, 7, 2):
                d.point((gx + lean + q, gy + i), fill=grip[3])
    lean = (grip_len - 1) // 3
    by = gy + grip_len
    for i in range(1 + ext_mag):                  # the magazine's foot
        d.line([(gx + lean + (i + 1) // 3, by + i), (gx + lean + 9 + (i + 1) // 3, by + i)],
               fill=frame[3] if i == ext_mag else frame[2])
    # trigger guard and trigger
    tx = gx - 9
    d.line([(tx, fr + 3), (tx, fr + 6)], fill=frame[1])
    d.line([(tx + 1, fr + 7), (gx, fr + 7)], fill=frame[2])
    d.line([(gx - 4, fr + 3), (gx - 4, fr + 4)], fill=frame[3])
    d.point((gx - 5, fr + 5), fill=frame[3])
    # the frame
    d.rectangle([x0 + 3, fr, x1 - 1, fr + 2], fill=frame[2])
    d.line([(x0 + 3, fr), (x1 - 1, fr)], fill=frame[1])
    d.line([(x0 + 5, fr + 2), (tx - 2, fr + 2)], fill=frame[3])
    d.line([(x1, fr), (x1 + 2, fr)], fill=frame[2])        # beavertail
    # the slide
    if barrel_out:
        d.rectangle([x0 - barrel_out, top + 1, x0, top + 3], fill=slide[2])
        d.line([(x0 - barrel_out, top + 1), (x0, top + 1)], fill=slide[0])
    d.rectangle([x0, top, x1, fr - 1], fill=slide[1])
    d.line([(x0 + 1, top), (x1 - 1, top)], fill=slide[0])
    d.line([(x0, fr - 1), (x1, fr - 1)], fill=slide[2])
    d.line([(x0, top), (x0, fr - 1)], fill=slide[2])
    for x in range(x1 - 9, x1 - 1, 2):                     # grip cuts
        d.line([(x, top + 1), (x, fr - 2)], fill=slide[3])
    px = x0 + length // 2 - 2                              # ejection port
    d.rectangle([px, top + 1, px + 6, top + 2], fill=slide[3])
    d.line([(px + 1, top + 2), (px + 5, top + 2)], fill="#ad9158")
    d.line([(x0 + 3, fr - 3), (px - 3, fr - 3)], fill=slide[2])
    d.point([(x0 + 2, top - 1), (x1 - 2, top - 1), (x1 - 3, top - 1)], fill=slide[3])   # sights
    d.point([(x1 + 1, top + 2), (x1 + 1, top + 3), (x1 + 2, top + 1)], fill=frame[2])      # hammer
    d.point((gx + 1, fr + 1), fill=frame[0])               # pin
    return im


GUNS = [
    gun(BLACK, BLACK, BLACK),
    gun(STEEL, BLACK, BLACK),
    gun(STEEL, STEEL, WOOD, x0=10, length=36, slide_h=5, barrel_out=2),
    gun(BLACK, TAN, TAN, x0=11, length=34),
    gun(BLACK, BLACK, WOOD, x0=16, length=26, slide_h=6, grip_len=9),
]


def from_drain(sprite, seed):
    """The same gun after time in a drain: rust and slime."""
    im = sprite.copy()
    px = im.load()
    r = random.Random(seed)
    pts = [(x, y) for y in range(H) for x in range(W) if px[x, y][3]]
    for _ in range(9):
        x, y = r.choice(pts)
        col = r.choice(["#893419", "#893419", "#a8693a", "#583223"])
        for q in [(x, y), (x + 1, y), (x + 2, y), (x + 1, y + 1), (x, y + 1)][:r.randint(2, 5)]:
            if q in pts:
                px[q] = tuple(int(col[i:i + 2], 16) for i in (1, 3, 5)) + (255,)
    d = ImageDraw.Draw(im)
    low = {}
    for x, y in pts:
        low[x] = max(low.get(x, 0), y)
    for x in r.sample(sorted(low), 9):                     # slime hanging off it
        for y in range(low[x] - r.randint(0, 2), low[x] + 1):
            d.point((x, y), fill="#6e7c42")
    return im


# ---------------------------------------------------------------- the rest

def ground(seed=3):
    im = Image.new("RGBA", (W, H), "#414449")
    d = ImageDraw.Draw(im)
    r = random.Random(seed)
    for _ in range(70):
        x, y = r.randrange(W), r.randrange(H)
        d.line([(x, y), (x + r.randint(0, 1), y)], fill=r.choice(["#343338", "#343338", "#555555"]))
    return im


def casing():
    """One casing on its side, one end on, by a scene marker."""
    im = ground()
    s, d = layer()
    # marker tent
    d.polygon([(5, 25), (9, 7), (16, 7), (20, 25)], fill="#ffcf4a")
    d.polygon([(16, 7), (20, 25), (23, 23), (18, 7)], fill="#c48a1a")
    d.line([(9, 7), (15, 7)], fill="#fff0b0")
    for a, b in (((12, 11), (9, 21)), ((13, 11), (16, 21)), ((10, 17), (15, 17))):
        d.line([a, b], fill=INK)
    # on its side, mouth to the left
    x, y = 29, 8
    d.rectangle([x, y, x + 20, y + 7], fill="#debb71")
    d.line([(x, y + 1), (x + 19, y + 1)], fill="#fff0b0")
    d.line([(x, y + 2), (x + 19, y + 2)], fill="#fff0b0")
    d.rectangle([x, y + 5, x + 20, y + 7], fill="#ad9158")
    d.line([(x, y + 7), (x + 20, y + 7)], fill="#7c5430")
    d.rectangle([x - 1, y + 1, x, y + 6], fill="#392118")            # the open mouth
    d.line([(x + 1, y), (x + 1, y + 7)], fill="#c48a1a")
    d.rectangle([x + 21, y + 1, x + 21, y + 6], fill="#7c5430")      # groove
    d.rectangle([x + 22, y, x + 23, y + 7], fill="#debb71")          # rim
    d.line([(x + 22, y + 1), (x + 22, y + 2)], fill="#fff0b0")
    d.line([(x + 23, y + 5), (x + 23, y + 7)], fill="#7c5430")
    # end on: rim, primer and the dent the firing pin left
    d.ellipse([33, 19, 42, 28], fill="#ad9158")
    d.ellipse([33, 19, 41, 27], fill="#debb71")
    d.arc([33, 19, 42, 28], 170, 280, fill="#fff0b0")
    d.ellipse([35, 21, 40, 26], fill="#c48a1a")
    d.ellipse([36, 22, 39, 25], fill="#d3cbbf")
    d.point([(37, 23), (38, 24), (38, 23)], fill="#392118")
    return stick(im, s, "#1a1f28")


def prints():
    """A lifted fingerprint on a card."""
    im = mat()
    s, d = layer()
    d.rectangle([6, 3, 55, 25], fill="#fafaf5")
    d.rectangle([6, 3, 55, 5], fill="#9e1430")
    d.line([(6, 25), (55, 25)], fill="#d3cbbf")
    for y, w in ((9, 17), (13, 13), (17, 17), (21, 9)):
        d.line([(9, y), (9 + w, y)], fill="#a4a6ab")
    d.rectangle([31, 7, 52, 24], fill="#ede6d2")
    px = s.load()
    for y in range(7, 25):
        for x in range(31, 53):
            dx, dy = (x - 41.5) / 7.2, (y - 15.5) / 8.4
            if dx * dx + dy * dy > 1:
                continue
            r = math.hypot((x - 41.5) * 1.05, (y - 16.5) * (0.85 if y < 17 else 1.25)) + (0.5 if x > 42 and y > 16 else 0)
            if int(r) % 2 == 0:
                px[x, y] = (26, 31, 40, 255)
    return stick(im, s)


def baggie(d, x, y, w=15, h=17, fill="#fafaf5"):
    d.rectangle([x, y, x + w, y + h], fill="#a6b8e8")
    d.rectangle([x, y, x + w, y + 2], fill="#9ec2ff")
    d.line([(x, y + 1), (x + w, y + 1)], fill="#2e3f8a")
    d.polygon([(x + 1, y + h - 1), (x + 1, y + h - 6), (x + w // 2, y + h - 9), (x + w - 1, y + h - 5), (x + w - 1, y + h - 1)], fill=fill)
    d.line([(x + w // 2 + 2, y + h - 4), (x + w - 2, y + h - 2)], fill="#b8b9bf")
    d.line([(x + 3, y + h - 2), (x + w // 2, y + h - 2)], fill="#b8b9bf")
    d.line([(x + 2, y + 4), (x + 2, y + h - 7)], fill="#f4f8ff")


def buy():
    im = mat()
    s, d = layer()
    baggie(d, 8, 6)
    for i, (x, y) in enumerate(((33, 15), (31, 11), (29, 7))):          # marked bills, fanned
        d.rectangle([x, y, x + 23, y + 9], fill="#2e7050")
        d.rectangle([x + 1, y + 1, x + 22, y + 8], fill="#9daccb" if i == 9 else "#6e7c42")
        d.line([(x, y), (x + 23, y)], fill="#c9bf9e")
        d.line([(x, y + 9), (x + 23, y + 9)], fill="#122c2d")
    d.ellipse([37, 8, 44, 15], fill="#c9bf9e")
    d.rectangle([40, 10, 41, 13], fill="#2e7050")
    d.point([(31, 9), (50, 14)], fill="#c9bf9e")
    return stick(im, s)


def figure(d, x, y, body, h=17, face="#a4a6ab", hood=False):
    """A small standing figure, feet at y."""
    top = y - h
    d.rectangle([x + 1, top, x + 4, top + 4], fill=body if hood else face)
    if hood:
        d.rectangle([x + 2, top + 1, x + 4, top + 3], fill=face)
    else:
        d.line([(x + 1, top), (x + 4, top)], fill="#1a1f28")
    d.rectangle([x, top + 5, x + 5, top + 11], fill=body)
    d.rectangle([x + 1, top + 12, x + 2, y], fill="#1a1f28")
    d.rectangle([x + 4, top + 12, x + 5, y], fill="#1a1f28")


def viewfinder(d):
    c = "#f4f8ff"
    for x, sx in ((3, 1), (W - 4, -1)):
        for y, sy in ((3, 1), (H - 4, -1)):
            d.line([(x, y), (x + 5 * sx, y)], fill=c)
            d.line([(x, y), (x, y + 4 * sy)], fill=c)


def sale_photo():
    """Long lens, black and white: a hand-to-hand on a corner."""
    im = Image.new("RGBA", (W, H), "#656971")
    d = ImageDraw.Draw(im)
    for y in range(2, 23, 4):                                           # brick wall
        d.line([(0, y), (W, y)], fill="#555555")
        for x in range((y // 4 % 2) * 4, W, 8):
            d.line([(x, y), (x, y + 3)], fill="#555555")
    d.rectangle([44, 5, 56, 23], fill="#343338")                        # shutter
    for y in range(6, 23, 2):
        d.line([(45, y), (55, y)], fill="#555555")
    d.rectangle([0, 24, W, H], fill="#848893")
    d.line([(0, 24), (W, 24)], fill="#a4a6ab")
    d.line([(0, 28), (W, 28)], fill="#656971")
    figure(d, 20, 27, "#343338", 20, hood=True)
    figure(d, 34, 27, "#b8b9bf", 19)
    d.line([(26, 14), (29, 16)], fill="#343338")                        # hands meeting
    d.line([(30, 16), (33, 14)], fill="#b8b9bf")
    d.rectangle([29, 15, 30, 16], fill="#fdfdfd")
    viewfinder(d)
    return im


def stash_photo():
    """Long lens, black and white: a runner with a bag at a front door."""
    im = Image.new("RGBA", (W, H), "#848893")
    d = ImageDraw.Draw(im)
    for y in range(1, 24, 3):                                           # siding
        d.line([(0, y), (W, y)], fill="#747982")
    d.rectangle([8, 6, 20, 16], fill="#dadce2")
    d.rectangle([9, 7, 19, 15], fill="#343338")
    d.line([(14, 7), (14, 15)], fill="#dadce2")
    d.line([(9, 11), (19, 11)], fill="#dadce2")
    d.rectangle([39, 4, 51, 24], fill="#dadce2")
    d.rectangle([40, 5, 50, 24], fill="#1a1f28")
    d.rectangle([40, 5, 43, 24], fill="#555555")                       # door ajar
    d.rectangle([0, 25, W, H], fill="#555555")
    d.rectangle([36, 25, 54, 27], fill="#a4a6ab")
    d.line([(36, 27), (54, 27)], fill="#747982")
    figure(d, 28, 28, "#414449", 19, hood=True)
    d.rectangle([23, 19, 29, 24], fill="#dadce2")                      # the bag
    d.line([(23, 24), (29, 24)], fill="#969ba8")
    d.line([(25, 18), (27, 18)], fill="#1a1f28")
    viewfinder(d)
    return im


def meet_photo():
    """Long lens, black and white: two people talking under a bridge."""
    im = Image.new("RGBA", (W, H), "#969ba8")
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, W, 7], fill="#414449")                           # the deck
    d.line([(0, 7), (W, 7)], fill="#1a1f28")
    for x in range(4, W, 9):
        d.line([(x, 1), (x, 5)], fill="#555555")
    for x in (6, 48):                                                   # pillars
        d.rectangle([x, 8, x + 8, 25], fill="#656971")
        d.rectangle([x + 6, 8, x + 8, 25], fill="#4b5263")
    for x, h in ((17, 5), (22, 8), (27, 4), (36, 7), (42, 5)):          # far bank
        d.rectangle([x, 20 - h, x + 4, 20], fill="#848893")
    d.rectangle([15, 20, 47, 24], fill="#a4a6ab")                       # water
    d.line([(18, 22), (26, 22)], fill="#dadce2")
    d.line([(34, 21), (41, 21)], fill="#dadce2")
    d.rectangle([0, 25, W, H], fill="#555555")
    figure(d, 23, 28, "#1a1f28", 18)
    figure(d, 33, 28, "#343338", 19, hood=True)
    viewfinder(d)
    return im


def cash_photo():
    """Long lens, black and white: a bag of cash passed through a car window."""
    im = Image.new("RGBA", (W, H), "#747982")
    d = ImageDraw.Draw(im)
    for x in range(2, W, 5):                                            # railings
        d.line([(x, 3), (x, 22)], fill="#555555")
    d.line([(0, 5), (W, 5)], fill="#555555")
    d.rectangle([0, 23, W, H], fill="#848893")
    d.line([(0, 23), (W, 23)], fill="#a4a6ab")
    d.polygon([(25, 17), (30, 9), (50, 9), (56, 17)], fill="#1a1f28")   # the car
    d.rectangle([20, 16, 61, 25], fill="#343338")
    d.line([(20, 16), (61, 16)], fill="#555555")
    d.polygon([(28, 16), (32, 11), (40, 11), (40, 16)], fill="#969ba8")
    d.polygon([(43, 16), (43, 11), (49, 11), (53, 16)], fill="#656971")
    d.rectangle([34, 12, 37, 16], fill="#dadce2")                       # the driver
    d.line([(34, 12), (37, 12)], fill="#1a1f28")
    for x in (25, 50):
        d.ellipse([x, 21, x + 7, 28], fill="#1a1f28")
        d.rectangle([x + 3, 24, x + 4, 25], fill="#969ba8")
    figure(d, 12, 28, "#dadce2", 19)
    d.line([(18, 15), (24, 16)], fill="#dadce2")                        # the arm
    d.rectangle([22, 14, 29, 20], fill="#fdfdfd")                       # the bag
    d.rectangle([23, 15, 28, 19], fill="#c9bf9e")
    d.line([(24, 13), (27, 13)], fill="#1a1f28")
    viewfinder(d)
    return im


def camera():
    """A still from a pole camera: high, blue and grainy."""
    im = Image.new("RGBA", (W, H), "#224650")
    d = ImageDraw.Draw(im)
    d.polygon([(0, 32), (0, 20), (40, 6), (62, 14), (62, 32)], fill="#36708d")      # street
    d.polygon([(0, 20), (40, 6), (44, 7), (0, 23)], fill="#68a1b1")                    # kerb
    d.polygon([(4, 0), (30, 0), (30, 7), (4, 16)], fill="#1c3a4f")                   # house
    d.rectangle([20, 3, 24, 10], fill="#9daccb")
    d.rectangle([36, 16, 56, 20], fill="#152239")                                      # parked car
    d.polygon([(40, 16), (43, 12), (50, 12), (53, 16)], fill="#152239")
    d.polygon([(42, 15), (44, 13), (46, 13), (46, 15)], fill="#68a1b1")
    d.polygon([(48, 15), (48, 13), (49, 13), (51, 15)], fill="#68a1b1")
    d.line([(37, 16), (55, 16)], fill="#1c3a4f")
    d.rectangle([39, 20, 42, 22], fill="#07091c")
    d.rectangle([50, 20, 53, 22], fill="#07091c")
    d.point([(36, 18), (56, 18)], fill="#e0ecff")
    d.rectangle([24, 13, 26, 18], fill="#0b1024")                                      # someone
    d.point((25, 12), fill="#9daccb")
    d.line([(27, 19), (30, 20)], fill="#1c3a4f")
    for y in range(1, H, 4):
        for x in range(0, W):
            if im.getpixel((x, y))[:3] == (0x36, 0x70, 0x8d):
                d.point((x, y), fill="#2d5564")
    d.rectangle([4, 27, 5, 28], fill="#ff3b4e")
    for x in (43, 46, 50, 53, 57):                                                      # time stamp
        d.rectangle([x - 1, 26, x, 28], fill="#e0ecff")
    d.point([(48, 26), (48, 28)], fill="#e0ecff")
    return im


def trash():
    im = mat()
    s, d = layer()
    d.polygon([(7, 25), (5, 18), (9, 11), (17, 8), (26, 10), (32, 17), (31, 25)], fill="#1a1f28")
    d.polygon([(15, 8), (13, 3), (17, 5), (21, 2), (21, 8)], fill="#2f3646")
    d.line([(15, 8), (21, 8)], fill="#bc4438")
    for a, b in (((10, 13), (8, 19)), ((15, 11), (13, 17)), ((24, 13), (27, 19)), ((18, 15), (19, 21))):
        d.line([a, b], fill="#4b5263")
    d.point([(9, 14), (14, 12), (8, 18)], fill="#969ba8")
    for x, y in ((36, 14), (46, 12)):                                 # torn baggies with residue
        d.rectangle([x, y, x + 7, y + 10], fill="#a6b8e8")
        d.line([(x, y + 1), (x + 7, y + 1)], fill="#2e3f8a")
        d.line([(x + 1, y + 9), (x + 5, y + 9)], fill="#fafaf5")
        d.point([(x + 2, y + 8), (x + 5, y + 7), (x + 1, y + 6)], fill="#fafaf5")
        d.line([(x + 1, y + 3), (x + 1, y + 5)], fill="#f4f8ff")
    return stick(im, s)


def bricks():
    im = mat()
    s, d = layer()

    def brick(x, y):
        d.rectangle([x, y + 3, x + 19, y + 9], fill="#c9bf9e")
        d.polygon([(x, y + 3), (x + 3, y), (x + 22, y), (x + 19, y + 3)], fill="#fafaf5")
        d.polygon([(x + 20, y + 3), (x + 22, y), (x + 22, y + 7), (x + 20, y + 9)], fill="#978b73")
        d.rectangle([x + 8, y + 3, x + 11, y + 9], fill="#a8693a")        # tape
        d.polygon([(x + 8, y + 3), (x + 11, y), (x + 14, y), (x + 11, y + 3)], fill="#bd9068")
        d.line([(x, y + 9), (x + 19, y + 9)], fill="#978b73")
        d.line([(x, y + 3), (x + 7, y + 3)], fill="#ede6d2")

    brick(7, 16), brick(32, 16), brick(19, 6)
    return stick(im, s)


def cuffs():
    im = mat()
    s, d = layer()
    for x, y in ((8, 7), (36, 7)):
        d.ellipse([x, y, x + 17, y + 17], fill="#969ba8")
        d.arc([x, y, x + 17, y + 17], 170, 290, fill="#f4f8ff")
        d.arc([x, y, x + 17, y + 17], 10, 110, fill="#656971")
        d.ellipse([x + 3, y + 3, x + 14, y + 14], fill=(0, 0, 0, 0))
    for x, y in ((21, 11), (34, 11)):                                  # locks
        d.rectangle([x, y, x + 6, y + 8], fill="#b8b9bf")
        d.line([(x, y), (x + 6, y)], fill="#f4f8ff")
        d.line([(x, y + 8), (x + 6, y + 8)], fill="#656971")
        d.point([(x + 3, y + 3), (x + 3, y + 4)], fill=INK)
    d.line([(28, 14), (33, 14)], fill="#dadce2")                       # chain
    d.line([(28, 16), (33, 16)], fill="#747982")
    d.point([(28, 15), (31, 15), (33, 15)], fill="#969ba8")
    return stick(im, s)


def door():
    """The stash house door after the ram."""
    im = Image.new("RGBA", (W, H), "#44304f")
    d = ImageDraw.Draw(im)
    for x in range(0, W, 7):
        d.line([(x, 0), (x, H)], fill="#241b2e")
    d.rectangle([0, 28, W, H], fill="#483120")
    d.rectangle([15, 2, 46, 28], fill="#a8693a")
    d.line([(15, 2), (46, 2)], fill="#debb71")
    d.line([(15, 2), (15, 28)], fill="#debb71")
    d.rectangle([18, 5, 43, 28], fill="#07091c")
    d.polygon([(26, 28), (43, 28), (43, 14)], fill="#1c2860")             # torchlight inside
    d.polygon([(18, 5), (29, 9), (29, 31), (18, 28)], fill="#82493f")         # door, hanging in
    d.line([(18, 5), (29, 9)], fill="#b87250")
    d.polygon([(20, 9), (27, 11), (27, 17), (20, 16)], fill="#583223")
    d.polygon([(20, 19), (27, 20), (27, 27), (20, 25)], fill="#583223")
    d.polygon([(29, 15), (26, 17), (28, 18), (25, 20), (29, 21)], fill="#07091c")   # burst lock
    d.line([(43, 14), (45, 18)], fill="#fff0b0")
    for p in ((34, 29), (38, 30), (49, 29), (32, 31), (52, 30)):              # splinters
        d.line([p, (p[0] + 2, p[1])], fill="#debb71")
    return im


def tip():
    """A detective's notebook page."""
    im = mat()
    s, d = layer()
    d.rectangle([13, 3, 40, 26], fill="#e8d870")
    d.rectangle([13, 3, 40, 6], fill="#6b312c")
    for x in range(15, 40, 3):
        d.point((x, 4), fill="#dadce2")
    for y, w in ((10, 20), (14, 16), (18, 21), (22, 11)):
        x = 16
        r = random.Random(y)
        while x < 16 + w:
            n = r.randint(2, 5)
            d.line([(x, y), (min(x + n, 37), y)], fill="#1c2860")
            x += n + 2
    d.line([(16, 24), (27, 24)], fill="#ff3b4e")
    for i in range(16):                                                   # pencil
        d.line([(37 + i, 23 - i), (39 + i, 23 - i)], fill="#ffb03a" if i > 2 else "#dfb48e")
        if i > 2:
            d.point((39 + i, 23 - i), fill="#d06c2c")
    d.point([(36, 24), (37, 24), (37, 23)], fill=INK)
    d.line([(52, 8), (54, 8)], fill="#a76151")
    d.line([(53, 7), (55, 7)], fill="#a76151")
    return stick(im, s)


def pictures():
    out = {}
    for i, g in enumerate(GUNS):
        out["gun_%d" % (i + 1)] = stick(mat(), g)
        out["gun_%d_drain" % (i + 1)] = stick(mat(), from_drain(g, i + 1))
    out.update(casing=casing(), prints=prints(), buy=buy(), sale_photo=sale_photo(), stash_photo=stash_photo(),
               meet_photo=meet_photo(), cash_photo=cash_photo(),
               camera=camera(), trash=trash(), bricks=bricks(), cuffs=cuffs(), door=door(), tip=tip())
    return {name: snap(im).convert("RGB") for name, im in out.items()}


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    pics = pictures()
    for name, im in pics.items():
        im.save(os.path.join(OUT, name + ".png"))
    if len(sys.argv) > 1:
        cols, z = 5, 4
        rows = math.ceil(len(pics) / cols)
        sheet = Image.new("RGB", (cols * (W + 4) + 4, rows * (H + 4) + 4), "#ede6d2")
        for i, im in enumerate(pics.values()):
            sheet.paste(im, (4 + i % cols * (W + 4), 4 + i // cols * (H + 4)))
        sheet.resize((sheet.width * z, sheet.height * z), Image.NEAREST).save(sys.argv[1])
