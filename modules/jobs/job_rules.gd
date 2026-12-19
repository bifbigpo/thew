class_name JobRules
extends RefCounted
## Which jobs exist, what they cost in action points, and whether a job can be
## given to a target.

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


## Returns "" if the job can be done on the target, otherwise the reason not.
static func check(ctx: GameContext, job_id: String, target: String) -> String:
	var j := job(job_id)
	if j.is_empty():
		return "No such job."
	if j.has("module") and not ctx.has_module(StringName(j.module)):
		return "%s needs the %s module." % [j.name, j.module]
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
		"incident":
			if KnowledgeQueries.incident(knowledge, target).is_empty():
				return "The unit doesn't know of that incident."
		"item":
			if not knowledge.get("items", {}).has(target):
				return "The unit doesn't hold that item."
	match job_id:
		"arrest":
			if not KnowledgeQueries.has_probable_cause(knowledge, target):
				return "An arrest needs probable cause: %d of %d points." % [KnowledgeQueries.probable_cause(knowledge, target), int(KnowledgeQueries.pc_rules().threshold)]
			if ctx.state.section(&"jobs").custody.has(target):
				return "Already in custody."
		"follow":
			if not KnowledgeQueries.is_identified(knowledge, target):
				return "Following someone needs a photo of them."
		"pull_records":
			if not KnowledgeQueries.knows(knowledge, target, "name"):
				return "Records need a legal name."
		"phone_records":
			if not KnowledgeQueries.knows(knowledge, target, "phone"):
				return "A subpoena needs a phone number."
			if not KnowledgeQueries.has_probable_cause(knowledge, target):
				return "A subpoena needs probable cause: %d of %d points." % [KnowledgeQueries.probable_cause(knowledge, target), int(KnowledgeQueries.pc_rules().threshold)]
	# Modules that own jobs add their own checks here.
	return ctx.pipelines.run(&"job_check", "", {"job": job_id, "target": target})


## A job with a fixed "chance" ignores skill (the module may roll its own odds).
static func chance(officer: Dictionary, j: Dictionary) -> float:
	if j.has("chance"):
		return float(j.chance)
	var d := data()
	return minf(d.base_chance + d.per_skill_point * officer.skills.get(j.skill, 0), d.max_chance)


## AP cost for this officer: skill in the job's skill takes points off.
static func cost(officer: Dictionary, j: Dictionary) -> int:
	var skill := int(officer.skills.get(j.skill, 0))
	var off := maxi(skill - 1, 0) / int(data().skill_points_per_ap_off)
	return maxi(int(j.ap_cost) - off, 1)


static func ap_used(ctx: GameContext, officer_id: String) -> int:
	var staff: Dictionary = ctx.state.section(&"staff")
	var officer: Dictionary = staff.officers[officer_id]
	var used := 0
	for a: Dictionary in staff.assignments.get(officer_id, []):
		var j := job(a.job)
		if not j.is_empty():
			used += cost(officer, j)
	return used


static func ap_left(ctx: GameContext, officer_id: String) -> int:
	var officer: Dictionary = ctx.state.section(&"staff").officers[officer_id]
	return StaffRules.action_points(officer) - ap_used(ctx, officer_id)


## Money this week's planned actions will spend if they succeed.
static func money_planned(ctx: GameContext) -> int:
	var total := 0
	for officer_id: String in ctx.state.section(&"staff").assignments:
		for a: Dictionary in ctx.state.section(&"staff").assignments[officer_id]:
			total += int(job(a.job).get("money_cost", 0))
	return total


## Money free to plan with, or -1 when the budget module is off (no limit).
static func money_free(ctx: GameContext) -> int:
	if not ctx.has_module(&"budget"):
		return -1
	return int(ctx.state.section(&"budget").balance) - money_planned(ctx)
