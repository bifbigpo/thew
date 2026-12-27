class_name UiStyle
extends RefCounted
## Colours and drawing helpers shared by the office screens, matching the
## approved office art. Colours go through GamePalette so they follow the
## palette variant.

const FONT: Font = preload("res://assets/fonts/wiretap_sans.ttf")   # UI, menus, names
const MONO: Font = preload("res://assets/fonts/wiretap_mono.ttf")   # wire room terminal
const HAND: Font = preload("res://assets/fonts/wiretap_hand.ttf")   # notes written by officers
const FONT_SIZE := 16   # the fonts are drawn 1:1 at 16; use whole multiples to scale
const CAP := 9          # capital height in pixels
const MONO_W := 6       # advance of every Wiretap Mono character

static var BG: Color
static var PANEL: Color
static var PANEL_HI: Color
static var EDGE: Color
static var EDGE_HI: Color
static var ACCENT: Color
static var TEXT: Color
static var TEXT_DIM: Color
static var TEXT_FAINT: Color
static var SHADOW: Color
static var GREEN: Color
static var AMBER: Color
static var RED: Color
static var RED_DARK: Color
static var LIGHT: Color
static var LINK: Color       # links to case files, on paper
static var LINK_HOT: Color   # the link under the mouse


static func _static_init() -> void:
	refresh()


## Snaps the colours to the palette, again after the variant changes.
static func refresh() -> void:
	BG = GamePalette.snap(Color("07091c"))
	PANEL = GamePalette.snap(Color("10163a"))
	PANEL_HI = GamePalette.snap(Color("1c2860"))
	EDGE = GamePalette.snap(Color("2e3f8a"))
	EDGE_HI = GamePalette.snap(Color("9ec2ff"))
	ACCENT = GamePalette.snap(Color("3ff0ff"))
	TEXT = GamePalette.snap(Color("e0ecff"))
	TEXT_DIM = GamePalette.snap(Color("a6b8e8"))
	TEXT_FAINT = GamePalette.snap(Color("2e3f8a"))
	SHADOW = GamePalette.snap(Color("04040c"))
	GREEN = GamePalette.snap(Color("3fe07a"))
	AMBER = GamePalette.snap(Color("ffb03a"))
	RED = GamePalette.snap(Color("ff3b4e"))
	RED_DARK = GamePalette.snap(Color("9e1430"))
	LIGHT = GamePalette.snap(Color("f4f8ff"))
	LINK = GamePalette.snap(Color("7a1424"))
	LINK_HOT = GamePalette.snap(Color("b8404e"))


## A 1px rectangle outline, pixel exact.
static func frame(ci: CanvasItem, r: Rect2, c: Color) -> void:
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), c)
	ci.draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1), Vector2(r.size.x, 1)), c)
	ci.draw_rect(Rect2(r.position, Vector2(1, r.size.y)), c)
	ci.draw_rect(Rect2(r.position + Vector2(r.size.x - 1, 0), Vector2(1, r.size.y)), c)


## Text with a 1px drop shadow. pos is the top-left of the capitals.
static func text(ci: CanvasItem, pos: Vector2, s: String, c: Color, shadow := true, font: Font = FONT) -> void:
	var base := pos + Vector2(0, CAP)
	if shadow:
		ci.draw_string(font, base + Vector2.ONE, s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, SHADOW)
	ci.draw_string(font, base, s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, c)


## Width in pixels of s as drawn, without the trailing letter gap.
static func text_width(s: String, font: Font = FONT) -> int:
	if s.is_empty():
		return 0
	return maxi(0, int(font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x) - 1)


## Text centred horizontally in a rect, top at y.
static func text_centered(ci: CanvasItem, r: Rect2, y: float, s: String, c: Color, shadow := true) -> void:
	text(ci, Vector2(floorf(r.position.x + (r.size.x - text_width(s)) / 2.0), y), s, c, shadow)


## Cuts text to a number of characters, ending with a full stop if it was cut.
static func fit(s: String, chars: int) -> String:
	return s if s.length() <= chars else s.left(maxi(chars - 1, 1)) + "."


## Cuts text to a width in pixels, the same way.
static func fit_px(s: String, width: float) -> String:
	if text_width(s) <= width:
		return s
	while s.length() > 1 and text_width(s + ".") > width:
		s = s.left(s.length() - 1)
	return s + "."


## Splits text into at most max_lines lines no wider than width pixels; the
## last line is cut short with a full stop if the text runs on.
static func wrap_lines(text: String, width: int, max_lines: int) -> Array[String]:
	var out: Array[String] = []
	if text == "" or max_lines <= 0:
		return out
	var line := ""
	var words := text.split(" ", false)
	var i := 0
	while i < words.size():
		var next: String = words[i] if line == "" else line + " " + words[i]
		if text_width(next) <= width:
			line = next
			i += 1
			continue
		if line == "":   # one word too wide: cut it
			line = words[i]
			while line.length() > 1 and text_width(line) > width:
				line = line.left(line.length() - 1)
			i += 1
		out.append(line)
		line = ""
		if out.size() == max_lines:
			break
	if line != "" and out.size() < max_lines:
		out.append(line)
	if i < words.size() and not out.is_empty():
		# out of lines: fill the last one with as much of the rest as fits
		var last := out[out.size() - 1] + " " + " ".join(words.slice(i))
		while last.length() > 1 and text_width(last + ".") > width:
			last = last.left(last.length() - 1)
		out[out.size() - 1] = last.strip_edges() + "."
	return out
