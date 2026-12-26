class_name JobRules
extends RefCounted
## Which jobs exist, how many hours they take, and whether a job can be
## given to a target.

const JOBS_PATH := "res://content/jobs/jobs.json"
const GANG_TARGET := "gang"   # the target gang, for jobs aimed at the gang or a person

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
			if KnowledgeQueries.is_raided(knowledge.places[target]):
				return "The unit raided it, and the gang has moved out."
		"person":
			if not knowledge.people.has(target):
				return "The unit doesn't know that person."
		"gang_or_person":
			if target == "":
				return "Pick the gang or a target to ask about."
			if target != GANG_TARGET and not knowledge.people.has(target):
				return "The unit doesn't know that person."
		"incident":
			if KnowledgeQueries.incident(knowledge, target).is_empty():
				return "The unit doesn't know of that incident."
		"item":
			if not knowledge.get("items", {}).has(target):
				return "The unit doesn't hold that item."
		"family":
			if FamilyQueries.through(ctx, target) == "":
				return "The unit doesn't know them."
		"witness":
			if not WitnessQueries.section(ctx).has(target):
				return "The unit doesn't know them."
	match job_id:
		"arrest":
			if not KnowledgeQueries.has_probable_cause(knowledge, target):
				return "An arrest needs probable cause: %d of %d points." % [KnowledgeQueries.probable_cause(knowledge, target), int(KnowledgeQueries.pc_rules().threshold)]
			for why in [ChargeRules.off_street(ctx, target), ChargeRules.rearrest_blocked(ctx, target)]:
				if why != "":
					return why
		"follow":
			if not KnowledgeQueries.is_identified(knowledge, target):
				return "Following someone needs a photo of them."
			var held := ChargeRules.off_street(ctx, target)
			if held != "":
				return held
		"ask_narcotics":
			if KnowledgeQueries.knows(knowledge, target, "name") and KnowledgeQueries.knows(knowledge, target, "street_name"):
				return "The unit already has their name and street name."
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
## Otherwise skill and experience raise it, up to the cap.
static func chance(officer: Dictionary, j: Dictionary) -> float:
	if j.has("chance"):
		return float(j.chance)
	var d := data()
	var c: float = d.base_chance + d.per_skill_point * officer.skills.get(j.skill, 0)
	c += float(d.get("success_per_experience", 0.0)) * int(officer.get("experience", 0))
	return minf(c, d.max_chance)


## What a job costs if it succeeds. Modules can change it on the "job_cost"
## pipeline (context {job, target}).
static func cost(ctx: GameContext, job_id: String, target: String) -> int:
	return int(ctx.pipelines.run(&"job_cost", int(job(job_id).get("money_cost", 0)), {"job": job_id, "target": target}))


## How many hours the job takes on the schedule. Skill doesn't change it.
static func hours(j: Dictionary) -> int:
	return maxi(int(j.get("hours", 1)), 1)


## Money this week's planned actions will spend if they succeed, plus the
## overtime they need.
static func money_planned(ctx: GameContext) -> int:
	var staff: Dictionary = ctx.state.section(&"staff")
	var total := 0
	for officer_id: String in staff.assignments:
		for a: Dictionary in staff.assignments[officer_id]:
			total += cost(ctx, a.job, a.target)
		if staff.officers.has(officer_id):
			total += StaffSchedule.overtime_pay(staff.officers[officer_id], staff.assignments[officer_id])
	return total


## Money free to plan with, or -1 when the budget module is off (no limit).
static func money_free(ctx: GameContext) -> int:
	if not ctx.has_module(&"budget"):
		return -1
	return int(ctx.state.section(&"budget").balance) - money_planned(ctx)
