class_name PortraitGenerator
extends RefCounted
## Builds 96x96 pixel portraits from a seed, for staff and for everyone on the
## cork board. The face is a height field (brow ridge, eye sockets, cheekbones,
## nose, lips, chin) lit from the upper left, then quantised into a hue-shifted
## skin ramp with light ordered dithering. Hair, clothes and accessories are
## layered on top.
##
##   PortraitGenerator.generate(seed, "staff", {"mood": "tired"})
##
## role: "staff" (navy backdrop) or "suspect" (mugshot height chart).
## Traits, all optional (missing ones are picked from the seed):
##   sex "m"/"f", age "young"/"adult"/"old", skin, hair_color (hex strings),
##   hair (short, messy, slick, buzz, bald, afro, cornrows, long, bun, ponytail,
##   braids), facial (none, stubble, beard, goatee, moustache), outfit
##   (shirt_tie, shirt, jacket, hoodie, tee, tracktop), cloth (hex), hat (none,
##   beanie, cap), glasses, scar, chain, earring (bools), eyes (hex),
##   mood (normal, tired, angry, smug), flaws (Array, e.g. ["alcoholic"]).
## The same seed and traits always give the same picture.

const S := 96

const SKINS := ["#f0c8a8", "#dfae8a", "#c99068", "#a87150", "#8a5a3e", "#66402c", "#4e3022"]
const HAIRS := ["#16110f", "#2a1c14", "#45301f", "#6e4a2c", "#a07a4a", "#cdb07a"]
const RED_HAIR := "#7a2e18"
const GREYS := ["#8a8580", "#bdb8b0"]
const CLOTHS := ["#2c3a52", "#4a5236", "#6a2c2a", "#3a3a40", "#1c1c22", "#7a6a52", "#2a5560", "#523a5e", "#8a8f9a", "#a48a5a"]
const DARK_EYES := ["#4a2a18", "#5e3a1e", "#2e1a10", "#6a4824"]
const LIGHT_EYES := ["#3a78c8", "#5a96d0", "#4a8a4a", "#6a9a5a", "#8a7a3a", "#a0782e", "#7a8a9c", "#5a7a8a"]

const BAYER := [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]

var R := RandomNumberGenerator.new()   # choices and geometry
var N := RandomNumberGenerator.new()   # pixel noise
var img := PackedVector3Array()        # RGB 0..255
var tr: Dictionary


static func generate(seed: int, role: String = "suspect", traits: Dictionary = {}) -> Image:
	var g := PortraitGenerator.new()
	return g._build(seed, role, traits)


## Picture as a texture, cached by seed, role and traits.
static var _cache: Dictionary = {}
static func texture(seed: int, role: String = "suspect", traits: Dictionary = {}) -> ImageTexture:
	var key := "%d|%s|%s" % [seed, role, var_to_str(traits)]
	if not _cache.has(key):
		_cache[key] = ImageTexture.create_from_image(generate(seed, role, traits))
	return _cache[key]


# ---------------------------------------------------------------- helpers

static func _hex(s: String) -> Vector3:
	var c := Color.html(s)
	return Vector3(c.r, c.g, c.b) * 255.0


static func _ramp(base: String, n: int = 8, dark: float = 0.16, light: float = 1.28,
		hue_dark: float = -0.035, hue_light: float = 0.02, sat_dark: float = 1.05) -> PackedVector3Array:
	var c := Color.html(base)
	var h := c.h; var sv := c.s; var v := c.v
	var out := PackedVector3Array()
	for i in n:
		var t := float(i) / (n - 1)
		var k := dark + (light - dark) * t
		var vv := minf(1.0, v * k)
		var over := maxf(0.0, v * k - 1.0)
		var hh := h + (hue_dark * (1.0 - t) if t < 0.6 else hue_light * (t - 0.6) / 0.4)
		hh = fposmod(hh, 1.0)
		var ss := sv * (1.0 + (sat_dark - 1.0) * (1.0 - t)) * (1.0 - minf(0.7, over * 2.5)) * (1.0 - 0.25 * maxf(0.0, t - 0.7))
		var col := Color.from_hsv(hh, clampf(ss, 0, 1), vv)
		out.append(Vector3(col.r, col.g, col.b) * 255.0)
	return out


static func _gauss(x: float, y: float, cx: float, cy: float, sx: float, sy: float, amp: float = 1.0) -> float:
	var a := (x - cx) / sx
	var b := (y - cy) / sy
	return amp * exp(-(a * a + b * b) / 2.0)


func _pick(arr: Array) -> Variant:
	return arr[R.randi_range(0, arr.size() - 1)]


func _t(key: String, default: Variant) -> Variant:
	return tr.get(key, default)


## Lambert lighting of a height field, light from overhead (like the office
## tubes). Returns [diffuse, side rim]; the rim is symmetric and faint.
static func _shade(h: PackedFloat32Array, scale: float = 1.0, L := Vector3(0.0, -0.78, 0.62)) -> Array:
	L = L.normalized()
	var d := PackedFloat32Array(); d.resize(S * S)
	var r := PackedFloat32Array(); r.resize(S * S)
	for y in S:
		for x in S:
			var i := y * S + x
			var gx: float
			var gy: float
			if x == 0: gx = h[i + 1] - h[i]
			elif x == S - 1: gx = h[i] - h[i - 1]
			else: gx = (h[i + 1] - h[i - 1]) * 0.5
			if y == 0: gy = h[i + S] - h[i]
			elif y == S - 1: gy = h[i] - h[i - S]
			else: gy = (h[i + S] - h[i - S]) * 0.5
			var n := Vector3(-gx * 6.0 * scale, -gy * 6.0 * scale, 1.0).normalized()
			d[i] = clampf(n.dot(L), 0.0, 1.0)
			r[i] = pow(absf(n.x), 3) * 0.08
	return [d, r]


func _quantize(val: PackedFloat32Array, pal: PackedVector3Array, noise: float, dither: float) -> PackedVector3Array:
	var n := pal.size()
	var out := PackedVector3Array(); out.resize(S * S)
	for y in S:
		for x in S:
			var i := y * S + x
			var v: float = clampf(val[i], 0.0, 1.0) * (n - 1) + (BAYER[y % 4][x % 4] / 16.0 - 0.5) * dither
			if noise > 0.0:
				v += N.randfn(0.0, noise * n)
			out[i] = pal[clampi(roundi(v), 0, n - 1)]
	return out


## A few tones picked from a full ramp, for flat, poster-like areas.
static func _flat(full: PackedVector3Array, picks: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in picks:
		out.append(full[i])
	return out


func _field(f: Callable) -> PackedFloat32Array:
	var out := PackedFloat32Array(); out.resize(S * S)
	for y in S:
		for x in S:
			out[y * S + x] = f.call(float(x), float(y))
	return out


func _mask(f: Callable) -> PackedByteArray:
	var out := PackedByteArray(); out.resize(S * S)
	for y in S:
		for x in S:
			out[y * S + x] = 1 if f.call(float(x), float(y)) else 0
	return out


func _poly(points: Array) -> PackedByteArray:
	var poly := PackedVector2Array()
	for p in points:
		poly.append(Vector2(p[0], p[1]))
	return _mask(func(x, y): return Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), poly))


func _paint(mask: PackedByteArray, cols: PackedVector3Array) -> void:
	for i in S * S:
		if mask[i]:
			img[i] = cols[i]


func _paint_c(mask: PackedByteArray, col: Vector3) -> void:
	for i in S * S:
		if mask[i]:
			img[i] = col


func _px(x: float, y: float) -> int:
	var xi := int(x); var yi := int(y)
	if xi < 0 or yi < 0 or xi >= S or yi >= S:
		return -1
	return yi * S + xi


func _put(x: float, y: float, col: Vector3) -> void:
	var i := _px(x, y)
	if i >= 0: img[i] = col


func _mul(x: float, y: float, k: float) -> void:
	var i := _px(x, y)
	if i >= 0: img[i] = img[i] * k


func _mix(x: float, y: float, col: Vector3, keep: float) -> void:
	var i := _px(x, y)
	if i >= 0: img[i] = img[i] * keep + col * (1.0 - keep)


# ---------------------------------------------------------------- build

var skin: PackedVector3Array        # full ramp, used for small details
var skin_flat: PackedVector3Array   # 4 tones for the face and neck planes
var hair: PackedVector3Array        # full ramp: hair keeps its detail
var cloth: PackedVector3Array
var cloth_flat: PackedVector3Array  # 3 tones for clothes
var cx: float; var top: float; var chin: float; var rx: float; var jaw: float
var cheek_y := 48.0
var yaw: float


func _hw_row(y: float) -> float:
	if y < cheek_y:
		var t := clampf((cheek_y - y) / (cheek_y - top), 0.0, 1.0)
		return rx * pow(clampf(1.0 - pow(t, 2.15), 0.0, 1.0), 1.0 / 2.15)
	var t2 := clampf((y - cheek_y) / (chin - cheek_y), 0.0, 1.0)
	var low := rx * (1.0 - (1.0 - jaw) * pow(t2, 1.4))
	if t2 > 0.66:
		low *= pow(clampf(1.0 - pow((t2 - 0.66) / 0.34, 2), 0.0, 1.0), 0.38)
	return low


func _dome(y: float, extra: float, lift: float) -> float:
	var t0 := top - lift
	var yy := maxf(y, t0)
	var t := clampf((cheek_y - yy) / (cheek_y - t0), 0.0, 1.0)
	return (rx + extra) * pow(clampf(1.0 - pow(t, 2.6), 0.0, 1.0), 1.0 / 2.6)


func _hair_tex(mask: PackedByteArray, cxh: float, cyh: float, rr: float, curl: bool = false) -> PackedVector3Array:
	var px_ := PackedFloat32Array(); var py_ := PackedFloat32Array(); var r_ := PackedFloat32Array()
	if curl:
		for k in 220:
			px_.append(N.randf_range(cxh - rr - 4, cxh + rr + 4))
			py_.append(N.randf_range(cyh - rr - 4, cyh + rr + 4))
			r_.append(N.randf_range(1.8, 3.0))
	var hh := PackedFloat32Array(); hh.resize(S * S)
	for y in S:
		for x in S:
			var i := y * S + x
			var ax := (x - cxh) / rr; var ay := (y - cyh) / rr
			var hz := sqrt(clampf(1.0 - ax * ax - (ay * 0.8) * (ay * 0.8), 0.02, 1.0))
			if curl:
				if not mask[i]:
					hh[i] = hz * 2.2
					continue
				var best := 99.0
				for k in px_.size():
					var dx := x - px_[k]; var dy := y - py_[k]
					if absf(dx) > 3.0 or absf(dy) > 3.0: continue
					best = minf(best, sqrt(dx * dx + dy * dy) / r_[k])
				hh[i] = hz * 2.2 + sqrt(clampf(1.0 - best, 0.0, 1.0)) * 0.9
			else:
				var ang := atan2(x - cxh, y - cyh + rr * 1.2)
				var lock := ang * rr * 1.1 / 3.2 + 0.6 * sin(y * 0.18 + x * 0.05)
				var k := floorf(lock)
				var frac := lock - k
				var jitter := fposmod(sin(k * 12.9898) * 43758.5453, 1.0)
				hh[i] = hz * 2.2 + sin(frac * PI) * (0.45 + 0.3 * jitter)
	var sh := _shade(hh)
	var val := PackedFloat32Array(); val.resize(S * S)
	for y in S:
		for x in S:
			var i := y * S + x
			var v: float = 0.06 + pow(sh[0][i], 1.2) + sh[1][i] * 0.35
			v += 0.12 * exp(-pow((y - (cyh - rr * 0.45)) / 3.0, 2))
			val[i] = v
	return _quantize(val, hair, 0.008, 0.25)


func _build(seed: int, role: String, traits: Dictionary) -> Image:
	tr = traits
	R.seed = seed
	N.seed = seed * 7919 + 17
	img.resize(S * S)

	var sex: String = _t("sex", _pick(["m", "m", "m", "f"]))
	var age: String = _t("age", _pick(["young", "young", "adult", "adult", "old"]))
	var mood: String = _t("mood", "normal")
	var flaws: Array = _t("flaws", [])
	var alcoholic := "alcoholic" in flaws
	var skin_hex: String = _t("skin", _pick(SKINS))
	var light_skin: bool = SKINS.find(skin_hex) in [0, 1, 2]
	var dark_skin: bool = SKINS.find(skin_hex) >= 4
	var hair_pool: Array = GREYS if age == "old" else HAIRS + ([RED_HAIR] if SKINS.find(skin_hex) in [0, 1] else [])
	var hair_hex: String = _t("hair_color", _pick(hair_pool))
	var style: String
	var facial: String
	if sex == "m":
		style = _t("hair", _pick(["short", "short", "buzz", "bald", "afro", "cornrows", "messy", "slick"]))
		facial = _t("facial", _pick(["none", "none", "stubble", "stubble", "beard", "goatee", "moustache"]))
	else:
		style = _t("hair", _pick(["long", "long", "bun", "afro", "ponytail", "braids"]))
		facial = "none"
	if age == "young" and facial == "beard": facial = "stubble"
	var outfit: String = _t("outfit", _pick(["shirt_tie", "shirt_tie", "jacket", "shirt"] if role == "staff"
		else ["hoodie", "tee", "jacket", "tee", "hoodie", "tracktop"]))
	var cloth_hex: String = _t("cloth", _pick(CLOTHS))
	var hat: String = _t("hat", _pick(["none", "none", "none", "none", "none", "beanie", "cap"]) if role == "suspect" else "none")
	if style in ["afro", "bun"]: hat = "none"
	var glasses: bool = _t("glasses", R.randf() < (0.22 if role == "staff" else 0.08))
	var scar: bool = _t("scar", role == "suspect" and R.randf() < 0.25)
	var chain: bool = _t("chain", role == "suspect" and outfit != "hoodie" and R.randf() < 0.4)
	var earring: bool = _t("earring", R.randf() < 0.2)

	skin = _ramp(skin_hex, 7, 0.4 if SKINS.find(skin_hex) >= 4 else 0.3, 1.4 if SKINS.find(skin_hex) >= 4 else 1.12, -0.025, 0.01, 1.1)
	var flush := _ramp("#c0605a", 7)
	hair = _ramp(hair_hex, 7, 0.25, 1.2 if hair_hex in GREYS else 1.6)
	cloth = _ramp(cloth_hex, 6, 0.3, 1.5)
	skin_flat = _flat(skin, [1, 3, 5, 6])
	cloth_flat = _flat(cloth, [1, 3, 4])

	# ---------------- geometry
	yaw = R.randf_range(-0.22, 0.22)
	cx = 48.0 + R.randf_range(-1, 1)
	top = R.randf_range(18, 21)
	chin = R.randf_range(70, 73) if sex == "m" else R.randf_range(68, 71)
	rx = R.randf_range(17.0, 19.5) if sex == "m" else R.randf_range(16.0, 17.8)
	jaw = R.randf_range(0.72, 0.88) if sex == "m" else R.randf_range(0.62, 0.74)
	var fx := cx + yaw * rx * 0.55
	var eye_y := R.randf_range(43.5, 45.5)
	var eye_sp := R.randf_range(7.2, 8.4)
	var nose_y := eye_y + R.randf_range(12.0, 14.0)
	var nose_w := R.randf_range(3.4, 4.6) + (0.8 if dark_skin else 0.0)
	var mouth_y := nose_y + R.randf_range(4.8, 5.8)
	var mouth_w := R.randf_range(4.5, 6.2)
	var lip_full := R.randf_range(0.7, 1.3) + (0.3 if dark_skin else 0.0) + (0.2 if sex == "f" else 0.0)
	var eL := fx - eye_sp * (1.0 - yaw * 0.25)
	var eR := fx + eye_sp * (1.0 + yaw * 0.25)

	var left_w := PackedFloat32Array(); var right_w := PackedFloat32Array()
	for y in S:
		var w := _hw_row(y)
		left_w.append(w * (1.0 - yaw * 0.25)); right_w.append(w * (1.0 + yaw * 0.25))
	var face_mask := _mask(func(x, y):
		var dx: float = x - cx
		if y < top or y > chin: return false
		return (-dx <= left_w[int(y)]) if dx < 0 else (dx <= right_w[int(y)]))

	# ---------------- height field
	var fold := 0.03 + (0.05 if age == "old" else 0.0) + (0.02 if mood == "tired" else 0.0)
	var h := _field(func(x, y):
		var i := int(y) * S + int(x)
		if not face_mask[i]: return 0.0
		var dx: float = x - cx
		var wrow: float = (left_w[int(y)] if dx < 0 else right_w[int(y)]) + 0.001
		var nx := clampf(dx / wrow, -1, 1)
		var vy := clampf((y - (top + chin) / 2.0) / ((chin - top) / 2.0), -1, 1)
		var v := sqrt(clampf(1 - nx * nx, 0, 1)) * sqrt(clampf(1 - vy * vy * 0.6, 0, 1))
		v += _gauss(x, y, fx, eye_y - 4.5, 11, 2.2, 0.14)
		v -= _gauss(x, y, eL, eye_y + 0.5, 3.8, 2.8, 0.26) + _gauss(x, y, eR, eye_y + 0.5, 3.8, 2.8, 0.26)
		v += _gauss(x, y, eL - 3, eye_y + 7, 4.5, 3.2, 0.12) + _gauss(x, y, eR + 3, eye_y + 7, 4.5, 3.2, 0.12)
		if y < nose_y + 1:
			v += exp(-pow((x - fx - yaw * 2) / 1.6, 2)) * pow(clampf((y - eye_y) / (nose_y - eye_y), 0, 1), 0.8) * 0.42
		v += _gauss(x, y, fx + yaw * 2.5, nose_y - 1.4, nose_w * 0.7, 2.2, 0.30)
		v += _gauss(x, y, fx - nose_w * 0.85, nose_y - 0.3, 1.7, 1.5, 0.14) + _gauss(x, y, fx + nose_w * 0.85, nose_y - 0.3, 1.7, 1.5, 0.14)
		v -= _gauss(x, y, fx, nose_y + 2.3, 1.2, 1.2, 0.06)
		v += _gauss(x, y, fx, mouth_y - 0.8, mouth_w * 0.8, 1.0 * lip_full, 0.05)
		v += _gauss(x, y, fx, mouth_y + 1.6, mouth_w * 0.7, 1.4 * lip_full, 0.09)
		v -= _gauss(x, y, fx, mouth_y + 3.8, 3.5, 1.0, 0.05)
		v += _gauss(x, y, fx, chin - 4, 4.5, 3.0, 0.08)
		v -= _gauss(x, y, fx - (nose_w + 2.5), nose_y + 2.5, 1.0, 3.5, fold) + _gauss(x, y, fx + (nose_w + 2.5), nose_y + 2.5, 1.0, 3.5, fold)
		v -= _gauss(x, y, cx - rx + 2, eye_y - 3, 2.5, 4, 0.04) + _gauss(x, y, cx + rx - 2, eye_y - 3, 2.5, 4, 0.04)
		return v)
	var sh := _shade(h)
	var light := _field(func(x, y):
		var i := int(y) * S + int(x)
		var v := 0.08 + pow(clampf(sh[0][i], 0, 1), 1.35)
		v -= _gauss(x, y, eL, eye_y - 0.5, 4.2, 2.6, 0.3) + _gauss(x, y, eR, eye_y - 0.5, 4.2, 2.6, 0.3)   # brow shades the eyes
		v -= _gauss(x, y, eL - 3.5, eye_y + 12, 2.6, 2.0, 0.07) + _gauss(x, y, eR + 3.5, eye_y + 12, 2.6, 2.0, 0.07)
		v -= _gauss(x, y, fx - nose_w * 0.6 - 0.8, nose_y - 3, 1.2, 4, 0.08) + _gauss(x, y, fx + nose_w * 0.6 + 0.8, nose_y - 3, 1.2, 4, 0.08)
		v -= pow(absf(x - cx) / rx, 3) * 0.1
		v -= _gauss(x, y, fx, nose_y + 2.0, 3.0, 1.5, 0.45)   # nose shadow straight down
		v -= _gauss(x, y, fx, mouth_y + 3.8, 3.6, 1.2, 0.26)
		v -= clampf((y - (chin - 5)) / 4.0, 0, 1) * 0.36
		v += sh[1][i] * 0.6
		return v)
	for i in S * S:   # flatten: pull the light toward the middle so most of the face is one tone
		light[i] = 0.62 + (light[i] - 0.62) * 0.8
	var face_rgb := _quantize(light, skin_flat, 0.0, 0.0)
	if alcoholic:
		var fr := _quantize(light, _flat(flush, [1, 3, 5, 6]), 0.0, 0.0)
		for y in S:
			for x in S:
				var i := y * S + x
				var fl := _gauss(x, y, eL - 2, eye_y + 6, 3.5, 2.5) + _gauss(x, y, eR + 2, eye_y + 6, 3.5, 2.5) \
					+ _gauss(x, y, fx + yaw * 2.5, nose_y - 1.5, 2.6, 2.6) * 1.4
				var a := 0.6 if fl > 0.45 else 0.0
				face_rgb[i] = face_rgb[i] * (1 - a) + fr[i] * a

	# ---------------- background
	for y in S:
		for x in S:
			var i := y * S + x
			if role == "staff":
				var v := clampf(1.0 - Vector2(x - 44, y - 40).length() / 70.0, 0, 1)
				img[i] = Vector3(14, 22, 40) * (1 - v) + Vector3(28, 44, 74) * v
			else:
				var v := clampf(1.0 - Vector2(x - 48, y - 40).length() / 80.0, 0, 1)
				img[i] = Vector3(52, 60, 78) * (0.7 + 0.5 * v)
				if y >= 6 and (y - 6) % 10 == 0:
					img[i] = Vector3(190, 198, 220) if x < 6 else img[i] * 0.6 + Vector3(150, 160, 185) * 0.4

	# ---------------- back hair
	if style in ["long", "braids"]:
		var m := PackedByteArray(); m.resize(S * S)
		for y in range(int(top) - 4, 92 if style == "long" else 94):
			var t_ := clampf((cheek_y - y) / (cheek_y - top + 4), 0, 1)
			var w := (rx + 5) * pow(1 - pow(t_, 2.6), 1 / 2.6) + maxf(0, (y - 62) * 0.25)
			if y > 82: w -= (y - 82) * 1.0
			for x in range(int(cx - w), int(cx + w) + 1):
				if x >= 0 and x < S and y >= 0 and y < S: m[y * S + x] = 1
		var tex := _hair_tex(m, cx, 50, 40)
		if style == "braids":
			for i in S * S:
				if (i % S / 3) % 2 == 0: tex[i] = tex[i] * 0.75
		_paint(m, tex)
	if style == "afro":
		var ar := rx + 8.5
		var m := _mask(func(x, y):
			var d: float = pow((x - cx) / ar, 2) + pow((y - (top + 11)) / (ar * 0.95), 2)
			return d < 1 and not (d > 0.85 and N.randf() < 0.25))
		_paint(m, _hair_tex(m, cx, top + 11, ar, true))

	# ---------------- neck, shoulders, clothes
	var neck_w := 7.5 if sex == "m" else 5.8
	var neck := _mask(func(x, y): return absf(x - cx - yaw * 2) < neck_w and y > chin - 10 and y < 88)
	var nl := _field(func(x, y):
		if y <= chin: return 0.35
		var v: float = 0.5 - pow(absf(x - cx) / neck_w, 2) * 0.15
		if y > chin - 2: v -= clampf(1 - (y - chin) / 6.0, 0, 1) * 0.35
		return v)
	_paint(neck, _quantize(nl, skin_flat, 0.0, 0.0))

	var sh_y := 80.0 + (1.0 if sex == "f" else 0.0)
	var shoulder_w := 30.0 if sex == "m" else 25.0
	var prof := PackedFloat32Array(); prof.resize(S)
	var body := PackedByteArray(); body.resize(S * S)
	for y in range(int(sh_y) - 4, S):
		var t := (y - (sh_y - 4)) / 12.0
		var w := neck_w + 4 + (shoulder_w + 12 - neck_w - 4) * pow(minf(1.0, t), 0.55)
		prof[y] = w
		for x in range(maxi(0, int(cx - w)), mini(S, int(cx + w) + 1)):
			body[y * S + x] = 1
	var bh := _field(func(x, y):
		var bx: float = (x - cx) / (prof[int(y)] + 0.001)
		var v := sqrt(clampf(1 - bx * bx, 0, 1)) * 1.2 + 0.012 * sin(x * 0.35 + y * 0.15)
		v += clampf((sh_y + 2 - y) / 6.0, 0, 1) * 0.6
		return v * 1.6)
	var bsh := _shade(bh)
	var bodyval := _field(func(x, y):
		var i := int(y) * S + int(x)
		return 0.15 + bsh[0][i] * 0.8 + bsh[1][i] * 0.3)
	_paint(body, _quantize(bodyval, cloth_flat, 0.0, 0.0))

	if outfit in ["shirt_tie", "shirt", "jacket"]:
		var shirt := _ramp("#dcdfe6", 6, 0.35, 1.15) if outfit != "shirt" else _ramp(_pick(["#d8dce4", "#9ab0cc", "#c8b89a"]), 6, 0.35, 1.2)
		var v: PackedByteArray
		if outfit == "shirt":
			v = body
		elif outfit == "shirt_tie":
			v = _poly([[cx - 9, sh_y - 5], [cx + 9, sh_y - 5], [cx + 2, S], [cx - 2, S]])
		else:
			v = _poly([[cx - 9, sh_y - 5], [cx + 9, sh_y - 5], [cx + 4, S], [cx - 4, S]])
		var m := PackedByteArray(); m.resize(S * S)
		for i in S * S:
			m[i] = 1 if v[i] and (body[i] or (neck[i] and i / S > chin + 4)) else 0
		var sv := _field(func(x, y): return 0.5 - absf(x - cx) / 40.0 + clampf((sh_y - y) / 6.0, 0, 1) * 0.25 - clampf((y - sh_y) / 30.0, 0, 1) * 0.15)
		_paint(m, _quantize(sv, _flat(shirt, [1, 3, 5]), 0.0, 0.0))
		for side in [-1, 1]:
			var cm := _poly([[cx + side * 1, sh_y - 1], [cx + side * 8, sh_y - 7], [cx + side * 10, sh_y - 3], [cx + side * 4, sh_y + 4]])
			var flat := _field(func(_x, _y): return 0.75 if side < 0 else 0.45)
			_paint(cm, _quantize(flat, _flat(shirt, [1, 3, 5]), 0.0, 0.0))
		if outfit == "shirt_tie":
			var tie := _ramp(_pick(["#7a1e2c", "#1e3270", "#2a4a34", "#5a4020", "#3a3a3a"]), 5, 0.4, 1.3)
			var loose := mood == "tired" or alcoholic
			var off := 1.5 if loose else 0.0
			var knot := _poly([[cx - 2.5 + off, sh_y - 2], [cx + 2.5 + off, sh_y - 2], [cx + 1.5 + off, sh_y + 2], [cx - 1.5 + off, sh_y + 2]])
			var blade := _poly([[cx - 1.5 + off, sh_y + 2], [cx + 1.5 + off, sh_y + 2], [cx + 3.5 + off, S], [cx - 3.5 + off, S]])
			for i in S * S: knot[i] = knot[i] | blade[i]
			_paint(knot, _quantize(_field(func(x, _y): return 0.55 - absf(x - cx - off) / 8.0), _flat(tie, [1, 2, 3]), 0.0, 0.0))
			if loose:
				_paint_c(_poly([[cx - 2, sh_y - 5], [cx + 1, sh_y - 5], [cx, sh_y - 1]]), skin[3])
	elif outfit == "hoodie":
		var hood := _mask(func(x, y):
			if y < sh_y - 9 or y >= sh_y + 6: return false
			var w: float = neck_w + 9 - maxf(0, y - sh_y) * 0.3
			if absf(x - cx) > w: return false
			return not (absf(x - cx) < neck_w + 0.5) or y > sh_y + 1)
		_paint(hood, _quantize(_field(func(x, _y): return 0.5 - absf(x - cx) / 40.0 + 0.15 * sin((x - cx) * 0.6)), cloth_flat, 0.0, 0.0))
		for s_ in [-4, 4]:
			_paint_c(_mask(func(x, y): return absf(x - cx - s_) < 0.6 and y > sh_y + 4 and y < sh_y + 14 + absi(s_) % 3), cloth[cloth.size() - 1])
	elif outfit == "tee":
		var m := _mask(func(x, y):
			var d := Vector2((x - cx) / (neck_w + 2.5), (y - (sh_y - 4)) / 4.0).length()
			return d < 1.15 and d > 0.8 and y > sh_y - 4)
		for i in S * S: m[i] = m[i] & body[i]
		_paint_c(m, cloth[1])
	elif outfit == "tracktop":
		_paint_c(_mask(func(x, y): return body[int(y) * S + int(x)] and absf(absf(x - cx) - (prof[int(y)] - 4)) < 1.2 and y > sh_y), Vector3(225, 225, 232))
		_paint_c(_mask(func(x, y): return absf(x - cx) < 0.6 and y > sh_y - 4), Vector3(170, 170, 180))
		var collar := _mask(func(x, y): return absf(x - cx) < neck_w + 2 and y > sh_y - 7 and y < sh_y - 2 and not absf(x - cx) < 1)
		_paint(collar, _quantize(_field(func(x, _y): return 0.55 - absf(x - cx) / 30.0), cloth_flat, 0.0, 0.0))
	if outfit == "jacket":
		for side in [-1, 1]:
			var lap := _poly([[cx + side * 3, sh_y + 3], [cx + side * 11, sh_y - 3], [cx + side * 20, S], [cx + side * 7, S]])
			for i in S * S: lap[i] = lap[i] & body[i]
			_paint(lap, _quantize(_field(func(_x, _y): return 0.4), cloth_flat, 0.0, 0.0))
	if chain:
		var gold := _ramp("#d8a838", 5, 0.4, 1.4)
		for k in 40:
			var t := -1.0 + 2.0 * k / 39.0
			var x := cx + t * (neck_w + 3); var y := sh_y - 3 + (1 - t * t) * 7
			_put(x, y, (gold[3] if t < 0 else gold[1]) if int(x * 2) % 2 else gold[2])
		for y in range(int(sh_y + 5), int(sh_y + 7)):
			for x in range(int(cx) - 1, int(cx) + 1):
				_put(x, y, gold[4])

	# ---------------- ears
	for side in [-1, 1]:
		if (side < 0 and yaw > 0.15) or (side > 0 and yaw < -0.15): continue
		var w: float = (left_w if side < 0 else right_w)[int(eye_y + 4)]
		var ex: float = cx + side * (w + 0.5)
		var em := _mask(func(x, y): return pow(absf((x - ex) / 2.6), 2) + pow((y - (eye_y + 5)) / 5.5, 2) < 1 and not face_mask[int(y) * S + int(x)])
		var ev := _field(func(x, y): return 0.5 - clampf((y - eye_y) / 14.0, 0, 1) * 0.2 - _gauss(x, y, ex, eye_y + 5, 1, 2, 0.25))
		_paint(em, _quantize(ev, skin_flat, 0.0, 0.0))
		if earring and side < 0:
			_put(ex, eye_y + 10, Vector3(255, 225, 130)); _put(ex, eye_y + 11, Vector3(190, 150, 60))

	# ---------------- face
	_paint(face_mask, face_rgb)

	# ---------------- facial hair
	var jaw_region := func(y0: float) -> PackedByteArray:
		return _mask(func(x, y): return face_mask[int(y) * S + int(x)] and y > y0 and not (absf(x - fx) < nose_w + 3.5 and y < mouth_y - 1.5))
	if facial == "stubble":
		var m: PackedByteArray = jaw_region.call(nose_y + 1)
		for y in S:
			for x in S:
				var i := y * S + x
				var lip := absf(x - fx) < mouth_w + 0.5 and absf(y - mouth_y - 0.8) < 1.6
				var top_lip := face_mask[i] and absf(x - fx) < mouth_w + 1 and absf(y - mouth_y + 1.8) < 0.8
				if ((m[i] and not lip) or top_lip) and N.randf() < 0.5:
					img[i] = img[i] * 0.6 + hair[1] * 0.4
	elif facial == "beard":
		var m: PackedByteArray = jaw_region.call(nose_y - 1)
		for y in S:
			for x in S:
				var i := y * S + x
				var on := m[i] == 1 or (face_mask[i] and absf(x - fx) < mouth_w + 1.5 and absf(y - mouth_y + 1.8) < 1.2)
				if absf(x - fx) < mouth_w - 0.5 and absf(y - mouth_y - 0.8) < 1.3: on = false
				if y > chin and y < chin + 3 and absf(x - fx) < 8: on = true
				m[i] = 1 if on else 0
		_paint(m, _hair_tex(m, fx, mouth_y, 18, true))
	elif facial in ["goatee", "moustache"]:
		var mm := _mask(func(x, y):
			var mt := clampf(absf(x - fx) / (mouth_w + 0.5), 0, 1)
			return face_mask[int(y) * S + int(x)] and mt < 1 and y > mouth_y - 3 + mt * 1.2 and y < mouth_y - 0.3 + mt * 1.5)
		_paint(mm, _quantize(_field(func(x, _y): return 0.4 - absf(x - fx) / 20.0 + N.randfn(0, 0.06)), hair, 0.02, 0.5))
		if facial == "goatee":
			var gm := _mask(func(x, y):
				var gw := 3.2 - clampf((y - mouth_y - 2.5) / 12.0, 0, 1) * 1.2
				return (face_mask[int(y) * S + int(x)] and absf(x - fx) < gw and y > mouth_y + 2.5) or (absf(x - fx) < 2 and y >= chin and y < chin + 1.5))
			_paint(gm, _quantize(_field(func(x, _y): return 0.35 - absf(x - fx) / 16.0 + N.randfn(0, 0.06)), hair, 0.02, 0.5))

	# ---------------- nose details
	var nx_ := fx + yaw * 2.5
	var ny_ := roundi(nose_y)
	for side in [-1, 1]:
		var xn := roundi(nx_ + side * nose_w * 0.5)
		_put(xn, ny_ + 1, skin[0] * 0.9)
		_put(xn + side, ny_ + 1, skin[1])
		for k in 4:
			_mul(roundi(nx_ + side * (nose_w * 0.95 + 0.6 - absf(k - 1.5) * 0.35)), ny_ - 2 + k, 0.72)
	for x in range(roundi(nx_ - nose_w * 0.4), roundi(nx_ + nose_w * 0.4) + 1):
		_mul(x, ny_ + 1, 0.82)
	for y in range(int(eye_y + 2), ny_ - 1):
		var tt := (y - eye_y) / (nose_y - eye_y)
		var i := _px(roundi(nx_), y)
		if i >= 0 and tt > 0.3: img[i] = img[i] * 0.8 + skin[skin.size() - 2] * 0.2
		_mul(roundi(nx_ - 1.4 - tt * nose_w * 0.3), y, 0.9)
		_mul(roundi(nx_ + 1.4 + tt * nose_w * 0.3), y, 0.9)
	_put(roundi(nx_), ny_ - 3, skin[skin.size() - 1])
	_put(roundi(nx_), ny_ - 2, skin[skin.size() - 2])

	# ---------------- eyes
	var pool: Array = (DARK_EYES + DARK_EYES + DARK_EYES + LIGHT_EYES) if light_skin \
		else (DARK_EYES + DARK_EYES + DARK_EYES + DARK_EYES + DARK_EYES + DARK_EYES + LIGHT_EYES.slice(4, 6))
	var iris := _ramp(_t("eyes", _pick(pool)), 4, 0.5, 1.45)
	var white := Vector3(228, 196, 186) if alcoholic else Vector3(224, 218, 206)
	var lid := 0.6 if (mood == "tired" or alcoholic) else 0.0
	var brow_col: Vector3 = hair[2] if hair_hex in GREYS else hair[0]
	for e in 2:
		var ex: float = eL if e == 0 else eR
		var far := (e == 0 and yaw > 0) or (e == 1 and yaw < 0)
		var ew := 3.9 * ((1 - absf(yaw) * 0.5) if far else 1.0)
		var eh := 2.1 if sex == "m" else 2.4
		var ix := ex + yaw * 1.5
		for y in S:
			for x in S:
				var i := y * S + x
				if pow((x + 0.5 - ex) / ew, 2) + pow((y + 0.5 - eye_y) / eh, 2) >= 1: continue
				var wsh := clampf((y + 0.5 - (eye_y - eh)) / (2 * eh), 0, 1)
				img[i] = white * (0.62 + 0.3 * wsh) + img[i] * 0.08
				if pow((x + 0.5 - ix) / 1.7, 2) + pow((y + 0.5 - eye_y - 0.2) / 2.0, 2) < 1:
					img[i] = iris[1]
					if y + 0.5 > eye_y + 0.3: img[i] = iris[2]
					if y + 0.5 > eye_y + 1.0 and x + 0.5 < ix: img[i] = iris[3]
				if pow((x + 0.5 - ix) / 0.8, 2) + pow((y + 0.5 - eye_y) / 0.9, 2) < 1:
					img[i] = Vector3(12, 8, 8)
		for x in range(int(ex - ew - 0.5), int(ex + ew + 1.5)):
			var t := (x + 0.5 - ex) / (ew + 0.5)
			if absf(t) > 1: continue
			var y := roundi(eye_y - eh * sqrt(maxf(0, 1 - t * t)) + lid * (1 - absf(t)))
			_put(x, y, skin[0] * 0.55)
			if absf(t) < 0.75: _put(x, y - 1, skin[0] * 0.8)
			if lid > 0: _put(x, y + 1, skin[3])
			_mul(x, y - 3, 0.82)
		_put(roundi(ix - 0.8), roundi(eye_y - 0.8), Vector3(250, 250, 245))
		for x in range(int(ex - ew + 0.5), int(ex + ew + 0.5)):
			var yb := roundi(eye_y + eh + 0.4)
			_mul(x, yb, 0.9)
			if mood == "tired":
				var i := _px(x, yb + 1)
				if i >= 0: img[i] = img[i] * 0.72 + Vector3(60, 40, 70) * 0.1
				_mul(x, yb + 2, 0.86)
		var bthick := 1.6 if sex == "m" else 1.0
		var side := -1 if e == 0 else 1
		for k in 10:
			var t := k / 9.0
			var x := ex - side * 3.5 + side * t * 8
			var y := eye_y - 4.2 - sin(t * PI * 0.9) * 1.6
			if mood == "angry": y += (1 - t) * 2.2 - 0.6
			if mood == "tired": y -= (1 - t) * 1.2 - 0.6
			if mood == "smug" and side > 0: y -= 1.2
			for dy in ceili(bthick * (1.2 - t * 0.6)):
				_mix(roundi(x), roundi(y + dy), brow_col, 0.35)

	# ---------------- mouth
	var lip_base := _ramp(skin_hex, 7)[3] * 0.62 + Vector3(168, 70, 78) * (0.38 if sex == "f" else 0.22)
	var lipR := _ramp(Color(lip_base.x / 255.0, lip_base.y / 255.0, lip_base.z / 255.0).to_html(false), 5, 0.45, 1.35)
	var up_h := 1.0 + 0.6 * lip_full
	var lo_h := 1.4 + 0.9 * lip_full
	for x in range(int(fx - mouth_w) - 1, int(fx + mouth_w) + 2):
		var t := (x + 0.5 - fx) / mouth_w
		if absf(t) > 1.15: continue
		var dy := 0.0
		if mood in ["angry", "tired"]: dy = t * t * 1.3
		if mood == "smug": dy = -pow(maxf(0, t), 2) * 1.4
		var yl := mouth_y + dy
		var taper := maxf(0.0, 1 - pow(absf(t), 2.2))
		var bow := 0.5 * exp(-pow((absf(t) - 0.28) / 0.16, 2)) - 0.35 * exp(-pow(t / 0.12, 2))
		var utop := yl - up_h * taper - bow * taper
		for y in range(floori(utop), roundi(yl)):
			_put(x, y, lipR[0] if absf(t) > 0.7 else lipR[1])   # upper lip faces down: in shade
		if taper > 0.2:
			var i := _px(x, floori(utop) - 1)
			if i >= 0: img[i] = img[i] * 0.9 + Vector3.ONE * 12
		var lbot := yl + lo_h * taper
		for y in range(roundi(yl) + 1, ceili(lbot) + 1):
			var k := 3 if absf(t) < 0.6 else 2
			if y == roundi(yl) + 1: k -= 1
			_put(x, y, lipR[clampi(k, 0, 4)])
		if absf(t) < 0.3 and lo_h * taper > 1.6:
			_put(x, roundi(yl) + 2, lipR[4])
		if taper > 0.1: _mul(x, ceili(lbot) + 1, 0.8)
		if absf(t) < 1.0: _put(x, roundi(yl), lipR[0] * 0.6)
		else: _mul(x, roundi(yl), 0.7)
	for side in [-1, 1]:
		var yc := mouth_y + (1.3 if mood in ["angry", "tired"] else (-1.4 if mood == "smug" and side > 0 else 0.0))
		_mul(roundi(fx + side * (mouth_w + 1)), roundi(yc), 0.6)

	# ---------------- top hair
	var hairline := top + R.randf_range(6.5, 9.5)
	if style in ["short", "messy", "slick", "long", "bun", "ponytail", "braids"]:
		var lift := 5.0 if style == "messy" else 4.0
		var short := style in ["short", "slick", "messy"]
		var side_lo := eye_y + (2.0 if short else 30.0)
		var part := fx - 3
		var m := _mask(func(x, y):
			var ax: float = absf(x - cx)
			var dm := _dome(y, 2.2, lift)
			var on: bool = ax <= dm and y >= top - lift and y <= hairline + 2 * ax / rx
			if short:
				on = on or (ax > _hw_row(y) - 2.0 and ax <= _dome(y, 2.5, lift) and y < side_lo and y > top)
			else:
				var inset := 1.5 if y < eye_y - 3 else 0.0
				on = on or (ax > _hw_row(y) - inset and ax <= _dome(y, 3.0, lift) and y < minf(side_lo, chin - 6) and y > top)
				var curtain: bool = y < minf(hairline + 3, eye_y - 5) - absf(x - part) * 0.5 and ax <= dm and y >= top - lift
				on = on or (curtain and absf(x - part) > 2.5)
			if style == "messy" and y < top - 2 and N.randf() < 0.35: on = false
			return on)
		_paint(m, _hair_tex(m, cx - 4, top + 8, rx + 6))
		if style == "bun":
			var bm := _mask(func(x, y): return pow((x - cx) / 6.5, 2) + pow((y - (top - 5)) / 5.0, 2) < 1)
			_paint(bm, _hair_tex(bm, cx - 2, top - 6, 7, true))
		if style == "ponytail":
			var pm := _poly([[cx + rx, top + 6], [cx + rx + 4, top + 8], [cx + rx + 3, top + 36], [cx + rx, top + 30]])
			_paint(pm, _hair_tex(pm, cx + rx, top + 18, 12))
	elif style in ["buzz", "cornrows"]:
		var m := _mask(func(x, y):
			var ax: float = absf(x - cx)
			var dm := _dome(y, 0.8, 1)
			return (ax <= dm and y >= top - 1 and y <= hairline - 1 + 1.5 * ax / rx) or (ax > _hw_row(y) - 1.5 and ax <= dm and y < eye_y and y > top))
		var tex := _hair_tex(m, cx - 4, top + 8, rx + 4)
		for y in S:
			for x in S:
				var i := y * S + x
				if not m[i]: continue
				if style == "buzz":
					if N.randf() >= 0.55: tex[i] = img[i] * 0.55 + tex[i] * 0.45
				else:
					tex[i] = tex[i] * (0.55 if absf(fposmod(x - cx, 4.0) - 2) < 0.8 else 1.08)
				tex[i] = tex[i].clamp(Vector3.ZERO, Vector3.ONE * 255)
		_paint(m, tex)
	elif style == "afro":
		var m := _mask(func(x, y): return absf(x - cx) <= _dome(y, 2, 2) and y >= top - 2 and y <= hairline - 1 + 1.2 * absf(x - cx) / rx)
		_paint(m, _hair_tex(m, cx, top + 11, rx + 8.5, true))
	elif style == "bald":
		for y in S:
			for x in S:
				var i := y * S + x
				if face_mask[i] and _gauss(x, y, cx - 6, top + 5, 3, 2) > 0.5:
					img[i] = img[i] * 0.6 + skin[skin.size() - 1] * 0.4
	if style != "bald":
		for y in S:
			for x in S:
				var i := y * S + x
				if face_mask[i] and y > hairline - 1 and y < hairline + 2.5: img[i] = img[i] * 0.88

	# ---------------- hats
	if hat != "none":
		var beanie := hat == "beanie"
		var hc := _ramp(_pick(["#2a2a30", "#6a1a1a", "#1a3a5a", "#3a4a2a", "#4a4a4a"] if beanie else ["#1a1a20", "#8a1c1c", "#1c3a7a", "#d0d0d0", "#2a4a2a"]), 6, 0.3, 1.4 if beanie else 1.3)
		var lift := 7.0 if beanie else 4.0
		var extra := 3.2 if beanie else 2.5
		var bottom := hairline + 1 if beanie else hairline
		var m := _mask(func(x, y): return absf(x - cx) <= _dome(y, extra, lift) and y >= top - lift and y <= bottom)
		var hsh := _shade(_field(func(x, y): return sqrt(clampf(1 - pow((x - cx) / (rx + 3), 2) - pow((y - (top + 6)) / 14.0, 2), 0.01, 1)) * 2.5))
		var hv := _field(func(x, y):
			var v: float = 0.25 + hsh[0][int(y) * S + int(x)] * 0.8
			if beanie and y > hairline - 4: v += 0.08 * sin(x * 1.6)
			return v)
		_paint(m, _quantize(hv, _flat(hc, [1, 3, 4]), 0.0, 0.0))
		if not beanie:
			var brim := _mask(func(x, y):
				var bt := clampf((x - fx) / (rx + 2), -1, 1)
				var by: float = hairline - 2 + 2.5 * (1 - bt * bt)
				return absf(x - fx) < rx + 2 and y >= by - 1.5 and y < by + 1.5)
			_paint(brim, _quantize(_field(func(x, _y): return 0.3), _flat(hc, [1, 3, 4]), 0.0, 0.0))
			for y in S:
				for x in S:
					var i := y * S + x
					if face_mask[i] and y >= hairline + 2 and y < hairline + 6: img[i] = img[i] * 0.72

	# ---------------- glasses
	if glasses:
		var fr: Vector3 = _pick([Vector3(20, 20, 26), Vector3(90, 60, 30), Vector3(160, 160, 170)])
		for ex in [eL, eR]:
			for x in range(int(ex - 4.5), int(ex + 4.5) + 1):
				_put(x, eye_y - 3, fr); _put(x, eye_y + 3, fr)
			for y in range(int(eye_y - 3), int(eye_y + 4)):
				_put(ex - 4.5, y, fr); _put(ex + 4.5, y, fr)
			for y in S:
				for x in S:
					if absf((x - (ex - 2)) + (y - eye_y)) < 0.7 and absf(x - ex + 2) < 1.6:
						img[y * S + x] = img[y * S + x] * 0.5 + Vector3.ONE * 120
		for x in range(int(eL + 4.5), int(eR - 4.5) + 1):
			_put(x, eye_y - 2, fr)

	# ---------------- scar
	if scar:
		var side: int = _pick([-1, 1])
		var sx := eL if side < 0 else eR
		for k in 9:
			var x := roundi(sx + side * (1 + k * 0.35))
			var y := roundi(eye_y - 6 + k * 1.3) + (3 if k > 4 else 0)
			_mix(x, y, Vector3(235, 180, 175), 0.4)
			_mul(x + side, y, 0.85)

	# ---------------- vignette, frame, output
	var out := Image.create(S, S, false, Image.FORMAT_RGB8)
	for y in S:
		for x in S:
			var i := y * S + x
			var vig := pow(clampf(Vector2(x - 48, y - 46).length() / 72.0, 0, 1), 2)
			var c := img[i] * (1.0 - vig * 0.45)
			if x == 0 or y == 0 or x == S - 1 or y == S - 1:
				c = Vector3(10, 8, 18)
			c = c.clamp(Vector3.ZERO, Vector3.ONE * 255) / 255.0
			out.set_pixel(x, y, Color(c.x, c.y, c.z))
	return out
