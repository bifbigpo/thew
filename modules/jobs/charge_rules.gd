class_name ChargeRules
extends RefCounted
## What the DA charges a suspect with, from the evidence the unit holds
## (content/jobs/charges.json), and what became of people already charged.

## Two of the answers off_street gives.
const DEAD := "They are dead."
const JAILED := "In jail, awaiting trial."
const CHARGES_PATH := "res://content/jobs/charges.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = Content.load_json(CHARGES_PATH)
	return _data


## Ids of every charge the evidence supports, most serious first. Never empty.
static func charges_for(knowledge: Dictionary, person_id: String) -> Array:
	var evidence: Array = knowledge.people.get(person_id, {}).get("evidence", [])
	var out := []
	for c: Dictionary in data().charges:
		if evidence.any(func(e): return e.kind in c.evidence and (not e.kind in c.get("needs_crime", []) or _tied_to_crime(knowledge, e))):
			out.append(c.id)
	if out.is_empty():
		out.append(data().fallback.id)
	return out


static func _tied_to_crime(knowledge: Dictionary, evidence: Dictionary) -> bool:
	var item: Dictionary = knowledge.get("items", {}).get(evidence.get("item", ""), {})
	return item.get("crime", "") != "" or not item.get("crimes", []).is_empty()


## The murders the unit's evidence ties someone to.
static func murder_crimes(knowledge: Dictionary, person_id: String) -> Array:
	var out := []
	for e: Dictionary in knowledge.people.get(person_id, {}).get("evidence", []):
		var item: Dictionary = knowledge.get("items", {}).get(e.get("item", ""), {})
		for crime: String in [e.get("crime", ""), item.get("crime", "")] + item.get("crimes", []):
			if crime != "" and not crime in out:
				out.append(crime)
	return out


## "murder and drug dealing"
static func names(charge_ids: Array) -> String:
	var by_id := {data().fallback.id: data().fallback.name}
	for c: Dictionary in data().charges:
		by_id[c.id] = c.name
	return " and ".join(charge_ids.map(func(id): return by_id.get(id, id)))


## The last time the unit charged them: {week, charges, pc, outcome ("bailed"
## or "jailed")}, or {} if it never has.
static func record(ctx: GameContext, person_id: String) -> Dictionary:
	return ctx.state.section(&"jobs").get("charged", {}).get(person_id, {})


## Why someone can't be found on the street, or "".
static func off_street(ctx: GameContext, person_id: String) -> String:
	if ctx.state.section(&"jobs").get("custody", {}).has(person_id):
		return "Already in custody."
	if record(ctx, person_id).get("outcome", "") == "jailed":
		return JAILED
	if ctx.state.section(&"knowledge").incidents.any(func(i): return i.kind == "murder" and i.victim == person_id):
		return DEAD
	return ""


## Why a charged suspect can't be arrested again, or "". Someone out on bail
## needs new evidence, so the same case can't be charged twice.
static func rearrest_blocked(ctx: GameContext, person_id: String) -> String:
	var r := record(ctx, person_id)
	if not r.is_empty() and KnowledgeQueries.probable_cause(ctx.state.section(&"knowledge"), person_id) <= int(r.pc):
		return "Already charged. A new arrest needs new evidence."
	return ""
