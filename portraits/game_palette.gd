class_name GamePalette
extends RefCounted
## The game's shared 128-colour palette (assets/palette/wiretap128.png, built
## by tools/art/build_palette.py). Generated art, such as portraits, is snapped
## to it so everything on screen comes from the same 128 colours.

const PATH := "res://assets/palette/wiretap128.png"

static var _colors: PackedColorArray = PackedColorArray()
static var _labs: PackedVector3Array = PackedVector3Array()
static var _cache: Dictionary = {}


static func colors() -> PackedColorArray:
	if _colors.is_empty():
		var img: Image = (load(PATH) as Texture2D).get_image()
		img.convert(Image.FORMAT_RGB8)
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				_colors.append(c)
				_labs.append(_lab(c))
	return _colors


## The nearest palette colour (by perceived difference, in Lab).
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


## Snaps every pixel of an image in place.
static func snap_image(img: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var s := snap(c)
			s.a = c.a
			img.set_pixel(x, y, s)


static func _lab(c: Color) -> Vector3:
	var lin := func(v: float) -> float: return pow((v + 0.055) / 1.055, 2.4) if v > 0.04045 else v / 12.92
	var r: float = lin.call(c.r); var g: float = lin.call(c.g); var b: float = lin.call(c.b)
	var x := (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
	var y := 0.2126 * r + 0.7152 * g + 0.0722 * b
	var z := (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
	var f := func(t: float) -> float: return pow(t, 1.0 / 3.0) if t > 0.008856 else 7.787 * t + 16.0 / 116.0
	var fx: float = f.call(x); var fy: float = f.call(y); var fz: float = f.call(z)
	return Vector3(116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))
