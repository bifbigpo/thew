class_name CommandQueries
extends RefCounted
## Read-only questions about the command state section.

const RULES_PATH := "res://content/command/command.json"

static var _rules: Dictionary = {}


## A word for command's mood at this satisfaction, for screens.
static func mood(satisfaction: int) -> String:
	if _rules.is_empty():
		_rules = Content.load_json(RULES_PATH)
	var out := ""
	for m: Array in _rules.moods:
		if satisfaction >= int(m[0]):
			out = m[1]
	return out
