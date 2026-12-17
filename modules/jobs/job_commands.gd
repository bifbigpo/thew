class_name JobCommands
extends RefCounted
## Player commands for planning the week.


## Adds an action to an officer's week. Returns "" on success, or why not.
static func plan(ctx: GameContext, officer_id: String, job_id: String, target: String) -> String:
	var staff: Dictionary = ctx.state.section(&"staff")
	if not staff.officers.has(officer_id):
		return "No such officer."
	var officer: Dictionary = staff.officers[officer_id]
	var problem := JobRules.check(ctx, job_id, target)
	if problem != "":
		return problem
	if not StaffRules.can_take(officer, job_id):
		return "%s won't do that job." % officer.name
	var price := JobRules.cost(officer, JobRules.job(job_id))
	if price > JobRules.ap_left(ctx, officer_id):
		return "Not enough action points: needs %d, %d left." % [price, JobRules.ap_left(ctx, officer_id)]
	var money := int(JobRules.job(job_id).get("money_cost", 0))
	var free := JobRules.money_free(ctx)
	if money > 0 and free >= 0 and money > free:
		return "Not enough money: needs %d, %d free." % [money, free]
	StaffCommands.add_action(ctx, officer_id, job_id, target)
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
