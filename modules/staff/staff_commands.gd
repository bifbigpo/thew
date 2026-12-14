class_name StaffCommands
extends RefCounted
## Player commands for the staff module, called by screens and tests.


## Gives an officer a job for this week, replacing any earlier one.
## The jobs module checks whether the job and target make sense
## (JobRules.check) before the screen calls this.
static func assign(ctx: GameContext, officer_id: String, job_id: String, target: String) -> bool:
	var s := ctx.state.section(&"staff")
	if not s.officers.has(officer_id):
		return false
	s.assignments[officer_id] = {"job": job_id, "target": target}
	return true


static func unassign(ctx: GameContext, officer_id: String) -> void:
	ctx.state.section(&"staff").assignments.erase(officer_id)
