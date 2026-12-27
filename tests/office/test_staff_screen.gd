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
	var asks := StaffScreen.targets(ctx, "ask_narcotics")
	check_eq(asks[0].id, JobRules.GANG_TARGET, "narcotics can be asked about the gang")
	check_eq(asks[0].label, ctx.state.section(&"knowledge").gang_name, "shown by its name")
	check_eq(asks.size(), 1 + ctx.state.section(&"knowledge").people.size(), "and about everyone the unit knows")


func test_clicking_an_hour_only_offers_jobs_that_fit_there() -> void:
	var ctx := _game()
	var by_id := func(at: Vector2i) -> Dictionary:
		var out := {}
		for j: Dictionary in StaffScreen.job_choices(ctx, "ruiz", at):
			out[j.id] = j
		return out
	check(by_id.call(Vector2i(1, 13)).hand_to_hand.enabled, "Tuesday 1pm is free")
	check(not by_id.call(Vector2i(6, 20)).hand_to_hand.enabled, "8 hours don't fit on Sunday night")
	check(by_id.call(Vector2i(6, 20)).stop_and_id.enabled, "4 hours do")
	JobCommands.plan(ctx, "ruiz", "photos", StaffScreen.targets(ctx, "photos")[0].id, 1, 16)
	check(not by_id.call(Vector2i(1, 13)).hand_to_hand.enabled, "no longer fits before the photos")


func test_clicking_an_hour_plans_the_job_then() -> void:
	var screen := StaffScreen.new()
	var old := Game.ctx
	var ctx := _game()
	Game.ctx = ctx
	screen.size = Vector2(640, 288)
	screen._selected = "ruiz"
	screen._cal = Rect2(192, 66, 420, 24 * StaffScreen.HOUR_H)
	screen._click(StaffScreen.cell_rect(screen._cal, Vector2i(1, 13)).get_center())
	check(screen._popup.get("title", "").contains("TUE 13:00"), "job list opens for that hour")
	var pick := func(id: String):
		for o: Dictionary in screen._popup.options:
			if o.id == id:
				screen._popup.pick.call(o)
				return
	pick.call("ask_narcotics")
	check(screen._popup.title.contains("ASK ABOUT"), "then asks what about")
	pick.call(JobRules.GANG_TARGET)
	var a: Array = ctx.state.section(&"staff").assignments.get("ruiz", [])
	check_eq(a.size(), 1, "planned")
	if a.size() == 1:
		check_eq([a[0].job, a[0].target, int(a[0].day), int(a[0].start)], ["ask_narcotics", "gang", 1, 13], "Tuesday 1pm, about the gang")
	Game.ctx = old
	screen.free()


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
	var lines := UiStyle.wrap_lines("MAST COURT AND ANCHOR STREET", 54, 4)
	check(lines.size() >= 2, "wrapped: %s" % [lines])
	for l in lines:
		check(UiStyle.text_width(l) <= 54, "%s fits" % l)
	var cut := UiStyle.wrap_lines("MAST COURT AND ANCHOR STREET", 54, 1)
	check_eq(cut.size(), 1, "one line when there's room for one")
	check(cut[0].ends_with("."), "cut short with a full stop")
	check(UiStyle.wrap_lines("", 54, 3).is_empty(), "nothing for no target")


func test_an_empty_squad_can_still_hire_and_a_new_week_drops_half_done_moves() -> void:
	var old := Game.ctx
	var ctx := _game()
	Game.ctx = ctx
	var screen := StaffScreen.new()
	screen.size = Vector2(640, 288)
	screen.refresh()
	screen._confirm_dismiss = true
	screen._carry = {"job": "photos", "target": "", "hours": 2}
	screen.refresh()
	check(not screen._confirm_dismiss and screen._carry.is_empty(), "nothing armed after the week ends")
	ctx.state.section(&"staff").officers.clear()
	screen.refresh()
	check_eq(screen._mode, "hire", "with nobody left the hiring page shows")
	screen._act({"kind": "hire"})
	check_eq(screen._mode, "hire", "and stays")
	screen.free()
	Game.ctx = old
