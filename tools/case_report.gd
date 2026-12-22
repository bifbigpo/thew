extends SceneTree
## Plays a few weeks with fixed assignments and prints what the unit knows.
##   godot --headless --script res://tools/case_report.gd -- [weeks] [seed]
## Each week: Ruiz arrests the starting corner's money taker once there is probable cause (and the
## arrest is charged), stops and IDs at the corner, then does hand-to-hands and Baptiste takes photos at the
## starting corner, three buys and five photo runs (each placed on shift first); Doherty
## asks narcotics, and subpoenas phones and pulls records wherever allowed.

const SMOKE_TARGET := "mt_1_1_1"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var weeks := int(args[0]) if args.size() > 0 else 4
	var seed_value := int(args[1]) if args.size() > 1 else 1
	var ctx := GameContext.create(ModuleLoader.read_enabled())
	ctx.new_game(seed_value)
	var k: Dictionary = ctx.state.section(&"knowledge")
	var corner: String = k.places.keys()[0]
	for i in weeks:
		for p: String in ctx.state.section(&"jobs").custody.keys():
			print("  charging %s: %s" % [p, JobCommands.charge(ctx, p)])
		JobCommands.plan(ctx, "ruiz", "arrest", SMOKE_TARGET if k.people.has(SMOKE_TARGET) else "")
		JobCommands.plan(ctx, "ruiz", "stop_and_id", corner)
		for n in 3:
			JobCommands.plan(ctx, "ruiz", "hand_to_hand", corner)
		JobCommands.plan(ctx, "doherty", "ask_narcotics", JobRules.GANG_TARGET)
		for n in 5:
			JobCommands.plan(ctx, "baptiste", "photos", corner)
		for p: String in k.people:
			JobCommands.plan(ctx, "doherty", "ask_narcotics", p)
			JobCommands.plan(ctx, "doherty", "phone_records", p)
			JobCommands.plan(ctx, "doherty", "pull_records", p)
		ctx.end_week()
		print("Week %d" % (ctx.state.week - 1))
		for r: Dictionary in ctx.state.section(&"jobs").last_results:
			print("  %-8s %-13s %s" % [r.officer, r.job, r.summary])
	print("\nBoard: %s" % k.gang_name)
	print("  %d phone numbers in the network" % k.numbers.size())
	for place_id: String in k.places:
		print("  %s: %d evidence" % [k.places[place_id].name, k.places[place_id].evidence.size()])
	for p: String in k.people:
		print("  %s" % KnowledgeQueries.display_name(k, p))
		for c: String in k.people[p].facts:
			print("      %-11s %s" % [c, k.people[p].facts[c].value])
		for e: Dictionary in k.people[p].evidence:
			print("      evidence  %s (week %d)" % [e.detail, e.week])
	quit()
