extends TestCase

const LT := "lt_1_1"
const CORNER := "corner_1_1_1"
const MT := "mt_1_1_1"
const RN := "rn_1_1_1"
const CB := "cb_1_1_1"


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


func _city(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"city_sim")


func _done() -> void:
	JobRules._data = {}


func _plan(ctx: GameContext, officer: String, job: String, target: String) -> void:
	check_eq(JobCommands.plan(ctx, officer, job, target), "", "plan %s %s" % [officer, job])


func _learn(ctx: GameContext, person: String, info_class: String, value: String) -> void:
	ctx.bus.publish(&"fact_learned", {"person": person, "class": info_class, "value": value, "source": "test"})


func _caught(ctx: GameContext, person: String) -> void:
	ctx.bus.publish(&"evidence_found", {"kind": "photographed_buy", "person": person, "detail": "", "source": "test"})


func test_starting_intel_is_gang_name_corner_and_street_name() -> void:
	var ctx := _game()
	var k := _k(ctx)
	check_eq(k.gang_name, "Harbour Boys", "gang name")
	check(k.places.has(CORNER), "corner known")
	check_eq(KnowledgeQueries.fact(k, LT, "street_name"), _city(ctx).people[LT].alias, "street name")
	check(not KnowledgeQueries.knows(k, LT, "name"), "real name not known yet")
	check(not KnowledgeQueries.is_identified(k, LT), "not photographed yet")
	check_eq(k.people.size(), 1, "people known")
	_done()


func test_hand_to_hand_shows_criminal_activity_at_the_corner() -> void:
	var ctx := _game()
	_plan(ctx, "ruiz", "hand_to_hand", CORNER)
	ctx.end_week()
	var ev: Array = _k(ctx).places[CORNER].evidence
	check_eq(ev.size(), 1, "evidence at corner")
	check_eq(ev[0].kind, "buy", "kind")
	check(not _k(ctx).people.has(RN) or _k(ctx).people[RN].evidence.is_empty(), "no evidence on sellers without a photo")
	_done()


func test_photographed_buy_is_evidence_against_money_taker_and_runner() -> void:
	var ctx := _game()
	_plan(ctx, "ruiz", "hand_to_hand", CORNER)
	_plan(ctx, "baptiste", "photos", CORNER)
	ctx.end_week()
	var k := _k(ctx)
	for seller in [MT, RN]:
		check(KnowledgeQueries.is_identified(k, seller), "%s photographed" % seller)
		check(KnowledgeQueries.has_probable_cause(k, seller), "%s has probable cause" % seller)
	_done()


func test_photos_identify_people_and_their_corner_jobs_without_naming_them() -> void:
	var ctx := _game()
	_plan(ctx, "baptiste", "photos", CORNER)
	ctx.end_week()
	var k := _k(ctx)
	check(KnowledgeQueries.fact(k, CB, "role").begins_with("Corner boss"), "corner boss's job: %s" % KnowledgeQueries.fact(k, CB, "role"))
	check(KnowledgeQueries.fact(k, MT, "role").begins_with("Takes the money"), "money taker's job")
	for p: String in k.people:
		if p != LT and KnowledgeQueries.is_identified(k, p):
			check(not KnowledgeQueries.knows(k, p, "name"), "%s named by a photo" % p)
			check(KnowledgeQueries.display_name(k, p).begins_with("Unknown"), "label for %s" % p)
	_done()


func test_records_need_a_legal_name() -> void:
	var ctx := _game()
	var truth: Dictionary = _city(ctx).people[LT]
	check(JobRules.check(ctx, "pull_records", LT) != "", "records refused on a street name only")
	_learn(ctx, LT, "name", truth.name)
	check_eq(KnowledgeQueries.display_name(_k(ctx), LT), truth.name, "board name")
	_plan(ctx, "doherty", "pull_records", LT)
	_plan(ctx, "doherty", "pull_records", LT)
	ctx.end_week()
	var k := _k(ctx)
	check_eq(KnowledgeQueries.fact(k, LT, "home"), truth.home, "home")
	check_eq(KnowledgeQueries.fact(k, LT, "car"), truth.car if truth.car != "" else "None on record", "car")
	_done()


func test_subpoena_needs_a_number_and_probable_cause() -> void:
	var ctx := _game()
	check(JobRules.check(ctx, "phone_records", LT).contains("phone number"), "no number")
	_learn(ctx, LT, "phone", _city(ctx).people[LT].phone)
	check(JobRules.check(ctx, "phone_records", LT).contains("probable cause"), "no probable cause")
	_caught(ctx, LT)
	check_eq(JobRules.check(ctx, "phone_records", LT), "", "subpoena allowed")
	_done()


func test_subpoena_gives_the_network_of_numbers() -> void:
	var ctx := _game()
	ctx.end_week()
	ctx.end_week()
	var city := _city(ctx)
	var phone: String = city.people[LT].phone
	_learn(ctx, LT, "phone", phone)
	_caught(ctx, LT)
	_plan(ctx, "doherty", "phone_records", LT)
	ctx.end_week()
	var numbers: Dictionary = _k(ctx).numbers
	var expected := {}
	for c in CityQueries.calls_on_phone(city, phone).filter(func(c): return c.week < 3):
		expected[c.to_phone if c.from_phone == phone else c.from_phone] = true
	check(numbers.has(phone), "lieutenant's number in network")
	check_eq(numbers[phone].contacts.keys().size(), expected.size(), "contacts")
	for other: String in numbers[phone].contacts:
		check_eq(numbers[other].contacts.get(phone), numbers[phone].contacts[other], "link back from %s" % other)
	_done()


func test_jobs_fill_the_week_in_hours() -> void:
	var ctx := _game()
	var hours := JobRules.hours(JobRules.job("photos"))
	var n := 0
	while JobCommands.plan(ctx, "ruiz", "photos", CORNER) == "":
		n += 1
		if n > 50:
			break
	check(n * hours <= StaffSchedule.WEEK_HOURS, "no more than the week holds")
	check(n * hours > StaffSchedule.WEEK_HOURS - 2 * hours, "the week is nearly full")
	check_eq(JobCommands.plan(ctx, "ruiz", "photos", CORNER), "No time left this week for that.", "then refused")
	_done()


func test_jobs_go_on_shift_first() -> void:
	var ctx := _game()
	_plan(ctx, "ruiz", "photos", CORNER)
	var a: Dictionary = ctx.state.section(&"staff").assignments.ruiz[0]
	check_eq(Vector2i(a.day, a.start), Vector2i(0, 8), "Monday at the start of the day shift")
	check_eq(StaffSchedule.overtime_hours(ctx.state.section(&"staff").officers.ruiz, [a]), 0, "no overtime")
	check(JobCommands.plan(ctx, "ruiz", "photos", CORNER, 0, 10) != "", "overlapping refused")
	_done()


func test_skill_and_experience_raise_odds_not_hours() -> void:
	var j := JobRules.job("hand_to_hand")
	var clumsy := {"skills": {"street": 1}, "experience": 0}
	var expert := {"skills": {"street": 5}, "experience": 0}
	var veteran := {"skills": {"street": 1}, "experience": 2}
	check(JobRules.chance(expert, j) > JobRules.chance(clumsy, j), "skill raises odds")
	check(absf(JobRules.chance(veteran, j) - JobRules.chance(clumsy, j) - 2 * float(JobRules.data().success_per_experience)) < 0.001, "experience adds its bonus")
	check_eq(JobRules.hours(j), int(j.hours), "hours are the job's")


func test_rules_refuse_bad_targets() -> void:
	var ctx := _game()
	check(JobRules.check(ctx, "hand_to_hand", "corner_1_2_1") != "", "unknown corner refused")
	check(JobRules.check(ctx, "pull_records", "leader") != "", "unknown person refused")
	check_eq(JobRules.check(ctx, "photos", CORNER), "", "photos at known corner")
	_done()


func test_failed_job_learns_nothing() -> void:
	var ctx := _game(false)
	_learn(ctx, LT, "name", "x")
	JobRules._data = JobRules.data().duplicate(true)
	JobRules._data.base_chance = 0.0
	JobRules._data.per_skill_point = 0.0
	_plan(ctx, "doherty", "pull_records", LT)
	ctx.end_week()
	check(not KnowledgeQueries.knows(_k(ctx), LT, "home"), "learned despite failing")
	check_eq(ctx.state.section(&"jobs").last_results[0].success, false, "result")
	_done()


func test_intel_pipeline_can_change_or_drop_facts() -> void:
	var ctx := _game()
	ctx.pipelines.add_filter(&"intel_fact", &"test", func(f, _c):
		return null if f.class == "home" else f)
	_learn(ctx, LT, "name", "x")
	_plan(ctx, "doherty", "pull_records", LT)
	ctx.end_week()
	check(KnowledgeQueries.knows(_k(ctx), LT, "name"), "name kept")
	check(not KnowledgeQueries.knows(_k(ctx), LT, "home"), "home dropped by filter")
	_done()


func test_stop_and_id_gets_a_legal_name() -> void:
	var ctx := _game()
	_plan(ctx, "ruiz", "stop_and_id", CORNER)
	ctx.end_week()
	var named: Array = _k(ctx).people.keys().filter(func(p): return KnowledgeQueries.knows(_k(ctx), p, "name"))
	check_eq(named.size(), 1, "one person named")
	if named.size() == 1:
		check_eq(KnowledgeQueries.fact(_k(ctx), named[0], "name"), _city(ctx).people[named[0]].name, "true name")
	_done()


func test_narcotics_must_be_asked_about_something() -> void:
	var ctx := _game()
	check(JobCommands.plan(ctx, "doherty", "ask_narcotics", "") != "", "no target refused")
	check(JobCommands.plan(ctx, "doherty", "ask_narcotics", CB) != "", "someone unknown refused")
	_done()


func test_narcotics_on_the_gang_finds_a_new_lieutenant() -> void:
	var ctx := _game()
	_plan(ctx, "doherty", "ask_narcotics", JobRules.GANG_TARGET)
	ctx.end_week()
	var k := _k(ctx)
	check(not KnowledgeQueries.knows(k, LT, "name"), "nothing on the known lieutenant")
	check_eq(k.people.size(), 2, "a second lieutenant learned")
	check_eq(k.places.size(), 2, "a corner their crew works learned")
	_done()


func test_narcotics_on_a_target_names_them() -> void:
	var ctx := _game()
	_learn(ctx, CB, "photo", "seen")
	_plan(ctx, "doherty", "ask_narcotics", LT)
	_plan(ctx, "doherty", "ask_narcotics", CB)
	_plan(ctx, "doherty", "ask_narcotics", CB)
	ctx.end_week()
	var k := _k(ctx)
	check_eq(KnowledgeQueries.fact(k, LT, "name"), _city(ctx).people[LT].name, "lieutenant named")
	check_eq(KnowledgeQueries.fact(k, CB, "name"), _city(ctx).people[CB].name, "corner boss named")
	check_eq(KnowledgeQueries.fact(k, CB, "street_name"), _city(ctx).people[CB].alias, "then their street name")
	check_eq(k.people.size(), 2, "nobody new")
	check(JobRules.check(ctx, "ask_narcotics", LT) != "", "nothing left to ask about them")
	_done()


func test_narcotics_only_knows_a_leaders_street_name() -> void:
	var ctx := _game()
	var leader: String = CityQueries.people_with_rank(_city(ctx), "leader", _city(ctx).gang.id)[0]
	_learn(ctx, leader, "photo", "seen")
	_plan(ctx, "doherty", "ask_narcotics", leader)
	_plan(ctx, "doherty", "ask_narcotics", leader)
	ctx.end_week()
	check_eq(KnowledgeQueries.fact(_k(ctx), leader, "street_name"), _city(ctx).people[leader].alias, "street name")
	check(not KnowledgeQueries.knows(_k(ctx), leader, "name"), "no legal name")
	_done()


func test_narcotics_has_nothing_on_a_disciplined_gang() -> void:
	var ctx := _game()
	_city(ctx).gang.discipline = 0.9
	_plan(ctx, "doherty", "ask_narcotics", JobRules.GANG_TARGET)
	ctx.end_week()
	check_eq(_k(ctx).people.size(), 1, "nothing new")
	_done()


func test_arrest_needs_probable_cause_and_seizes_the_phone() -> void:
	var ctx := _game()
	ctx.end_week()
	check(JobRules.check(ctx, "arrest", LT).contains("probable cause"), "needs PC")
	_caught(ctx, LT)
	_plan(ctx, "ruiz", "arrest", LT)
	ctx.end_week()
	var k := _k(ctx)
	var city := _city(ctx)
	check_eq(KnowledgeQueries.fact(k, LT, "name"), city.people[LT].name, "name")
	check_eq(KnowledgeQueries.fact(k, LT, "phone"), city.people[LT].phone, "phone")
	check(not k.numbers[city.people[LT].phone].contacts.is_empty(), "contacts from seized phone")
	check_eq(city.people[LT].status, "in_custody", "held")
	check(ctx.state.section(&"jobs").custody.has(LT), "in custody list")
	_done()


func test_people_in_custody_make_no_calls() -> void:
	var ctx := _game()
	_caught(ctx, LT)
	_plan(ctx, "ruiz", "arrest", LT)
	ctx.end_week()
	var phone: String = _city(ctx).people[LT].phone
	check_eq(CityQueries.calls_on_phone(_city(ctx), phone).filter(func(c): return c.week == 1).size(), 0, "calls while held")
	_done()


func test_charged_low_rank_stays_in_jail_and_valued_member_is_bailed() -> void:
	var ctx := _game()
	_caught(ctx, MT)
	_plan(ctx, "ruiz", "arrest", MT)
	ctx.end_week()
	check_eq(JobCommands.charge(ctx, MT), "", "charge")
	var city := _city(ctx)
	check_eq(city.people[MT].status, "jailed", "money taker not bailed")
	ctx.bus.publish(&"person_arrested", {"person": "lt_1_2"})
	ctx.state.section(&"jobs").custody["lt_1_2"] = {"week": ctx.state.week}
	JobCommands.charge(ctx, "lt_1_2")
	check_eq(city.people["lt_1_2"].status, "active", "lieutenant bailed")
	_done()


func test_released_or_unhandled_suspects_go_back_to_the_street() -> void:
	var ctx := _game()
	_caught(ctx, LT)
	_plan(ctx, "ruiz", "arrest", LT)
	ctx.end_week()
	ctx.end_week()
	check_eq(_city(ctx).people[LT].status, "active", "released")
	check(not ctx.state.section(&"jobs").custody.has(LT), "custody cleared")
	_done()


func test_no_buy_when_money_taker_and_runner_are_locked_up() -> void:
	var ctx := _game()
	ctx.bus.publish(&"person_arrested", {"person": MT})
	ctx.bus.publish(&"person_arrested", {"person": RN})
	_plan(ctx, "ruiz", "hand_to_hand", CORNER)
	ctx.end_week()
	check_eq(_k(ctx).places[CORNER].evidence.size(), 0, "no buy evidence")
	_done()


func test_follow_needs_a_photo_and_leads_somewhere() -> void:
	var ctx := _game()
	var d: Dictionary = JobRules._data
	d.follow_lost_per_smarts = 0.0
	ctx.end_week()
	check(JobRules.check(ctx, "follow", LT).contains("photo"), "needs a photo")
	_learn(ctx, LT, "photo", "test")
	var stash_seen := false
	var home_seen := false
	for i in 8:
		_plan(ctx, "ruiz", "follow", LT)
		ctx.end_week()
		var k := _k(ctx)
		home_seen = home_seen or KnowledgeQueries.knows(k, LT, "home")
		for p: String in k.places:
			if k.places[p].kind == "stash_house":
				stash_seen = true
	check(home_seen, "never followed home in 8 weeks")
	check(stash_seen, "a lieutenant leads to their crew's stash")
	_done()


func test_following_can_catch_crimes_with_the_boss() -> void:
	var ctx := _game()
	var d: Dictionary = JobRules._data
	d.follow_lost_per_smarts = 0.0
	d.follow_crime_chance = 1.0
	_learn(ctx, LT, "photo", "test")
	for i in 12:
		_plan(ctx, "ruiz", "follow", LT)
		ctx.end_week()
	var k := _k(ctx)
	var kinds := {}
	var partners := {}
	for e: Dictionary in k.people[LT].evidence:
		if not e.kind in ["criminal_meeting", "cash_handover"]:
			continue
		var others: Array = k.people.keys().filter(func(p): return p != LT and k.people[p].evidence.has(e))
		check_eq(others.size(), 1, "the same photo is in one other file")
		kinds[e.kind] = true
		partners[others[0]] = true
		check(KnowledgeQueries.is_identified(k, others[0]), "and they have a photo now")
		check(_city(ctx).people[others[0]].boss == LT or _city(ctx).people[LT].boss == others[0], "someone they work with")
	check_eq(kinds.size(), 2, "meetings and cash: %s" % [kinds.keys()])
	check(partners.has("right_hand"), "caught with their boss")
	check(KnowledgeQueries.has_probable_cause(k, "right_hand"), "which builds a case higher up")
	check(k.people[LT].evidence.any(func(e): return e.kind == "stash_traffic"), "leaving the stash counts against them")
	_done()


func test_a_lookout_is_not_caught_in_meetings() -> void:
	var ctx := _game()
	var d: Dictionary = JobRules._data
	d.follow_lost_per_smarts = 0.0
	d.follow_crime_chance = 1.0
	_learn(ctx, "lo_1_1_1_1", "photo", "test")
	for i in 4:
		_plan(ctx, "ruiz", "follow", "lo_1_1_1_1")
		ctx.end_week()
	check(_k(ctx).people["lo_1_1_1_1"].evidence.is_empty(), "nothing to see")
	_done()


func test_smart_suspects_can_lose_the_tail() -> void:
	var ctx := _game()
	var d: Dictionary = JobRules._data
	d.follow_lost_per_smarts = 100.0
	_learn(ctx, LT, "photo", "test")
	_plan(ctx, "ruiz", "follow", LT)
	ctx.end_week()
	var res: Array = ctx.state.section(&"jobs").last_results.filter(func(r): return r.job == "follow")
	check(res[0].summary.contains("lost"), res[0].summary)
	_done()


func test_the_da_picks_charges_from_the_evidence() -> void:
	var ctx := _game()
	_caught(ctx, MT)
	check_eq(ChargeRules.charges_for(_k(ctx), MT), ["drugs"], "caught selling")
	_k(ctx).items["item_1"] = {"crime": "", "crimes": []}
	ctx.bus.publish(&"evidence_found", {"kind": "prints_on_gun", "person": MT, "detail": "", "source": "test", "item": "item_1"})
	check_eq(ChargeRules.charges_for(_k(ctx), MT), ["drugs"], "a gun tied to nothing is no murder")
	_k(ctx).items["item_1"].crimes.append("crime_1")
	check_eq(ChargeRules.charges_for(_k(ctx), MT), ["murder", "drugs"], "ballistics tied it to a murder")
	check_eq(ChargeRules.charges_for(_k(ctx), LT), ["conspiracy"], "nothing specific")
	_done()


func test_a_charged_suspect_needs_new_evidence_to_be_arrested_again() -> void:
	var ctx := _game()
	_caught(ctx, "lt_1_2")
	ctx.bus.publish(&"person_arrested", {"person": "lt_1_2"})
	check_eq(JobRules.check(ctx, "arrest", "lt_1_2"), "Already in custody.", "held")
	JobCommands.charge(ctx, "lt_1_2")
	check_eq(ChargeRules.record(ctx, "lt_1_2").outcome, "bailed", "the gang paid")
	check(JobRules.check(ctx, "arrest", "lt_1_2").contains("new evidence"), "not on the same case")
	_caught(ctx, "lt_1_2")
	check_eq(JobRules.check(ctx, "arrest", "lt_1_2"), "", "new evidence, new arrest")
	_caught(ctx, MT)
	ctx.bus.publish(&"person_arrested", {"person": MT})
	JobCommands.charge(ctx, MT)
	check(JobRules.check(ctx, "arrest", MT).contains("In jail"), "nobody bailed the money taker")
	_done()


func test_a_job_from_the_file_goes_in_the_next_free_shift_space() -> void:
	var ctx := _game()
	_learn(ctx, LT, "name", "Test Name")
	var staff: Dictionary = ctx.state.section(&"staff")
	var used := {}
	for n in staff.officers.size():
		check_eq(JobCommands.plan_next(ctx, "pull_records", LT), "", "planned")
	for id: String in staff.assignments:
		used[id] = true
		check_eq(staff.assignments[id].size(), 1, "one each before anyone gets a second")
		check_eq(StaffSchedule.action_overtime(staff.officers[id], staff.assignments[id][0]), 0, "on shift")
	check_eq(used.size(), staff.officers.size(), "everyone starts free at the same hour")
	# fill the week: it is refused before it would spill into overtime
	var why := ""
	for n in 200:
		why = JobCommands.plan_next(ctx, "pull_records", LT)
		if why != "":
			break
	check(why.contains("No free shift space"), why)
	for id: String in staff.officers:
		check_eq(StaffSchedule.overtime_hours(staff.officers[id], staff.assignments[id]), 0, "no overtime")
	_done()


func test_a_job_longer_than_a_shift_still_finds_a_place() -> void:
	var ctx := _game()
	var d: Dictionary = JobRules._data
	for j: Dictionary in d.jobs:
		if j.id == "pull_records":
			j.hours = 20
	_learn(ctx, LT, "name", "Test Name")
	check_eq(JobCommands.plan_next(ctx, "pull_records", LT), "", "planned with overtime")
	_done()
