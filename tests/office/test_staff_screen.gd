extends TestCase


func _game() -> GameContext:
	var ctx := GameContext.create(ModuleLoader.read_enabled())
	ctx.new_game(11)
	return ctx


func test_job_list_shows_cost_and_why_not() -> void:
	var ctx := _game()
	var jobs := StaffScreen.job_choices(ctx, "ruiz")
	check(not jobs.is_empty(), "jobs listed")
	var by_id := {}
	for j: Dictionary in jobs:
		by_id[j.id] = j
		check(j.enabled or j.reason != "", "%s says why it can't be picked" % j.id)
	check(by_id.has("hand_to_hand"), "hand-to-hands listed")
	check(String(by_id.hand_to_hand.label).contains("AP"), "cost shown")
	check(not by_id.arrest.enabled, "no arrest without probable cause")


func test_targets_follow_the_job() -> void:
	var ctx := _game()
	var places := StaffScreen.targets(ctx, "photos")
	check(not places.is_empty(), "the starting corner can be photographed")
	check_eq(StaffScreen.targets(ctx, "ask_narcotics")[0].id, "", "no-target jobs have one empty target")


func test_planned_action_reads_as_job_and_target() -> void:
	var ctx := _game()
	var t: Dictionary = StaffScreen.targets(ctx, "photos")[0]
	check_eq(JobCommands.plan(ctx, "ruiz", "photos", t.id), "", "plan photos")
	var a: Dictionary = ctx.state.section(&"staff").assignments.ruiz[0]
	check(StaffScreen.action_label(ctx, a).begins_with("Surveillance photos: "), "label names job and place")


func test_a_long_option_list_splits_into_columns() -> void:
	var popup := {"rect": Rect2(10, 30, 200, 18 + 10 * 13), "options": range(19), "rows": 10, "col_w": 100}
	check_eq(StaffScreen.popup_index(popup, Vector2(20, 30 + 15 + 2)), 0, "first row, first column")
	check_eq(StaffScreen.popup_index(popup, Vector2(120, 30 + 15 + 13 * 3 + 2)), 13, "second column")
	check_eq(StaffScreen.popup_index(popup, Vector2(20, 30 + 5)), -1, "title is not an option")
