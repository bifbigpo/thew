extends GameModule
## The wire. The unit taps a suspect's phone on a warrant (WiretapWarrants:
## an officer writes the affidavit, the DA backs it and a judge sets how long
## it runs). Every monitored call on a tapped phone
## in the week becomes an intercept: the conversation as text, coded words the
## player can highlight and pick a meaning for, and voice descriptions the
## player can attribute to suspects. Wrong decodes and attributions are never
## flagged (Liam's design); they only show up later.
##
## Jobs (jobs.json, "module": "wiretap"), on a known person:
##   tap_warrant   writes the affidavit; see WiretapWarrants. Takes the week.
##   monitor_wire  an officer sits on the person's live taps this week. A live
##                 tap nobody monitors records nothing that week. Every week
##                 monitored brings a new set of calls (Liam, 2026-12-27): it
##                 can't fail, unless they are locked up or dead.
## Each live tap costs weekly_cost a week from the budget (money_spent). A tap
## ends after the last week its warrant runs; the judge's length is final.
## Rules in content/wiretap/wiretap.json; wording in content/wiretap/routine.json
## (routine calls), content/city/lingo.json (calls about real gang actions) and
## content/wiretap/codes.json (what each coded word means).
##
## Each call's lines pass through the "call_script" pipeline (value: lines, caller
## first; context {call, city, people}), so another module can add to what is said.
##
## State section "wiretap" (what the player sees; the truth stays in city_sim):
##   warrants    person -> {judge, judge_name, judge_trait, pc, weeks, written_week, started_week, ends_week}
##   taps        phone -> {person, label, started_week, ends_week, status, unheard {week -> calls}}
##               person: the knowledge person id the warrant named. status: active, ended.
##               Active from started_week (the week after the paperwork).
##   monitored   person -> last week an officer monitored their taps
##   intercepts  [{id, week, day, minute, pertinent, medium, duration_seconds, tap_phone, other_phone, direction,
##                voices {a, b}, speakers {a, b}, lines [{speaker, text, phrase_ids}], phrases [{id, text, options}],
##                names [street names said on the call], decoded {phrase_id -> option index}, attributed {a, b}, attributed_by_hand {a, b}, read}]
##               pertinent: about business, so it can be evidence (WiretapEvidence).
##               thrown_out {a, b}: the player's reading of the call when the DA
##               rejected it as evidence against that side.
##               medium: "call", or "text" for a text exchange (no voices, no length).
##               Speaker a is always the tapped phone. direction: "out" when the
##               tapped phone made the call, "in" when it received it. speakers
##               holds the sim's people behind each voice; screens never show it,
##               it only lets a named voice be recognised on other calls. A line's text marks each coded
##               phrase as [text]; phrase_ids lists them in order. options are meaning
##               strings, the true one among decoys, shuffled.
##   voice_ids   sim person -> knowledge person the player last named that voice as
##               (WiretapCommands.attribute). Once a voice is named on one call it
##               is named on every other call it is heard on, past and future,
##               unless the player named that call's voice by hand (Liam, 2026-12-20).
##   next_intercept
##
## evidence_reviewed {person, note}: the unit is acting on its evidence
## against someone; this module has the DA check their calls and adds to note what the player is told.
## Events published: evidence_found and evidence_dropped {call} (WiretapEvidence), place_heard {place, source} (a place named on a call
## the unit heard), call_heard {call (as in city_sim), owner (whose phone was tapped)}, name_heard {name, call} (a street name said on one), tap_started {phone, person}, tap_granted {person, weeks, judge},
## tap_refused {person, pc}, tap_ended {phone, person}, intercepts_ready {week, count}.

const JOBS: Array[String] = ["tap_warrant", "monitor_wire"]
const ROUTINE_PATH := "res://content/wiretap/routine.json"

var _routine: Dictionary = {}
var _said: Array = []   # routine wording already used this week, so calls don't repeat


func rules() -> Dictionary:
	return WiretapRules.data()


func register(ctx: GameContext) -> void:
	_routine = Content.load_json(ROUTINE_PATH).topics
	ctx.turns.add_handler(TurnRunner.INTERCEPT, id, _on_intercept)
	ctx.bus.subscribe(&"run_job", func(p: Dictionary): _on_run_job(ctx, p))
	ctx.bus.subscribe(&"evidence_reviewed", func(p: Dictionary): p.note += WiretapEvidence.review_note(WiretapEvidence.review(ctx, p.person)))
	ctx.pipelines.add_filter(&"job_check", id, func(reason: Variant, c: Dictionary): return _check(ctx, reason, c))


func new_game(ctx: GameContext) -> void:
	var s := state(ctx)
	s.taps = {}
	s.warrants = {}
	s.monitored = {}
	s.intercepts = []
	s.voice_ids = {}
	s.next_intercept = 1


func _check(ctx: GameContext, reason: Variant, c: Dictionary) -> Variant:
	if reason != "" or not c.job in JOBS:
		return reason
	match c.job:
		"tap_warrant":
			return WiretapWarrants.check(ctx, c.target)
		"monitor_wire":
			if WiretapQueries.live_taps_of(state(ctx), c.target, ctx.state.week).is_empty():
				return "There's no live tap on them this week."
			var gone := ChargeRules.off_street(ctx, c.target)
			if gone != "":
				return "Their phone is silent. " + gone
	return reason


func _on_run_job(ctx: GameContext, p: Dictionary) -> void:
	match p.job:
		"tap_warrant":
			p.summary = WiretapWarrants.file(ctx, p.target, rng(ctx)).summary
		"monitor_wire":
			state(ctx).get_or_add("monitored", {})[p.target] = ctx.state.week
			p.summary = "Sat on the wire for %s." % KnowledgeQueries.display_name(ctx.state.section(&"knowledge"), p.target)


func _on_intercept(ctx: GameContext) -> void:
	var s := state(ctx)
	var city: Dictionary = ctx.state.section(&"city_sim")
	var week: int = ctx.state.week
	var calls := CityQueries.calls_in_week(city, week)
	calls.sort_custom(func(a, b): return [a.day, a.minute] < [b.day, b.minute])
	var count := 0
	_said.clear()
	for c: Dictionary in calls:
		for phone: String in [c.from_phone, c.to_phone]:
			if not WiretapQueries.is_live(s, phone, week):
				continue
			var tap: Dictionary = s.taps[phone]
			if int(s.get("monitored", {}).get(tap.person, -1)) != week:
				var unheard: Dictionary = tap.get_or_add("unheard", {})
				unheard[str(week)] = int(unheard.get(str(week), 0)) + 1
				continue
			s.intercepts.append(_intercept(ctx, city, c, phone))
			ctx.bus.publish(&"call_heard", {"call": c, "owner": c.from if c.from_phone == phone else c.to})
			for m: String in c.mentions:
				if city.places.has(m):
					ctx.bus.publish(&"place_heard", {"place": m, "source": "wire"})
			count += 1
			break
	_charge_and_end(ctx, s, week)
	ctx.bus.publish(&"intercepts_ready", {"week": week, "count": count})


## Each live tap costs its weekly fee; one whose warrant runs out this week ends.
func _charge_and_end(ctx: GameContext, s: Dictionary, week: int) -> void:
	var phones: Array = s.taps.keys()
	phones.sort()
	for phone: String in phones:
		var tap: Dictionary = s.taps[phone]
		if not WiretapQueries.is_live(s, phone, week):
			continue
		if int(rules().weekly_cost) > 0:
			ctx.bus.publish(&"money_spent", {"amount": int(rules().weekly_cost), "reason": "Wiretap line: %s" % tap.label})
		if week >= int(tap.ends_week):
			tap.status = "ended"
			ctx.bus.publish(&"tap_ended", {"phone": phone, "person": tap.person})


func _intercept(ctx: GameContext, city: Dictionary, c: Dictionary, tap_phone: String) -> Dictionary:
	var s := state(ctx)
	var r := rng(ctx)
	var tapped_called: bool = c.from_phone == tap_phone
	var a_person: String = c.from if tapped_called else c.to
	var b_person: String = c.to if tapped_called else c.from
	var script_info := {"call": c, "city": city, "people": []}
	var script: Array = ctx.pipelines.run(&"call_script", _script(city, c, r, script_info.people), script_info)
	var names := []
	for named: String in script_info.people:
		if not city.people[named].alias in names:
			names.append(city.people[named].alias)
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
	var texted: bool = c.get("medium", "call") == "text"
	var span: Array = rules().duration_seconds["pertinent" if c.pertinent else "chatter"]
	var entry := {
		"id": "i%d" % s.next_intercept, "week": c.week, "day": c.day, "minute": c.minute,
		"pertinent": c.pertinent,
		"medium": "text" if texted else "call",
		"duration_seconds": 0 if texted else r.randi_range(int(span[0]), int(span[1])),
		"tap_phone": tap_phone, "other_phone": c.to_phone if tapped_called else c.from_phone,
		"direction": "out" if tapped_called else "in",
		"voices": {"a": "", "b": ""} if texted else {"a": city.people[a_person].voice, "b": city.people[b_person].voice},
		"speakers": {"a": a_person, "b": b_person},
		"lines": lines, "phrases": phrases, "names": names, "decoded": {}, "read": false,
		"attributed": {"a": String(s.get("voice_ids", {}).get(a_person, "")),
			"b": String(s.get("voice_ids", {}).get(b_person, ""))},
		"attributed_by_hand": {"a": false, "b": false},
	}
	s.next_intercept += 1
	for heard: String in names:
		ctx.bus.publish(&"name_heard", {"name": heard, "call": entry.id})
	return entry


## The conversation as lines, caller first, alternating. Adds the id of anyone
## named in it to people.
func _script(city: Dictionary, c: Dictionary, r: RandomNumberGenerator, people: Array) -> Array:
	if c.has("script"):
		return c.script.duplicate()
	if c.get("line", "") != "":
		var replies: Array = rules().replies
		return [c.line, GameRng.pick(replies, r)]
	var place := ""
	var person := ""
	var person_id := ""
	for m: String in c.mentions:
		if city.places.has(m):
			place = city.places[m].name
		elif city.people.has(m):
			person = city.people[m].alias
			person_id = m
	var options: Array = _routine.get(c.topic, _routine.chatter).filter(func(ex: Array):
		var joined := " ".join(ex)
		return (place != "" or not joined.contains("{place}")) and (person != "" or not joined.contains("{person}")))
	if options.is_empty():
		options = _routine.chatter
	var fresh := options.filter(func(ex): return not ex in _said)
	var pick: Array = GameRng.pick(options if fresh.is_empty() else fresh, r)
	_said.append(pick)
	if " ".join(pick).contains("{person}"):
		people.append(person_id)
	return pick.map(func(t: String): return t.replace("{place}", place).replace("{person}", person))


## The true meaning of a coded phrase among decoys, shuffled.
func _options(phrase: String, r: RandomNumberGenerator) -> Array:
	var truth: String = WiretapEvidence.codes().get(phrase.to_lower(), "")
	var pool: Array = WiretapEvidence.codes().values().filter(func(m): return m != truth)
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
