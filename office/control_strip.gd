class_name ControlStrip
extends Control
## The control strip along the bottom fifth of the screen: unit status, one
## button per section (Office first), and End week. Keys 1-6 pick a section.
## A small menu button in the status block opens the options menu (as Esc does).

signal section_chosen(id: StringName)
signal end_week_pressed
signal menu_pressed

const SECTIONS: Array[StringName] = [&"office", &"board", &"wire", &"staff", &"files", &"boss"]
const LABELS := {&"office": "OFFICE", &"board": "BOARD", &"wire": "WIRE", &"staff": "STAFF", &"files": "FILES", &"boss": "BOSS"}
const BUTTON_X := 136
const BUTTON_W := 64
const BUTTON_GAP := 4
const TOP_PAD := 8
const BOTTOM_PAD := 6

var selected: StringName = &"office"
var week := 1
var money := ""          # empty hides the line
var heat := ""           # empty shows "--"
var boss := ""           # command's mood; empty hides the line

var _hover := -2         # -2 none, -1 end week, -3 menu, else section index
var _icons := {}


func _ready() -> void:
	custom_minimum_size = Vector2(640, 72)
	mouse_filter = Control.MOUSE_FILTER_STOP
	for id in SECTIONS:
		_icons[id] = GamePalette.texture("res://assets/ui/icons/%s.png" % id)


func _button_rect(i: int) -> Rect2:
	return Rect2(BUTTON_X + i * (BUTTON_W + BUTTON_GAP), TOP_PAD, BUTTON_W, size.y - TOP_PAD - BOTTOM_PAD)


func _end_rect() -> Rect2:
	var x0 := BUTTON_X + SECTIONS.size() * (BUTTON_W + BUTTON_GAP)
	return Rect2(x0, TOP_PAD, size.x - 6 - x0, size.y - TOP_PAD - BOTTOM_PAD)


func _menu_rect() -> Rect2:
	return Rect2(110, TOP_PAD + 3, 15, 12)


func _hit(p: Vector2) -> int:
	if _menu_rect().has_point(p):
		return -3
	for i in SECTIONS.size():
		if _button_rect(i).has_point(p):
			return i
	if _end_rect().has_point(p):
		return -1
	return -2


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h := _hit(event.position)
		if h != _hover:
			_hover = h
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != -2 else Control.CURSOR_ARROW
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var h := _hit(event.position)
		if h >= 0:
			section_chosen.emit(SECTIONS[h])
		elif h == -1:
			end_week_pressed.emit()
		elif h == -3:
			menu_pressed.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover != -2:
		_hover = -2
		queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var n: int = event.keycode - KEY_1
		if n >= 0 and n < SECTIONS.size():
			section_chosen.emit(SECTIONS[n])
			get_viewport().set_input_as_handled()


func _draw() -> void:
	var w := size.x
	draw_rect(Rect2(Vector2.ZERO, size), UiStyle.BG)
	draw_rect(Rect2(0, 0, w, 1), UiStyle.ACCENT)
	draw_rect(Rect2(0, 1, w, 1), UiStyle.EDGE)
	draw_rect(Rect2(0, 2, w, 1), UiStyle.PANEL)

	# status block
	var status := Rect2(6, TOP_PAD, 122, size.y - TOP_PAD - BOTTOM_PAD)
	draw_rect(status, UiStyle.PANEL)
	UiStyle.frame(self, status, UiStyle.EDGE)
	UiStyle.text(self, Vector2(12, TOP_PAD + 6), "WEEK %d" % week, UiStyle.TEXT)
	if money != "":
		UiStyle.text(self, Vector2(12, TOP_PAD + 18), money, UiStyle.GREEN)
	UiStyle.text(self, Vector2(12, TOP_PAD + 30), "HEAT %s" % (heat if heat != "" else "--"), UiStyle.AMBER)
	if boss != "":
		UiStyle.text(self, Vector2(12, TOP_PAD + 42), "BOSS " + boss.to_upper(), UiStyle.TEXT_DIM)

	var m := _menu_rect()
	var mhov := _hover == -3
	draw_rect(m, UiStyle.PANEL_HI if mhov else UiStyle.BG)
	UiStyle.frame(self, m, UiStyle.ACCENT if mhov else UiStyle.EDGE)
	for k in 3:
		draw_rect(Rect2(m.position.x + 4, m.position.y + 3 + k * 2, 7, 1), UiStyle.TEXT if mhov else UiStyle.TEXT_DIM)

	for i in SECTIONS.size():
		var id := SECTIONS[i]
		var r := _button_rect(i)
		var sel := id == selected
		var hov := _hover == i
		draw_rect(r, UiStyle.PANEL_HI if sel else UiStyle.PANEL)
		UiStyle.frame(self, r, UiStyle.ACCENT if sel else (UiStyle.EDGE_HI if hov else UiStyle.EDGE))
		if sel:
			draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(r.size.x - 2, 1)), UiStyle.EDGE_HI)
		var icon: Texture2D = _icons[id]
		draw_texture(icon, Vector2(r.position.x + floorf((r.size.x - icon.get_width()) / 2.0), r.position.y + 8))
		var label: String = LABELS[id]
		UiStyle.text_centered(self, r, r.position.y + 30, label, UiStyle.TEXT if (sel or hov) else UiStyle.TEXT_DIM)
		UiStyle.text_centered(self, r, r.position.y + 44, str(i + 1), UiStyle.EDGE, false)

	var e := _end_rect()
	draw_rect(e, UiStyle.RED_DARK if _hover != -1 else GamePalette.snap(UiStyle.RED_DARK.lightened(0.15)))
	UiStyle.frame(self, e, UiStyle.RED)
	draw_rect(Rect2(e.position + Vector2(1, 1), Vector2(e.size.x - 2, 1)), UiStyle.RED)
	UiStyle.text_centered(self, e, e.position.y + 14, "END", UiStyle.LIGHT)
	UiStyle.text_centered(self, e, e.position.y + 26, "WEEK", UiStyle.LIGHT)
