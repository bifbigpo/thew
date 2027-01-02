extends TestCase


func test_history_runs_oldest_first_with_sources() -> void:
	var k := {"people": {"p": {"label": "?", "facts": {
		"street_name": {"value": "Smoke", "source": "starting intel", "week": 1},
		"name": {"value": "Darnell Price", "source": "stop and ID", "week": 3}},
		"evidence": [{"kind": "photographed_buy", "detail": "Photographed selling", "source": "Det. Ruiz", "week": 2}]}}}
	var h := FilesScreen.history(k, "p")
	check_eq(h.size(), 3, "two facts and one piece of evidence")
	check_eq(h[0].week, 1, "oldest first")
	check(String(h[1].text).begins_with("evidence:"), "evidence in its week")
	check(String(h[2].text).contains("stop and ID"), "each line says where it came from")


func test_suspects_sorted_by_name() -> void:
	var k := {"people": {"a": {"label": "?", "facts": {"street_name": {"value": "Zed"}}, "evidence": []},
		"b": {"label": "?", "facts": {"street_name": {"value": "Ace"}}, "evidence": []}}}
	check_eq(FilesScreen.suspect_ids(k), ["b", "a"], "by the name the files use")


func test_a_known_alias_goes_between_first_and_last_name() -> void:
	var k := {"people": {
		"both": {"label": "?", "facts": {"name": {"value": "Darnell Price"}, "street_name": {"value": "Smoke"}}},
		"name": {"label": "?", "facts": {"name": {"value": "Lee Moss"}}},
		"alias": {"label": "?", "facts": {"street_name": {"value": "Kez"}}},
		"none": {"label": "Unknown 2", "facts": {}}}}
	check_eq(FilesScreen.full_name(k, "both"), 'DARNELL "SMOKE" PRICE', "both")
	check_eq(FilesScreen.full_name(k, "both", 110.0), 'D. "SMOKE" PRICE', "where there's less room")
	check_eq(FilesScreen.full_name(k, "name"), "LEE MOSS", "no alias known")
	check_eq(FilesScreen.full_name(k, "alias"), "KEZ", "no real name known")
	check_eq(FilesScreen.full_name(k, "none"), "UNKNOWN 2", "nothing known")


func test_a_job_button_plans_and_a_second_press_takes_it_off() -> void:
	var ctx := GameContext.create(ModuleLoader.read_enabled())
	ctx.new_game(11)
	var jobs := FilesScreen.person_jobs(ctx, "lt_1_1")
	check(jobs.any(func(j): return j.id == "arrest" and j.reason.contains("probable cause")), "says why it can't be done")
	check(not jobs.any(func(j): return j.id == "photos"), "only jobs aimed at a person")
	check(FilesScreen.press_job(ctx, "ask_narcotics", "lt_1_1").begins_with("Added."), "planned")
	check(not JobCommands.planned(ctx, "ask_narcotics", "lt_1_1").is_empty(), "on the schedule")
	FilesScreen.press_job(ctx, "ask_narcotics", "lt_1_1")
	check(JobCommands.planned(ctx, "ask_narcotics", "lt_1_1").is_empty(), "off again")


func test_rows_of_one_week_keep_their_order() -> void:
	var rows := []
	for i in 60:
		rows.append({"week": 3 - i % 3, "n": i})
	var out := FilesScreen.by_week(rows, func(row): return row.week)
	check_eq(out.size(), 60, "all there")
	for i in range(1, out.size()):
		check(out[i - 1].week < out[i].week or (out[i - 1].week == out[i].week and out[i - 1].n < out[i].n), "row %d in order" % i)
