class_name StaffRules
extends RefCounted
## Action points and trait rules, from content/staff/traits.json.

const TRAITS_PATH := "res://content/staff/traits.json"
const HIRING_PATH := "res://content/staff/hiring.json"

static var _data: Dictionary = {}
static var _hiring: Dictionary = {}


static func hiring() -> Dictionary:
	if _hiring.is_empty():
		_hiring = Content.load_json(HIRING_PATH)
	return _hiring


## Weekly wage from skills and experience.
static func wage(officer: Dictionary) -> int:
	var h := hiring()
	var points := 0
	for v in officer.get("skills", {}).values():
		points += int(v)
	return int(h.base_wage) + int(h.wage_per_skill_point) * points + int(h.wage_per_experience) * int(officer.get("experience", 0))


## Why this candidate can't be hired now, or "".
static func can_hire(ctx: GameContext, candidate_id: String) -> String:
	var s: Dictionary = ctx.state.section(&"staff")
	var c := candidate(s, candidate_id)
	if c.is_empty():
		return "No such candidate."
	if s.officers.size() >= int(s.max_officers):
		return "No free slots: the unit has %d of %d officers." % [s.officers.size(), s.max_officers]
	if ctx.has_module(&"budget") and int(ctx.state.section(&"budget").balance) < int(c.wage):
		return "Not enough money for the first week's wage (%d)." % c.wage
	return ""


static func candidate(s: Dictionary, candidate_id: String) -> Dictionary:
	for c: Dictionary in s.get("candidates", []):
		if c.id == candidate_id:
			return c
	return {}


## Total weekly wages.
static func wage_bill(s: Dictionary) -> int:
	var total := 0
	for o: Dictionary in s.officers.values():
		total += int(o.get("wage", 0))
	return total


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
