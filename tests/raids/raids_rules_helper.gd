class_name RaidsRulesHelper
extends RefCounted
## Test helper: changes the raids module's rules for one test.

const MODULE := preload("res://modules/raids/raids_module.gd")


static func set_trash_chance(v: float) -> void:
	MODULE.rules()
	var d: Dictionary = MODULE._rules.duplicate(true)
	d.trash_find_chance = v
	MODULE._rules = d


static func reset() -> void:
	MODULE._rules = {}
