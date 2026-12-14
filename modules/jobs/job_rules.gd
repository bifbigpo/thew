class_name JobRules
extends RefCounted
## Which jobs exist and whether a job can be given to a target.

const JOBS_PATH := "res://content/jobs/jobs.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = Content.load_json(JOBS_PATH)
	return _data


static func job(job_id: String) -> Dictionary:
	for j: Dictionary in data().jobs:
		if j.id == job_id:
			return j
	return {}


## Returns "" if the job can be done, otherwise the reason it cannot.
static func check(ctx: GameContext, job_id: String, target: String) -> String:
	var j := job(job_id)
	if j.is_empty():
		return "No such job."
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	match j.target:
		"place":
			if not knowledge.places.has(target):
				return "The unit doesn't know that place."
			if not knowledge.places[target].kind in j.place_kinds:
				return "%s can't be done at a %s." % [j.name, knowledge.places[target].kind.replace("_", " ")]
		"person":
			if not knowledge.people.has(target):
				return "The unit doesn't know that person."
			if job_id == "pull_records" and not (KnowledgeQueries.knows(knowledge, target, "photo")
					or KnowledgeQueries.knows(knowledge, target, "street_name")):
				return "Records need at least a photo or a street name."
	return ""


static func chance(officer: Dictionary, j: Dictionary) -> float:
	var d := data()
	return minf(d.base_chance + d.per_skill_point * officer.skills.get(j.skill, 0), d.max_chance)
