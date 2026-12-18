class_name WiretapRules
extends RefCounted
## Wiretap rules from content/wiretap/wiretap.json.

const RULES_PATH := "res://content/wiretap/wiretap.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = Content.load_json(RULES_PATH)
	return _data
