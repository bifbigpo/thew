class_name BoardRoles
extends RefCounted
## The board's PLACE KNOWN ROLES button (Liam, 2026-12-27): puts everyone whose
## role is on their file into a slot for that role. It works only from the case
## files. Someone photographed working a corner goes in that corner's column,
## with the corner's own card. The files don't say who answers to whom, so
## lieutenants, captains and corner columns take the first free spot, and the
## player moves them. Anyone already in a slot for their role stays put.

const CREW: Array[String] = ["money_taker", "runner", "lookout"]


## Returns {placed, already, left_over}: how many people were moved into a
## slot, were already in one, or have a role the chart has no (free) slot for.
static func place_known(ctx: GameContext) -> Dictionary:
	var out := {"placed": 0, "already": 0, "left_over": 0}
	for p: Dictionary in _known(ctx):
		var fits := _fits(ctx, p)
		if BoardCommands.slot_of(ctx, p.id) in fits:
			out.already += 1
			continue
		var free := fits.filter(func(slot): return BoardCommands.in_slot(ctx, slot) == "")
		if free.is_empty() and not p.gone:
			free = fits.filter(func(slot): return not _belongs(ctx, BoardCommands.in_slot(ctx, slot), slot))
		if free.is_empty():
			out.left_over += 1
			continue
		BoardCommands.settle(ctx, free[0], p.id)
		out.placed += 1
	return out


## Known members of the target gang whose role is known: {id, role, place,
## gone, week}. Those dead or in jail come last, so they never take a slot
## from someone still working; otherwise first learned, first placed.
static func _known(ctx: GameContext) -> Array:
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	var out := []
	for id: String in knowledge.people:
		var p := _person(ctx, id)
		if not p.is_empty():
			out.append(p)
	out.sort_custom(func(a, b): return [int(a.gone), a.week, a.id] < [int(b.gone), b.week, b.id])
	return out


static func _person(ctx: GameContext, id: String) -> Dictionary:
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	var city: Dictionary = ctx.state.section(&"city_sim")
	var known := KnowledgeQueries.role_of(knowledge, id)
	if known.is_empty() or city.people[id].gang != city.gang.id:
		return {}   # the chart is the target gang's
	return known.merged({"id": id, "gone": ChargeRules.off_street(ctx, id) in [ChargeRules.DEAD, ChargeRules.JAILED],
		"week": int(knowledge.people[id].facts.role.week)})


## The slots that suit someone, best first.
static func _fits(ctx: GameContext, p: Dictionary) -> Array:
	var corner_job: bool = p.role == "corner_boss" or p.role in CREW
	if not corner_job or p.place == "":
		return BoardChart.slots_for_role(p.role)
	var column := _column(ctx, p.place)
	if column == "":
		return []
	if p.role == "corner_boss":
		return ["cb_" + column]
	return range(1, int(BoardChart.config().crew_per_corner) + 1).map(func(n): return "crew_%s_%d" % [column, n])


## The chart column of a corner ("1_2_1"): where its card is, else the first
## column with nobody in it, else the first without a corner card. Its card is
## put there. "" if every column has another corner.
static func _column(ctx: GameContext, place_id: String) -> String:
	var card := "place/" + place_id
	var at := BoardCommands.slot_of(ctx, card)
	if at != "":
		return at.trim_prefix("corner_")
	var open: Array = BoardChart.slots_for_role("corner").map(func(s): return s.trim_prefix("corner_")).filter(
		func(column): return BoardCommands.in_slot(ctx, "corner_" + column) == "")
	if open.is_empty():
		return ""
	var empty := open.filter(func(column): return not BoardChart.slots().any(func(s):
		return (s.id == "cb_" + column or s.id.begins_with("crew_%s_" % column)) and BoardCommands.in_slot(ctx, s.id) != ""))
	var column: String = open[0] if empty.is_empty() else empty[0]
	BoardCommands.place(ctx, "corner_" + column, card)
	return column


## Whether the person in a slot is known to belong there and is still around.
static func _belongs(ctx: GameContext, id: String, slot: String) -> bool:
	var p := _person(ctx, id)
	return not p.is_empty() and not p.gone and slot in _fits(ctx, p)
