class_name WiretapEvidence
extends RefCounted
## Calls as evidence (Liam, 2026-12-27). A business call the unit has listened
## to counts against each voice the player named, once every coded word in it
## has a meaning. The player's word is taken for it: a wrong meaning or a wrong
## name counts just the same, until the evidence is used. Then the DA goes
## through the calls (review) and throws out the ones that don't hold up,
## without saying what was wrong with them.
##
## Evidence of kind "wire_call", its "call" being "<intercept id>/<side>".
## Points, and the most that calls alone can add up to, are in
## content/knowledge/probable_cause.json.

const KIND := "wire_call"
const CODES_PATH := "res://content/wiretap/codes.json"
const DAYS := ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

static var _codes: Dictionary = {}


static func codes() -> Dictionary:
	if _codes.is_empty():
		_codes = Content.load_json(CODES_PATH).codes
	return _codes


## Coded words in a call with no meaning picked yet.
static func undecoded(i: Dictionary) -> int:
	return i.phrases.filter(func(p): return not i.decoded.has(p.id)).size()


## The sides of a call that count against someone now: ["a", "b"] at most.
static func sides(i: Dictionary) -> Array:
	if not i.get("pertinent", false) or not i.read or undecoded(i) > 0:
		return []
	var out := []
	var named := {}
	for side: String in ["a", "b"]:
		var who := String(i.attributed[side])
		if who != "" and not named.has(who) and not is_thrown_out(i, side):
			named[who] = true
			out.append(side)
	return out


## The DA threw this side out and the player hasn't changed their mind since.
static func is_thrown_out(i: Dictionary, side: String) -> bool:
	return i.get("thrown_out", {}).get(side, "") == _reading(i, side)


## The player's reading of a call: who they named and what they decoded.
static func _reading(i: Dictionary, side: String) -> String:
	return "%s|%s" % [i.attributed[side], ",".join(i.phrases.map(func(p): return str(int(i.decoded.get(p.id, -1)))))]


## Brings the case files in line with how the player reads the calls.
static func sync(ctx: GameContext) -> void:
	var people: Dictionary = ctx.state.section(&"knowledge").people
	var held := {}   # call -> person id
	for person_id: String in people:
		for e: Dictionary in people[person_id].evidence:
			if e.kind == KIND:
				held[e.call] = person_id
	for i: Dictionary in ctx.state.section(&"wiretap").intercepts:
		if not i.get("pertinent", false):
			continue
		var counts := sides(i)
		for side: String in ["a", "b"]:
			var call := "%s/%s" % [i.id, side]
			var who := String(i.attributed[side]) if side in counts else ""
			if held.get(call, "") == who:
				continue
			if held.has(call):
				ctx.bus.publish(&"evidence_dropped", {"call": call})
			if who != "":
				ctx.bus.publish(&"evidence_found", {"kind": KIND, "person": who, "call": call,
					"detail": _detail(i), "source": "wire, week %d" % int(i.week)})


static func _detail(i: Dictionary) -> String:
	var said := String(i.lines[0].text).replace("[", "").replace("]", "")
	return "%s, %s %02d:%02d: \"%s\"" % ["Text" if i.get("medium", "call") == "text" else "Call",
		DAYS[clampi(int(i.day) - 1, 0, 6)], int(i.minute) / 60, int(i.minute) % 60, said]


## The DA goes through the calls held against someone. Those with a wrong word
## or the wrong name on the voice are thrown out. Returns how many.
static func review(ctx: GameContext, person_id: String) -> int:
	var out := 0
	for i: Dictionary in ctx.state.section(&"wiretap").intercepts:
		for side: String in sides(i):
			if i.attributed[side] == person_id and not _holds_up(i, side):
				i.get_or_add("thrown_out", {})[side] = _reading(i, side)
				out += 1
	if out > 0:
		sync(ctx)
	return out


static func _holds_up(i: Dictionary, side: String) -> bool:
	return i.attributed[side] == i.speakers[side] and i.phrases.all(func(p):
		return p.options[int(i.decoded[p.id])] == codes().get(String(p.text).to_lower(), ""))


## "The DA threw out 2 wire calls. ", or "" for none.
static func review_note(count: int) -> String:
	return "" if count == 0 else "The DA threw out %d wire call%s. " % [count, "" if count == 1 else "s"]
