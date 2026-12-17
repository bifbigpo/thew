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
