class_name StaffCommands
extends RefCounted
## Stores the actions given to officers this week. Screens should go through
## JobCommands.plan, which checks the job, the target and the action points.


static func add_action(ctx: GameContext, officer_id: String, job_id: String, target: String) -> bool:
	var s := ctx.state.section(&"staff")
	if not s.officers.has(officer_id):
		return false
	if not s.assignments.has(officer_id):
		s.assignments[officer_id] = []
	s.assignments[officer_id].append({"job": job_id, "target": target})
	return true


static func remove_action(ctx: GameContext, officer_id: String, index: int) -> void:
	var list: Array = ctx.state.section(&"staff").assignments.get(officer_id, [])
	if index >= 0 and index < list.size():
		list.remove_at(index)


static func clear(ctx: GameContext, officer_id: String) -> void:
	ctx.state.section(&"staff").assignments.erase(officer_id)


## Hires an offered officer into a free slot. Their wage is paid weekly.
static func hire(ctx: GameContext, candidate_id: String) -> String:
	var problem := StaffRules.can_hire(ctx, candidate_id)
	if problem != "":
		return problem
	var s := ctx.state.section(&"staff")
	var c := StaffRules.candidate(s, candidate_id)
	s.candidates.erase(c)
	var officer := c.duplicate(true)
	officer.erase("id")
	officer.erase("expires_week")
	s.officers[candidate_id] = officer
	ctx.bus.publish(&"officer_hired", {"officer": candidate_id})
	return ""


## Lets an officer go; their planned actions go with them.
static func dismiss(ctx: GameContext, officer_id: String) -> String:
	var s := ctx.state.section(&"staff")
	if not s.officers.has(officer_id):
		return "No such officer."
	var blocked := CommandQueries.dismiss_blocked(ctx)
	if blocked != "":
		return blocked
	s.officers.erase(officer_id)
	s.assignments.erase(officer_id)
	ctx.bus.publish(&"officer_dismissed", {"officer": officer_id})
	return ""
