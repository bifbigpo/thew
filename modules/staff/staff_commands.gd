class_name StaffCommands
extends RefCounted
## Stores the actions given to officers this week, each placed on the weekly
## schedule (StaffSchedule). Screens should go through JobCommands.plan, which
## checks the job, the target, the time and the money.


## Puts an action on the officer's week at {day, start}, or at the first free
## time on their shift when day is -1. Returns "" or why not.
static func add_action(ctx: GameContext, officer_id: String, job_id: String, target: String,
		hours: int = 1, day: int = -1, start: int = -1) -> String:
	var s := ctx.state.section(&"staff")
	if not s.officers.has(officer_id):
		return "No such officer."
	var actions: Array = s.assignments.get(officer_id, [])
	if day < 0:
		var at := StaffSchedule.first_free(s.officers[officer_id], actions, hours)
		if at.x < 0:
			return "No time left this week for that."
		day = at.x
		start = at.y
	var why := StaffSchedule.fits(actions, day, start, hours)
	if why != "":
		return why
	if not s.assignments.has(officer_id):
		s.assignments[officer_id] = []
	s.assignments[officer_id].append({"job": job_id, "target": target, "hours": hours, "day": day, "start": start})
	return ""


## Moves an action to another time. Returns "" or why not.
static func move_action(ctx: GameContext, officer_id: String, index: int, day: int, start: int) -> String:
	var list: Array = ctx.state.section(&"staff").assignments.get(officer_id, [])
	if index < 0 or index >= list.size():
		return "No such action."
	var a: Dictionary = list[index]
	var why := StaffSchedule.fits(list, day, start, int(a.get("hours", 1)), index)
	if why != "":
		return why
	a.day = day
	a.start = start
	return ""


static func remove_action(ctx: GameContext, officer_id: String, index: int) -> void:
	var list: Array = ctx.state.section(&"staff").assignments.get(officer_id, [])
	if index >= 0 and index < list.size():
		list.remove_at(index)


## Puts an officer on the day or night shift. Planned jobs stay where they are.
static func set_shift(ctx: GameContext, officer_id: String, shift: String) -> String:
	var s := ctx.state.section(&"staff")
	if not s.officers.has(officer_id):
		return "No such officer."
	if not StaffSchedule.data().shifts.has(shift):
		return "No such shift."
	s.officers[officer_id].shift = shift
	return ""


## Buys the office a coffee machine: tired officers lose less.
static func buy_coffee_machine(ctx: GameContext) -> String:
	var s := ctx.state.section(&"staff")
	if s.get("coffee_machine", false):
		return "The office already has one."
	var cost := int(StaffSchedule.data().coffee_machine_cost)
	if ctx.has_module(&"budget") and int(ctx.state.section(&"budget").balance) < cost:
		return "Not enough money: a coffee machine costs %d." % cost
	s.coffee_machine = true
	ctx.bus.publish(&"money_spent", {"amount": cost, "reason": "coffee machine"})
	return ""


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
