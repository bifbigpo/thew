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
	StaffCommands.add_action(ctx, officer_id, job_id, target)
	return ""
