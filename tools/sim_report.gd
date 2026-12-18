extends SceneTree
## Prints the target gang and a few weeks of its calls, to eyeball the sim.
##   godot --headless --script res://tools/sim_report.gd -- [weeks] [seed]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var weeks := int(args[0]) if args.size() > 0 else 2
	var seed_value := int(args[1]) if args.size() > 1 else 1

	var ctx := GameContext.create(PackedStringArray(["city_sim"]))
	ctx.new_game(seed_value)
	for i in weeks:
		ctx.end_week()
	var city: Dictionary = ctx.state.section(&"city_sim")

	print("Target: %s (discipline %.1f), seed %d" % [city.gang.name, city.gang.discipline, seed_value])
	for g: String in city.gangs:
		var size: int = city.people.values().filter(func(x): return x.gang == g).size()
		print("  %s: %d members" % [city.gangs[g].name, size])
	print("")
	for p: String in city.people:
		var person: Dictionary = city.people[p]
		if person.gang != city.gang.id:
			continue
		var runs: String = (" runs " + city.places[person.runs].name) if person.runs != "" else ""
		print("  %-13s %-16s \"%s\"  %s%s" % [person.rank, person.name, person.alias, person.phone, runs])
	print("\nStarting intel: gang name, %s, %s\n" % [
		city.places[city.starting_intel.places[0]].name, city.people[city.starting_intel.people[0]].name])
	for c: Dictionary in city.calls:
		var mentions := ", ".join(c.mentions.map(func(m): return city.people[m].alias if city.people.has(m) else city.places[m].name))
		print("  wk%d day%d %02d:%02d  %-7s -> %-7s  %-11s %s%s%s" % [c.week, c.day, c.minute / 60, c.minute % 60,
			city.people[c.from].alias, city.people[c.to].alias,
			c.topic, "" if c.pertinent else "(not pertinent)", (" mentions " + mentions) if mentions != "" else "",
			(' "%s" (%s)' % [c.line, c.style]) if c.line != "" else ""])
	quit()
