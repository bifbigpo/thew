class_name JobCommands
extends RefCounted
## Player commands for planning the week.


## Adds an action to an officer's week at {day, start} (day 0 = Monday), or
## at the first free time on their shift when day is -1. Returns "" on
## success, or why not.
static func plan(ctx: GameContext, officer_id: String, job_id: String, target: String,
		day: int = -1, start: int = -1) -> String:
	var staff: Dictionary = ctx.state.section(&"staff")
	if not staff.officers.has(officer_id):
		return "No such officer."
	var officer: Dictionary = staff.officers[officer_id]
	var problem := JobRules.check(ctx, job_id, target)
	if problem != "":
		return problem
	if not StaffRules.can_take(officer, job_id):
		return "%s won't do that job." % officer.name
	var free := JobRules.money_free(ctx)
	var actions: Array = staff.assignments.get(officer_id, [])
	var overtime_before := StaffSchedule.overtime_pay(officer, actions)
	var why := StaffCommands.add_action(ctx, officer_id, job_id, target, JobRules.hours(JobRules.job(job_id)), day, start)
	if why != "":
		return why
	# Refuse it again if the buy money and extra overtime can't be paid.
	actions = staff.assignments[officer_id]
	var money := JobRules.cost(ctx, job_id, target) + StaffSchedule.overtime_pay(officer, actions) - overtime_before
	if money > 0 and free >= 0 and money > free:
		StaffCommands.remove_action(ctx, officer_id, actions.size() - 1)
		return "Not enough money: needs %d, %d free." % [money, free]
	return ""


## Moves a planned action to another time, if it fits and any extra overtime
## can be paid. Returns "" or why not.
static func move(ctx: GameContext, officer_id: String, index: int, day: int, start: int) -> String:
	var staff: Dictionary = ctx.state.section(&"staff")
	if not staff.officers.has(officer_id):
		return "No such officer."
	var actions: Array = staff.assignments.get(officer_id, [])
	if index < 0 or index >= actions.size():
		return "No such action."
	var officer: Dictionary = staff.officers[officer_id]
	var free := JobRules.money_free(ctx)
	var before := StaffSchedule.overtime_pay(officer, actions)
	var was := Vector2i(int(actions[index].get("day", 0)), int(actions[index].get("start", 0)))
	var why := StaffCommands.move_action(ctx, officer_id, index, day, start)
	if why != "":
		return why
	var extra := StaffSchedule.overtime_pay(officer, actions) - before
	if extra > 0 and free >= 0 and extra > free:
		StaffCommands.move_action(ctx, officer_id, index, was.x, was.y)
		return "Not enough money for the overtime: needs %d, %d free." % [extra, free]
	return ""


## Where a job would go if the player leaves it to the squad: the earliest
## time it fits wholly on an officer's shift, and the officer with the best
## odds if several are free then. A job longer than any shift goes where it
## needs the least overtime. {officer, day, start}, or {why}.
static func next_slot(ctx: GameContext, job_id: String, target: String) -> Dictionary:
	var problem := JobRules.check(ctx, job_id, target)
	if problem != "":
		return {"why": problem}
	var staff: Dictionary = ctx.state.section(&"staff")
	var j := JobRules.job(job_id)
	var hours := JobRules.hours(j)
	var best := {}
	var willing := false
	for officer_id: String in staff.officers:
		var officer: Dictionary = staff.officers[officer_id]
		if not StaffRules.can_take(officer, job_id):
			continue
		willing = true
		var at := StaffSchedule.first_free(officer, staff.assignments.get(officer_id, []), hours)
		if at.x < 0:
			continue
		var overtime := StaffSchedule.action_overtime(officer, {"day": at.x, "start": at.y, "hours": hours})
		if overtime > 0 and hours <= StaffSchedule.longest_shift(officer):
			continue   # it would fit a shift, but none has room left
		var rank := [overtime, at.x * 24 + at.y, -JobRules.chance(officer, j)]
		if best.is_empty() or rank < best.rank:
			best = {"officer": officer_id, "day": at.x, "start": at.y, "rank": rank}
	if best.is_empty():
		return {"why": "No free shift space left this week." if willing else "Nobody on the squad will take that job."}
	best.erase("rank")
	return best


## Plans a job on a target in the next free shift space (next_slot).
## Returns "" on success, or why not.
static func plan_next(ctx: GameContext, job_id: String, target: String) -> String:
	var slot := next_slot(ctx, job_id, target)
	if slot.has("why"):
		return slot.why
	return plan(ctx, slot.officer, job_id, target, slot.day, slot.start)


## Where a job on a target is already planned this week: {officer, index}, or {}.
static func planned(ctx: GameContext, job_id: String, target: String) -> Dictionary:
	var assignments: Dictionary = ctx.state.section(&"staff").assignments
	for officer_id: String in assignments:
		for i in assignments[officer_id].size():
			if assignments[officer_id][i].job == job_id and assignments[officer_id][i].target == target:
				return {"officer": officer_id, "index": i}
	return {}


## Charges someone in custody. The DA picks the charges from the evidence
## (ChargeRules). The gang then bails them or they stay in jail; with no_bail
## (someone who gave a statement) they stay in jail whatever the gang thinks.
static func charge(ctx: GameContext, person_id: String, no_bail := false) -> String:
	var jobs: Dictionary = ctx.state.section(&"jobs")
	if not jobs.custody.has(person_id):
		return "Not in custody."
	jobs.custody.erase(person_id)
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	var charges := ChargeRules.charges_for(knowledge, person_id)
	jobs.get_or_add("charged", {})[person_id] = {"week": ctx.state.week, "charges": charges,
		"pc": KnowledgeQueries.probable_cause(knowledge, person_id), "outcome": ""}
	ctx.bus.publish(&"evidence_found", {"kind": "charged", "person": person_id,
		"detail": "Charged with %s" % ChargeRules.names(charges), "source": "the DA"})
	ctx.bus.publish(&"suspect_charged", {"person": person_id, "charges": charges, "no_bail": no_bail})
	return ""


## Lets someone in custody go without charge.
static func release(ctx: GameContext, person_id: String) -> String:
	var jobs: Dictionary = ctx.state.section(&"jobs")
	if not jobs.custody.has(person_id):
		return "Not in custody."
	jobs.custody.erase(person_id)
	ctx.bus.publish(&"suspect_released", {"person": person_id})
	return ""
