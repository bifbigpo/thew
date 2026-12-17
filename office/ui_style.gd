class_name UiStyle
extends RefCounted
## Colours and drawing helpers shared by the office screens, matching the
## approved office art (cold blue, neon accents).

const BG := Color("07091c")
const PANEL := Color("10163a")
const PANEL_HI := Color("1c2860")
const EDGE := Color("2e3f8a")
const EDGE_HI := Color("9ec2ff")
const ACCENT := Color("3ff0ff")
const TEXT := Color("e0ecff")
const TEXT_DIM := Color("a6b8e8")
const TEXT_FAINT := Color("2e3f8a")
const SHADOW := Color("04040c")
const GREEN := Color("3fe07a")
const AMBER := Color("ffb03a")
const RED := Color("ff3b4e")
const RED_DARK := Color("9e1430")
const LIGHT := Color("f4f8ff")


## A 1px rectangle outline, pixel exact.
static func frame(ci: CanvasItem, r: Rect2, c: Color) -> void:
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), c)
	ci.draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1), Vector2(r.size.x, 1)), c)
	ci.draw_rect(Rect2(r.position, Vector2(1, r.size.y)), c)
	ci.draw_rect(Rect2(r.position + Vector2(r.size.x - 1, 0), Vector2(1, r.size.y)), c)


## Text with a 1px drop shadow. pos is the top-left of the text.
static func text(ci: CanvasItem, pos: Vector2, s: String, c: Color, shadow := true) -> void:
	var font: Font = ci.get_theme_default_font()
	var base := pos + Vector2(0, 7)
	if shadow:
		ci.draw_string(font, base + Vector2.ONE, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, SHADOW)
	ci.draw_string(font, base, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, c)


static func text_width(s: String) -> int:
	return maxi(0, s.length() * 6 - 1)


## Text centred horizontally in a rect, top at y.
static func text_centered(ci: CanvasItem, r: Rect2, y: float, s: String, c: Color, shadow := true) -> void:
	text(ci, Vector2(floorf(r.position.x + (r.size.x - text_width(s)) / 2.0), y), s, c, shadow)
