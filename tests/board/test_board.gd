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


func test_chart_runs_from_leader_to_slingers() -> void:
	var c := BoardChart.config()
	var slots := BoardChart.slots()
	var by_id := {}
	var tiers := {}
	for s in slots:
		by_id[s.id] = s
		tiers[s.tier] = tiers.get(s.tier, 0) + 1
	check_eq(tiers.leader, 1, "one leader")
	check_eq(tiers.command, 1 + int(c.enforcers), "right hand and enforcers")
	var corners := int(c.captains) * int(c.lieutenants_per_captain) * int(c.corners_per_lieutenant)
	check_eq(tiers.corner_boss, corners, "a boss per corner")
	check_eq(tiers.corner, corners, "a corner card slot per corner")
	check_eq(tiers.crew, corners * int(c.crew_per_corner), "slingers on every corner")
	check_eq(by_id["corner_1_1_1"].parent, "cb_1_1_1", "corner hangs under its boss")
	check_eq(by_id["crew_1_1_1_1"].parent, "corner_1_1_1", "slingers hang under their corner")
	for s in slots:
		if s.parent != "":
			check(by_id.has(s.parent), "%s hangs off a real slot" % s.id)
			check(by_id[s.parent].rect.position.y < s.rect.position.y, "%s sits below its parent" % s.id)
		check(Rect2(Vector2.ZERO, BoardChart.canvas_size()).encloses(s.rect), "%s is on the board" % s.id)


func test_slots_do_not_overlap() -> void:
	var slots := BoardChart.slots()
	for i in slots.size():
		for j in range(i + 1, slots.size()):
			check(not (slots[i].rect as Rect2).intersects(slots[j].rect), "%s and %s overlap" % [slots[i].id, slots[j].id])


func test_placing_swaps_and_unplacing_frees() -> void:
	var ctx := _game()
	var ids := _know(ctx, 2)
	check(BoardCommands.place(ctx, "leader", ids[0]), "place a suspect")
	check(BoardCommands.place(ctx, "right_hand", ids[1]), "place another")
	check(BoardCommands.place(ctx, "leader", ids[1]), "move into a taken slot")
	check_eq(BoardCommands.in_slot(ctx, "leader"), ids[1], "new leader")
	check_eq(BoardCommands.in_slot(ctx, "right_hand"), ids[0], "the old one swapped down")
	BoardCommands.unplace(ctx, ids[0], Vector2(20, 30))
	check_eq(BoardCommands.slot_of(ctx, ids[0]), "", "off the chart")
	check_eq(BoardCommands.position(ctx, ids[0]), Vector2(20, 30), "loose where dropped")
	check(not BoardCommands.place(ctx, "leader", "nobody_known"), "only known people")
	check(BoardCommands.place(ctx, "corner_1_1_1", "place/dock"), "a corner card goes in a corner slot")
	check_eq(BoardCommands.slot_of(ctx, "place/dock"), "corner_1_1_1", "corner card placed")


func test_strings_tie_a_person_to_an_item() -> void:
	var ctx := _game()
	var ids := _know(ctx, 2)
	check(BoardCommands.add_link(ctx, ids[0], "ev/1"), "person to evidence")
	check(not BoardCommands.add_link(ctx, "ev/1", ids[0]), "same pair either way round is one string")
	check(not BoardCommands.add_link(ctx, ids[0], ids[1]), "people are tied by the chart, not loose string")
	check(not BoardCommands.add_link(ctx, "ev/1", "place/x"), "needs a person")
	check(BoardCommands.remove_link(ctx, "ev/1", ids[0]), "cut it")
	check_eq(BoardCommands.links(ctx).size(), 0, "no strings left")


func test_items_come_from_knowledge_only() -> void:
	var k := {"people": {"p": {"label": "?", "facts": {}, "evidence": [{"kind": "photographed_buy", "detail": "d", "source": "s", "week": 1, "place": "c1"}]}},
		"places": {"c1": {"name": "Dock and Mill", "kind": "corner", "evidence": []}},
		"incidents": [{"kind": "murder", "place": "c1", "week": 2}]}
	k.places.c1.evidence.append(k.people.p.evidence[0].duplicate())
	var kinds := []
	for item in BoardScreen.items(k):
		kinds.append(item.kind)
	check_eq(kinds, ["evidence", "place", "crime"], "one card each, evidence not doubled")


func test_card_shows_only_what_is_known() -> void:
	var k := {"people": {"p": {"label": "?", "facts": {"street_name": {"value": "Smoke"}}, "evidence": []}}}
	check_eq(BoardScreen.card_lines(k, "p"), ["UNKNOWN", '"SMOKE"'] as Array[String], "street name only")
	k.people.p.facts["name"] = {"value": "Darnell Whitaker-Jones"}
	check_eq(BoardScreen.card_lines(k, "p")[0], "D. WHITAK.", "long names shortened to fit the card")
	check_eq(BoardScreen.photo_seed("p"), BoardScreen.photo_seed("p"), "same face every time")


func test_string_sags_between_pins() -> void:
	var pts := BoardScreen.string_points(Vector2(0, 0), Vector2(100, 0))
	check(pts[pts.size() / 2].y > 0, "string hangs down in the middle")
	check_eq(pts[0], Vector2(0, 0), "starts at the first pin")
	check_eq(pts[pts.size() - 1], Vector2(100, 0), "ends at the second pin")


func test_a_confirmed_role_goes_on_the_board() -> void:
	var ctx := GameContext.create(ModuleLoader.read_enabled())
	ctx.new_game(3)
	for p in ["leader", "lt_1_1", "enforcer_1", "enforcer_2"]:
		ctx.bus.publish(&"fact_learned", {"person": p, "class": "photo", "value": "yes", "source": "test"})
	var confirm := func(p, role): ctx.bus.publish(&"role_confirmed", {"person": p, "role": role})
	confirm.call("enforcer_1", "enforcer")
	check_eq(BoardCommands.slot_of(ctx, "enforcer_1"), "enforcer_1", "first free slot")
	BoardCommands.place(ctx, "enforcer_4", "enforcer_2")
	confirm.call("enforcer_2", "enforcer")
	check_eq(BoardCommands.slot_of(ctx, "enforcer_2"), "enforcer_4", "already right, so left alone")
	BoardCommands.place(ctx, "leader", "lt_1_1")
	BoardCommands.place(ctx, "captain_1", "leader")
	confirm.call("leader", "leader")
	check_eq(BoardCommands.in_slot(ctx, "leader"), "leader", "takes the place of a wrong guess")
	check_eq(BoardCommands.slot_of(ctx, "lt_1_1"), "", "who comes loose")
	check_eq(BoardCommands.in_slot(ctx, "captain_1"), "", "and leaves their old slot empty")
	for role in ["leader", "right_hand", "enforcer", "captain", "lieutenant", "lawyer", "money_man", "supplier"]:
		check(not BoardChart.slots_for_role(role).is_empty(), "somewhere to put a " + role)
