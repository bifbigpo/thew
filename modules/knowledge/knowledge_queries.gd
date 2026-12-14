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
