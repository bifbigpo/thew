class_name KnowledgeQueries
extends RefCounted
## Read-only questions about the knowledge state section.


static func knows(knowledge: Dictionary, person_id: String, info_class: String) -> bool:
	return knowledge.people.has(person_id) and knowledge.people[person_id].facts.has(info_class)


static func fact(knowledge: Dictionary, person_id: String, info_class: String) -> String:
	if not knows(knowledge, person_id, info_class):
		return ""
	return str(knowledge.people[person_id].facts[info_class].value)


## A photo identifies someone well enough to follow or listen to them.
static func is_identified(knowledge: Dictionary, person_id: String) -> bool:
	return knows(knowledge, person_id, "photo")


## How the board names someone: real name, else street name, else their label.
static func display_name(knowledge: Dictionary, person_id: String) -> String:
	for info_class in ["name", "street_name"]:
		if knows(knowledge, person_id, info_class):
			return fact(knowledge, person_id, info_class)
	return knowledge.people[person_id].label if knowledge.people.has(person_id) else "?"


const PC_PATH := "res://content/knowledge/probable_cause.json"
static var _pc: Dictionary = {}


## Points and threshold from content/knowledge/probable_cause.json.
static func pc_rules() -> Dictionary:
	if _pc.is_empty():
		_pc = Content.load_json(PC_PATH)
	return _pc


## The probable cause score on a person: the points of every piece of
## evidence the unit holds on them.
static func probable_cause(knowledge: Dictionary, person_id: String) -> int:
	if not knowledge.people.has(person_id):
		return 0
	var points: Dictionary = pc_rules().points
	var total := 0
	for e: Dictionary in knowledge.people[person_id].evidence:
		total += int(points.get(e.kind, 0))
	return total


## What makes up a person's probable cause score: each piece of evidence that
## adds points, oldest first. Each: {kind, points, week, detail}
static func probable_cause_parts(knowledge: Dictionary, person_id: String) -> Array[Dictionary]:
	if not knowledge.people.has(person_id):
		return [] as Array[Dictionary]
	return _pc_parts(knowledge.people[person_id].evidence)


## The same for a place (a stash house's score, for instance).
static func place_probable_cause_parts(knowledge: Dictionary, place_id: String) -> Array[Dictionary]:
	if not knowledge.get("places", {}).has(place_id):
		return [] as Array[Dictionary]
	return _pc_parts(knowledge.places[place_id].evidence)


static func _pc_parts(evidence: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var points: Dictionary = pc_rules().points
	for e: Dictionary in evidence:
		var n := int(points.get(e.kind, 0))
		if n != 0:
			out.append({"kind": String(e.kind), "points": n, "week": int(e.get("week", 0)), "detail": String(e.get("detail", "")),
				"key": "ev/%d" % absi(hash(var_to_str(e)))})
	return out


## The probable cause score on a place: points of every piece of evidence on it.
static func place_probable_cause(knowledge: Dictionary, place_id: String) -> int:
	if not knowledge.places.has(place_id):
		return 0
	var points: Dictionary = pc_rules().points
	var total := 0
	for e: Dictionary in knowledge.places[place_id].evidence:
		total += int(points.get(e.kind, 0))
	return total


## Enough evidence for an arrest or a subpoena.
static func has_probable_cause(knowledge: Dictionary, person_id: String) -> bool:
	return probable_cause(knowledge, person_id) >= int(pc_rules().threshold)


## The known person whose phone this is, or "".
static func person_with_phone(knowledge: Dictionary, phone: String) -> String:
	for person_id: String in knowledge.people:
		if fact(knowledge, person_id, "phone") == phone:
			return person_id
	return ""


## Prints are on file for anyone the unit has arrested.
static func prints_on_file(knowledge: Dictionary, person_id: String) -> bool:
	if not knowledge.people.has(person_id):
		return false
	for e: Dictionary in knowledge.people[person_id].evidence:
		if e.kind == "arrest":
			return true
	return false


## The incident with this id, or {}.
static func incident(knowledge: Dictionary, incident_id: String) -> Dictionary:
	for i: Dictionary in knowledge.incidents:
		if i.id == incident_id and incident_id != "":
			return i
	return {}
