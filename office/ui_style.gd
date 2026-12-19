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

static var BG := GamePalette.snap(Color("07091c"))
static var PANEL := GamePalette.snap(Color("10163a"))
static var PANEL_HI := GamePalette.snap(Color("1c2860"))
static var EDGE := GamePalette.snap(Color("2e3f8a"))
static var EDGE_HI := GamePalette.snap(Color("9ec2ff"))
static var ACCENT := GamePalette.snap(Color("3ff0ff"))
static var TEXT := GamePalette.snap(Color("e0ecff"))
static var TEXT_DIM := GamePalette.snap(Color("a6b8e8"))
static var TEXT_FAINT := GamePalette.snap(Color("2e3f8a"))
static var SHADOW := GamePalette.snap(Color("04040c"))
static var GREEN := GamePalette.snap(Color("3fe07a"))
static var AMBER := GamePalette.snap(Color("ffb03a"))
static var RED := GamePalette.snap(Color("ff3b4e"))
static var RED_DARK := GamePalette.snap(Color("9e1430"))
static var LIGHT := GamePalette.snap(Color("f4f8ff"))


## Re-snaps the colours after the palette variant changes.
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
