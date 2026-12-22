class_name RolesRules
extends RefCounted
## Role clue rules and wording from content/roles/roles.json.

const RULES_PATH := "res://content/roles/roles.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = Content.load_json(RULES_PATH)
	return _data


static func has_role(role: String) -> bool:
	return data().roles.any(func(r): return r.id == role)


static func role_name(role: String) -> String:
	for r: Dictionary in data().roles:
		if r.id == role:
			return r.name
	return role.replace("_", " ").capitalize()
