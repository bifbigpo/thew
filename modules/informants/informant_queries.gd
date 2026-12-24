class_name InformantQueries
extends RefCounted
## Read-only questions about loyalty and informants. Rules and wording come
## from content/informants/informants.json.
##
## The informant jobs aim at a person and a topic, as "<person id>|<topic>"
## (target); the topic is ALL for a full debrief.

const PATH := "res://content/informants/informants.json"
const ALL := "all"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = Content.load_json(PATH)
	return _data


## The section, with its keys filled in (saves from before this module lack them).
static func section(ctx: GameContext) -> Dictionary:
	var s := ctx.state.section(&"informants")
	for key in ["ties", "informants", "refused", "exposed"]:
		s.get_or_add(key, {})
	return s


# --- Loyalty ----------------------------------------------------------------

## A gang member's loyalty: {score (0-100), why (what weighs on them most)}.
## {} for someone who isn't in a gang. The charges and evidence only weigh on
## them while they are held.
static func loyalty(ctx: GameContext, person_id: String) -> Dictionary:
	var ties: Dictionary = section(ctx).ties.get(person_id, {})
	if ties.is_empty():
		return {}
	var d := data()
	var score := int(d.rank_loyalty.get(_rank(ctx, person_id), 80))
	var why := ""
	var most := 0
	for kind: String in ["family", "money", "temper"]:
		var tie: Dictionary = d[kind][int(ties[kind])]
		score -= int(tie.points)
		if int(tie.points) > most:
			most = int(tie.points)
			why = tie.why
	if ctx.state.section(&"jobs").get("custody", {}).has(person_id):
		var knowledge: Dictionary = ctx.state.section(&"knowledge")
		for c: String in ChargeRules.charges_for(knowledge, person_id):
			score -= int(d.charge_points.get(c, 0))
		var spare := KnowledgeQueries.probable_cause(knowledge, person_id) - int(KnowledgeQueries.pc_rules().threshold)
		score -= clampi(spare * int(d.evidence_per_point), 0, int(d.evidence_max))
	return {"score": clampi(score, 0, 100), "why": why}


## True for someone who won't flip whatever happens.
static func never_flips(ctx: GameContext, person_id: String) -> bool:
	return float(section(ctx).ties[person_id].never) < float(data().never.get(_rank(ctx, person_id), 0.0))


## The chance an officer flips someone who can be flipped.
static func flip_chance(ctx: GameContext, person_id: String, officer: Dictionary) -> float:
	var points := 100 - int(loyalty(ctx, person_id).score) + int(data().skill_bonus) * int(officer.get("skills", {}).get("investigation", 0))
	return clampf(points / 100.0, 0.0, 1.0)


static func check_flip(ctx: GameContext, person_id: String) -> String:
	if not ctx.state.section(&"jobs").get("custody", {}).has(person_id):
		return "They have to be under arrest first."
	if section(ctx).ties.get(person_id, {}).is_empty():
		return "They have nothing to trade."
	if active(ctx, person_id):
		return "They already talk to us."
	if section(ctx).refused.has(person_id):
		return "They will never talk."
	return ""


static func _rank(ctx: GameContext, person_id: String) -> String:
	return ctx.state.section(&"city_sim").people[person_id].rank


# --- Informants -------------------------------------------------------------

## An informant's record: {kind ("gang" or "addict"), place, week, status
## ("active", "killed", "shot" or "missing", see informant_lost), told, asked}, or {}.
static func informant(ctx: GameContext, person_id: String) -> Dictionary:
	return section(ctx).informants.get(person_id, {})


static func active(ctx: GameContext, person_id: String) -> bool:
	return informant(ctx, person_id).get("status", "") == "active"


## Everyone who talks to the unit now, in id order.
static func all_active(ctx: GameContext) -> Array:
	var out: Array = section(ctx).informants.keys().filter(func(p): return active(ctx, p))
	out.sort()
	return out


static func topics(ctx: GameContext, person_id: String) -> Array:
	return data().topics.get(informant(ctx, person_id).get("kind", ""), [])


static func target(person_id: String, topic: String) -> String:
	return "%s|%s" % [person_id, topic]


## {person, topic} from a job's target.
static func parse(job_target: String) -> Dictionary:
	return {"person": job_target.get_slice("|", 0), "topic": job_target.get_slice("|", 1) if "|" in job_target else ""}


## "Smoke: stash house"
static func target_label(ctx: GameContext, job_target: String) -> String:
	var t := parse(job_target)
	var who := KnowledgeQueries.display_name(ctx.state.section(&"knowledge"), t.person)
	for topic: Dictionary in topics(ctx, t.person):
		if topic.id == t.topic:
			return "%s: %s" % [who, topic.name.to_lower()]
	return who


static func check_meet(ctx: GameContext, job_id: String, job_target: String) -> String:
	var t := parse(job_target)
	match informant(ctx, t.person).get("status", ""):
		"active":
			pass
		"":
			return "They don't talk to us."
		_:
			return "They are gone."
	var off := ChargeRules.off_street(ctx, t.person)
	if off != "":
		return off
	if job_id == "debrief_informant":
		return "" if t.topic == ALL else "A debrief covers everything."
	return "" if topics(ctx, t.person).any(func(x): return x.id == t.topic) else "They can't help with that."
