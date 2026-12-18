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


## Evidence kinds that show the person committed a crime.
const CRIME_EVIDENCE: Array[String] = ["photographed_buy"]


## Evidence of a crime on the person: what an arrest or subpoena needs.
static func has_probable_cause(knowledge: Dictionary, person_id: String) -> bool:
	if not knowledge.people.has(person_id):
		return false
	for e: Dictionary in knowledge.people[person_id].evidence:
		if e.kind in CRIME_EVIDENCE:
			return true
	return false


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
