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


func _give_pc_and_phone(ctx: GameContext, person: String) -> void:
	ctx.bus.publish(&"fact_learned", {"person": person, "class": "phone", "value": _city(ctx).people[person].phone, "source": "test"})
	ctx.bus.publish(&"evidence_found", {"kind": "photographed_buy", "person": person, "detail": "", "source": "test"})


func test_a_tap_needs_a_phone_and_probable_cause() -> void:
	var ctx := _game()
	check(WiretapCommands.request_tap(ctx, LT).contains("phone number"), "needs a number")
	ctx.bus.publish(&"fact_learned", {"person": LT, "class": "phone", "value": _city(ctx).people[LT].phone, "source": "test"})
	check(WiretapCommands.request_tap(ctx, LT).contains("probable cause"), "needs PC")
	ctx.bus.publish(&"evidence_found", {"kind": "photographed_buy", "person": LT, "detail": "", "source": "test"})
	check_eq(WiretapCommands.request_tap(ctx, LT), "", "granted")
	check_eq(WiretapQueries.active_taps(_w(ctx)), [_city(ctx).people[LT].phone], "active")
	check(WiretapCommands.request_tap(ctx, LT).contains("already"), "once")


func test_every_call_on_a_tapped_phone_becomes_an_intercept() -> void:
	var ctx := _game()
	_give_pc_and_phone(ctx, LT)
	WiretapCommands.request_tap(ctx, LT)
	ctx.end_week()
	var phone: String = _city(ctx).people[LT].phone
	var calls := CityQueries.calls_in_week(_city(ctx), 1).filter(func(c): return phone in [c.from_phone, c.to_phone])
	var got := WiretapQueries.intercepts_for_week(_w(ctx), 1)
	check(not calls.is_empty(), "the lieutenant made calls")
	check_eq(got.size(), calls.size(), "one intercept per call")
	for i: Dictionary in got:
		check_eq(i.tap_phone, phone, "speaker a is the tapped phone")
		check(i.lines.size() >= 2, "a conversation")
		check(i.duration_seconds > 0, "duration")
		check(i.voices.a != "" and i.voices.b != "", "voices")
		for line: Dictionary in i.lines:
			check(not line.text.contains("{"), "placeholders filled: " + line.text)
		for p: Dictionary in i.phrases:
			check(p.options.size() >= 2, "options for " + p.text)
		check_eq(WiretapQueries.unread_count(_w(ctx)) > 0, true, "unread")


func test_coded_phrases_offer_the_true_meaning() -> void:
	var ctx := _game()
	_give_pc_and_phone(ctx, LT)
	WiretapCommands.request_tap(ctx, LT)
	for n in 3:
		ctx.end_week()
	var codes: Dictionary = Content.load_json("res://content/wiretap/codes.json").codes
	var seen := 0
	for i: Dictionary in _w(ctx).intercepts:
		for p: Dictionary in i.phrases:
			seen += 1
			check(codes[p.text.to_lower()] in p.options, "truth offered for " + p.text)
	check(seen > 0, "no coded phrases in 3 weeks")


func test_decode_and_attribute_are_stored_without_feedback() -> void:
	var ctx := _game()
	_give_pc_and_phone(ctx, LT)
	WiretapCommands.request_tap(ctx, LT)
	for n in 3:
		ctx.end_week()
	var i: Dictionary = _w(ctx).intercepts.filter(func(x): return not x.phrases.is_empty())[0]
	check_eq(WiretapCommands.decode(ctx, i.id, i.phrases[0].id, 0), "", "decoded")
	check_eq(i.decoded[i.phrases[0].id], 0, "stored")
	check_eq(WiretapCommands.decode(ctx, i.id, i.phrases[0].id, 99), "No such option.", "bad option")
	check_eq(WiretapCommands.attribute(ctx, i.id, "a", LT), "", "attributed")
	check_eq(i.attributed.a, LT, "stored")
	check(WiretapCommands.attribute(ctx, i.id, "b", "nobody") != "", "unknown person refused")
	check_eq(WiretapCommands.mark_read(ctx, i.id), "", "read")


func test_a_tap_that_catches_nothing_pertinent_lapses() -> void:
	var ctx := _game()
	var city := _city(ctx)
	_give_pc_and_phone(ctx, LT)
	WiretapCommands.request_tap(ctx, LT)
	# Silence the lieutenant: nobody calls a jailed phone.
	city.people[LT].status = "jailed"
	for n in int(WiretapRules.data().tap_weeks):
		ctx.end_week()
	check_eq(_w(ctx).taps[city.people[LT].phone].status, "lapsed", "lapsed")


func test_a_tap_that_meets_its_goal_renews() -> void:
	var ctx := _game()
	_give_pc_and_phone(ctx, LT)
	WiretapCommands.request_tap(ctx, LT)
	var weeks := int(WiretapRules.data().tap_weeks)
	for n in weeks:
		ctx.end_week()
	var tap: Dictionary = _w(ctx).taps[_city(ctx).people[LT].phone]
	check_eq(tap.status, "active", "still up")
	check(tap.ends_week > weeks, "renewed")


func test_calls_about_real_hits_read_as_their_lingo_line() -> void:
	var ctx := _game()
	var city := _city(ctx)
	var rh: String = CityQueries.people_with_rank(city, "right_hand", "harbour_boys")[0]
	_give_pc_and_phone(ctx, rh)
	WiretapCommands.request_tap(ctx, rh)
	for n in 6:
		ctx.end_week()
	var orders: Array = city.calls.filter(func(c): return c.about.get("kind", "") == "hit_ordered" and c.from == rh)
	check(not orders.is_empty(), "the right hand ordered no hits in 6 weeks")
	var texts := []
	for i: Dictionary in _w(ctx).intercepts:
		texts.append(i.lines[0].text)
	for c: Dictionary in orders:
		check(c.line in texts, "intercepted: " + c.line)
