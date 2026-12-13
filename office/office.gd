extends Control
## The office hub. For now: the week number and an End week button.
## Later it asks each enabled module for its screens (ModuleDef.screens) and
## shows them as places in the office.

@onready var _week_label: Label = $Margin/Column/WeekLabel
@onready var _modules_label: Label = $Margin/Column/ModulesLabel
@onready var _end_week: Button = $Margin/Column/EndWeek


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
