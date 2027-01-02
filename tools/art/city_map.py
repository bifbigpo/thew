"""Draws the city map behind the board's MAP tab from content/city/map.json,
once for each of the board's zoom levels so no picture is ever scaled. Seen
from above, tilted enough to show front walls. Same manner as the portraits:
flat colours, three tones each, dark outlines, light from the upper left, no
dithering, all in the shared palette.
  python3 tools/art/city_map.py   (writes assets/map/city_200.png, _300, _400)"""
import json, os, random, sys
import numpy as np
from PIL import Image, ImageDraw
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from apply_palette import snap

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
MAP = json.load(open(os.path.join(ROOT, "content", "city", "map.json")))
W, H = MAP["size"]
ROAD, WALK = 5, 8          # half widths of the road, and of the road with its pavements
INK = "#0b1024"
WINDOW = ("#ffcf4a", "#9ec2ff", "#1a1f28")
# outline-side dark, mid, light
SLATE = ("#2f3646", "#4b5263", "#656971")
NAVY = ("#1c2860", "#2e3f8a", "#5c6f9a")
RUST = ("#6b312c", "#8f3a24", "#b87250")
BROWN = ("#392118", "#6e4424", "#8b5f42")
OCHRE = ("#7c5430", "#ad9158", "#c9bc9a")
TEAL = ("#1c4250", "#2f6478", "#6aa0b0")
OLIVE = ("#26281c", "#444c30", "#8a7a50")
PLUM = ("#30204c", "#5a3d6a", "#8a7a88")
PALE = ("#656971", "#969ba8", "#b8b9bf")
BRICK = ("#4e1f1c", "#6e2a26", "#a85c4c")
TERRACE = [SLATE, SLATE, BROWN, RUST, NAVY, OLIVE, PLUM, TEAL]
SHED = [PALE, TEAL, RUST, SLATE, NAVY, OCHRE]
WORKS = [BRICK, BRICK, RUST, BROWN, SLATE, OCHRE]


def dist_to_line(points, xx, yy):
    best = np.full(xx.shape, 1e9)
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        dx, dy = x1 - x0, y1 - y0
        t = np.clip(((xx - x0) * dx + (yy - y0) * dy) / max(1e-9, dx * dx + dy * dy), 0, 1)
        best = np.minimum(best, np.hypot(xx - x0 - t * dx, yy - y0 - t * dy))
    return best


def masks(s):
    """Water, road and pavement at a scale, one bool per pixel."""
    w, h = round(W * s), round(H * s)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    xx, yy = (xx + 0.5) / s, (yy + 0.5) / s
    coast = np.interp(xx[0], [p[0] for p in MAP["coast"]], [p[1] for p in MAP["coast"]])
    water = (dist_to_line(MAP["river"]["points"], xx, yy) < MAP["river"]["half_width"]) | (yy > coast[None, :])
    road = np.zeros(xx.shape, bool)
    walk = np.zeros(xx.shape, bool)
    for pts in MAP["streets"].values():
        d = dist_to_line(pts, xx, yy)
        road |= d < ROAD
        walk |= d < WALK
    return water, road, walk


# ---------------------------------------------------------------- the plan
# Everything standing on the map, in map pixels, so all three pictures agree.

PARK = (478, 246, 50, 84)
PIT = (1062, 256, 112, 62)
YARD_Y = 398                # below this the docks: open quay for cranes and containers


def plan():
    r = random.Random(7)
    water, _road, walk = masks(1.0)
    taken = water | walk
    for x, y, w, h in (PARK, PIT):
        taken[y:y + h, x:x + w] = True
    things = []
    for x, y in MAP["flats"].values():
        things.append(("flats", x - 9, y - 11, 18, 22, SLATE))
        taken[max(0, y - 13):y + 13, max(0, x - 11):x + 11] = True
    for x, y in ((1096, 368), (1140, 350), (1010, 306), (858, 306)):      # the brickworks' kilns
        if not taken[y - 8:y + 8, x - 8:x + 8].any():
            things.append(("kiln", x - 8, y - 8, 16, 16, BRICK))
            taken[y - 10:y + 10, x - 10:x + 10] = True
    for y in range(2, 409, 2):
        for x in range(2, W - 8, 2):
            if taken[y, x]:
                continue
            east = x > 680
            docks = not east and y > 292
            works = east and y > 196
            if docks:
                sizes, tones, kind = [(44, 24), (34, 20), (26, 18), (18, 14), (12, 12), (10, 8)], SHED, "shed"
            elif works:
                sizes, tones, kind = [(38, 22), (28, 20), (20, 16), (14, 14), (10, 10), (8, 8)], WORKS, "shed"
            else:
                sizes, tones, kind = [(26, 18), (22, 16), (16, 16), (12, 16), (12, 12), (10, 8)], TERRACE, "house"
            if r.random() < 0.6:
                sizes = sizes[1:] + sizes[:1]
            for w, h in sizes:
                if y + h > 412 or x + w > W - 2 or taken[y:y + h + 2, x:x + w + 2].any():
                    continue
                if r.random() < 0.07:
                    things.append(("trees", x, y, w, h, OLIVE))
                else:
                    things.append((kind, x, y, w, h, r.choice(tones)))
                taken[y:y + h + 2, x:x + w + 2] = True
                break
    things.sort(key=lambda t: t[2] + t[4])
    return things


# ---------------------------------------------------------------- drawing

class Pen:
    def __init__(self, image, s):
        self.d, self.s = ImageDraw.Draw(image), s

    def px(self, v):
        return int(round(v * self.s))

    def box(self, x0, y0, x1, y1, fill):
        """Fills screen pixels x0..x1-1, y0..y1-1."""
        if x1 > x0 and y1 > y0:
            self.d.rectangle([x0, y0, x1 - 1, y1 - 1], fill=fill)

    def rect(self, x, y, w, h):
        return self.px(x), self.px(y), self.px(x + w), self.px(y + h)


def windows(p, x0, y0, x1, y1, r, lit=0.3):
    for y in range(y0, y1 - (1 if p.s > 0.6 else 0), 3):
        for x in range(x0 + 1, x1 - 1, 3):
            p.box(x, y, x + 1, y + (2 if p.s > 0.6 and y + 2 <= y1 else 1), r.choice(WINDOW[:2]) if r.random() < lit else WINDOW[2])


def building(p, thing, r):
    kind, x, y, w, h, (dark, mid, light) = thing
    x0, y0, x1, y1 = p.rect(x, y, w, h)
    tall = {"house": 5, "shed": 5, "flats": 10}.get(kind, 4)
    wall = max(2, p.px(tall))
    p.box(x0 + 1, y1, x1 + 1, y1 + 1, "#1a1f28")          # shadow on the ground
    p.box(x1, y0 + 1, x1 + 1, y1 + 1, "#1a1f28")
    p.box(x0, y0, x1, y1, INK)
    x0, y0, x1, y1 = x0 + 1, y0 + 1, x1 - 1, y1 - 1
    roof = y1 - wall
    p.box(x0, y0, x1, roof, mid)
    p.box(x0, roof, x1, y1, dark)
    if kind == "house":                                       # a ridge: lit slope above, shaded below
        ridge = (y0 + roof) // 2
        p.box(x0, y0, x1, ridge, light)
        p.box(x0, y0, x1, y0 + 1, mid)
        for hx in range(x0 + 2, x1 - 1, max(4, p.px(10))):    # chimneys
            p.box(hx, ridge - 1, hx + max(1, p.px(2)), ridge + 1, INK)
    elif kind == "shed":                                      # ribbed roof
        for rx in range(x0, x1, max(2, p.px(5))):
            p.box(rx, y0, rx + 1, roof, light)
        p.box(x0, y0, x1, y0 + 1, light)
        door = max(2, p.px(6))
        if x1 - x0 > door * 2:
            p.box((x0 + x1 - door) // 2, roof + 1, (x0 + x1 + door) // 2, y1, INK)
    else:                                                     # flats: a flat roof with a lift house
        p.box(x0, y0, x1, y0 + 1, light)
        p.box(x0, y0, x0 + 1, roof, light)
        q = max(2, p.px(5))
        p.box(x0 + q // 2 + 1, y0 + q // 2 + 1, x0 + q // 2 + 1 + q, y0 + q // 2 + 1 + q, light)
        p.box(x0 + q // 2 + 1, y0 + q // 2 + q, x0 + q // 2 + 1 + q, y0 + q // 2 + 1 + q, dark)
    if kind != "shed" and x1 - x0 > 3:
        windows(p, x0, roof + 1, x1, y1, r, 0.45 if kind == "flats" else 0.3)


def tree(p, x, y, size=5):
    x0, y0, x1, y1 = p.rect(x, y, size, size)
    x1, y1 = max(x1, x0 + 3), max(y1, y0 + 3)
    p.box(x0, y0 + 1, x1, y1 - 1, "#26281c")
    p.box(x0 + 1, y0, x1 - 1, y1, "#26281c")
    p.box(x0 + 1, y0 + 1, x1 - 1, y1 - 1, "#444c30")
    p.box(x0 + 1, y0 + 1, x0 + 2, y0 + 2, "#6a8a4a")


def kiln(p, x, y):
    x0, y0, x1, y1 = p.rect(x, y, 16, 16)
    p.d.ellipse([x0, y0, x1 - 1, y1 - 1], fill=INK)
    p.d.ellipse([x0 + 1, y0 + 1, x1 - 2, y1 - 2], fill=BRICK[1])
    p.d.arc([x0 + 1, y0 + 1, x1 - 2, y1 - 2], 170, 290, fill=BRICK[2])
    q = p.px(3)
    cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
    p.box(cx - q, cy - q, cx + q, cy + q, INK)
    p.box(cx - q + 1, cy - q + 1, cx + q - 1, cy + q - 1, "#f07818")


def ship(p, x, y, w, hull, r):
    x0, y0, x1, y1 = p.rect(x, y, w, 16)
    bow = p.px(9)
    p.d.polygon([(x0, y0), (x1 - bow, y0), (x1, (y0 + y1) // 2), (x1 - bow, y1), (x0, y1)], fill=hull[1], outline=INK)
    p.d.line([(x0 + 1, y0 + 1), (x1 - bow, y0 + 1)], fill=hull[2])
    p.box(x0 + 2, y0 + 2, x0 + 2 + p.px(9), y1 - 1, INK)      # bridge
    p.box(x0 + 3, y0 + 3, x0 + 1 + p.px(9), y1 - 2, "#dcdce0")
    boxes(p, x + 15, y + 3, w - 28, 10, r)


def boxes(p, x, y, w, h, r):
    """Stacked containers."""
    cw, ch = max(4, p.px(9)), max(2, p.px(5))
    x0, y0, x1, y1 = p.rect(x, y, w, h)
    for by in range(y0, y1 - ch + 1, ch):
        for bx in range(x0, x1 - cw + 1, cw):
            if r.random() < 0.85:
                dark, mid, light = r.choice([RUST, NAVY, TEAL, OCHRE, BRICK, PALE])
                p.box(bx, by, bx + cw, by + ch, INK)
                p.box(bx, by, bx + cw - 1, by + ch - 1, mid)
                p.box(bx, by, bx + cw - 1, by + 1, light)


def crane(p, x, y):
    """A quay crane: a yellow gantry reaching over the water."""
    x0, y0, x1, y1 = p.rect(x, y, 9, 34)
    for bx in (x0, x1 - 1):
        p.box(bx - 1, y0, bx + 2, y1, INK)
        p.box(bx, y0, bx + 1, y1, "#ffcf4a")
    for by in range(y0 + 1, y1, max(3, p.px(7))):
        p.box(x0, by, x1, by + 1, "#c48a1a")
    p.box(x0 - 1, y0 + p.px(9), x1 + 1, y0 + p.px(15), INK)
    p.box(x0, y0 + p.px(9) + 1, x1, y0 + p.px(15) - 1, "#ffb03a")


def draw(s, things):
    r = random.Random(11)
    water, road, walk = masks(s)
    h, w = water.shape
    rgb = lambda c: [int(c[i:i + 2], 16) for i in (1, 3, 5)]
    a = np.zeros((h, w, 3), np.uint8)
    a[:] = rgb("#343338")
    a[water] = rgb("#1b3a5c")
    # the river wall: a pale edge where the land meets the water, its shadow on the water
    up = np.zeros_like(water); up[1:] = ~water[:-1]
    left = np.zeros_like(water); left[:, 1:] = ~water[:, :-1]
    land_edge = ~water & (np.roll(water, -1, 0) | np.roll(water, -1, 1) | np.roll(water, 1, 1))
    land_edge[-1] = False; land_edge[:, 0] = False; land_edge[:, -1] = False
    a[land_edge] = rgb("#969ba8")
    a[water & (up | left)] = rgb("#0e142c")
    im = Image.fromarray(a)
    p = Pen(im, s)
    for _ in range(420):                                      # ripples
        x, y = r.randrange(w - 8), r.randrange(h)
        n = r.randint(2, 5)
        if water[max(0, y - 2):y + 3, max(0, x - 1):x + n + 1].all():
            p.box(x, y, x + n, y + 1, r.choice(["#2f6478", "#2f6478", "#5c6f9a"]))
    # parks and the clay pit sit under the streets
    x0, y0, x1, y1 = p.rect(*PARK)
    p.box(x0, y0, x1, y1, "#444c30")
    p.box(x0, y0, x1, y0 + 1, "#6a8a4a")
    pond = p.rect(PARK[0] + 16, PARK[1] + 30, 22, 14)
    p.d.ellipse([pond[0], pond[1], pond[2], pond[3]], fill="#1c4250")
    p.d.arc([pond[0], pond[1], pond[2], pond[3]], 180, 300, fill="#6aa0b0")
    x, y, pw, ph = PIT
    for i, c in enumerate(["#8b5f42", "#7c5430", "#6e4424", "#392118"]):
        b = p.rect(x + i * 8, y + i * 6, pw - i * 16, ph - i * 12)
        p.d.ellipse([b[0], b[1], b[2], b[3]], fill=c)
    a = np.array(im)
    # streets, bridges included: pavement, kerb line, tarmac
    bridge = walk & water
    a[walk] = rgb("#656971")
    a[road] = rgb("#4b4c50")
    rail = bridge & ~road
    a[rail] = rgb("#b8b9bf")
    im = Image.fromarray(a)
    p = Pen(im, s)
    for pts in MAP["streets"].values():                       # broken white line
        for (ax, ay), (bx, by) in zip(pts, pts[1:]):
            n = np.hypot(bx - ax, by - ay)
            t = 6
            while t < n - 6:
                q0 = (p.px(ax + (bx - ax) * t / n), p.px(ay + (by - ay) * t / n))
                q1 = (p.px(ax + (bx - ax) * (t + 4) / n), p.px(ay + (by - ay) * (t + 4) / n))
                p.d.line([q0, q1], fill="#969ba8")
                t += 12
    names = list(MAP["streets"].values())                     # no lines through the junctions
    for i, one in enumerate(names):
        for two in names[i + 1:]:
            for a0, a1 in zip(one, one[1:]):
                for b0, b1 in zip(two, two[1:]):
                    d = (a1[0] - a0[0]) * (b1[1] - b0[1]) - (a1[1] - a0[1]) * (b1[0] - b0[0])
                    if d == 0:
                        continue
                    t = ((b0[0] - a0[0]) * (b1[1] - b0[1]) - (b0[1] - a0[1]) * (b1[0] - b0[0])) / d
                    u = ((b0[0] - a0[0]) * (a1[1] - a0[1]) - (b0[1] - a0[1]) * (a1[0] - a0[0])) / d
                    if -0.05 <= t <= 1.05 and -0.05 <= u <= 1.05:
                        x, y = a0[0] + t * (a1[0] - a0[0]), a0[1] + t * (a1[1] - a0[1])
                        p.box(p.px(x - 4), p.px(y - 4), p.px(x + 4), p.px(y + 4), "#4b4c50")
    for t in range(0, 14):                                    # trees round the park
        tree(p, PARK[0] + 1 + (t % 7) * 7, PARK[1] + 2 + (t // 7) * 74)
    for t in range(1, 9):
        tree(p, PARK[0] + 1, PARK[1] + 2 + t * 8)
        tree(p, PARK[0] + 43, PARK[1] + 2 + t * 8)
    for thing in things:
        kind, x, y, tw, th, _tones = thing
        if kind == "kiln":
            kiln(p, x, y)
        elif kind == "trees":
            x0, y0, x1, y1 = p.rect(x, y, tw, th)
            p.box(x0, y0, x1, y1, "#444c30")
            for ty in range(y, y + th - 5, 7):
                for tx in range(x, x + tw - 5, 7):
                    if r.random() < 0.7:
                        tree(p, tx, ty)
        else:
            building(p, thing, r)
    # the port
    for x in (120, 214, 330, 520, 780, 960):
        crane(p, x, 402)
    ship(p, 90, 440, 96, BRICK, r)
    ship(p, 290, 438, 120, NAVY, r)
    ship(p, 760, 446, 86, TEAL, r)
    ship(p, 1010, 452, 60, RUST, r)
    for x, y in ((560, 446), (694, 110), (640, 326), (900, 462), (1160, 440)):   # tugs
        x0, y0, x1, y1 = p.rect(x, y, 12, 6)
        p.box(x0, y0, x1, y1, INK)
        p.box(x0 + 1, y0 + 1, x1 - 1, y1 - 1, "#dcdce0")
    return snap(im)


if __name__ == "__main__":
    out = os.path.join(ROOT, "assets", "map")
    os.makedirs(out, exist_ok=True)
    things = plan()
    for level in (200, 300, 400):
        draw(level / 400.0, things).save(os.path.join(out, "city_%d.png" % level))
