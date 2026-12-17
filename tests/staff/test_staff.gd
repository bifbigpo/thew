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


func test_action_points_are_base_plus_experience_plus_traits() -> void:
	var traits: Dictionary = StaffRules.data().traits
	var officer := {"experience": 2, "personality": "driven", "flaw": "lazy"}
	var expected := 5 + 2 + int(traits.driven.ap) + int(traits.lazy.ap)
	check_eq(StaffRules.action_points(officer), expected, "ap")
	check_eq(StaffRules.action_points({"experience": 0, "personality": "normal", "flaw": ""}), 5, "base ap")


func test_actions_clear_after_the_week() -> void:
	var ctx := _game()
	check(StaffCommands.add_action(ctx, "ruiz", "photos", "corner_dock_mill"), "add")
	check(StaffCommands.add_action(ctx, "ruiz", "photos", "corner_dock_mill"), "add a second")
	check(not StaffCommands.add_action(ctx, "nobody", "photos", "x"), "unknown officer refused")
	check_eq(ctx.state.section(&"staff").assignments.ruiz.size(), 2, "ruiz's actions")
	ctx.end_week()
	check_eq(ctx.state.section(&"staff").assignments.size(), 0, "assignments after week")
