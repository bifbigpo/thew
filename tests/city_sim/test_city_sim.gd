extends TestCase


func _game(seed_value: int, weeks: int) -> GameContext:
	var ctx := GameContext.create(PackedStringArray(["city_sim"]))
	ctx.new_game(seed_value)
	for i in weeks:
		ctx.end_week()
	return ctx


func _city(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"city_sim")


func test_gang_has_every_role() -> void:
	var city := _city(_game(1, 0))
	for rank in ["leader", "right_hand", "enforcer", "captain", "lieutenant", "stash_runner", "corner_boss", "money_taker", "runner", "lookout"]:
		check(not CityQueries.people_with_rank(city, rank).is_empty(), "no %s" % rank)


func test_structure_matches_the_gang_file() -> void:
	var city := _city(_game(1, 0))
	# Liam, 2027-01-01: three corners, 2 lieutenants, 2 enforcers, a right hand and a boss.
	var start := {"leader": 1, "right_hand": 1, "enforcer": 2, "captain": 0, "lieutenant": 2, "stash_runner": 1, "corner_boss": 3}
	for rank: String in start:
		check_eq(CityQueries.people_with_rank(city, rank, city.gang.id).size(), start[rank], "how many: " + rank)
	for p in CityQueries.people_with_rank(city, "lieutenant", city.gang.id) + CityQueries.people_with_rank(city, "stash_runner", city.gang.id):
		check_eq(city.people[p].boss, "right_hand", "%s answers to the right hand" % p)
	for cap in CityQueries.people_with_rank(city, "captain"):
		var lts: Array = city.people.keys().filter(func(p): return city.people[p].boss == cap and city.people[p].rank == "lieutenant")
		var file: Dictionary = Content.load_json("res://content/gangs/%s.json" % city.people[cap].gang)
		check_eq(lts.size(), file.structure.corners.size(), "%s's lieutenants" % cap)
	for lt in CityQueries.people_with_rank(city, "lieutenant"):
		var corners := CityQueries.corners_of(city, lt)
		check(corners.size() >= 1 and corners.size() <= 3, "%s runs %d corners" % [lt, corners.size()])
	for place_id: String in city.places:
		if city.places[place_id].kind == "corner":
			check_eq(CityQueries.on_corner(city, place_id, "corner_boss").size(), 1, "%s boss" % place_id)
			check_eq(CityQueries.on_corner(city, place_id, "money_taker").size(), 1, "%s money taker" % place_id)
			check_eq(CityQueries.on_corner(city, place_id, "runner").size(), 1, "%s runner" % place_id)
			check_eq(CityQueries.on_corner(city, place_id, "lookout").size(), 2, "%s lookouts" % place_id)
	for p in CityQueries.people_with_rank(city, "stash_runner"):
		check_eq(city.places[city.people[p].runs].kind, "stash_house", p)


func test_names_and_aliases_are_unique() -> void:
	var city := _city(_game(1, 0))
	var names := {}
	var aliases := {}
	for p: String in city.people:
		names[city.people[p].name] = true
		aliases[city.people[p].alias] = true
	check_eq(names.size(), city.people.size(), "names")
	check_eq(aliases.size(), city.people.size(), "aliases")


func test_same_seed_builds_the_same_gang() -> void:
	check_eq(_city(_game(8, 0)).people, _city(_game(8, 0)).people, "people")


func test_starting_intel_is_a_name_a_watchable_corner_and_a_lieutenant() -> void:
	var city := _city(_game(1, 0))
	var intel: Dictionary = city.starting_intel
	check_eq(intel.gang_name, true, "gang name given")
	check_eq(intel.places.size(), 1, "places")
	check(city.places[intel.places[0]].watchable, "place is watchable")
	check_eq(intel.people.size(), 1, "people")
	check_eq(city.people[intel.people[0]].rank, "lieutenant", "person's rank")
	check(intel.places[0] in CityQueries.corners_of(city, intel.people[0]), "corner is that lieutenant's")


func test_phones_are_unique() -> void:
	var city := _city(_game(1, 0))
	var phones := {}
	for p in city.people:
		phones[city.people[p].phone] = true
	check_eq(phones.size(), city.people.size(), "unique phones")


func test_same_seed_gives_same_calls() -> void:
	check_eq(_city(_game(42, 20)).calls, _city(_game(42, 20)).calls, "calls")


func test_different_seed_gives_different_calls() -> void:
	check(_city(_game(1, 5)).calls != _city(_game(2, 5)).calls, "seeds 1 and 2 matched")


func test_calls_follow_the_topic_table() -> void:
	var city := _city(_game(7, 20))
	var topics: Dictionary = Content.load_json("res://content/city/call_topics.json")
	var by_id := {}
	for t in topics.topics:
		by_id[t.id] = t
	check(city.calls.size() > 100, "only %d calls in 20 weeks" % city.calls.size())
	for c: Dictionary in city.calls:
		check(c.from != c.to, "%s: calls self" % c.id)
		var t: Dictionary = by_id[c.topic]
		check_eq(c.pertinent, t.pertinent, "%s pertinent" % c.id)
		if t.pairs is String:
			check(c.to in CallGenerator.linked_people(city, c.from), "%s: chatter between unlinked people" % c.id)
		else:
			var ranks := [city.people[c.from].rank, city.people[c.to].rank]
			var ok := false
			for pair: Array in t.pairs:
				ok = ok or ranks == pair or ranks == [pair[1], pair[0]]
			check(ok, "%s: %s between %s" % [c.id, c.topic, ranks])
		for m: String in c.mentions:
			check(city.people.has(m) or city.places.has(m), "%s mentions unknown %s" % [c.id, m])


func test_weeks_mix_pertinent_calls_and_chatter() -> void:
	var city := _city(_game(3, 10))
	var pertinent: int = city.calls.filter(func(c): return c.pertinent).size()
	check(pertinent > 0 and pertinent < city.calls.size(), "%d of %d pertinent" % [pertinent, city.calls.size()])


## Liam, 2026-12-27: 5-10 calls or messages a week on a phone, 1-5 of them evidence.
func test_every_phone_is_busy_and_the_style_sets_how_much_is_evidence() -> void:
	var average := {}
	for style: String in CityQueries.STYLES:
		var ctx := GameContext.create(PackedStringArray(["city_sim", "gang_war", "knowledge", "families"]))
		ctx.new_game(11)
		var city := _city(ctx)
		for g: String in city.gangs:
			city.gangs[g].comms_style = style
		var evidence_total := 0
		var phones := 0
		for n in 4:
			var active := CallGenerator.active_ids(city)
			ctx.end_week()
			var calls := CityQueries.calls_in_week(city, ctx.state.week - 1)
			for p: String in active:
				if city.people[p].rank == "leader" or city.people[p].status != "active":
					continue
				var mine := calls.filter(func(c): return p in [c.from, c.to])
				var evidence: int = mine.filter(func(c): return c.pertinent).size()
				check(mine.size() >= 5 and mine.size() <= 10, "%s %s week %d: %d calls" % [style, p, n + 1, mine.size()])
				check(evidence >= 1 and evidence <= 5, "%s %s week %d: %d evidence" % [style, p, n + 1, evidence])
				evidence_total += evidence
				phones += 1
		average[style] = float(evidence_total) / phones
	check(average.dumb > average.lazy + 0.5 and average.lazy > average.smart + 0.5, "sloppier gangs give more away: %s" % average)


func test_calls_link_the_starting_lieutenant_to_others() -> void:
	var city := _city(_game(5, 4))
	var lt: String = city.starting_intel.people[0]
	var contacts := {}
	for c in CityQueries.calls_on_phone(city, city.people[lt].phone):
		contacts[c.to if c.from == lt else c.from] = true
	check(contacts.size() >= 2, "starting lieutenant talked to %d people in 4 weeks" % contacts.size())


func test_calls_survive_save_and_load() -> void:
	var ctx := _game(9, 3)
	ctx.save_to("user://city_test.json")
	var other := GameContext.create(PackedStringArray(["city_sim"]))
	other.load_from("user://city_test.json")
	check_eq(_city(other).calls, _city(ctx).calls, "calls")
	ctx.end_week()
	other.end_week()
	check_eq(_city(other).calls, _city(ctx).calls, "next week's calls after load")


func test_jailed_corner_boss_is_replaced_by_a_worker_on_that_corner() -> void:
	var ctx := _game(1, 0)
	var city := _city(ctx)
	var corner := "corner_1_1_1"
	var workers: Array = city.people.keys().filter(func(p): return city.people[p].works == corner)
	ctx.bus.publish(&"person_arrested", {"person": "cb_1_1_1"})
	ctx.end_week()
	check_eq(CityQueries.on_corner(city, corner, "corner_boss"), ["cb_1_1_1"], "no promotion while only in custody")
	city.people.cb_1_1_1.status = "jailed"
	ctx.end_week()
	var bosses := CityQueries.on_corner(city, corner, "corner_boss")
	check_eq(bosses.size(), 1, "one corner boss")
	check(bosses[0] in workers, "a worker from that corner was promoted")
	check_eq(city.people[bosses[0]].boss, "lt_1_1", "reports to the lieutenant")
	for w in workers:
		if w != bosses[0]:
			check_eq(city.people[w].boss, bosses[0], "%s reports to the new boss" % w)


func test_jailed_lieutenant_is_replaced_by_one_of_their_corner_bosses() -> void:
	var ctx := _game(1, 0)
	var city := _city(ctx)
	var old_corners := CityQueries.corners_of(city, "lt_1_1")
	city.people.lt_1_1.status = "jailed"
	ctx.end_week()
	var new_lt: Array = city.people.keys().filter(func(p): return city.people[p].rank == "lieutenant" and city.people[p].boss == "right_hand" and p != "lt_1_1" and city.people[p].status == "active" and p.begins_with("cb_1_1"))
	check_eq(new_lt.size(), 1, "a corner boss promoted")
	if new_lt.size() == 1:
		var corners := CityQueries.corners_of(city, new_lt[0])
		check_eq(corners.size(), old_corners.size(), "keeps every corner")


func test_corner_goes_quiet_when_nobody_is_left() -> void:
	var ctx := _game(1, 0)
	var city := _city(ctx)
	for p: String in city.people:
		if city.people[p].runs == "corner_1_1_1" or city.people[p].works == "corner_1_1_1":
			city.people[p].status = "jailed"
	ctx.end_week()
	for p in CityQueries.on_corner(city, "corner_1_1_1", "corner_boss"):
		check_eq(city.people[p].status, "jailed", "nobody new")



func test_rival_gang_shares_the_city() -> void:
	var city := _city(_game(1, 0))
	check_eq(city.gangs.size(), 2, "gangs")
	check(city.gangs.has("kiln_street_crew"), "rival loaded")
	var rivals: Array = city.people.keys().filter(func(p): return city.people[p].gang == "kiln_street_crew")
	check(rivals.size() > 20, "%d rival members" % rivals.size())
	for p: String in rivals:
		check(p.begins_with("ksc_"), "%s has the rival prefix" % p)
		var boss: String = city.people[p].boss
		check(boss == "" or city.people[boss].gang == "kiln_street_crew", "%s's boss is in their gang" % p)
	check_eq(CityQueries.people_with_rank(city, "leader").size(), 2, "two leaders")
	for p in city.starting_intel.people:
		check_eq(city.people[p].gang, city.gang.id, "starting intel is about the target gang")


func test_calls_stay_within_a_gang_and_rival_talk_names_rivals() -> void:
	var city := _city(_game(6, 10))
	var rival_mentions := 0
	for c: Dictionary in city.calls:
		var gang: String = city.people[c.from].gang
		check_eq(city.people[c.to].gang, gang, "%s crosses gangs" % c.id)
		for m: String in c.mentions:
			var other: String = city.people[m].gang if city.people.has(m) else city.places[m].gang
			if c.topic == "other_gangs":
				check(other != gang, "%s: other_gangs names own gang" % c.id)
				rival_mentions += 1
			else:
				check_eq(other, gang, "%s mentions another gang" % c.id)
	check(rival_mentions > 0, "no rival mentions in 10 weeks")


func test_gangs_earn_and_pay_weekly_costs() -> void:
	var ctx := _game(1, 0)
	var city := _city(ctx)
	var start: int = city.gangs.harbour_boys.money
	ctx.end_week()
	var paid := {}
	var total := 0
	for e: Dictionary in city.spending:
		if e.gang == "harbour_boys" and e.week == 1:
			paid[e.kind] = true
			total += e.amount
	for kind in ["wages", "product", "cars"]:
		check(paid.has(kind), "paid %s" % kind)
	var corners: int = city.places.values().filter(func(p): return p.kind == "corner" and p.gang == "harbour_boys").size()
	check_eq(city.gangs.harbour_boys.money, start + corners * int(city.gangs.harbour_boys.income_per_corner) - total, "money")


func test_locked_up_members_cost_lawyers() -> void:
	var ctx := _game(1, 0)
	var city := _city(ctx)
	city.people.lt_1_1.status = "jailed"
	ctx.end_week()
	var lawyers: Array = city.spending.filter(func(e): return e.gang == "harbour_boys" and e.kind == "lawyers")
	check_eq(lawyers.size(), 1, "lawyer paid")
