class_name GamePalette
extends RefCounted
## The game's shared 128-colour palette (assets/palette/wiretap128.png, built
## by tools/art/build_palette.py). All art is drawn in those 128 colours, then
## shown through a graded copy of the palette with the same order (for example
## wiretap128_grime.png, from tools/art/grade_palette.py): each base colour is
## swapped for the entry at the same index. The player picks the variant in
## the options menu; "" is the base (standard) look.

const PATH := "res://assets/palette/wiretap128.png"
## Variant id -> name shown in the options menu, in menu order.
const VARIANTS := {"": "STANDARD", "grime": "GRIME", "neon": "NEON"}

## The variant in use, read from the player's settings on first use.
static var variant: String = Settings.get_value("graphics", "palette", "")

static var _colors: PackedColorArray = PackedColorArray()
static var _labs: PackedVector3Array = PackedVector3Array()
static var _cache: Dictionary = {}
static var _textures: Dictionary = {}


static func _swatch(path: String) -> PackedColorArray:
	var out := PackedColorArray()
	var img: Image = (load(path) as Texture2D).get_image()
	img.convert(Image.FORMAT_RGB8)
	for y in img.get_height():
		for x in img.get_width():
			out.append(img.get_pixel(x, y))
	return out


## The 128 colours as shown on screen (the graded variant), in base order.
static func colors() -> PackedColorArray:
	if _colors.is_empty():
		var base := _swatch(PATH)
		for c in base:
			_labs.append(_lab(c))
		_colors = base if variant == "" else _swatch(PATH.replace(".png", "_%s.png" % variant))
	return _colors


## Switches the shown palette and forgets everything drawn in the old one.
## Screens built before the switch keep their old colours, so the caller
## rebuilds them (the options menu reloads the scene).
static func set_variant(v: String) -> void:
	if not VARIANTS.has(v):
		v = ""
	variant = v
	_colors = PackedColorArray()
	_labs = PackedVector3Array()
	_cache.clear()
	_textures.clear()
	PortraitGenerator._cache.clear()
	UiStyle.refresh()
	ReportNotes.refresh()


## Snaps a colour to the nearest base colour (by perceived difference, in Lab)
## and returns how that entry is shown.
static func snap(c: Color) -> Color:
	var key := c.to_rgba32()
	if _cache.has(key):
		return _cache[key]
	var pal := colors()
	var l := _lab(c)
	var best := 0
	var best_d := INF
	for i in _labs.size():
		var d := l.distance_squared_to(_labs[i])
		if d < best_d:
			best_d = d
			best = i
	_cache[key] = pal[best]
	return pal[best]


## Snaps every pixel of an image in place, keeping alpha.
static func snap_image(img: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var s := snap(c)
			s.a = c.a
			img.set_pixel(x, y, s)


## Loads art drawn in the base palette and returns it in the shown palette.
static func texture(path: String) -> Texture2D:
	if _textures.has(path):
		return _textures[path]
	if variant == "":   # the art is already in these colours
		_textures[path] = load(path)
		return _textures[path]
	var img: Image = (load(path) as Texture2D).get_image()
	img.convert(Image.FORMAT_RGBA8)
	snap_image(img)
	var tex := ImageTexture.create_from_image(img)
	_textures[path] = tex
	return tex


static func _lab(c: Color) -> Vector3:
	var lin := func(v: float) -> float: return pow((v + 0.055) / 1.055, 2.4) if v > 0.04045 else v / 12.92
	var r: float = lin.call(c.r); var g: float = lin.call(c.g); var b: float = lin.call(c.b)
	var x := (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
	var y := 0.2126 * r + 0.7152 * g + 0.0722 * b
	var z := (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
	var f := func(t: float) -> float: return pow(t, 1.0 / 3.0) if t > 0.008856 else 7.787 * t + 16.0 / 116.0
	var fx: float = f.call(x); var fy: float = f.call(y); var fz: float = f.call(z)
	return Vector3(116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))
