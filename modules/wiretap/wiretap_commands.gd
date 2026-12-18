class_name WiretapCommands
extends RefCounted
## Player commands on the wire. Each returns "" on success, or why not.


## Puts a tap on a suspect's phone. Needs their number and probable cause.
static func request_tap(ctx: GameContext, person_id: String) -> String:
	if not ctx.has_module(&"wiretap"):
		return "No wire room."
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	var wire: Dictionary = ctx.state.section(&"wiretap")
	if not knowledge.people.has(person_id):
		return "The unit doesn't know that person."
	var phone := KnowledgeQueries.fact(knowledge, person_id, "phone")
	if phone == "":
		return "A tap needs their phone number."
	if wire.taps.has(phone) and wire.taps[phone].status == "active":
		return "That phone is already tapped."
	if not KnowledgeQueries.has_probable_cause(knowledge, person_id):
		return "A tap warrant needs probable cause: %d of %d points." % [
			KnowledgeQueries.probable_cause(knowledge, person_id), int(KnowledgeQueries.pc_rules().threshold)]
	var rules := WiretapRules.data()
	wire.taps[phone] = {"person": person_id, "label": KnowledgeQueries.display_name(knowledge, person_id),
		"started_week": ctx.state.week, "ends_week": ctx.state.week + int(rules.tap_weeks) - 1,
		"goal": {"needed": int(rules.goal_pertinent), "found": 0}, "status": "active"}
	ctx.bus.publish(&"tap_started", {"phone": phone, "person": person_id})
	return ""


## Picks a meaning for a coded phrase. Right or wrong, nothing says which.
static func decode(ctx: GameContext, intercept_id: String, phrase_id: String, option_index: int) -> String:
	var i := WiretapQueries.intercept(ctx.state.section(&"wiretap"), intercept_id)
	if i.is_empty():
		return "No such intercept."
	for p: Dictionary in i.phrases:
		if p.id == phrase_id:
			if option_index < 0 or option_index >= p.options.size():
				return "No such option."
			i.decoded[phrase_id] = option_index
			return ""
	return "No such phrase."


## Says whose voice a side of the call is (side "a" or "b"); "" clears it.
static func attribute(ctx: GameContext, intercept_id: String, side: String, person_id: String) -> String:
	var i := WiretapQueries.intercept(ctx.state.section(&"wiretap"), intercept_id)
	if i.is_empty():
		return "No such intercept."
	if not side in ["a", "b"]:
		return "No such speaker."
	if person_id != "" and not ctx.state.section(&"knowledge").people.has(person_id):
		return "The unit doesn't know that person."
	i.attributed[side] = person_id
	return ""


static func mark_read(ctx: GameContext, intercept_id: String) -> String:
	var i := WiretapQueries.intercept(ctx.state.section(&"wiretap"), intercept_id)
	if i.is_empty():
		return "No such intercept."
	i.read = true
	return ""
