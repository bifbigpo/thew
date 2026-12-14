extends SceneTree
## Plays a few weeks with fixed assignments and prints what the unit knows.
##   godot --headless --script res://tools/case_report.gd -- [weeks] [seed]
## Week by week: Ruiz does hand-to-hands and Baptiste takes photos at the
## starting corner; Doherty pulls records on the newest photographed person.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var weeks := int(args[0]) if args.size() > 0 else 4
	var seed_value := int(args[1]) if args.size() > 1 else 1
	var ctx := GameContext.create(ModuleLoader.read_enabled())
	ctx.new_game(seed_value)
	var k: Dictionary = ctx.state.section(&"knowledge")
	var corner: String = k.places.keys()[0]
	for i in weeks:
		StaffCommands.assign(ctx, "ruiz", "hand_to_hand", corner)
		StaffCommands.assign(ctx, "baptiste", "photos", corner)
		var target := ""
		for p: String in k.people:
			if JobRules.check(ctx, "pull_records", p) == "":
				target = p
		StaffCommands.assign(ctx, "doherty", "pull_records", target)
		ctx.end_week()
		print("Week %d" % (ctx.state.week - 1))
		for r: Dictionary in ctx.state.section(&"jobs").last_results:
			print("  %-8s %-13s %s" % [r.officer, r.job, r.summary])
	print("\nBoard: %s" % k.gang_name)
	for place_id: String in k.places:
		print("  %s: %d evidence" % [k.places[place_id].name, k.places[place_id].evidence.size()])
	for p: String in k.people:
		print("  %s" % KnowledgeQueries.display_name(k, p))
		for c: String in k.people[p].facts:
			print("      %-11s %s" % [c, k.people[p].facts[c].value])
		for e: Dictionary in k.people[p].evidence:
			print("      evidence  %s (week %d)" % [e.detail, e.week])
	quit()
