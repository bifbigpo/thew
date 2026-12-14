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
	StaffCommands.assign(ctx, "ruiz", "hand_to_hand", CORNER)
	ctx.end_week()
	var ev: Array = _k(ctx).places[CORNER].evidence
	check_eq(ev.size(), 1, "evidence at corner")
	check_eq(ev[0].kind, "buy", "kind")
	check_eq(_k(ctx).people[SMOKE].evidence.size(), 0, "no evidence on the dealer without a photo")
	_done()


func test_photographed_buy_is_evidence_against_the_dealer() -> void:
	var ctx := _game()
	StaffCommands.assign(ctx, "ruiz", "hand_to_hand", CORNER)
	StaffCommands.assign(ctx, "baptiste", "photos", CORNER)
	ctx.end_week()
	var k := _k(ctx)
	check(KnowledgeQueries.is_identified(k, SMOKE), "dealer photographed")
	var kinds: Array = k.people[SMOKE].evidence.map(func(e): return e.kind)
	check("photographed_buy" in kinds, "photographed buy on dealer: %s" % [kinds])
	_done()


func test_photos_identify_unknown_people_without_naming_them() -> void:
	var ctx := _game()
	ctx.end_week()  # a week of calls so people mention the corner
	StaffCommands.assign(ctx, "baptiste", "photos", CORNER)
	ctx.end_week()
	var k := _k(ctx)
	for p: String in k.people:
		if p != SMOKE and KnowledgeQueries.is_identified(k, p):
			check(not KnowledgeQueries.knows(k, p, "name"), "%s named by a photo" % p)
			check(KnowledgeQueries.display_name(k, p).begins_with("Unknown"), "label for %s" % p)
	_done()


func test_records_find_name_then_home_then_car() -> void:
	var ctx := _game()
	for i in 3:
		StaffCommands.assign(ctx, "doherty", "pull_records", SMOKE)
		ctx.end_week()
	var k := _k(ctx)
	check_eq(KnowledgeQueries.fact(k, SMOKE, "name"), "Darnell Price", "name")
	check_eq(KnowledgeQueries.fact(k, SMOKE, "home"), "Flat 22, Mill Court", "home")
	check_eq(KnowledgeQueries.fact(k, SMOKE, "car"), "blue Vauxhall Corsa", "car")
	check_eq(KnowledgeQueries.display_name(k, SMOKE), "Darnell Price", "board name")
	_done()


func test_rules_refuse_bad_targets() -> void:
	var ctx := _game()
	check(JobRules.check(ctx, "hand_to_hand", "corner_ferry") != "", "unknown corner refused")
	check(JobRules.check(ctx, "pull_records", "leader") != "", "unknown person refused")
	check_eq(JobRules.check(ctx, "pull_records", SMOKE), "", "records on known street name")
	check_eq(JobRules.check(ctx, "photos", CORNER), "", "photos at known corner")
	_done()


func test_failed_job_learns_nothing() -> void:
	var ctx := _game(false)
	JobRules._data = JobRules.data().duplicate(true)
	JobRules._data.base_chance = 0.0
	JobRules._data.per_skill_point = 0.0
	StaffCommands.assign(ctx, "doherty", "pull_records", SMOKE)
	ctx.end_week()
	check(not KnowledgeQueries.knows(_k(ctx), SMOKE, "name"), "learned despite failing")
	check_eq(ctx.state.section(&"jobs").last_results[0].success, false, "result")
	_done()


func test_intel_pipeline_can_change_or_drop_facts() -> void:
	var ctx := _game()
	ctx.pipelines.add_filter(&"intel_fact", &"test", func(f, _c):
		return null if f.class == "home" else f)
	for i in 2:
		StaffCommands.assign(ctx, "doherty", "pull_records", SMOKE)
		ctx.end_week()
	check(KnowledgeQueries.knows(_k(ctx), SMOKE, "name"), "name kept")
	check(not KnowledgeQueries.knows(_k(ctx), SMOKE, "home"), "home dropped by filter")
	_done()
