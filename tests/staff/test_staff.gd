extends TestCase


func _game() -> GameContext:
	var ctx := GameContext.create(PackedStringArray(["staff"]))
	ctx.new_game(1)
	return ctx


func test_three_officers_with_the_three_skills() -> void:
	var officers: Dictionary = _game().state.section(&"staff").officers
	check_eq(officers.size(), 3, "officers")
	for o: String in officers:
		var skills: Dictionary = officers[o].skills
		check(skills.has("focus") and skills.has("investigation") and skills.has("street"), "%s skills" % o)
		check(officers[o].personality in ["driven", "uninterested", "normal"], "%s personality" % o)
		check(officers[o].flaw in ["", "alcoholic", "lazy"], "%s flaw" % o)


func test_assignments_clear_after_the_week() -> void:
	var ctx := _game()
	check(StaffCommands.assign(ctx, "ruiz", "photos", "corner_dock_mill"), "assign")
	check(not StaffCommands.assign(ctx, "nobody", "photos", "x"), "unknown officer refused")
	check_eq(ctx.state.section(&"staff").assignments.size(), 1, "assignments")
	ctx.end_week()
	check_eq(ctx.state.section(&"staff").assignments.size(), 0, "assignments after week")
