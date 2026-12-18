extends TestCase


func _game() -> GameContext:
	var ctx := GameContext.create(ModuleLoader.read_enabled())
	ctx.new_game(11)
	return ctx


func _know(ctx: GameContext, n: int) -> Array:
	var city: Dictionary = ctx.state.section(&"city_sim")
	var ids: Array = city.people.keys()
	ids.sort()
	ids = ids.slice(0, n)
	for id: String in ids:
		ctx.bus.publish(&"fact_learned", {"person": id, "class": "street_name", "value": city.people[id].alias, "source": "test"})
	return ids


func test_strings_join_known_people_once() -> void:
	var ctx := _game()
	var ids := _know(ctx, 3)
	check(BoardCommands.add_link(ctx, ids[0], ids[1]), "tie a string")
	check(not BoardCommands.add_link(ctx, ids[1], ids[0]), "same pair either way round is one string")
	check(not BoardCommands.add_link(ctx, ids[2], ids[2]), "no string to yourself")
	check(not BoardCommands.add_link(ctx, ids[0], "nobody_known"), "only people the player knows")
	check_eq(BoardCommands.links(ctx).size(), 1, "one string")
	check(BoardCommands.remove_link(ctx, ids[1], ids[0]), "cut it")
	check_eq(BoardCommands.links(ctx).size(), 0, "no strings left")


func test_card_positions_are_saved() -> void:
	var ctx := _game()
	var ids := _know(ctx, 1)
	check_eq(BoardCommands.position(ctx, ids[0]), null, "unmoved card has no saved spot")
	BoardCommands.move(ctx, ids[0], Vector2(40.4, 12.6))
	check_eq(BoardCommands.position(ctx, ids[0]), Vector2(40, 13), "saved, whole pixels")


func test_card_shows_only_what_is_known() -> void:
	var k := {"people": {"p": {"label": "?", "facts": {"street_name": {"value": "Smoke"}}, "evidence": []}}}
	check_eq(BoardScreen.card_lines(k, "p"), ["UNKNOWN", '"SMOKE"'] as Array[String], "street name only")
	k.people.p.facts["name"] = {"value": "Darnell Whitaker-Jones"}
	check_eq(BoardScreen.card_lines(k, "p")[0], "D. WHITAKER.", "long names shortened to fit the card")
	check_eq(BoardScreen.photo_seed("p"), BoardScreen.photo_seed("p"), "same face every time")


func test_string_sags_between_pins() -> void:
	var pts := BoardScreen.string_points(Vector2(0, 0), Vector2(100, 0))
	check(pts[pts.size() / 2].y > 0, "string hangs down in the middle")
	check_eq(pts[0], Vector2(0, 0), "starts at the first pin")
	check_eq(pts[pts.size() - 1], Vector2(100, 0), "ends at the second pin")
