class_name WireScreen
extends CloseupScreen
## The wire room close-up. Until intercepts and decoding exist this lists last
## week's calls as plain facts (the old dev view).

var _log: Label
var _scroll: ScrollContainer


func _ready() -> void:
	super()
	title = "WIRE ROOM"
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_log = Label.new()
	_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log.add_theme_color_override("font_color", UiStyle.TEXT)
	_scroll.add_child(_log)
	resized.connect(_layout)
	_layout()
	refresh()


func _layout() -> void:
	if _scroll:
		var r := content_rect()
		_scroll.position = r.position
		_scroll.size = r.size


func refresh() -> void:
	if _log == null:
		return
	subtitle = "WEEK %d" % (Game.ctx.state.week - 1) if Game.ctx.state.week > 1 else ""
	_log.text = describe_last_week()
	queue_redraw()


## Last week's calls as plain lines.
static func describe_last_week() -> String:
	if not Game.ctx.has_module(&"city_sim"):
		return "City sim is switched off."
	var city: Dictionary = Game.ctx.state.section(&"city_sim")
	var calls := CityQueries.calls_in_week(city, Game.ctx.state.week - 1)
	if calls.is_empty():
		return "No calls yet. Press End week."
	var lines: PackedStringArray = ["%s: %d calls" % [city.gang.name, calls.size()]]
	for c: Dictionary in calls:
		var mentions: PackedStringArray = []
		for m: String in c.mentions:
			mentions.append(city.people[m].alias if city.people.has(m) else city.places[m].name)
		lines.append("Day %d  %s > %s  %s%s" % [
			c.day, city.people[c.from].alias, city.people[c.to].alias, c.topic.replace("_", " "),
			(", about " + ", ".join(mentions)) if not mentions.is_empty() else ""])
	return "\n".join(lines)
