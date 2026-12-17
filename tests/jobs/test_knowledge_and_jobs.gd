extends TestCase

const SMOKE := "lt_smoke"
const CORNER := "corner_dock_mill"


func _game(always_succeed: bool = true) -> GameContext:
	JobRules._data = {}
	if always_succeed:
		var d: Dictionary = JobRules.data().duplicate(true)
		d.base_chance = 1.0
		d.max_chance = 1.0
		JobRules._data = d
	var ctx := GameContext.create(ModuleLoader.read_enabled())
	ctx.new_game(11)
	return ctx


func _k(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"knowledge")


func _done() -> void:
	JobRules._data = {}


func _plan(ctx: GameContext, officer: String, job: String, target: String) -> void:
	var problem := JobCommands.plan(ctx, officer, job, target)
	check_eq(problem, "", "plan %s %s" % [officer, job])


func _learn(ctx: GameContext, person: String, info_class: String, value: String) -> void:
	ctx.bus.publish(&"fact_learned", {"person": person, "class": info_class, "value": value, "source": "test"})


func test_starting_intel_is_gang_name_corner_and_street_name() -> void:
	var ctx := _game()
	var k := _k(ctx)
	check_eq(k.gang_name, "Harbour Boys", "gang name")
	check(k.places.has(CORNER), "corner known")
	check_eq(KnowledgeQueries.fact(k, SMOKE, "street_name"), "Smoke", "street name")
	check(not KnowledgeQueries.knows(k, SMOKE, "name"), "real name not known yet")
	check(not KnowledgeQueries.is_identified(k, SMOKE), "not photographed yet")
	check_eq(k.people.size(), 1, "people known")
	_done()


func test_hand_to_hand_shows_criminal_activity_at_the_corner() -> void:
	var ctx := _game()
	_plan(ctx, "ruiz", "hand_to_hand", CORNER)
	ctx.end_week()
	var ev: Array = _k(ctx).places[CORNER].evidence
	check_eq(ev.size(), 1, "evidence at corner")
	check_eq(ev[0].kind, "buy", "kind")
	check_eq(_k(ctx).people[SMOKE].evidence.size(), 0, "no evidence on the dealer without a photo")
	_done()


func test_photographed_buy_is_evidence_against_the_dealer() -> void:
	var ctx := _game()
	_plan(ctx, "ruiz", "hand_to_hand", CORNER)
	_plan(ctx, "baptiste", "photos", CORNER)
	ctx.end_week()
	var k := _k(ctx)
	check(KnowledgeQueries.is_identified(k, SMOKE), "dealer photographed")
	var kinds: Array = k.people[SMOKE].evidence.map(func(e): return e.kind)
	check("photographed_buy" in kinds, "photographed buy on dealer: %s" % [kinds])
	_done()


func test_photos_identify_unknown_people_without_naming_them() -> void:
	var ctx := _game()
	ctx.end_week()  # a week of calls so people mention the corner
	_plan(ctx, "baptiste", "photos", CORNER)
	ctx.end_week()
	var k := _k(ctx)
	for p: String in k.people:
		if p != SMOKE and KnowledgeQueries.is_identified(k, p):
			check(not KnowledgeQueries.knows(k, p, "name"), "%s named by a photo" % p)
			check(KnowledgeQueries.display_name(k, p).begins_with("Unknown"), "label for %s" % p)
	_done()


func test_records_need_a_legal_name() -> void:
	var ctx := _game()
	check(JobRules.check(ctx, "pull_records", SMOKE) != "", "records refused on a street name only")
	_learn(ctx, SMOKE, "name", "Darnell Price")
	check_eq(KnowledgeQueries.display_name(_k(ctx), SMOKE), "Darnell Price", "board name")
	_plan(ctx, "doherty", "pull_records", SMOKE)
	_plan(ctx, "doherty", "pull_records", SMOKE)
	ctx.end_week()
	var k := _k(ctx)
	check_eq(KnowledgeQueries.fact(k, SMOKE, "home"), "Flat 22, Mill Court", "home")
	check_eq(KnowledgeQueries.fact(k, SMOKE, "car"), "blue Vauxhall Corsa", "car")
	_done()


func test_subpoena_needs_a_number_and_probable_cause() -> void:
	var ctx := _game()
	var phone: String = ctx.state.section(&"city_sim").people[SMOKE].phone
	check(JobRules.check(ctx, "phone_records", SMOKE).contains("phone number"), "no number")
	_learn(ctx, SMOKE, "phone", phone)
	check(JobRules.check(ctx, "phone_records", SMOKE).contains("probable cause"), "no probable cause")
	ctx.bus.publish(&"evidence_found", {"kind": "photographed_buy", "person": SMOKE, "detail": "", "source": "test"})
	check_eq(JobRules.check(ctx, "phone_records", SMOKE), "", "subpoena allowed")
	_done()


func test_subpoena_gives_the_network_of_numbers() -> void:
	var ctx := _game()
	ctx.end_week()
	ctx.end_week()
	var city: Dictionary = ctx.state.section(&"city_sim")
	var phone: String = city.people[SMOKE].phone
	_learn(ctx, SMOKE, "phone", phone)
	ctx.bus.publish(&"evidence_found", {"kind": "photographed_buy", "person": SMOKE, "detail": "", "source": "test"})
	_plan(ctx, "doherty", "phone_records", SMOKE)
	ctx.end_week()
	var numbers: Dictionary = _k(ctx).numbers
	var expected := {}
	for c in CityQueries.calls_on_phone(city, phone).filter(func(c): return c.week < 3):
		expected[c.to_phone if c.from_phone == phone else c.from_phone] = true
	check(numbers.has(phone), "smoke's number in network")
	check_eq(numbers[phone].contacts.keys().size(), expected.size(), "contacts")
	for other: String in numbers[phone].contacts:
		check_eq(numbers[other].contacts.get(phone), numbers[phone].contacts[other], "link back from %s" % other)
	_done()


func test_action_points_limit_the_week() -> void:
	var ctx := _game()
	var officer: Dictionary = ctx.state.section(&"staff").officers.ruiz
	var price := JobRules.cost(officer, JobRules.job("photos"))
	var ap := StaffRules.action_points(officer)
	for i in ap / price:
		_plan(ctx, "ruiz", "photos", CORNER)
	check(JobCommands.plan(ctx, "ruiz", "photos", CORNER).begins_with("Not enough action points"), "over budget refused")
	check_eq(JobRules.ap_left(ctx, "ruiz"), ap % price, "ap left")
	_done()


func test_skill_lowers_ap_cost() -> void:
	var j := JobRules.job("hand_to_hand")
	var clumsy := {"skills": {"street": 1}}
	var expert := {"skills": {"street": 5}}
	check_eq(JobRules.cost(clumsy, j), int(j.ap_cost), "no discount at skill 1")
	check(JobRules.cost(expert, j) < JobRules.cost(clumsy, j), "skill 5 is cheaper")
	check(JobRules.cost({"skills": {"street": 99}}, j) >= 1, "never below 1")


func test_rules_refuse_bad_targets() -> void:
	var ctx := _game()
	check(JobRules.check(ctx, "hand_to_hand", "corner_ferry") != "", "unknown corner refused")
	check(JobRules.check(ctx, "pull_records", "leader") != "", "unknown person refused")
	check_eq(JobRules.check(ctx, "photos", CORNER), "", "photos at known corner")
	_done()


func test_failed_job_learns_nothing() -> void:
	var ctx := _game(false)
	_learn(ctx, SMOKE, "name", "Darnell Price")
	JobRules._data = JobRules.data().duplicate(true)
	JobRules._data.base_chance = 0.0
	JobRules._data.per_skill_point = 0.0
	_plan(ctx, "doherty", "pull_records", SMOKE)
	ctx.end_week()
	check(not KnowledgeQueries.knows(_k(ctx), SMOKE, "home"), "learned despite failing")
	check_eq(ctx.state.section(&"jobs").last_results[0].success, false, "result")
	_done()


func test_intel_pipeline_can_change_or_drop_facts() -> void:
	var ctx := _game()
	ctx.pipelines.add_filter(&"intel_fact", &"test", func(f, _c):
		return null if f.class == "home" else f)
	_learn(ctx, SMOKE, "name", "Darnell Price")
	_plan(ctx, "doherty", "pull_records", SMOKE)
	ctx.end_week()
	check(KnowledgeQueries.knows(_k(ctx), SMOKE, "name"), "name kept")
	check(not KnowledgeQueries.knows(_k(ctx), SMOKE, "home"), "home dropped by filter")
	_done()


func _caught(ctx: GameContext, person: String) -> void:
	ctx.bus.publish(&"evidence_found", {"kind": "photographed_buy", "person": person, "detail": "", "source": "test"})


func test_stop_and_id_gets_a_legal_name() -> void:
	var ctx := _game()
	_plan(ctx, "ruiz", "stop_and_id", CORNER)
	ctx.end_week()
	check_eq(KnowledgeQueries.fact(_k(ctx), SMOKE, "name"), "Darnell Price", "smoke named")
	_done()


func test_ask_narcotics_names_a_known_lieutenant_then_finds_new_ones() -> void:
	var ctx := _game()
	_plan(ctx, "doherty", "ask_narcotics", "")
	_plan(ctx, "doherty", "ask_narcotics", "")
	ctx.end_week()
	var k := _k(ctx)
	check_eq(KnowledgeQueries.fact(k, SMOKE, "name"), "Darnell Price", "smoke named")
	check_eq(k.people.size(), 2, "a second lieutenant learned")
	check_eq(k.places.size(), 2, "their corner learned")
	_done()


func test_narcotics_has_nothing_on_a_disciplined_gang() -> void:
	var ctx := _game()
	ctx.state.section(&"city_sim").gang.discipline = 0.9
	_plan(ctx, "doherty", "ask_narcotics", "")
	ctx.end_week()
	check_eq(_k(ctx).people.size(), 1, "nothing new")
	_done()


func test_arrest_needs_probable_cause_and_seizes_the_phone() -> void:
	var ctx := _game()
	ctx.end_week()
	check(JobRules.check(ctx, "arrest", SMOKE).contains("probable cause"), "needs PC")
	_caught(ctx, SMOKE)
	_plan(ctx, "ruiz", "arrest", SMOKE)
	ctx.end_week()
	var k := _k(ctx)
	var city: Dictionary = ctx.state.section(&"city_sim")
	check_eq(KnowledgeQueries.fact(k, SMOKE, "name"), "Darnell Price", "name")
	check_eq(KnowledgeQueries.fact(k, SMOKE, "phone"), city.people[SMOKE].phone, "phone")
	check(not k.numbers[city.people[SMOKE].phone].contacts.is_empty(), "contacts from seized phone")
	check_eq(city.people[SMOKE].status, "in_custody", "held")
	check(ctx.state.section(&"jobs").custody.has(SMOKE), "in custody list")
	_done()


func test_people_in_custody_make_no_calls() -> void:
	var ctx := _game()
	_caught(ctx, SMOKE)
	_plan(ctx, "ruiz", "arrest", SMOKE)
	ctx.end_week()
	var city: Dictionary = ctx.state.section(&"city_sim")
	var phone: String = city.people[SMOKE].phone
	check_eq(CityQueries.calls_on_phone(city, phone).filter(func(c): return c.week == 1).size(), 0, "calls while held")
	_done()


func test_charged_lieutenant_stays_in_jail_and_valued_member_is_bailed() -> void:
	var ctx := _game()
	_caught(ctx, SMOKE)
	_plan(ctx, "ruiz", "arrest", SMOKE)
	ctx.end_week()
	check_eq(JobCommands.charge(ctx, SMOKE), "", "charge")
	var city: Dictionary = ctx.state.section(&"city_sim")
	check_eq(city.people[SMOKE].status, "jailed", "lieutenant not bailed")
	ctx.bus.publish(&"person_arrested", {"person": "captain_1"})
	ctx.state.section(&"jobs").custody["captain_1"] = {"week": ctx.state.week}
	JobCommands.charge(ctx, "captain_1")
	check_eq(city.people["captain_1"].status, "active", "captain bailed")
	_done()


func test_released_or_unhandled_suspects_go_back_to_the_street() -> void:
	var ctx := _game()
	_caught(ctx, SMOKE)
	_plan(ctx, "ruiz", "arrest", SMOKE)
	ctx.end_week()
	ctx.end_week()  # no decision taken during the following week
	check_eq(ctx.state.section(&"city_sim").people[SMOKE].status, "active", "released")
	check(not ctx.state.section(&"jobs").custody.has(SMOKE), "custody cleared")
	_done()


func test_no_buy_when_the_corner_dealer_is_locked_up() -> void:
	var ctx := _game()
	ctx.bus.publish(&"person_arrested", {"person": SMOKE})
	_plan(ctx, "ruiz", "hand_to_hand", CORNER)
	ctx.end_week()
	check_eq(_k(ctx).places[CORNER].evidence.size(), 0, "no buy evidence")
	_done()
