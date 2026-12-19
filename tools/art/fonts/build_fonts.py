"""Build the Wiretap pixel fonts (Sans, Mono, Hand) as TTF from the text glyph
bitmaps in glyphs/. Usage: python3 build_fonts.py tools/art/fonts/glyphs assets/fonts
Each "#" is one pixel; 16px em, so Godot font_size 16 draws them 1:1."""
import sys, unicodedata, json
from pathlib import Path
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

GDIR = Path(sys.argv[1]); OUT = Path(sys.argv[2]); OUT.mkdir(parents=True, exist_ok=True)
P = 64           # font units per pixel
EM = 16          # pixels per em -> font_size 16 = 1:1 pixels
ASC, DESC = 12, 4

def parse(path):
    g = {}
    blocks = path.read_text(encoding="utf-8").strip("\n").split("\n\n")
    for b in blocks:
        lines = b.strip("\n").split("\n")
        ch, desc = lines[0].rsplit(" ", 1)
        rows = lines[1:]
        w = max(len(r) for r in rows)
        rows = [r.ljust(w, ".") for r in rows]
        above = len(rows) - int(desc)
        px = set()
        for i, r in enumerate(rows):
            y = above - 1 - i
            for x, c in enumerate(r):
                if c == "#": px.add((x, y))
        g[ch] = {"px": px, "w": w}
    return g

MARKS = {  # rows top->bottom
    "\u0300": ["#.", ".#"], "\u0301": [".#", "#."], "\u0302": [".#.", "#.#"],
    "\u0303": [".#.#", "#.#."], "\u0308": ["#.#"], "\u030A": [".#.", "#.#", ".#."],
    "\u030C": ["#.#", ".#."], "\u0307": ["#"], "\u030B": [".#.#", "#.#."],
    "\u0306": ["#..#", ".##."], "\u0304": ["####"],
}
BELOW = {"\u0327": [".#", "#."], "\u0328": ["#.", ".#"]}

def mark_px(rows, bottom):
    s = set()
    for i, r in enumerate(rows):
        y = bottom + len(rows) - 1 - i
        for x, c in enumerate(r):
            if c == "#": s.add((x, y))
    return s, max(len(r) for r in rows)

def compose(g, xtop, cell=None):
    for cp in list(range(0xC0, 0x180)) + [0x1E9E]:
        ch = chr(cp)
        if ch in g: continue
        d = unicodedata.decomposition(ch).split()
        if len(d) != 2 or d[0].startswith("<"): continue
        base, mk = chr(int(d[0], 16)), chr(int(d[1], 16))
        if base in "ij" and mk in MARKS: base = {"i": "ı", "j": "j"}[base]
        if base not in g: continue
        b = g[base]; bw = b["w"]; px = set(b["px"])
        top = max(y for _, y in px)
        if mk in MARKS:
            if base.islower() and top > xtop and base != "ı":
                if mk != "\u030C": continue           # ascender + mark: skip
                m, mw = mark_px(["#", "#"], top - 1)  # caron on d/t/l -> apostrophe
                px |= {(x + bw + 1, y) for x, y in m}; w = bw + 2
                g[ch] = {"px": px, "w": w}; continue
            rows = MARKS[mk]
            bottom = (xtop + 2) if (base.islower() or base == "ı") else (9 if mk == "\u030A" else 10)
            m, mw = mark_px(rows, bottom)
        elif mk in BELOW:
            m, mw = mark_px(BELOW[mk], -2)
        else:
            continue
        w = max(bw, mw)
        bo = (w - bw) // 2
        mo = (w - mw + 1) // 2 if mk != "\u0328" else bo + bw - mw
        g[ch] = {"px": {(x + bo, y) for x, y in px} | {(x + mo, y) for x, y in m}, "w": w}

def trace(px):
    edges = {}
    def add(a, b): edges.setdefault(a, []).append(b)
    for x, y in px:
        if (x - 1, y) not in px: add((x, y), (x, y + 1))
        if (x, y + 1) not in px: add((x, y + 1), (x + 1, y + 1))
        if (x + 1, y) not in px: add((x + 1, y + 1), (x + 1, y))
        if (x, y - 1) not in px: add((x + 1, y), (x, y))
    contours = []
    while edges:
        start = next(iter(edges)); pts = [start]; cur = start; prev = None
        while True:
            outs = edges[cur]
            if len(outs) > 1 and prev is not None:
                dx, dy = cur[0] - prev[0], cur[1] - prev[1]
                right = (cur[0] + dy, cur[1] - dx)   # clockwise turn (y up)
                nxt = right if right in outs else outs[0]
            else:
                nxt = outs[0]
            outs.remove(nxt)
            if not outs: del edges[cur]
            prev, cur = cur, nxt
            if cur == start and start not in edges: break
            if cur == start: break
            pts.append(cur)
        # drop collinear points
        out = []
        n = len(pts)
        for i in range(n):
            a, b, c = pts[i - 1], pts[i], pts[(i + 1) % n]
            if (b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0]) != 0: out.append(b)
        contours.append(out)
    return contours

def build(name, style, g, space, out):
    order = sorted(g, key=ord)
    names = {ch: ("uni%04X" % ord(ch)) for ch in order}
    fb = FontBuilder(EM * P, isTTF=True)
    glyph_order = [".notdef", "space"] + [names[c] for c in order]
    fb.setupGlyphOrder(glyph_order)
    cmap = {32: "space", 0xA0: "space"}; cmap.update({ord(c): names[c] for c in order})
    fb.setupCharacterMap(cmap)
    glyphs, metrics = {}, {}
    pen = TTGlyphPen(None)
    for x0, y0, x1, y1 in [(0, 0, 4, 9)]:
        pass
    # .notdef box
    pen = TTGlyphPen(None)
    for c in trace({(x, y) for x in range(5) for y in range(9) if x in (0, 4) or y in (0, 8)}):
        pen.moveTo((c[0][0] * P, c[0][1] * P))
        for p in c[1:]: pen.lineTo((p[0] * P, p[1] * P))
        pen.closePath()
    glyphs[".notdef"] = pen.glyph(); metrics[".notdef"] = (6 * P, 0)
    glyphs["space"] = TTGlyphPen(None).glyph(); metrics["space"] = (space * P, 0)
    for ch in order:
        d = g[ch]; pen = TTGlyphPen(None)
        for c in trace(d["px"]):
            pen.moveTo((c[0][0] * P, c[0][1] * P))
            for p in c[1:]: pen.lineTo((p[0] * P, p[1] * P))
            pen.closePath()
        gl = pen.glyph(); glyphs[names[ch]] = gl
        minx = min((x for x, _ in d["px"]), default=0)
        metrics[names[ch]] = (d["adv"] * P, minx * P)
    fb.setupGlyf(glyphs); fb.setupHorizontalMetrics(metrics)
    fb.setupHorizontalHeader(ascent=ASC * P, descent=-DESC * P)
    fb.setupNameTable({"familyName": name, "styleName": style})
    fb.setupOS2(sTypoAscender=ASC * P, sTypoDescender=-DESC * P, sTypoLineGap=0,
                usWinAscent=ASC * P, usWinDescent=DESC * P)
    fb.setupPost(); fb.save(out)

sans = parse(GDIR / "sans.txt")
fix = {"ß": ".##..\n#..#.\n#..#.\n#.#..\n#.##.\n#...#\n#...#\n#...#\n#.##.",
       "“": ".#..#\n#..#.\n##.##\n.....\n.....\n.....\n.....\n.....\n.....",
       "”": "##.##\n.#..#\n#..#.\n.....\n.....\n.....\n.....\n.....\n.....",
       "æ": ".##.##.\n...#..#\n.######\n#..#...\n#..#...\n#..#..#\n.##.##."}
for k, v in fix.items():
    sans[k] = parse_block = None
import tempfile
tmp = Path(tempfile.mkdtemp()) / "fix.txt"
tmp.write_text("\n\n".join(f"{k} 0\n{v}" for k, v in fix.items()), encoding="utf-8")
sans.update(parse(tmp))

def finish(g, xtop, adv_extra=1):
    compose(g, xtop)
    for d in g.values(): d["adv"] = d["w"] + adv_extra

# --- Sans
S = {k: dict(v) for k, v in sans.items()}
finish(S, 6)
# --- Mono: overrides, then every glyph centred in a 5px cell, advance 6
M = {k: dict(v) for k, v in sans.items()}
M.update(parse(GDIR / "mono.txt"))
M["…"] = {"px": {(0, 0), (2, 0), (4, 0)}, "w": 5}
M["—"] = {"px": {(x, 3) for x in range(6)}, "w": 6}
compose(M, 6)
for ch, d in M.items():
    w = d["w"]
    if w > 6: print("mono too wide:", ch, w)
    off = (5 - w) // 2 if w < 5 else 0
    d["px"] = {(x + off, y) for x, y in d["px"]}; d["w"] = max(w, 5); d["adv"] = 6
# --- Hand: own lowercase (x-height 6), sans caps/digits, italic shear
H = {k: dict(v) for k, v in sans.items()}
H.update(parse(GDIR / "hand.txt"))
H["ß"] = parse(tmp)["ß"]
compose(H, 5)
for ch, d in H.items():
    d["px"] = {(x + (y + 1) // 4, y) for x, y in d["px"]}
    d["adv"] = d["w"] + 1
OUT_FONTS = {"sans": (S, 4), "mono": (M, 6), "hand": (H, 4)}
names = {"sans": "Wiretap Sans", "mono": "Wiretap Mono", "hand": "Wiretap Hand"}
dump = {}
for key, (g, space) in OUT_FONTS.items():
    build(names[key], "Regular", g, space, str(OUT / f"wiretap_{key}.ttf"))
    dump[key] = {"space": space, "glyphs": {ch: {"adv": d["adv"], "px": sorted(d["px"])} for ch, d in g.items()}}
    print(key, len(g), "glyphs")
(OUT / "glyphs.json").write_text(json.dumps(dump, ensure_ascii=False))
