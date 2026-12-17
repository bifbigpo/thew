extends TestCase


func _game(seed_value: int, weeks: int) -> GameContext:
	var ctx := GameContext.create(PackedStringArray(["city_sim"]))
	ctx.new_game(seed_value)
	for i in weeks:
		ctx.end_week()
	return ctx


func _city(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"city_sim")


func test_gang_has_every_rank() -> void:
	var city := _city(_game(1, 0))
	for rank in ["leader", "consigliere", "enforcer", "captain", "lieutenant", "stash_runner"]:
		check(not CityQueries.people_with_rank(city, rank).is_empty(), "no %s" % rank)


func test_lieutenants_run_corners_and_stash_runners_run_stash_houses() -> void:
	var city := _city(_game(1, 0))
	for p in CityQueries.people_with_rank(city, "lieutenant"):
		check_eq(city.places[city.people[p].runs].kind, "corner", p)
		check_eq(city.people[city.people[p].boss].rank, "captain", "%s's boss" % p)
	for p in CityQueries.people_with_rank(city, "stash_runner"):
		check_eq(city.places[city.people[p].runs].kind, "stash_house", p)


func test_starting_intel_is_a_name_a_watchable_place_and_a_lieutenant() -> void:
	var city := _city(_game(1, 0))
	var intel: Dictionary = city.starting_intel
	check_eq(intel.gang_name, true, "gang name given")
	check_eq(intel.places.size(), 1, "places")
	check(city.places[intel.places[0]].watchable, "place is watchable")
	check_eq(intel.people.size(), 1, "people")
	check_eq(city.people[intel.people[0]].rank, "lieutenant", "person's rank")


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


func test_jailed_lieutenant_is_replaced_by_a_worker_on_that_corner() -> void:
	var ctx := _game(1, 0)
	var city := _city(ctx)
	var workers: Array = city.people.keys().filter(func(p): return city.people[p].works == "corner_dock_mill")
	check(workers.size() >= 1, "corner has workers")
	ctx.bus.publish(&"person_arrested", {"person": "lt_smoke"})
	ctx.end_week()
	check(city.people.keys().all(func(p): return city.people[p].works != "corner_dock_mill" or city.people[p].rank == "corner_worker"), "no promotion while only in custody")
	city.people.lt_smoke.status = "jailed"
	ctx.end_week()
	var new_lt: Array = city.people.keys().filter(func(p): return city.people[p].runs == "corner_dock_mill")
	check_eq(new_lt.size(), 1, "one person runs the corner")
	check(new_lt[0] in workers, "a worker from that corner was promoted")
	check_eq(city.people[new_lt[0]].rank, "lieutenant", "rank")
	check_eq(city.people[new_lt[0]].boss, "captain_1", "boss")


func test_corner_goes_quiet_when_nobody_is_left() -> void:
	var ctx := _game(1, 0)
	var city := _city(ctx)
	for p: String in city.people:
		if p == "lt_smoke" or city.people[p].works == "corner_dock_mill":
			city.people[p].status = "jailed"
	ctx.end_week()
	check(city.people.keys().all(func(p): return city.people[p].runs != "corner_dock_mill" or p == "lt_smoke"), "nobody new")
