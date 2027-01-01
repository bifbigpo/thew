extends TestCase

const LT := "lt_1_1"


func _game() -> GameContext:
	var ctx := GameContext.create(PackedStringArray(["city_sim", "gang_war", "knowledge", "wiretap"]))
	ctx.new_game(3)
	return ctx


func _w(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"wiretap")


func _city(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"city_sim")


func _rng(seed_value: int = 1) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r


func _evidence(ctx: GameContext, person: String, kind: String) -> void:
	ctx.bus.publish(&"evidence_found", {"kind": kind, "person": person, "detail": "", "source": "test"})


## Puts a monitored tap on a person: affidavit this week, live from next week.
func _tap(ctx: GameContext, person: String) -> void:
	_give_pc_and_phone(ctx, person)
	check(WiretapWarrants.file(ctx, person, _rng()).granted, "tap granted")
	ctx.end_week()


## Ends the week with an officer on the person's wire.
func _monitored_week(ctx: GameContext, person: String) -> void:
	ctx.bus.publish(&"run_job", {"officer": "test", "officer_name": "Test", "job": "monitor_wire", "target": person, "summary": ""})
	ctx.end_week()


func _give_pc_and_phone(ctx: GameContext, person: String) -> void:
	ctx.bus.publish(&"fact_learned", {"person": person, "class": "phone", "value": _city(ctx).people[person].phone, "source": "test"})
	ctx.bus.publish(&"evidence_found", {"kind": "photographed_buy", "person": person, "detail": "", "source": "test"})


func test_an_affidavit_needs_a_phone_and_probable_cause() -> void:
	var ctx := _game()
	check(WiretapWarrants.check(ctx, LT).contains("phone number"), "needs a number")
	ctx.bus.publish(&"fact_learned", {"person": LT, "class": "phone", "value": _city(ctx).people[LT].phone, "source": "test"})
	check(WiretapWarrants.check(ctx, LT).contains("DA"), "needs PC")
	_evidence(ctx, LT, "photographed_buy")
	check_eq(WiretapWarrants.check(ctx, LT), "", "can file")
	var got := WiretapWarrants.file(ctx, LT, _rng())
	check(got.granted, "granted: " + got.summary)
	check(got.summary.contains("Exhaustion: passed"), "exhaustion shown")
	var phone: String = _city(ctx).people[LT].phone
	check_eq(WiretapQueries.active_taps(_w(ctx)), [phone], "granted")
	check(not WiretapQueries.is_live(_w(ctx), phone, ctx.state.week), "paperwork week: not live yet")
	check(WiretapQueries.is_live(_w(ctx), phone, ctx.state.week + 1), "live next week")
	check(WiretapWarrants.check(ctx, LT).contains("already"), "once")


func test_the_da_backs_four_points_about_half_the_time() -> void:
	var granted := 0
	for n in 40:
		var ctx := _game()
		ctx.bus.publish(&"fact_learned", {"person": LT, "class": "phone", "value": _city(ctx).people[LT].phone, "source": "test"})
		_evidence(ctx, LT, "witness")
		_evidence(ctx, LT, "witness")
		check_eq(KnowledgeQueries.probable_cause(ctx.state.section(&"knowledge"), LT), 4, "4 points")
		if WiretapWarrants.file(ctx, LT, _rng(n + 1)).granted:
			granted += 1
	check(granted > 8 and granted < 32, "about half granted: %d of 40" % granted)


func test_the_judge_sets_the_length() -> void:
	var seen := {}
	for n in 20:
		var ctx := _game()
		_give_pc_and_phone(ctx, LT)
		_evidence(ctx, LT, "witness")  # 7 points: strength 2
		check(WiretapWarrants.file(ctx, LT, _rng(n + 1)).granted, "granted")
		var w: Dictionary = _w(ctx).warrants[LT]
		var judge: Dictionary = WiretapWarrants.judges().filter(func(j): return j.id == w.judge)[0]
		check_eq(int(w.weeks), 4 + 2 + int(judge.weeks), "4 + PC strength + judge")
		check_eq(int(w.ends_week) - int(w.started_week) + 1, int(w.weeks), "runs that long")
		seen[w.judge] = true
	check(seen.has("voss"), "an ambitious judge came up")
	check_eq(WiretapWarrants.length_sum(4, 2, 2), "4 + 2 PC + 2 judge", "explained")
	check_eq(WiretapWarrants.length_sum(4, 0, -1), "4 - 1 judge", "explained")


func test_every_monitored_call_becomes_an_intercept() -> void:
	var ctx := _game()
	_tap(ctx, LT)
	_monitored_week(ctx, LT)
	var phone: String = _city(ctx).people[LT].phone
	var calls := CityQueries.calls_in_week(_city(ctx), 2).filter(func(c): return phone in [c.from_phone, c.to_phone])
	var got := WiretapQueries.intercepts_for_week(_w(ctx), 2)
	check(WiretapQueries.intercepts_for_week(_w(ctx), 1).is_empty(), "nothing in the paperwork week")
	check(not calls.is_empty(), "the lieutenant made calls")
	check_eq(got.size(), calls.size(), "one intercept per call")
	for i: Dictionary in got:
		check_eq(i.tap_phone, phone, "speaker a is the tapped phone")
		check(i.lines.size() >= 2, "a conversation")
		var texted: bool = i.medium == "text"
		check_eq(i.duration_seconds == 0, texted, "a call has a length, a text doesn't")
		check_eq(i.voices.a == "" and i.voices.b == "", texted, "a call has voices, a text doesn't")
		for line: Dictionary in i.lines:
			check(not line.text.contains("{"), "placeholders filled: " + line.text)
		for p: Dictionary in i.phrases:
			check(p.options.size() >= 2, "options for " + p.text)
		check_eq(WiretapQueries.unread_count(_w(ctx)) > 0, true, "unread")


func test_nobody_on_the_wire_hears_nothing() -> void:
	var ctx := _game()
	_tap(ctx, LT)
	check(JobRules.check(ctx, "monitor_wire", LT) == "", "monitor job open on a live tap")
	ctx.end_week()
	var phone: String = _city(ctx).people[LT].phone
	check(WiretapQueries.intercepts_for_week(_w(ctx), 2).is_empty(), "no intercepts")
	check(int(_w(ctx).taps[phone].unheard.get("2", 0)) > 0, "calls counted as unheard")


func test_monitoring_needs_a_live_tap() -> void:
	var ctx := _game()
	check(JobRules.check(ctx, "monitor_wire", LT).contains("no live tap"), "no tap")
	_give_pc_and_phone(ctx, LT)
	WiretapWarrants.file(ctx, LT, _rng())
	check(JobRules.check(ctx, "monitor_wire", LT).contains("no live tap"), "not live in the paperwork week")


func test_a_tap_ends_when_the_warrant_runs_out_and_costs_each_week() -> void:
	var ctx := GameContext.create(PackedStringArray(["city_sim", "gang_war", "knowledge", "budget", "wiretap"]))
	ctx.new_game(3)
	_tap(ctx, LT)
	var phone: String = _city(ctx).people[LT].phone
	var tap: Dictionary = _w(ctx).taps[phone]
	var weeks := int(tap.ends_week) - int(tap.started_week) + 1
	for n in weeks:
		check_eq(tap.status, "active", "running in week %d" % ctx.state.week)
		_monitored_week(ctx, LT)
	check_eq(tap.status, "ended", "ended, no renewal")
	var fees: Array = ctx.state.section(&"budget").ledger.filter(func(e): return String(e.reason).begins_with("Wiretap line"))
	check_eq(fees.size(), weeks, "one fee per live week")
	check_eq(int(fees[0].amount), -int(WiretapRules.data().weekly_cost), "fee")
	check_eq(WiretapWarrants.check(ctx, LT), "", "a new affidavit can be written")


func test_a_new_number_joins_the_running_warrant() -> void:
	var ctx := _game()
	_tap(ctx, LT)
	var w: Dictionary = _w(ctx).warrants[LT].duplicate()
	var new_phone := "555-0199"
	ctx.bus.publish(&"fact_learned", {"person": LT, "class": "phone", "value": new_phone, "source": "test"})
	check_eq(WiretapWarrants.check(ctx, LT), "", "can add the new number")
	var got := WiretapWarrants.file(ctx, LT, _rng())
	check(got.granted and got.summary.contains("new number"), got.summary)
	check_eq(_w(ctx).warrants[LT], w, "same warrant, no new judge")
	check_eq(int(_w(ctx).taps[new_phone].ends_week), int(w.ends_week), "runs to the warrant's end")
	check(not WiretapQueries.is_live(_w(ctx), new_phone, ctx.state.week), "another week of paperwork")


func test_the_wire_screen_explains_how_to_get_a_tap() -> void:
	var ctx := _game()
	check(WireScreen.show_how_to(_w(ctx)), "how-to with no tap")
	_give_pc_and_phone(ctx, LT)
	WiretapWarrants.file(ctx, LT, _rng())
	check(not WireScreen.show_how_to(_w(ctx)), "hidden once granted")
	check(WireScreen.tap_lines(ctx)[0].contains("LIVE WK 2"), "pending tap says when it starts")


func test_coded_phrases_offer_the_true_meaning() -> void:
	var ctx := _game()
	_tap(ctx, LT)
	for n in 3:
		_monitored_week(ctx, LT)
	var codes: Dictionary = Content.load_json("res://content/wiretap/codes.json").codes
	var seen := 0
	for i: Dictionary in _w(ctx).intercepts:
		for p: Dictionary in i.phrases:
			seen += 1
			check(codes[p.text.to_lower()] in p.options, "truth offered for " + p.text)
	check(seen > 0, "no coded phrases in 3 weeks")


func test_decode_and_attribute_are_stored_without_feedback() -> void:
	var ctx := _game()
	_tap(ctx, LT)
	for n in 3:
		_monitored_week(ctx, LT)
	var i: Dictionary = _w(ctx).intercepts.filter(func(x): return not x.phrases.is_empty())[0]
	check_eq(WiretapCommands.decode(ctx, i.id, i.phrases[0].id, 0), "", "decoded")
	check_eq(i.decoded[i.phrases[0].id], 0, "stored")
	check_eq(WiretapCommands.decode(ctx, i.id, i.phrases[0].id, 99), "No such option.", "bad option")
	check_eq(WiretapCommands.attribute(ctx, i.id, "a", LT), "", "attributed")
	check_eq(i.attributed.a, LT, "stored")
	check(WiretapCommands.attribute(ctx, i.id, "b", "nobody") != "", "unknown person refused")
	check_eq(WiretapCommands.mark_read(ctx, i.id), "", "read")


func test_calls_show_whether_the_tapped_phone_made_or_took_them() -> void:
	var ctx := _game()
	_tap(ctx, LT)
	for n in 3:
		_monitored_week(ctx, LT)
	var dirs := {}
	for i: Dictionary in _w(ctx).intercepts:
		var made := WiretapQueries.direction(i) == "out"
		dirs[i.direction] = true
		check_eq(i.lines[0].speaker, "a" if made else "b", "the caller speaks first")
	check(dirs.has("out") and dirs.has("in"), "both made and taken calls heard: %s" % [dirs.keys()])


func test_a_named_voice_is_named_on_its_other_calls() -> void:
	var ctx := _game()
	_tap(ctx, LT)
	for n in 2:
		_monitored_week(ctx, LT)
	var calls: Array = _w(ctx).intercepts
	check(calls.size() >= 3, "enough calls")
	var other: String = CityQueries.people_with_rank(_city(ctx), "leader", "harbour_boys")[0]
	ctx.bus.publish(&"fact_learned", {"person": other, "class": "street_name", "value": "X", "source": "test"})
	# A wrong name on the tapped voice of one call...
	check_eq(WiretapCommands.attribute(ctx, calls[0].id, "a", other), "", "named")
	for i: Dictionary in calls:
		check_eq(i.attributed.a, other, "same voice named on %s" % i.id)
	# ...is overruled by hand on another call, which then spreads instead.
	check_eq(WiretapCommands.attribute(ctx, calls[1].id, "a", LT), "", "renamed")
	check_eq(calls[0].attributed.a, other, "a hand-named call keeps its name")
	check_eq(calls[2].attributed.a, LT, "the rest follow the latest name")
	# New calls arrive already named.
	_monitored_week(ctx, LT)
	var last: Dictionary = _w(ctx).intercepts[-1]
	check_eq(last.attributed.a, LT, "a later call is named")
	check(not last.attributed_by_hand.a, "but not by hand")


func test_calls_about_real_hits_read_as_their_lingo_line() -> void:
	var ctx := _game()
	var city := _city(ctx)
	var rh: String = CityQueries.people_with_rank(city, "right_hand", "harbour_boys")[0]
	city.gangs.harbour_boys.aggression = 10.0   # hits are rare; make sure some are ordered
	city.gangs.harbour_boys.money = 100000
	_tap(ctx, rh)
	for n in 6:
		_monitored_week(ctx, rh)
	var tap: Dictionary = _w(ctx).taps[city.people[rh].phone]
	var first := int(tap.started_week)
	var last := int(tap.ends_week)
	var orders: Array = city.calls.filter(func(c): return c.about.get("kind", "") == "hit_ordered" and c.from == rh and c.week >= first and c.week <= last)
	check(not orders.is_empty(), "the right hand ordered no hits while tapped")
	var texts := []
	for i: Dictionary in _w(ctx).intercepts:
		texts.append(i.lines[0].text)
	for c: Dictionary in orders:
		check(c.line in texts, "intercepted: " + c.line)


# --- Calls as evidence ------------------------------------------------------

func _pc(ctx: GameContext, person: String) -> int:
	return KnowledgeQueries.probable_cause(ctx.state.section(&"knowledge"), person)


## Picks a meaning for every coded word: the true one, or a wrong one.
func _decode_all(ctx: GameContext, i: Dictionary, right: bool) -> void:
	for p: Dictionary in i.phrases:
		var truth: int = p.options.find(WiretapEvidence.codes()[p.text.to_lower()])
		WiretapCommands.decode(ctx, i.id, p.id, truth if right else (truth + 1) % p.options.size())


## A game with three heard weeks, and a coded business call on the wire.
func _heard() -> Array:
	var ctx := _game()
	_tap(ctx, LT)
	for n in 3:
		_monitored_week(ctx, LT)
	return [ctx, _w(ctx).intercepts.filter(func(x): return x.pertinent and not x.phrases.is_empty())[0]]


func test_a_call_is_evidence_once_decoded_and_named() -> void:
	var got := _heard()
	var ctx: GameContext = got[0]
	var i: Dictionary = got[1]
	var before := _pc(ctx, LT)
	WiretapCommands.attribute(ctx, i.id, "a", LT)
	check(WireScreen.evidence_line(ctx, i).contains("DECODE"), "words still to decode")
	var named_only := _pc(ctx, LT)
	_decode_all(ctx, i, true)
	check_eq(_pc(ctx, LT), named_only + 1, "one point")
	check(WireScreen.evidence_line(ctx, i).begins_with("EVIDENCE AGAINST"), "the screen says so")
	WiretapCommands.attribute(ctx, i.id, "a", "")
	check_eq(_pc(ctx, LT), before, "nobody named, no evidence")
	check(BoardScreen.items(ctx.state.section(&"knowledge")).all(func(c): return c.title != "wire call"), "calls stay off the board")


func test_small_talk_is_never_evidence() -> void:
	var ctx: GameContext = _heard()[0]
	var before := _pc(ctx, LT)
	for i: Dictionary in _w(ctx).intercepts.filter(func(x): return not x.pertinent):
		i.attributed.a = LT
		i.read = true
		check_eq(WireScreen.evidence_line(ctx, i), "", "says nothing")
	WiretapEvidence.sync(ctx)
	check_eq(_pc(ctx, LT), before, "no points")


func test_calls_alone_add_up_to_five_at_most() -> void:
	var ctx: GameContext = _heard()[0]
	var before := _pc(ctx, LT)
	var calls: Array = _w(ctx).intercepts.filter(func(x): return x.pertinent)
	check(calls.size() > 5, "%d business calls" % calls.size())
	WiretapCommands.attribute(ctx, calls[0].id, "a", LT)
	for i: Dictionary in calls:
		_decode_all(ctx, i, true)
		WiretapCommands.mark_read(ctx, i.id)
	check_eq(_pc(ctx, LT), before + 5, "capped")


func test_the_da_throws_out_calls_that_were_read_wrong() -> void:
	var got := _heard()
	var ctx: GameContext = got[0]
	var i: Dictionary = got[1]
	var before := _pc(ctx, LT)
	_decode_all(ctx, i, false)
	WiretapCommands.attribute(ctx, i.id, "a", LT)
	var wrong := _pc(ctx, LT)
	check(wrong > before, "a wrong reading counts, and nothing says it's wrong")
	check_eq(WiretapEvidence.review(ctx, LT), 1, "thrown out when it is used")
	check_eq(_pc(ctx, LT), wrong - 1, "the point is gone")
	check(WireScreen.evidence_line(ctx, i).contains("THREW"), "the call says so")
	check_eq(WiretapEvidence.review(ctx, LT), 0, "only once")
	_decode_all(ctx, i, true)
	check_eq(_pc(ctx, LT), wrong, "a new reading counts again")
	check_eq(WiretapEvidence.review(ctx, LT), 0, "and holds up")


func test_a_wrong_name_falls_apart_at_the_affidavit() -> void:
	var got := _heard()
	var ctx: GameContext = got[0]
	var other := "right_hand"
	ctx.bus.publish(&"fact_learned", {"person": other, "class": "phone", "value": _city(ctx).people[other].phone, "source": "test"})
	WiretapCommands.attribute(ctx, got[1].id, "a", other)   # really the lieutenant
	for i: Dictionary in _w(ctx).intercepts:
		_decode_all(ctx, i, true)
		WiretapCommands.mark_read(ctx, i.id)
	check_eq(_pc(ctx, other), 5, "looks like enough")
	check_eq(WiretapWarrants.check(ctx, other), "", "so the affidavit can be written")
	var filed := WiretapWarrants.file(ctx, other, _rng())
	check(not filed.granted and filed.summary.contains("threw out"), filed.summary)
	check_eq(_pc(ctx, other), 0, "nothing left")


func test_wire_evidence_survives_save_and_load() -> void:
	var got := _heard()
	var ctx: GameContext = got[0]
	_decode_all(ctx, got[1], false)
	WiretapCommands.attribute(ctx, got[1].id, "a", LT)
	WiretapEvidence.review(ctx, LT)
	var pc := _pc(ctx, LT)
	ctx.save_to("user://wire_test.json")
	var other := _game()
	other.load_from("user://wire_test.json")
	WiretapEvidence.sync(other)
	check_eq(_pc(other, LT), pc, "same score, still thrown out")
	DirAccess.remove_absolute("user://wire_test.json")


## Liam, 2026-12-27: each turn the wire is monitored brings another set.
func test_every_monitored_week_brings_a_new_set_even_when_tired() -> void:
	for seed_value in 6:
		var ctx := GameContext.create(ModuleLoader.read_enabled())
		ctx.new_game(seed_value + 1)
		_tap(ctx, LT)
		for n in 3:
			_city(ctx).people[LT].status = "active"   # whatever the war does
			ctx.state.section(&"knowledge").incidents.clear()
			# straight after a very long day, so the officer is tired
			var staff := ctx.state.section(&"staff")
			staff.assignments["ruiz"] = [{"job": "stop_and_id", "target": "corner_1_1_1", "hours": 20, "day": 1, "start": 0},
				{"job": "monitor_wire", "target": LT, "hours": 10, "day": 1, "start": 20}]
			check(StaffSchedule.is_tired(staff.officers.ruiz, staff.assignments.ruiz, staff.assignments.ruiz[1]), "tired")
			var week: int = ctx.state.week
			ctx.end_week()
			var got := WiretapQueries.intercepts_for_week(_w(ctx), week)
			check(got.size() >= 5 and got.size() <= 10, "seed %d week %d: %d heard" % [seed_value + 1, week, got.size()])


func test_a_phone_goes_silent_when_its_owner_is_held() -> void:
	var ctx := GameContext.create(ModuleLoader.read_enabled())
	ctx.new_game(3)
	_tap(ctx, LT)
	check_eq(JobRules.check(ctx, "monitor_wire", LT), "", "can be monitored")
	ctx.bus.publish(&"person_arrested", {"person": LT})
	check(JobRules.check(ctx, "monitor_wire", LT).contains("silent"), "and says why not once they're held")
