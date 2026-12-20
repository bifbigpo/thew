extends TestCase


func _game(seed_value: int, weeks: int, modules: Array = ["city_sim", "gang_war", "knowledge"]) -> GameContext:
	var ctx := GameContext.create(PackedStringArray(modules))
	ctx.new_game(seed_value)
	for i in weeks:
		ctx.end_week()
	return ctx


func _war(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"gang_war").wars[0]


func _city(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"city_sim")


func test_game_starts_at_war() -> void:
	var ctx := _game(1, 0)
	check_eq(_war(ctx).active, true, "at war")
	check_eq(_war(ctx).sides, ["harbour_boys", "kiln_street_crew"], "sides")


func test_hits_kill_people_on_the_targeted_rival_corner() -> void:
	var ctx := _game(2, 12)
	var hits: Array = ctx.state.section(&"gang_war").hits
	check(not hits.is_empty(), "no hits in 12 weeks")
	var city := _city(ctx)
	for h: Dictionary in hits:
		check_eq(city.people[h.enforcer].rank, "enforcer", "carried out by an enforcer")
		check_eq(city.people[h.enforcer].gang, h.gang, "enforcer's own gang")
		check(city.people[h.victim].gang != h.gang, "victim is a rival")
		if h.killed:
			check_eq(city.people[h.victim].status, "dead", "victim dead")


func test_dead_make_no_calls_and_police_hear_of_murders() -> void:
	var ctx := _game(2, 12)
	var city := _city(ctx)
	var dead: Array = city.people.keys().filter(func(p): return city.people[p].status == "dead")
	check(not dead.is_empty(), "nobody died in 12 weeks")
	var killed_week := {}
	for h: Dictionary in ctx.state.section(&"gang_war").hits:
		if h.killed:
			killed_week[h.victim] = h.week
	for c: Dictionary in city.calls:
		for p in [c.from, c.to]:
			if killed_week.has(p):
				check(c.week <= killed_week[p], "%s called after dying" % p)
	check_eq(ctx.state.section(&"knowledge").incidents.size(), dead.size(), "murders reported")


func test_no_hits_without_a_leader_or_right_hand() -> void:
	var ctx := _game(3, 0)
	var city := _city(ctx)
	for p: String in city.people:
		if city.people[p].rank in ["leader", "right_hand"]:
			city.people[p].status = "jailed"
	for i in 8:
		ctx.end_week()
	check_eq(ctx.state.section(&"gang_war").hits.size(), 0, "hits")


func test_emptied_corner_is_taken_and_restaffed() -> void:
	var ctx := _game(4, 0)
	var city := _city(ctx)
	var war := _war(ctx)
	war.targets["harbour_boys"] = "ksc_corner_1_1_1"
	for p: String in city.people:
		if city.people[p].runs == "ksc_corner_1_1_1" or city.people[p].works == "ksc_corner_1_1_1":
			city.people[p].status = "dead"
	ctx.end_week()
	check_eq(city.places["ksc_corner_1_1_1"].gang, "harbour_boys", "corner changed hands")
	var crew := CityQueries.on_corner(city, "ksc_corner_1_1_1", "corner_boss")
	check_eq(crew.size(), 1, "new corner boss")
	if crew.size() == 1:
		check_eq(city.people[crew[0]].gang, "harbour_boys", "boss from the winners")
		check_eq(city.people[city.people[crew[0]].boss].rank, "lieutenant", "under a lieutenant")


func test_side_that_loses_forty_percent_of_its_corners_gives_up() -> void:
	var ctx := _game(5, 0)
	var city := _city(ctx)
	var war := _war(ctx)
	var start: int = war.start_corners["kiln_street_crew"]
	var to_take := ceili(0.4 * start)
	var taken := 0
	for place_id: String in city.places.keys():
		if taken < to_take and city.places[place_id].gang == "kiln_street_crew" and city.places[place_id].kind == "corner":
			city.places[place_id].gang = "harbour_boys"
			taken += 1
	ctx.end_week()
	check_eq(war.active, false, "war over")
	check_eq(war.loser, "kiln_street_crew", "loser")


func test_war_is_deterministic() -> void:
	check_eq(_game(9, 10).state.section(&"gang_war").hits, _game(9, 10).state.section(&"gang_war").hits, "hits")


func test_without_the_module_nobody_is_hit() -> void:
	var ctx := _game(2, 12, ["city_sim", "knowledge"])
	var city := _city(ctx)
	check(city.people.keys().all(func(p): return city.people[p].status != "dead"), "nobody dead")


func test_enforcers_never_exceed_the_structure_limit() -> void:
	var ctx := _game(2, 30)
	var city := _city(ctx)
	for g: String in city.gangs:
		var active: int = CityQueries.people_with_rank(city, "enforcer", g).filter(func(p): return city.people[p].status == "active").size()
		check(active <= int(city.gangs[g].max_enforcers), "%s has %d enforcers" % [g, active])


func _action_calls(ctx: GameContext, kind: String) -> Array:
	return _city(ctx).calls.filter(func(c): return c.about.get("kind", "") == kind)


func test_every_hit_order_is_communicated_before_the_hit() -> void:
	var ctx := _game(2, 12)
	var hits: Array = ctx.state.section(&"gang_war").hits
	var orders := _action_calls(ctx, "hit_ordered")
	check_eq(orders.size(), hits.size(), "one order call per hit (both styles talk about orders)")
	for h: Dictionary in hits:
		var c: Dictionary = orders.filter(func(o): return o.about.crime == h.crime)[0]
		check_eq([c.from, c.to], [h.authorised_by, h.enforcer], "boss calls enforcer")
		check_eq([c.week, c.day], [h.week, h.day], "same day")
		check(c.minute <= h.minute, "before the hit")
		check(c.line != "" and c.meaning != "", "worded")
		check_eq(c.style, _city(ctx).gangs[h.gang].comms_style, "gang's style")


func test_smart_gangs_never_report_a_kill_on_the_phone() -> void:
	var ctx := _game(2, 20)
	var city := _city(ctx)
	var done := _action_calls(ctx, "hit_done")
	check(not done.is_empty(), "the lazy gang talks about kills")
	for c: Dictionary in done:
		check_eq(city.gangs[city.people[c.from].gang].comms_style, "lazy", "only lazy or dumb gangs report kills")
	for c: Dictionary in _action_calls(ctx, "hit_ordered"):
		if c.style == "smart":
			check(not c.line.contains(city.places[c.mentions[0]].name), "smart lines don't name the corner")


func test_a_dumb_gang_says_where_the_gun_went() -> void:
	var ctx := GameContext.create(PackedStringArray(["city_sim", "gang_war", "knowledge", "evidence"]))
	ctx.new_game(2)
	var city := _city(ctx)
	for g: String in city.gangs:
		city.gangs[g].comms_style = "dumb"
	for p: String in city.people:
		if city.people[p].rank == "enforcer":
			city.people[p].smarts = 0.4  # drain
	for i in 8:
		ctx.end_week()
	var calls := _action_calls(ctx, "gun_dumped_sewer")
	check(not calls.is_empty(), "no disposal calls")
	for c: Dictionary in calls:
		check(c.line.contains(city.places[c.mentions[0]].name), "names the corner: " + c.line)


func test_hit_odds_rise_after_being_shot_and_fall_while_lying_low() -> void:
	var rules := {"base_chance": 0.1, "retaliation_bonus": 0.3, "murder_lay_low": 0.5, "arrest_lay_low": 0.8, "raid_lay_low": 0.4}
	var gang := {"aggression": 0.6, "recklessness": 0.4}
	var calm := HitOdds.chance(rules, gang, {})
	check(absf(calm - 0.18) < 0.001, "base x (1 + 0.6 + 0.2): %s" % calm)
	check(HitOdds.chance(rules, gang, {"shot_at": true}) > calm, "retaliation")
	check(HitOdds.chance(rules, gang, {"own_murders": 1}) < calm, "lies low after murders")
	check(HitOdds.chance(rules, gang, {"arrests": 2}) < calm, "lies low with heat")
	check(HitOdds.chance(rules, gang, {"cautious": true}) < calm, "lies low after a raid")


func test_no_hits_without_cash_or_a_free_enforcer() -> void:
	var ctx := _game(5, 0)
	var city := _city(ctx)
	for g: String in city.gangs:
		city.gangs[g].money = -100000
		city.gangs[g].aggression = 10.0
	for i in 4:
		ctx.end_week()
	check_eq(ctx.state.section(&"gang_war").hits.size(), 0, "broke gangs order no hits")
	var ctx2 := _game(5, 0)
	city = _city(ctx2)
	for g: String in city.gangs:
		city.gangs[g].money = 100000
		city.gangs[g].aggression = 10.0
	for i in 6:
		ctx2.end_week()
	var hits: Array = ctx2.state.section(&"gang_war").hits
	check(not hits.is_empty(), "rich, aggressive gangs hit")
	var last := {}
	for h: Dictionary in hits:
		if last.has(h.enforcer):
			check(int(h.week) - int(last[h.enforcer]) > 2, "%s lay low after a hit" % h.enforcer)
		last[h.enforcer] = h.week
