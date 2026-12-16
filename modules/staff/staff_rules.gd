class_name StaffRules
extends RefCounted
## Action points and trait rules, from content/staff/traits.json.

const TRAITS_PATH := "res://content/staff/traits.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = Content.load_json(TRAITS_PATH)
	return _data


## Action points per week: base + experience + personality and flaw modifiers.
static func action_points(officer: Dictionary) -> int:
	var ap := int(data().base_ap) + int(officer.get("experience", 0))
	for t in _traits(officer):
		ap += int(t.get("ap", 0))
	return maxi(ap, 0)


## Whether the officer's personality or flaw rules a job out.
static func can_take(officer: Dictionary, job_id: String) -> bool:
	for t in _traits(officer):
		if job_id in t.get("blocked_jobs", []):
			return false
	return true


static func _traits(officer: Dictionary) -> Array:
	var out := []
	for key in [officer.get("personality", ""), officer.get("flaw", "")]:
		if key != "" and data().traits.has(key):
			out.append(data().traits[key])
	return out
