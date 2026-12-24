class_name WitnessCommands
extends RefCounted
## Player commands on witnesses.


## Puts someone on a witness's door, or takes them off it. Paid each week from
## the budget. Returns "" or why not.
static func protect(ctx: GameContext, id: String, on: bool) -> String:
	if not WitnessQueries.section(ctx).has(id):
		return "No such witness."
	if on and not WitnessQueries.can_protect(ctx, id):
		return "There's nothing left to protect."
	var cost := int(WitnessQueries.data().protection_cost)
	var free := JobRules.money_free(ctx)
	if on and free >= 0 and free < cost:
		return "Not enough money: needs %d, %d free." % [cost, free]
	WitnessQueries.section(ctx)[id].protected = on
	if on:
		ctx.bus.publish(&"hit_called_off", {"victim": id})
	return ""
