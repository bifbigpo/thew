extends Control
## The office hub: the section on top (80% of the screen) and the control
## strip along the bottom (20%). Office shows the room itself, where objects
## are clickable; the other sections are close-ups.
## Later, enabled modules can add their own screens (ModuleDef.screens).

const STRIP_H := 72

var _strip: ControlStrip
var _view: Control
var _sections := {}
var _current: StringName = &""


func _ready() -> void:
	Game.ctx.new_game(randi())
	_view = Control.new()
	_view.position = Vector2.ZERO
	_view.size = Vector2(640, 360 - STRIP_H)
	_view.clip_contents = true
	add_child(_view)

	var hub := OfficeHub.new()
	hub.section_chosen.connect(show_section)
	_add_section(&"office", hub)
	_add_section(&"board", BoardScreen.new())
	_add_section(&"wire", WireScreen.new())
	_add_section(&"staff", StaffScreen.new())
	_add_section(&"files", _closeup("CASE FILES", "Close-up coming soon"))
	_add_section(&"boss", _closeup("LIEUTENANT'S OFFICE", "Close-up coming soon"))

	_strip = ControlStrip.new()
	_strip.position = Vector2(0, 360 - STRIP_H)
	_strip.size = Vector2(640, STRIP_H)
	_strip.section_chosen.connect(show_section)
	_strip.end_week_pressed.connect(_on_end_week)
	add_child(_strip)

	show_section(&"office")
	_refresh()


func _closeup(title: String, placeholder: String) -> CloseupScreen:
	var c := CloseupScreen.new()
	c.title = title
	c.placeholder = placeholder
	return c


func _add_section(id: StringName, node: Control) -> void:
	node.position = Vector2.ZERO
	node.size = _view.size
	node.visible = false
	_view.add_child(node)
	_sections[id] = node


func show_section(id: StringName) -> void:
	if not _sections.has(id):
		return
	if _current != &"":
		_sections[_current].visible = false
	_current = id
	_sections[id].visible = true
	if _sections[id].has_method("refresh"):
		_sections[id].refresh()
	if _strip:
		_strip.selected = id
		_strip.queue_redraw()


func current_section() -> StringName:
	return _current


func _on_end_week() -> void:
	Game.ctx.end_week()
	_refresh()


func _refresh() -> void:
	_strip.week = Game.ctx.state.week
	_strip.money = ("$" + _thousands(int(Game.ctx.state.section(&"budget").get("balance", 0)))) if Game.ctx.has_module(&"budget") else ""
	var heat: Variant = Game.ctx.state.section(&"heat").get("value") if Game.ctx.has_module(&"heat") else null
	_strip.heat = str(heat) if heat != null else ""
	_strip.boss = CommandQueries.mood(int(Game.ctx.state.section(&"command").get("satisfaction", 50))) if Game.ctx.has_module(&"command") else ""
	_strip.queue_redraw()
	if _sections[_current].has_method("refresh"):
		_sections[_current].refresh()


static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
