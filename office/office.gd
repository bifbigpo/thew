extends Control
## The office hub. For now: the week number, an End week button and a dev
## view of the gang's calls. Later it asks each enabled module for its screens
## (ModuleDef.screens) and shows them as places in the office.

@onready var _week_label: Label = $Margin/Column/WeekLabel
@onready var _modules_label: Label = $Margin/Column/ModulesLabel
@onready var _end_week: Button = $Margin/Column/EndWeek
@onready var _call_log: Label = $Margin/Column/Scroll/CallLog


func _ready() -> void:
	Game.ctx.new_game(randi())
	var names: PackedStringArray = []
	for module in Game.ctx.modules:
		names.append(module.def.display_name)
	_modules_label.text = "Modules: " + (", ".join(names) if not names.is_empty() else "none")
	_end_week.pressed.connect(_on_end_week)
	_refresh()


func _on_end_week() -> void:
	Game.ctx.end_week()
	_refresh()


func _refresh() -> void:
	_week_label.text = "Week %d" % Game.ctx.state.week
	_call_log.text = _describe_last_week()


## Temporary until the wire room exists: lists last week's calls as plain facts.
func _describe_last_week() -> String:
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
