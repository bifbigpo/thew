class_name OfficeHub
extends Control
## The office itself, side-on. Objects in the room are clickable and open the
## matching section. The room is drawn from a background per office level, so
## upgrades can swap in a bigger or better-equipped office later.

signal section_chosen(id: StringName)

## Background art per office level. Add levels as the office is upgraded.
const BACKGROUNDS := {1: "res://assets/office/office_bg.png"}

## Clickable objects: section, label, rect in background pixels.
const HOTSPOTS := [
	[&"board", "CORK BOARD", Rect2(11, 37, 125, 105)],
	[&"boss", "LIEUTENANT'S OFFICE", Rect2(94, 146, 46, 100)],
	[&"wire", "WIRE ROOM", Rect2(150, 168, 122, 80)],
	[&"staff", "THE SQUAD", Rect2(350, 168, 132, 80)],
	[&"files", "CASE FILES", Rect2(560, 150, 72, 96)],
]

var level := 1:
	set(value):
		level = value
		_background = GamePalette.texture(BACKGROUNDS.get(level, BACKGROUNDS[1]))
		queue_redraw()

var _background: Texture2D
var _hover := -1
var _tick := 0.0


func _ready() -> void:
	level = level
	mouse_filter = Control.MOUSE_FILTER_STOP


func _process(delta: float) -> void:
	_tick += delta
	if _hover >= 0:
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h := _hit(event.position)
		if h != _hover:
			_hover = h
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h >= 0 else Control.CURSOR_ARROW
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var h := _hit(event.position)
		if h >= 0:
			section_chosen.emit(HOTSPOTS[h][0])


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover != -1:
		_hover = -1
		queue_redraw()


func _hit(p: Vector2) -> int:
	for i in HOTSPOTS.size():
		if (HOTSPOTS[i][2] as Rect2).has_point(p):
			return i
	return -1


func _draw() -> void:
	if _background:
		draw_texture(_background, Vector2.ZERO)
	if _hover < 0:
		return
	var r: Rect2 = HOTSPOTS[_hover][2]
	var c := UiStyle.ACCENT if int(_tick * 3.0) % 2 == 0 else UiStyle.EDGE_HI
	# corner brackets around the object
	var g := r.grow(2)
	var k := 5.0
	for corner in [g.position, Vector2(g.end.x - 1, g.position.y), Vector2(g.position.x, g.end.y - 1), g.end - Vector2.ONE]:
		var sx := 1.0 if corner.x == g.position.x else -1.0
		var sy := 1.0 if corner.y == g.position.y else -1.0
		draw_rect(Rect2(Vector2(minf(corner.x, corner.x + sx * (k - 1)), corner.y), Vector2(k, 1)), c)
		draw_rect(Rect2(Vector2(corner.x, minf(corner.y, corner.y + sy * (k - 1))), Vector2(1, k)), c)
	# name tag above the object
	var label: String = HOTSPOTS[_hover][1]
	var tw := UiStyle.text_width(label) + 8
	var tag := Rect2(clampf(g.get_center().x - tw / 2.0, 2, size.x - tw - 2), maxf(2, g.position.y - 14), tw, 12)
	tag.position = tag.position.floor()
	draw_rect(tag, UiStyle.BG)
	UiStyle.frame(self, tag, c)
	UiStyle.text(self, tag.position + Vector2(4, 2), label, UiStyle.TEXT)
