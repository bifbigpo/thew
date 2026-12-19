class_name OptionsMenu
extends Control
## The Esc menu. In a game it opens over whatever screen is showing (Esc or the
## strip's menu button), and while open it takes all mouse and key input. The
## main menu uses the same panel with its own first page (in_game = false).
##
## Pages: root, options, graphics, sound, save, load, and a confirm page before
## leaving the game. Esc goes back one page, and closes the menu from the root.

const PANEL_W := 220
const ROW_H := 20
const ROW_GAP := 4
const MAIN_MENU_SCENE := "res://office/main_menu.tscn"
const OFFICE_SCENE := "res://office/office.tscn"

## false on the main menu: always shown, no dimming, and a different first page.
var in_game := true

var page := &"root"
var message := ""         # a line under the rows, e.g. "SAVED TO SLOT 1"
var _confirm := &""       # what the confirm page will do on YES
## Set before the scene reloads (palette change): the next menu opens on this page.
static var reopen_page := &""
var _hover := -1
var _rows: Array[Dictionary] = []   # rows of the current page, rebuilt after any change


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	if reopen_page != &"":
		var p := reopen_page
		reopen_page = &""
		open()
		_go(p)


func open() -> void:
	_go(&"root")
	visible = true


func close() -> void:
	visible = false


func _go(to: StringName) -> void:
	page = to
	message = ""
	_rows = []
	_hover = -1
	queue_redraw()


func title() -> String:
	match page:
		&"root":
			return "OPTIONS" if in_game else "MAIN MENU"
		&"confirm":
			return "ARE YOU SURE?"
	return String(page).to_upper()


## The rows on the current page: {id, label, value, enabled}.
func rows() -> Array[Dictionary]:
	if _rows.is_empty():
		_rows = _build_rows()
	return _rows


func _build_rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match page:
		&"root":
			if in_game:
				for r in [[&"options", "OPTIONS"], [&"graphics", "GRAPHICS"], [&"sound", "SOUND"], [&"save", "SAVE"],
						[&"load", "LOAD"], [&"exit_main", "EXIT TO MAIN MENU"], [&"exit_windows", "EXIT TO WINDOWS"]]:
					out.append(_row(r[0], r[1]))
			else:
				for r in [[&"new_game", "NEW GAME"], [&"load", "LOAD"], [&"options", "OPTIONS"], [&"graphics", "GRAPHICS"],
						[&"sound", "SOUND"], [&"exit_windows", "EXIT TO WINDOWS"]]:
					out.append(_row(r[0], r[1]))
		&"options":
			out.append(_row(&"palette", "PALETTE", "< %s >" % GamePalette.VARIANTS.get(GamePalette.variant, "STANDARD")))
			out.append(_row(&"back", "BACK"))
		&"graphics":
			out.append(_row(&"fullscreen", "DISPLAY", "FULLSCREEN" if Settings.fullscreen() else "WINDOWED"))
			var ws := Settings.window_size()
			out.append(_row(&"window_size", "WINDOW SIZE", "%dX%d" % [ws.x, ws.y], not Settings.fullscreen()))
			out.append(_row(&"back", "BACK"))
		&"sound":
			out.append(_row(&"volume", "MASTER VOLUME", "< %d%% >" % Settings.volume()))
			out.append(_row(&"back", "BACK"))
		&"save", &"load":
			for slot in range(1, SaveSlots.COUNT + 1):
				var filled := SaveSlots.exists(slot)
				out.append(_row(StringName("slot_%d" % slot), "SLOT %d" % slot, SaveSlots.describe(slot), page == &"save" or filled))
			out.append(_row(&"back", "BACK"))
		&"confirm":
			out.append(_row(&"yes", "YES, LEAVE"))
			out.append(_row(&"back", "NO"))
	return out


func _row(id: StringName, label: String, value := "", enabled := true) -> Dictionary:
	return {"id": id, "label": label, "value": value, "enabled": enabled}


## A line of text shown above the rows, if the page has one.
func note() -> String:
	match page:
		&"confirm":
			return "UNSAVED PROGRESS WILL BE LOST"
	return ""


func _panel_rect() -> Rect2:
	var n := rows().size()
	var h := 28 + (12 if note() != "" else 0) + n * (ROW_H + ROW_GAP) + (16 if page in [&"save", &"load"] else 6)
	return Rect2(floorf((size.x - PANEL_W) / 2.0), floorf((size.y - h) / 2.0), PANEL_W, h)


func _row_rect(i: int) -> Rect2:
	var p := _panel_rect()
	var top := p.position.y + 26 + (12 if note() != "" else 0)
	return Rect2(p.position.x + 10, top + i * (ROW_H + ROW_GAP), PANEL_W - 20, ROW_H)


func _hit(pos: Vector2) -> int:
	var n := rows().size()
	for i in n:
		if _row_rect(i).has_point(pos):
			return i
	return -1


## Acts on a row. right_half matters only for left/right rows like volume.
func choose(id: StringName, right_half := true) -> void:
	match id:
		&"options", &"graphics", &"sound", &"save", &"load":
			_go(id)
		&"back":
			_go(&"root")
		&"exit_main", &"exit_windows":
			_confirm = id
			_go(&"confirm")
		&"yes":
			if _confirm == &"exit_windows":
				get_tree().quit()
			else:
				Game.started = false
				get_tree().change_scene_to_file(MAIN_MENU_SCENE)
		&"new_game":
			Game.new_game()
			get_tree().change_scene_to_file(OFFICE_SCENE)
		&"fullscreen":
			Settings.set_value("display", "fullscreen", not Settings.fullscreen())
			Settings.apply()
		&"window_size":
			var sizes := Settings.WINDOW_SIZES
			var i := sizes.find(Settings.window_size())
			Settings.set_value("display", "window_size", sizes[(i + 1) % sizes.size()])
			Settings.apply()
		&"palette":
			var ids: Array = GamePalette.VARIANTS.keys()
			var next: String = ids[posmod(ids.find(GamePalette.variant) + (1 if right_half else -1), ids.size())]
			Settings.set_value("graphics", "palette", next)
			GamePalette.set_variant(next)
			# Everything on screen was drawn in the old palette: rebuild the scene,
			# then come back to this page (the game itself is untouched).
			reopen_page = &"options"
			if is_inside_tree():
				get_tree().reload_current_scene()
		&"volume":
			var v := clampi(Settings.volume() + (Settings.VOLUME_STEP if right_half else -Settings.VOLUME_STEP), 0, 100)
			Settings.set_value("sound", "master", v)
			Settings.apply()
		_:
			if String(id).begins_with("slot_"):
				_slot(int(String(id).trim_prefix("slot_")))
	_rows = []
	queue_redraw()


func _slot(slot: int) -> void:
	if page == &"save":
		message = ("SAVED TO SLOT %d" % slot) if SaveSlots.save(Game.ctx, slot) == OK else "COULD NOT SAVE"
	elif page == &"load":
		if Game.load_slot(slot) != OK:
			message = "COULD NOT LOAD SLOT %d" % slot
		elif in_game:
			get_tree().reload_current_scene()
		else:
			get_tree().change_scene_to_file(OFFICE_SCENE)


## Esc: back one page, or close from the root (in a game) / open if closed.
func escape() -> void:
	if not visible:
		open()
	elif page != &"root":
		_go(&"root")
	elif in_game:
		close()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h := _hit(event.position)
		if h != _hover:
			_hover = h
			var ok: bool = h != -1 and rows()[h].enabled
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if ok else Control.CURSOR_ARROW
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var h := _hit(event.position)
		if h != -1 and rows()[h].enabled:
			choose(rows()[h].id, event.position.x >= _row_rect(h).get_center().x)
	accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_ESCAPE:
		escape()
	elif not visible:
		return
	# The menu is modal: keys don't reach the screens behind it.
	var vp := get_viewport()
	if vp:
		vp.set_input_as_handled()


func _draw() -> void:
	if in_game:
		draw_rect(Rect2(Vector2.ZERO, size), Color(UiStyle.SHADOW, 0.7))
	var p := _panel_rect()
	draw_rect(p, UiStyle.PANEL)
	UiStyle.frame(self, p, UiStyle.EDGE_HI)
	draw_rect(Rect2(p.position + Vector2(1, 1), Vector2(p.size.x - 2, 16)), UiStyle.PANEL_HI)
	draw_rect(Rect2(p.position + Vector2(1, 17), Vector2(p.size.x - 2, 1)), UiStyle.ACCENT)
	UiStyle.text(self, p.position + Vector2(6, 5), title(), UiStyle.TEXT)
	if in_game or page != &"root":
		var hint := "ESC CLOSE" if page == &"root" else "ESC BACK"
		UiStyle.text(self, Vector2(p.end.x - 6 - UiStyle.text_width(hint), p.position.y + 5), hint, UiStyle.TEXT_DIM)
	if note() != "":
		UiStyle.text_centered(self, p, p.position.y + 25, note(), UiStyle.AMBER)
	var list := rows()
	for i in list.size():
		var row: Dictionary = list[i]
		var r := _row_rect(i)
		var hov: bool = _hover == i and row.enabled
		draw_rect(r, UiStyle.PANEL_HI if hov else UiStyle.BG)
		UiStyle.frame(self, r, UiStyle.ACCENT if hov else UiStyle.EDGE)
		var c: Color = UiStyle.TEXT if hov else (UiStyle.TEXT_DIM if row.enabled else UiStyle.TEXT_FAINT)
		if row.value == "":
			UiStyle.text_centered(self, r, r.position.y + 6, row.label, c)
		else:
			UiStyle.text(self, r.position + Vector2(6, 6), row.label, c)
			UiStyle.text(self, Vector2(r.end.x - 6 - UiStyle.text_width(row.value), r.position.y + 6), row.value,
					UiStyle.ACCENT if hov else c)
	if message != "":
		UiStyle.text_centered(self, p, p.end.y - 12, message, UiStyle.GREEN)
