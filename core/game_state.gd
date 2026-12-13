class_name GameState
extends RefCounted
## Everything that gets saved. Each module owns one section, keyed by its id.
## Modules may read other sections but only write their own.
## A section belonging to a switched-off module is kept untouched, so switching
## the module back on restores its data.

const SAVE_VERSION := 1

var week: int = 1
var sections: Dictionary = {}  # String module id -> Dictionary


## The module's own section, created empty on first use.
func section(module_id: StringName) -> Dictionary:
	var key := String(module_id)
	if not sections.has(key):
		sections[key] = {}
	return sections[key]


func to_dict() -> Dictionary:
	return {"week": week, "sections": sections.duplicate(true)}


func load_dict(data: Dictionary) -> void:
	week = data.get("week", 1)
	sections = data.get("sections", {}).duplicate(true)
