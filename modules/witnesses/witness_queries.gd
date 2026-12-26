class_name WitnessQueries
extends RefCounted
## Read-only questions about witnesses to murders.

const PATH := "res://content/witnesses/witnesses.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = Content.load_json(PATH)
	return _data


## Witness id -> {crime, seen_as, saw, status, visits, protected}. See witnesses_module.
static func section(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"witnesses").get_or_add("witnesses", {})


## Ids of the witnesses to a crime, in order.
static func of_crime(ctx: GameContext, crime_id: String) -> Array:
	var s := section(ctx)
	var out: Array = s.keys().filter(func(id): return s[id].crime == crime_id)
	out.sort()
	return out


static func name_of(ctx: GameContext, id: String) -> String:
	return ctx.state.section(&"city_sim").people[id].name


## "Hannah Marsh (murder of Dre Kerr)"
static func label(ctx: GameContext, id: String) -> String:
	var crime := KnowledgeQueries.incident(ctx.state.section(&"knowledge"), section(ctx)[id].crime)
	return "%s (murder of %s)" % [name_of(ctx, id), crime.get("victim_name", "?")]


## Where things stand, as the unit knows it.
static func status_text(ctx: GameContext, id: String) -> String:
	return {"wary": "Won't talk yet", "won": "Gave a statement", "scared": "Scared off", "dead": "Dead"}[section(ctx)[id].status]


## Why an officer can't try to win them over, or "".
static func check_win(ctx: GameContext, id: String) -> String:
	match section(ctx)[id].status:
		"won":
			return "They have already given a statement."
		"scared":
			return "They're too frightened to talk to us again."
		"dead":
			return "They're dead."
	return ""


## Someone who can still be protected.
static func can_protect(ctx: GameContext, id: String) -> bool:
	return section(ctx)[id].status in ["wary", "won"]


static func win_chance(ctx: GameContext, id: String, officer: Dictionary) -> float:
	var d: Dictionary = data().win
	var w: Dictionary = section(ctx)[id]
	return minf(float(d.max), float(d.base) + float(d.per_skill) * int(officer.get("skills", {}).get("street", 0))
		+ float(d.per_visit) * int(w.visits) + (float(d.protected) if w.protected else 0.0))
