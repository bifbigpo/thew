class_name ReportPopup
extends Control
## The sergeant's notes on the week just ended, over the office after End
## Week. Wheel or arrow keys scroll; the button, Enter, Space or Esc closes.
## A copy stays in the case files (REPORTS tab).

signal closed
signal open_files(week: int)
signal open_link(tab: String, id: String)

const PAD_SIZE := Vector2(440, 320)

var week := 0
var _report: Dictionary = {}
var _rows: Array = []
var _scroll := 0
var _fit := 0
var _hover := Vector2(-1, -1)
var _hits: Array = []


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP


## Shows the notes for that week, if there are any.
func open(for_week: int) -> void:
	var reports: Array = Game.ctx.state.section(&"weekly_report").get("reports", [])
	_report = {}
	for r: Dictionary in reports:
		if int(r.week) == for_week:
			_report = r
	if _report.is_empty():
		return
	week = for_week
	_rows = ReportNotes.rows(_report, ReportNotes.text_width_for(PAD_SIZE.x), Game.ctx.state.section(&"knowledge"))
	_scroll = 0
	visible = true
	queue_redraw()


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func _pad() -> Rect2:
	return Rect2(((size - PAD_SIZE) / 2.0).floor(), PAD_SIZE)


func _button(i: int) -> Rect2:
	var p := _pad()
	var w := 92.0
	return Rect2(p.end.x - (w + 8) * (i + 1), p.end.y - 20, w, 14)


func _scroll_by(d: int) -> void:
	_scroll = clampi(_scroll + d, 0, maxi(0, _rows.size() - _fit))
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = event.position
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_scroll_by(-1)
			MOUSE_BUTTON_WHEEL_DOWN:
				_scroll_by(1)
			MOUSE_BUTTON_LEFT:
				for h: Dictionary in _hits:
					if (h.rect as Rect2).has_point(event.position):
						close()
						open_link.emit(h.tab, h.id)
						accept_event()
						return
				if _button(0).has_point(event.position):
					close()
				elif _button(1).has_point(event.position):
					var w := week
					close()
					open_files.emit(w)
	accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey and event.pressed):
		return
	match event.keycode:
		KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if not event.echo:
				close()
		KEY_UP:
			_scroll_by(-1)
		KEY_DOWN:
			_scroll_by(1)
		KEY_PAGEUP:
			_scroll_by(-maxi(1, _fit - 1))
		KEY_PAGEDOWN:
			_scroll_by(maxi(1, _fit - 1))
	# Modal: keys don't reach the office or the options menu behind it.
	get_viewport().set_input_as_handled()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiStyle.SHADOW, 0.7))
	var p := _pad()
	var body := Rect2(p.position, p.size - Vector2(0, 24))
	_hits.clear()
	_fit = ReportNotes.draw_pad(self, body, "SGT'S NOTES - WEEK %d" % week, _rows, _scroll, _hits, _hover)
	var over_link := _hits.any(func(h): return (h.rect as Rect2).has_point(_hover))
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if over_link else Control.CURSOR_ARROW
	# the pad's last strip holds the buttons
	draw_rect(Rect2(p.position.x, body.end.y, p.size.x, 24), ReportNotes.PAD)
	UiStyle.frame(self, Rect2(p.position.x, body.end.y - 1, p.size.x, 25), ReportNotes.PAD_EDGE)
	if _rows.size() > _fit:
		var more := "%d-%d OF %d  (SCROLL)" % [_scroll + 1, mini(_scroll + _fit, _rows.size()), _rows.size()]
		UiStyle.text(self, Vector2(p.position.x + 10, p.end.y - 17), more, ReportNotes.INK_DIM, false)
	for i in 2:
		var b := _button(i)
		var hot := b.has_point(_hover)
		draw_rect(b, UiStyle.PANEL_HI if hot else UiStyle.PANEL)
		UiStyle.frame(self, b, UiStyle.EDGE_HI if hot else UiStyle.EDGE)
		UiStyle.text_centered(self, b, b.position.y + 3, "GOT IT" if i == 0 else "OPEN IN FILES", UiStyle.TEXT, false)
