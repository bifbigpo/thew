extends TestCase
## The board's city map: what it shows, and acting from it.

const CORNER := "corner_1_1_1"


func _ctx(modules: Array = ["city_sim", "knowledge", "staff", "jobs", "evidence", "board"]) -> GameContext:
	var ctx := GameContext.create(PackedStringArray(modules))
	ctx.new_game(3)
	return ctx


func _at(ctx: GameContext, place: String) -> Dictionary:
	return CityMapView.spots(ctx).get(ctx.state.section(&"city_sim").places[place].name, {})


func _see(ctx: GameContext, person: String, place: String) -> void:
	ctx.bus.publish(&"evidence_found", {"kind": "photographed_buy", "person": person, "place": place, "detail": "sale", "source": "test"})


func test_only_shows_what_the_unit_knows() -> void:
	var ctx := _ctx()
	var spots := CityMapView.spots(ctx)
	check_eq(spots.size(), ctx.state.section(&"knowledge").places.size(), "the starting corner and nothing else")
	var spot := _at(ctx, CORNER)
	check_eq(spot.gang, "harbour_boys", "narcotics said whose corner it is")
	check_eq(spot.crew, [], "nobody seen on it yet")
	_see(ctx, "rn_1_1_1", CORNER)
	check_eq(_at(ctx, CORNER).crew, ["rn_1_1_1"], "seen there, so shown there")


func test_holder_follows_what_was_last_seen() -> void:
	var ctx := _ctx()
	var rival := "ksc_corner_1_1_1"
	ctx.bus.publish(&"place_heard", {"place": rival, "source": "wire"})
	check_eq(_at(ctx, rival).gang, "", "a name on the wire doesn't say who holds it")
	_see(ctx, "ksc_rn_1_1_1", rival)
	check_eq(_at(ctx, rival).gang, "kiln_street_crew", "their crew was seen there")
	ctx.bus.publish(&"corner_taken", {"place": rival, "gang": "harbour_boys"})
	check_eq(_at(ctx, rival).gang, "kiln_street_crew", "nobody has looked since it changed hands")
	ctx.state.week += 1
	_see(ctx, "rn_1_1_1", rival)
	check_eq(_at(ctx, rival).gang, "harbour_boys", "until someone looks again")


func test_murders_and_homes() -> void:
	var ctx := _ctx()
	var city: Dictionary = ctx.state.section(&"city_sim")
	ctx.bus.publish(&"murder", {"crime": "crime_1", "gang": "harbour_boys", "victim": "ksc_rn_1_1_1", "place": "ksc_corner_1_1_1", "week": 1, "day": 1, "minute": 5})
	var spot := _at(ctx, "ksc_corner_1_1_1")
	check_eq([spot.kind, spot.place, spot.murders.size()], ["murder", "", 1], "a murder shows even where the unit knows nothing else")
	check_eq(CityMapView.jobs(ctx, spot).map(func(j): return j.id), ["liaise_scene", "search_weapon"], "what can be done at a murder")
	ctx.bus.publish(&"fact_learned", {"person": "lt_1_1", "class": "home", "value": city.people["lt_1_1"].home, "source": "test"})
	var home: Dictionary = CityMapView.spots(ctx)[city.people["lt_1_1"].home]
	check_eq([home.kind, home.homes], ["home", ["lt_1_1"]], "a home, once the address is known")


func test_jobs_from_the_map() -> void:
	var ctx := _ctx()
	var jobs := CityMapView.jobs(ctx, _at(ctx, CORNER))
	check_eq(jobs.map(func(j): return j.id), ["hand_to_hand", "photos", "stop_and_id"], "the jobs for a corner")
	check(FilesScreen.press_job(ctx, "photos", ctx.state.section(&"knowledge").places.keys()[0]).begins_with("Added"), "a press plans it")
	check(not CityMapView.jobs(ctx, _at(ctx, CORNER))[1].planned.is_empty(), "and the card says so")


func test_chain_comes_from_the_players_chart() -> void:
	var ctx := _ctx()
	check_eq(CityMapView.chain(ctx, CORNER), {}, "nothing until the player charts it")
	BoardCommands.place(ctx, "corner_1_1_1", "place/" + CORNER)
	BoardCommands.place(ctx, "lt_1_1", "lt_1_1")
	check_eq(CityMapView.chain(ctx, CORNER), {"lieutenant": "lt_1_1"}, "the lieutenant they put over it")


func test_view_draws_and_clicks() -> void:
	var old := Game.ctx
	Game.ctx = _ctx(ModuleLoader.read_enabled())
	var board := BoardScreen.new()
	board.size = Vector2(640, 288)
	board._ready()   # tests run before the scene tree does
	board.set_mode("map")
	var map := board.city_map()
	check_eq([map.visible, board._canvas.visible], [true, false], "the map replaces the cork")
	var name: String = map._spots.keys()[0]
	map._mouse = map.to_view(map._spots[name].at)
	map._click()
	map._let_go()
	check_eq(map._selected, name, "clicking a marker opens its card")
	map.zoom_by(2, map.to_view(map._spots[name].at))
	check(Rect2(Vector2.ZERO, map.size).has_point(map.to_view(map._spots[name].at)), "zooming in keeps it in view")
	map._act({"kind": "show", "id": "corner"})
	check_eq([map._selected, map._order()], ["", []], "corners switched off")
	board.set_mode("gang")
	check_eq([map.visible, board._canvas.visible], [false, true], "and back")
	board.free()
	Game.ctx = old
