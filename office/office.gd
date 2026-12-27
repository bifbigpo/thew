extends Control
## The office hub: the section on top (80% of the screen) and the control
## strip along the bottom (20%). Office shows the room itself, where objects
## are clickable; the other sections are close-ups.
## Later, enabled modules can add their own screens (ModuleDef.screens).

const STRIP_H := 72
const STRIP_EVENTS: Array[StringName] = [&"budget_changed", &"command_mood_changed"]

var _bus: EventBus
var _strip: ControlStrip
var _options: OptionsMenu
var _report: ReportPopup
var _files: FilesScreen
var _view: Control
var _sections := {}
var _current: StringName = &""
## The section showing when the scene was last left, so a palette change
## (which rebuilds the scene) comes back to it.
static var _last_section: StringName = &"office"


func _ready() -> void:
	if not Game.started:
		Game.new_game()
	_view = Control.new()
	_view.position = Vector2.ZERO
	_view.size = Vector2(640, 360 - STRIP_H)
	_view.clip_contents = true
	add_child(_view)

	var hub := OfficeHub.new()
	hub.section_chosen.connect(show_section)
	_add_section(&"office", hub)
	var board := BoardScreen.new()
	var files := FilesScreen.new()
	_files = files
	board.file_requested.connect(func(tab: String, id: String) -> void:
		files.open_file(tab, id)
		show_section(&"files"))
	_add_section(&"board", board)
	_add_section(&"wire", WireScreen.new())
	_add_section(&"staff", StaffScreen.new())
	_add_section(&"files", files)
	_add_section(&"boss", BossScreen.new())

	_strip = ControlStrip.new()
	_strip.position = Vector2(0, 360 - STRIP_H)
	_strip.size = Vector2(640, STRIP_H)
	_strip.section_chosen.connect(show_section)
	_strip.end_week_pressed.connect(_on_end_week)
	_strip.menu_pressed.connect(func() -> void: _options.open())
	add_child(_strip)

	var resume := _last_section if OptionsMenu.reopen_page != &"" else &"office"
	_options = OptionsMenu.new()
	_options.position = Vector2.ZERO
	_options.size = Vector2(640, 360)
	add_child(_options)

	# The week's notes, over everything after End Week (modal, above the menu).
	_report = ReportPopup.new()
	_report.position = Vector2.ZERO
	_report.size = Vector2(640, 360)
	_report.open_files.connect(func(week: int) -> void:
		_files.open_file("reports", str(week))
		show_section(&"files"))
	_report.open_link.connect(func(tab: String, id: String) -> void:
		_files.open_file(tab, id)
		show_section(&"files"))
	add_child(_report)

	show_section(resume)
	_refresh()
	# Money and mood also move mid-week (a coffee machine, a charge).
	_bus = Game.ctx.bus
	for event: StringName in STRIP_EVENTS:
		_bus.subscribe(event, _refresh_strip)


## The bus outlives this scene, so stop listening with it.
func _exit_tree() -> void:
	for event: StringName in STRIP_EVENTS:
		_bus.unsubscribe(event, _refresh_strip)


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
	_last_section = id
	_sections[id].visible = true
	if _sections[id].has_method("refresh"):
		_sections[id].refresh()
	if _strip:
		_strip.selected = id
		_strip.queue_redraw()


func _on_end_week() -> void:
	var ended: int = Game.ctx.state.week
	Game.ctx.end_week()
	_refresh()
	_report.open(ended)


func report_popup() -> ReportPopup:
	return _report


func _refresh() -> void:
	_refresh_strip()
	if _sections[_current].has_method("refresh"):
		_sections[_current].refresh()


func _refresh_strip(_event := {}) -> void:
	_strip.week = Game.ctx.state.week
	_strip.money = ("$" + _thousands(int(Game.ctx.state.section(&"budget").get("balance", 0)))) if Game.ctx.has_module(&"budget") else ""
	var heat: Variant = Game.ctx.state.section(&"heat").get("value") if Game.ctx.has_module(&"heat") else null
	_strip.heat = str(heat) if heat != null else ""
	_strip.boss = CommandQueries.mood(int(Game.ctx.state.section(&"command").get("satisfaction", 50))) if Game.ctx.has_module(&"command") else ""
	_strip.queue_redraw()


static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
