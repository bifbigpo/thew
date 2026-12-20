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
	var money := int(JobRules.job(job_id).get("money_cost", 0)) + StaffSchedule.overtime_pay(officer, actions) - overtime_before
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


## Charges someone in custody. The gang then bails them or they stay in jail.
static func charge(ctx: GameContext, person_id: String) -> String:
	var jobs: Dictionary = ctx.state.section(&"jobs")
	if not jobs.custody.has(person_id):
		return "Not in custody."
	jobs.custody.erase(person_id)
	ctx.bus.publish(&"evidence_found", {"kind": "charged", "person": person_id,
		"detail": "Charged", "source": "custody"})
	ctx.bus.publish(&"suspect_charged", {"person": person_id})
	return ""


## Lets someone in custody go without charge.
static func release(ctx: GameContext, person_id: String) -> String:
	var jobs: Dictionary = ctx.state.section(&"jobs")
	if not jobs.custody.has(person_id):
		return "Not in custody."
	jobs.custody.erase(person_id)
	ctx.bus.publish(&"suspect_released", {"person": person_id})
	return ""
