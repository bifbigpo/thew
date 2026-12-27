class_name KnowledgeQueries
extends RefCounted
## Read-only questions about the knowledge state section.


static func knows(knowledge: Dictionary, person_id: String, info_class: String) -> bool:
	return knowledge.people.has(person_id) and knowledge.people[person_id].facts.has(info_class)


static func fact(knowledge: Dictionary, person_id: String, info_class: String) -> String:
	if not knows(knowledge, person_id, info_class):
		return ""
	return str(knowledge.people[person_id].facts[info_class].value)


## How the files word the jobs seen on the street, as "<job> at <place>".
const POST_NAMES := {
	"corner_boss": "Corner boss", "money_taker": "Takes the money and signals",
	"runner": "Fetches from the street stash", "lookout": "Lookout",
	"stash_runner": "Runs the stash house",
}


## The role on someone's file: {role (rank id), place (id, or "" if the file
## doesn't say where)}, or {} if it isn't known.
static func role_of(knowledge: Dictionary, person_id: String) -> Dictionary:
	var value := fact(knowledge, person_id, "role")
	if value == "":
		return {}
	var place := ""
	for place_id: String in knowledge.places:
		var at := " at " + String(knowledge.places[place_id].name)
		if value.ends_with(at):
			place = place_id
			value = value.trim_suffix(at)
			break
	for rank: String in POST_NAMES:
		if value == POST_NAMES[rank]:
			return {"role": rank, "place": place}
	return {"role": value.to_lower().replace(" ", "_"), "place": place}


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
	return _score(probable_cause_parts(knowledge, person_id))


## The probable cause score on a place: points of every piece of evidence on it.
static func place_probable_cause(knowledge: Dictionary, place_id: String) -> int:
	return _score(place_probable_cause_parts(knowledge, place_id))


static func _score(parts: Array[Dictionary]) -> int:
	return parts.reduce(func(total: int, part: Dictionary): return total + part.points, 0)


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
	var most: Dictionary = pc_rules().get("max_points", {})
	var so_far := {}   # kind -> points, for kinds with a ceiling
	for e: Dictionary in evidence:
		var n := int(points.get(e.kind, 0))
		if most.has(e.kind):
			n = mini(n, int(most[e.kind]) - int(so_far.get(e.kind, 0)))
			so_far[e.kind] = int(so_far.get(e.kind, 0)) + n
		if n != 0:
			out.append({"kind": String(e.kind), "points": n, "week": int(e.get("week", 0)), "detail": String(e.get("detail", "")),
				"key": evidence_key(e)})
	return out


## The unit has raided this place, so the gang has left it.
static func is_raided(place: Dictionary) -> bool:
	return place.get("evidence", []).any(func(e): return e.kind == "raided")


## Enough evidence for an arrest or a subpoena.
static func has_probable_cause(knowledge: Dictionary, person_id: String) -> bool:
	return probable_cause(knowledge, person_id) >= int(pc_rules().threshold)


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


## The key of a piece of evidence: its card on the board, its row in the files.
static func evidence_key(e: Dictionary) -> String:
	return "ev/%d" % absi(hash(var_to_str(e)))


## The key of a crime, used the same way.
static func crime_key(knowledge: Dictionary, crime: Dictionary) -> String:
	var id := String(crime.get("id", ""))
	return "crime/" + (id if id != "" else str(knowledge.get("incidents", []).find(crime)))
