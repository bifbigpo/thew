class_name CloseupScreen
extends Control
## Base for a section's close-up: a framed panel with a title bar. Sections
## that have no close-up yet show a placeholder line.

const POPUP_ROW := 13   # row height of the lists that open on a click

var title := ""
var subtitle := ""
var placeholder := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS


## The area inside the frame, below the title bar.
func content_rect() -> Rect2:
	return Rect2(14, 30, size.x - 28, size.y - 40)


func refresh() -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), GamePalette.snap(Color("0b1024")))
	# faint scanline texture
	for y in range(0, int(size.y), 3):
		draw_rect(Rect2(0, y, size.x, 1), GamePalette.snap(Color("0e142c")))
	var panel := Rect2(8, 8, size.x - 16, size.y - 14)
	draw_rect(panel, UiStyle.PANEL)
	UiStyle.frame(self, panel, UiStyle.EDGE)
	draw_rect(Rect2(panel.position + Vector2(1, 1), Vector2(panel.size.x - 2, 16)), UiStyle.PANEL_HI)
	draw_rect(Rect2(panel.position + Vector2(1, 17), Vector2(panel.size.x - 2, 1)), UiStyle.ACCENT)
	UiStyle.text(self, panel.position + Vector2(6, 5), title, UiStyle.TEXT)
	if subtitle != "":
		UiStyle.text(self, Vector2(panel.end.x - 6 - UiStyle.text_width(subtitle), panel.position.y + 5), subtitle, UiStyle.TEXT_DIM)
	if placeholder != "":
		UiStyle.text_centered(self, panel, panel.get_center().y - 4, placeholder, UiStyle.TEXT_DIM)


## The option under a point of an open popup list, or -1. The popup is
## {rect, options, rows (per column), col_w}: options run down each column.
static func popup_index(popup: Dictionary, p: Vector2) -> int:
	var r: Rect2 = popup.rect
	var row := floori((p.y - r.position.y - 15) / POPUP_ROW)
	if row < 0 or row >= int(popup.rows):
		return -1
	return int((p.x - r.position.x) / int(popup.col_w)) * int(popup.rows) + row
