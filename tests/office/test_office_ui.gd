extends TestCase


func test_strip_has_office_first_then_close_ups() -> void:
	check_eq(ControlStrip.SECTIONS[0], &"office", "office first")
	check_eq(ControlStrip.SECTIONS.size(), 6, "six sections")


func test_every_hotspot_opens_a_known_section() -> void:
	for h in OfficeHub.HOTSPOTS:
		check(h[0] in ControlStrip.SECTIONS, "hotspot %s" % h[0])
		var r: Rect2 = h[2]
		check(r.end.x <= 640 and r.end.y <= 288, "hotspot %s inside the room" % h[0])


func test_hub_has_a_background_for_level_one() -> void:
	check(ResourceLoader.exists(OfficeHub.BACKGROUNDS[1]), "level 1 background")
	var tex: Texture2D = load(OfficeHub.BACKGROUNDS[1])
	check_eq(tex.get_size(), Vector2(640, 288), "background fills the top 80%")


func test_strip_follows_money_and_mood_during_the_week() -> void:
	var old := Game.ctx
	var was_started: bool = Game.started
	var ctx := GameContext.create(ModuleLoader.read_enabled())
	ctx.new_game(3)
	ctx.state.section(&"budget").balance = 9000
	Game.ctx = ctx
	Game.started = true
	var office: Control = load("res://office/office.tscn").instantiate()
	office._ready()   # tests run before the scene tree does
	var before: String = office._strip.money
	check_eq(StaffCommands.buy_coffee_machine(ctx), "", "bought")
	check(office._strip.money != before, "the strip shows the money left")
	ctx.state.section(&"command").satisfaction = 0
	ctx.bus.publish(&"command_mood_changed", {"satisfaction": 0})
	check_eq(office._strip.boss, CommandQueries.mood(0), "and the new mood")
	office._exit_tree()
	office.free()
	ctx.bus.publish(&"budget_changed", {"balance": 0})   # nobody left listening: no error
	Game.ctx = old
	Game.started = was_started
