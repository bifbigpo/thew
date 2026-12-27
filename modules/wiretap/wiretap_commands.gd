class_name WiretapCommands
extends RefCounted
## Player commands on the wire. Each returns "" on success, or why not.
## Getting a tap is an officer job: see WiretapWarrants.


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
			i.read = true
			WiretapEvidence.sync(ctx)
			return ""
	return "No such phrase."


## Says whose voice a side of the call is (side "a" or "b"); "" clears it.
## The same voice on every other call, past and future, takes the same name,
## except where the player named that call's voice by hand. Right or wrong,
## nothing says which.
static func attribute(ctx: GameContext, intercept_id: String, side: String, person_id: String) -> String:
	var wire := ctx.state.section(&"wiretap")
	var i := WiretapQueries.intercept(wire, intercept_id)
	if i.is_empty():
		return "No such intercept."
	if not side in ["a", "b"]:
		return "No such speaker."
	if person_id != "" and not ctx.state.section(&"knowledge").people.has(person_id):
		return "The unit doesn't know that person."
	i.attributed[side] = person_id
	i.read = true
	i.get_or_add("attributed_by_hand", {})[side] = true
	var voice := String(i.get("speakers", {}).get(side, ""))
	if voice == "":
		WiretapEvidence.sync(ctx)
		return ""
	wire.get_or_add("voice_ids", {})[voice] = person_id
	for other: Dictionary in wire.intercepts:
		for s: String in ["a", "b"]:
			if String(other.get("speakers", {}).get(s, "")) == voice and not other.get("attributed_by_hand", {}).get(s, false):
				other.attributed[s] = person_id
	WiretapEvidence.sync(ctx)
	return ""


static func mark_read(ctx: GameContext, intercept_id: String) -> String:
	var i := WiretapQueries.intercept(ctx.state.section(&"wiretap"), intercept_id)
	if i.is_empty():
		return "No such intercept."
	if not i.read:
		i.read = true
		WiretapEvidence.sync(ctx)
	return ""
