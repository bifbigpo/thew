extends TestCase

const MODULES := ["city_sim", "staff", "knowledge", "jobs", "evidence"]
const SHOOTER := "enforcer_1"
const VICTIM := "ksc_mt_1_1_1"


func _game(modules: Array = MODULES, scene: Dictionary = {}, disposal: Dictionary = {}) -> GameContext:
	JobRules._data = {}
	var d: Dictionary = JobRules.data().duplicate(true)
	d.base_chance = 1.0
	d.max_chance = 1.0
	JobRules._data = d
	var ctx := GameContext.create(PackedStringArray(modules))
	ctx.new_game(5)
	var ev := ctx.get_module(&"evidence")
	if ev != null:
		ev._rules = ev._rules.duplicate(true)
		ev._rules.scene.merge(scene, true)
		ev._rules.disposal.merge(disposal, true)
	return ctx


func _done() -> void:
	JobRules._data = {}


func _ev(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"evidence")


func _k(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"knowledge")


func _shoot(ctx: GameContext, crime: String, killed: bool = true, victim: String = VICTIM) -> void:
	var city: Dictionary = ctx.state.section(&"city_sim")
	var place: String = city.people[victim].works
	ctx.bus.publish(&"shooting", {"crime": crime, "gang": "harbour_boys", "shooter": SHOOTER,
		"victim": victim, "place": place, "week": ctx.state.week, "killed": killed})
	if killed:
		ctx.bus.publish(&"person_killed", {"person": victim})
		ctx.bus.publish(&"murder", {"crime": crime, "victim": victim, "place": place, "week": ctx.state.week})


func _plan(ctx: GameContext, job: String, target: String) -> void:
	check_eq(JobCommands.plan(ctx, "baptiste", job, target), "", "plan %s" % job)


func _keep_guns() -> Dictionary:
	return {"ocean_min_smarts": 2.0, "sewer_min_smarts": 2.0}


func test_a_shooting_tags_the_shooters_gun_with_prints_and_crime() -> void:
	var ctx := _game(MODULES, {}, _keep_guns())
	_shoot(ctx, "crime_1", false)
	_shoot(ctx, "crime_2", false, "ksc_rn_1_1_1")
	var gun_id: String = _ev(ctx).guns[SHOOTER]
	var gun: Dictionary = _ev(ctx).items[gun_id]
	check_eq(gun.prints, [SHOOTER], "shooter's prints")
	check_eq(gun.crimes, ["crime_1", "crime_2"], "a kept gun is used again")
	check_eq(gun.location, "carried", "still carried")
	_done()


func test_shooters_get_rid_of_guns_by_smarts() -> void:
	var cases := [[0.9, "ocean"], [0.4, "sewer"], [0.1, "carried"]]
	for c: Array in cases:
		var ctx := _game(MODULES, {"gun_dropped_chance": 0.0})
		ctx.state.section(&"city_sim").people[SHOOTER].smarts = c[0]
		_shoot(ctx, "crime_1", false)
		var gun: Dictionary = _ev(ctx).items["item_1"]
		check_eq(gun.location, c[1], "smarts %s" % c[0])
		check_eq(_ev(ctx).guns.has(SHOOTER), c[1] == "carried", "still has a gun at smarts %s" % c[0])
	_done()


func test_liaising_with_scene_officers_recovers_casings_once() -> void:
	var ctx := _game(MODULES, {"casings_chance": 1.0, "gun_dropped_chance": 0.0})
	_shoot(ctx, "crime_1")
	check(JobRules.check(ctx, "liaise_scene", "crime_9") != "", "unknown incident refused")
	_plan(ctx, "liaise_scene", "crime_1")
	ctx.end_week()
	var items: Dictionary = _k(ctx).items
	check_eq(items.size(), 1, "one casing found")
	check_eq(items.values()[0].kind, "casing", "kind")
	check_eq(items.values()[0].tags, {}, "tags start hidden")
	check(JobRules.check(ctx, "liaise_scene", "crime_1").contains("already"), "only once")
	_done()


func test_each_tag_takes_its_own_step() -> void:
	var ctx := _game(MODULES, {"casings_chance": 1.0, "casing_prints_chance": 10.0, "gun_dropped_chance": 0.0})
	_shoot(ctx, "crime_1")
	_plan(ctx, "liaise_scene", "crime_1")
	ctx.end_week()
	var casing: String = _k(ctx).items.keys()[0]
	check(JobRules.check(ctx, "print_match", casing).contains("prints first"), "match needs a print test")
	_plan(ctx, "lab_prints", casing)
	ctx.end_week()
	check_eq(_k(ctx).items[casing].tags.prints, "1 set of prints", "prints found")
	# Not on file until the unit has arrested the shooter.
	_plan(ctx, "print_match", casing)
	ctx.end_week()
	check(_k(ctx).items[casing].tags.print_match.contains("not on file"), "no match yet")
	ctx.bus.publish(&"evidence_found", {"kind": "arrest", "person": SHOOTER, "detail": "Arrested", "source": "test"})
	_plan(ctx, "print_match", casing)
	ctx.end_week()
	var who := KnowledgeQueries.display_name(_k(ctx), SHOOTER)
	check_eq(_k(ctx).items[casing].tags.print_match, "Matches " + who, "matched")
	var kinds: Array = _k(ctx).people[SHOOTER].evidence.map(func(e): return e.kind)
	check("prints_on_casing" in kinds, "evidence on the shooter")
	_done()


func test_ballistics_ties_a_seized_gun_to_murders() -> void:
	var ctx := _game(MODULES, {"casings_chance": 1.0, "gun_dropped_chance": 0.0}, _keep_guns())
	_shoot(ctx, "crime_1")
	_shoot(ctx, "crime_2", true, "ksc_rn_1_1_1")
	_plan(ctx, "liaise_scene", "crime_1")
	_plan(ctx, "liaise_scene", "crime_2")
	ctx.end_week()
	# The shooter is arrested (with probable cause given by the test) and the gun seized.
	ctx.bus.publish(&"fact_learned", {"person": SHOOTER, "class": "street_name", "value": "x", "source": "test"})
	ctx.bus.publish(&"evidence_found", {"kind": "photographed_buy", "person": SHOOTER, "detail": "", "source": "test"})
	_plan(ctx, "arrest", SHOOTER)
	ctx.end_week()
	var gun_id: String = _ev(ctx).items.keys().filter(func(i): return _ev(ctx).items[i].kind == "gun")[0]
	check(_k(ctx).items.has(gun_id), "gun seized")
	check_eq(_ev(ctx).items[gun_id].location, "police", "in police hands")
	_plan(ctx, "ballistics", gun_id)
	ctx.end_week()
	var value: String = _k(ctx).items[gun_id].tags.ballistics
	var city: Dictionary = ctx.state.section(&"city_sim")
	check(value.contains(city.people[VICTIM].name) and value.contains(city.people["ksc_rn_1_1_1"].name), value)
	_done()


func test_evidence_jobs_need_the_module() -> void:
	var ctx := _game(["city_sim", "staff", "knowledge", "jobs"])
	check(JobRules.check(ctx, "lab_prints", "item_1").contains("evidence module"), "refused")
	_done()


func test_gang_war_hits_leave_evidence() -> void:
	JobRules._data = {}
	var ctx := GameContext.create(PackedStringArray(["city_sim", "gang_war", "knowledge", "evidence"]))
	ctx.new_game(2)
	for i in 12:
		ctx.end_week()
	var hits: Array = ctx.state.section(&"gang_war").hits
	check(not hits.is_empty(), "no hits")
	for h: Dictionary in hits:
		var crime: Dictionary = _ev(ctx).crimes[h.crime]
		check_eq(crime.shooter, h.enforcer, "shooter")
		check(h.crime in _ev(ctx).items[crime.gun].crimes, "gun tagged")
	for i: Dictionary in _k(ctx).incidents:
		check(_ev(ctx).crimes.has(i.id), "incident has a crime id")


func test_weapon_search_finds_drain_guns_sometimes_and_ocean_guns_never() -> void:
	for c: Array in [[0.4, true], [0.9, false]]:
		var ctx := _game(MODULES, {"gun_dropped_chance": 0.0, "casings_chance": 0.0})
		ctx.get_module(&"evidence")._rules.search.sewer_find_chance = 1.0
		ctx.state.section(&"city_sim").people[SHOOTER].smarts = c[0]
		_shoot(ctx, "crime_1")
		_plan(ctx, "search_weapon", "crime_1")
		ctx.end_week()
		check_eq(_k(ctx).items.size() == 1, c[1], "found at smarts %s" % c[0])
	_done()


func test_sewer_search_odds_come_from_content() -> void:
	var ctx := _game(MODULES, {"gun_dropped_chance": 0.0, "casings_chance": 0.0})
	ctx.get_module(&"evidence")._rules.search.sewer_find_chance = 0.0
	ctx.state.section(&"city_sim").people[SHOOTER].smarts = 0.4
	_shoot(ctx, "crime_1")
	for i in 3:
		_plan(ctx, "search_weapon", "crime_1")
		ctx.end_week()
	check(_k(ctx).items.is_empty(), "never found at 0%")
	check_eq(_ev(ctx).items["item_1"].location, "sewer", "still in the drain")
	_done()


func test_probable_cause_is_a_score() -> void:
	var ctx := _game()
	var k := _k(ctx)
	ctx.bus.publish(&"fact_learned", {"person": SHOOTER, "class": "street_name", "value": "x", "source": "test"})
	check_eq(KnowledgeQueries.probable_cause(k, SHOOTER), 0, "nothing yet")
	ctx.bus.publish(&"evidence_found", {"kind": "witness", "person": SHOOTER, "detail": "", "source": "test"})
	check_eq(KnowledgeQueries.probable_cause(k, SHOOTER), 2, "witness +2")
	check(not KnowledgeQueries.has_probable_cause(k, SHOOTER), "below 5")
	check(JobRules.check(ctx, "arrest", SHOOTER).contains("2 of 5"), JobRules.check(ctx, "arrest", SHOOTER))
	ctx.bus.publish(&"evidence_found", {"kind": "prints_on_gun", "person": SHOOTER, "detail": "", "source": "test"})
	check_eq(KnowledgeQueries.probable_cause(k, SHOOTER), 7, "gun prints +5")
	check(KnowledgeQueries.has_probable_cause(k, SHOOTER), "at or over 5")
	_done()


func test_matching_the_same_prints_again_is_not_new_evidence() -> void:
	var ctx := _game(MODULES, {"casings_chance": 0.0, "gun_dropped_chance": 0.0}, _keep_guns())
	_shoot(ctx, "crime_1")
	ctx.bus.publish(&"evidence_found", {"kind": "arrest", "person": SHOOTER, "detail": "Arrested", "source": "test"})
	ctx.bus.publish(&"person_arrested", {"person": SHOOTER})
	var gun: String = _k(ctx).items.keys()[0]
	var pc := []
	for n in 2:
		for job in ["lab_prints", "print_match"]:
			ctx.bus.publish(&"run_job", {"officer": "x", "officer_name": "Test", "job": job, "target": gun, "summary": ""})
		pc.append(KnowledgeQueries.probable_cause(_k(ctx), SHOOTER))
	check(_k(ctx).people[SHOOTER].evidence.any(func(e): return e.kind == "prints_on_gun"), "the match is evidence")
	check_eq(pc[1], pc[0], "the second match adds nothing")
	_done()
