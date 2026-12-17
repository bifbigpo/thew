extends SceneTree
## Runs the city for some weeks and prints how the gang war goes.
##   godot --headless --script res://tools/war_report.gd -- [weeks] [seed]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var weeks := int(args[0]) if args.size() > 0 else 30
	var seed_value := int(args[1]) if args.size() > 1 else 1
	var ctx := GameContext.create(PackedStringArray(["city_sim", "gang_war"]))
	ctx.new_game(seed_value)
	var city: Dictionary = ctx.state.section(&"city_sim")
	var war: Dictionary = ctx.state.section(&"gang_war").wars[0]
	for i in weeks:
		ctx.end_week()
		var line := "wk%-3d" % (ctx.state.week - 1)
		for g: String in war.sides:
			var corners: int = city.places.values().filter(func(p): return p.kind == "corner" and p.gang == g).size()
			var alive: int = city.people.values().filter(func(p): return p.gang == g and p.status == "active").size()
			line += "  %s: %d corners, %d active, $%d" % [city.gangs[g].name, corners, alive, city.gangs[g].money]
		var killed: int = ctx.state.section(&"gang_war").hits.filter(func(h): return h.week == ctx.state.week - 1 and h.killed).size()
		print("%s  killed %d%s" % [line, killed, "" if war.active else "  (war over, %s gave up week %d)" % [city.gangs[war.loser].name, war.ended_week]])
		if not war.active:
			break
	quit()
