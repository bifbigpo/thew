extends GameModule
## The wire. The unit taps a suspect's phone (WiretapCommands.request_tap,
## which needs their number and probable cause). Every call on a tapped phone
## in the week becomes an intercept: the conversation as text, coded words the
## player can highlight and pick a meaning for, and voice descriptions the
## player can attribute to suspects. Wrong decodes and attributions are never
## flagged (Liam's design); they only show up later.
##
## Taps are goal-based: a tap lasts tap_weeks and must catch goal_pertinent
## pertinent calls in that time. Met, it renews; missed, it lapses.
## Rules in content/wiretap/wiretap.json; wording in content/wiretap/routine.json
## (routine calls), content/city/lingo.json (calls about real gang actions) and
## content/wiretap/codes.json (what each coded word means).
##
## State section "wiretap" (what the player sees; the truth stays in city_sim):
##   taps        phone -> {person, label, started_week, ends_week, goal {needed, found}, status}
##               person: the knowledge person id the warrant named. status: active, lapsed.
##   intercepts  [{id, week, day, minute, duration_seconds, tap_phone, other_phone,
##                voices {a, b}, lines [{speaker, text, phrase_ids}], phrases [{id, text, options}],
##                decoded {phrase_id -> option index}, attributed {a, b}, read}]
##               Speaker a is always the tapped phone. A line's text marks each coded
##               phrase as [text]; phrase_ids lists them in order. options are meaning
##               strings, the true one among decoys, shuffled.
##   next_intercept
##
## Events published: place_heard {place, source} (a place named on a call
## the unit heard), tap_started {phone, person}, tap_lapsed {phone, person},
## intercepts_ready {week, count}.

const ROUTINE_PATH := "res://content/wiretap/routine.json"
const CODES_PATH := "res://content/wiretap/codes.json"

var _routine: Dictionary = {}
var _codes: Dictionary = {}


func rules() -> Dictionary:
	return WiretapRules.data()


func register(ctx: GameContext) -> void:
	_routine = Content.load_json(ROUTINE_PATH).topics
	_codes = Content.load_json(CODES_PATH).codes
	ctx.turns.add_handler(TurnRunner.INTERCEPT, id, _on_intercept)


func new_game(ctx: GameContext) -> void:
	var s := state(ctx)
	s.taps = {}
	s.intercepts = []
	s.next_intercept = 1


func _on_intercept(ctx: GameContext) -> void:
	var s := state(ctx)
	var city: Dictionary = ctx.state.section(&"city_sim")
	var week: int = ctx.state.week
	var calls := CityQueries.calls_in_week(city, week)
	calls.sort_custom(func(a, b): return [a.day, a.minute] < [b.day, b.minute])
	var count := 0
	for c: Dictionary in calls:
		for phone: String in [c.from_phone, c.to_phone]:
			if s.taps.has(phone) and s.taps[phone].status == "active":
				s.intercepts.append(_intercept(ctx, city, c, phone))
				for m: String in c.mentions:
					if city.places.has(m):
						ctx.bus.publish(&"place_heard", {"place": m, "source": "wire"})
				count += 1
				if c.pertinent:
					s.taps[phone].goal.found += 1
				break
	_check_goals(ctx, s, week)
	ctx.bus.publish(&"intercepts_ready", {"week": week, "count": count})


## At the end of a tap's period: met goal renews it, missed goal lapses it.
func _check_goals(ctx: GameContext, s: Dictionary, week: int) -> void:
	for phone: String in s.taps:
		var tap: Dictionary = s.taps[phone]
		if tap.status != "active" or week < tap.ends_week:
			continue
		if tap.goal.found >= tap.goal.needed:
			tap.ends_week = week + int(rules().tap_weeks)
			tap.goal.found = 0
		else:
			tap.status = "lapsed"
			ctx.bus.publish(&"tap_lapsed", {"phone": phone, "person": tap.person})


func _intercept(ctx: GameContext, city: Dictionary, c: Dictionary, tap_phone: String) -> Dictionary:
	var s := state(ctx)
	var r := rng(ctx)
	var tapped_called: bool = c.from_phone == tap_phone
	var a_person: String = c.from if tapped_called else c.to
	var b_person: String = c.to if tapped_called else c.from
	var script: Array = _script(city, c, r)
	var lines := []
	var phrases := []
	for i in script.size():
		# The caller speaks first.
		var caller_side := "a" if tapped_called else "b"
		var other_side := "b" if tapped_called else "a"
		var text: String = script[i]
		var ids := []
		for m in RegEx.create_from_string("\\[([^\\]]+)\\]").search_all(text):
			var phrase_id := "p%d" % (phrases.size() + 1)
			phrases.append({"id": phrase_id, "text": m.get_string(1), "options": _options(m.get_string(1), r)})
			ids.append(phrase_id)
		lines.append({"speaker": caller_side if i % 2 == 0 else other_side, "text": text, "phrase_ids": ids})
	var span: Array = rules().duration_seconds["pertinent" if c.pertinent else "chatter"]
	var entry := {
		"id": "i%d" % s.next_intercept, "week": c.week, "day": c.day, "minute": c.minute,
		"duration_seconds": r.randi_range(int(span[0]), int(span[1])),
		"tap_phone": tap_phone, "other_phone": c.to_phone if tapped_called else c.from_phone,
		"voices": {"a": city.people[a_person].voice, "b": city.people[b_person].voice},
		"lines": lines, "phrases": phrases, "decoded": {}, "attributed": {"a": "", "b": ""}, "read": false,
	}
	s.next_intercept += 1
	return entry


## The conversation as lines, caller first, alternating.
func _script(city: Dictionary, c: Dictionary, r: RandomNumberGenerator) -> Array:
	if c.get("line", "") != "":
		var replies: Array = rules().replies
		return [c.line, replies[r.randi_range(0, replies.size() - 1)]]
	var place := ""
	var person := ""
	for m: String in c.mentions:
		if city.places.has(m):
			place = city.places[m].name
		elif city.people.has(m):
			person = city.people[m].alias
	var options: Array = _routine.get(c.topic, _routine.chatter).filter(func(ex: Array):
		var joined := " ".join(ex)
		return (place != "" or not joined.contains("{place}")) and (person != "" or not joined.contains("{person}")))
	if options.is_empty():
		options = _routine.chatter
	var pick: Array = options[r.randi_range(0, options.size() - 1)]
	return pick.map(func(t: String): return t.replace("{place}", place).replace("{person}", person))


## The true meaning of a coded phrase among decoys, shuffled.
func _options(phrase: String, r: RandomNumberGenerator) -> Array:
	var truth: String = _codes.get(phrase.to_lower(), "")
	var pool: Array = _codes.values().filter(func(m): return m != truth)
	pool.sort()
	var out := [truth] if truth != "" else []
	while out.size() < int(rules().decoy_options) + 1 and not pool.is_empty():
		out.append(pool.pop_at(r.randi_range(0, pool.size() - 1)))
	for i in range(out.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var t: Variant = out[i]
		out[i] = out[j]
		out[j] = t
	return out
