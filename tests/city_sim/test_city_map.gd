extends TestCase
## Where places are on the map, and what distance does to the gangs.


func _gang(id: String) -> Dictionary:
	return Content.load_json("res://content/gangs/%s.json" % id)


func _city(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"city_sim")


func test_every_street_is_on_the_map() -> void:
	for id in ["harbour_boys", "kiln_street_crew"]:
		var streets: Array = _gang(id).pools.streets
		for s: String in streets:
			check(not CityMap.street(s).is_empty(), "%s is drawn" % s)
			for address in ["1 " + s, "120 " + s, "Flat 1, %s House" % s.get_slice(" ", 0), "Flat 40, %s House" % s.get_slice(" ", 0)]:
				var at := CityMap.locate(address)
				check(at != CityMap.NOWHERE and Rect2(Vector2.ZERO, CityMap.size()).has_point(at), "%s is on the map" % address)
		check(CityMap.corners(streets).size() >= 20, "%s has corners to hold" % id)


func test_locate() -> void:
	check_eq(CityMap.locate("Ferry Road and Pier Road"), Vector2(470, 240), "a corner is where its streets cross")
	check_eq(CityMap.locate("Pier Road and Ferry Road"), Vector2(470, 240), "whichever way round")
	check(CityMap.distance("2 Ferry Road", "4 Ferry Road") < CityMap.distance("2 Ferry Road", "90 Ferry Road"), "numbers run along the street")
	check(CityMap.locate("Kiln Street and Dock Street") != CityMap.NOWHERE, "an older save's impossible corner still gets a spot")
	for nonsense in ["", "Nowhere Road", "12 Nowhere Road", "Flat 2, Nowhere House", "Ferry Road and Nowhere Road"]:
		check_eq(CityMap.locate(nonsense), CityMap.NOWHERE, "'%s' has no spot" % nonsense)


func test_gangs_hold_corners_close_together() -> void:
	for s in range(1, 9):
		var ctx := GameContext.create(PackedStringArray(["city_sim"]))
		ctx.new_game(s)
		var seen := {}
		for gang: String in _city(ctx).gangs:
			var held: Array = _city(ctx).places.values().filter(func(p): return p.gang == gang and p.kind == "corner").map(func(p): return p.name)
			for c: String in held:
				check(not seen.has(c), "each corner is held once")
				seen[c] = true
				check(CityMap._crossing(CityMap.street(c.get_slice(" and ", 0)), CityMap.street(c.get_slice(" and ", 1))) != CityMap.NOWHERE, "%s is a real junction" % c)
				check(held.any(func(h): return h != c and CityMap.distance(c, h) < 150.0), "%s is near another of theirs" % c)


func test_a_gang_goes_for_the_nearest_rival_corner() -> void:
	var war := GameContext.create(PackedStringArray(["city_sim", "gang_war", "knowledge"]))
	war.new_game(4)
	var city := _city(war)
	var step := float(Content.load_json("res://content/city/setup.json").distance_step)
	var module: Object = load("res://modules/gang_war/gang_war_module.gd").new()
	module._setup = Content.load_json("res://content/city/setup.json")
	var target: String = module._target_corner(city, {"targets": {}}, "harbour_boys", "kiln_street_crew")
	var gap := func(place: String): return module._corners_held(city, "harbour_boys").map(func(h): return CityMap.distance(city.places[h].name, city.places[place].name)).min()
	for other: String in module._corners_held(city, "kiln_street_crew"):
		check(gap.call(target) < gap.call(other) + step, "none is clearly nearer")
