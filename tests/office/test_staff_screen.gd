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
	check(String(by_id.hand_to_hand.label).contains("%dH" % JobRules.hours(JobRules.job("hand_to_hand"))), "hours shown")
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


func test_diary_cells_and_blocks_line_up() -> void:
	var cal := Rect2(100, 50, 420, 24 * StaffScreen.HOUR_H)
	check_eq(StaffScreen.cell_at(cal, Vector2(101, 51)), Vector2i(0, 0), "top left is Monday midnight")
	check_eq(StaffScreen.cell_at(cal, Vector2(519, 50 + 24 * StaffScreen.HOUR_H - 1)), Vector2i(6, 23), "bottom right is Sunday 23:00")
	check_eq(StaffScreen.cell_at(cal, Vector2(90, 60)), Vector2i(-1, -1), "outside is nowhere")
	var night := {"day": 1, "start": 20, "hours": 10}
	var rects := StaffScreen.block_rects(cal, night)
	check_eq(rects.size(), 2, "a job past midnight splits in two")
	check_eq(StaffScreen.cell_at(cal, (rects[1] as Rect2).position + Vector2(2, 2)), Vector2i(2, 0), "carries on Wednesday")


func test_targets_wrap_to_fit_a_job_box() -> void:
	var lines := StaffScreen.wrap_lines("MAST COURT AND ANCHOR STREET", 54, 4)
	check(lines.size() >= 2, "wrapped: %s" % [lines])
	for l in lines:
		check(UiStyle.text_width(l) <= 54, "%s fits" % l)
	var cut := StaffScreen.wrap_lines("MAST COURT AND ANCHOR STREET", 54, 1)
	check_eq(cut.size(), 1, "one line when there's room for one")
	check(cut[0].ends_with("."), "cut short with a full stop")
	check(StaffScreen.wrap_lines("", 54, 3).is_empty(), "nothing for no target")
