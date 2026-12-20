extends TestCase

const CORNER := "corner_1_1_1"


func _game() -> GameContext:
	JobRules._data = {}
	var d: Dictionary = JobRules.data().duplicate(true)
	d.base_chance = 1.0
	d.max_chance = 1.0
	JobRules._data = d
	var ctx := GameContext.create(ModuleLoader.read_enabled())
	ctx.new_game(11)
	return ctx


func _reports(ctx: GameContext) -> Array:
	return ctx.state.section(&"weekly_report").reports


func _officer(r: Dictionary, name: String) -> Dictionary:
	for o: Dictionary in r.squad:
		if o.name == name:
			return o
	return {}


func test_one_report_per_week_from_the_start() -> void:
	var ctx := _game()
	check_eq(_reports(ctx).size(), 0, "nothing before the first week ends")
	for i in 3:
		ctx.end_week()
	var weeks: Array = _reports(ctx).map(func(r): return int(r.week))
	check_eq(weeks, [1, 2, 3], "every week kept, oldest first")
	JobRules._data = {}


func test_each_officer_gets_their_results_or_an_idle_line() -> void:
	var ctx := _game()
	check_eq(JobCommands.plan(ctx, "ruiz", "hand_to_hand", CORNER), "", "plan buy")
	ctx.end_week()
	var r: Dictionary = _reports(ctx)[0]
	var staff: Dictionary = ctx.state.section(&"staff").officers
	check_eq(r.squad.size(), staff.size(), "every officer listed")
	var ruiz := _officer(r, staff.ruiz.name)
	check_eq(ruiz.lines.size(), 1, "one action")
	check(String(ruiz.lines[0].text).begins_with("Hand-to-hand buy: "), "job name then result: %s" % ruiz.lines[0].text)
	check(ruiz.lines[0].ok, "success marked")
	var other := _officer(r, staff.baptiste.name)
	check(String(other.lines[0].text).begins_with("Nothing assigned"), "idle officer noted")
	JobRules._data = {}


func test_player_actions_get_feedback() -> void:
	var ctx := _game()
	check_eq(JobCommands.plan(ctx, "ruiz", "hand_to_hand", CORNER), "", "plan buy")
	ctx.end_week()
	var person: String = ctx.state.section(&"knowledge").people.keys()[0]
	ctx.bus.publish(&"suspect_charged", {"person": person})
	ctx.end_week()
	var street: Array = _reports(ctx)[1].street
	check(street.any(func(t): return t is String and t.begins_with("Charged ")), "charge noted: %s" % [street])
	JobRules._data = {}


func test_desk_reports_money_and_command() -> void:
	var ctx := _game()
	ctx.end_week()
	var desk: Array = _reports(ctx)[0].desk
	check(desk.any(func(t): return String(t).begins_with("Balance: $")), "balance: %s" % [desk])
	check(desk.any(func(t): return String(t).begins_with("Command: ")), "command mood: %s" % [desk])
	check(desk.any(func(t): return String(t).begins_with("Wages $")), "wages: %s" % [desk])
	JobRules._data = {}


func test_murders_are_reported() -> void:
	var ctx := _game()
	var found := false
	for i in 20:
		ctx.end_week()
		for t in _reports(ctx).back().street:
			if String(t.text if t is Dictionary else t).begins_with("Murder reported"):
				found = true
		if found:
			break
	check(found, "a murder shows up in the notes within 20 weeks of war")
	JobRules._data = {}


func test_notes_survive_save_and_load() -> void:
	var ctx := _game()
	ctx.end_week()
	var path := "user://test_weekly_report.json"
	check_eq(ctx.save_to(path), OK, "saved")
	var ctx2 := GameContext.create(ModuleLoader.read_enabled())
	ctx2.new_game(1)
	check_eq(ctx2.load_from(path), OK, "loaded")
	check_eq(_reports(ctx2).size(), 1, "report kept")
	ctx2.end_week()
	check_eq(int(_reports(ctx2).back().week), 2, "next week's notes follow on")
	DirAccess.remove_absolute(path)
	JobRules._data = {}


func test_notes_lay_out_within_the_pad() -> void:
	var ctx := _game()
	check_eq(JobCommands.plan(ctx, "ruiz", "hand_to_hand", CORNER), "", "plan buy")
	ctx.end_week()
	var rows := ReportNotes.rows(_reports(ctx)[0], 200)
	check(rows.size() > 4, "rows laid out")
	for row: Dictionary in rows:
		check(int(row.x) + UiStyle.text_width(row.text, UiStyle.HAND) <= 200 or not String(row.text).contains(" "),
			"row fits: %s" % row.text)
	JobRules._data = {}


func test_wire_costs_and_ended_taps_are_noted() -> void:
	var ctx := _game()
	ctx.bus.publish(&"money_spent", {"amount": 50, "reason": "Wiretap line: test"})
	ctx.bus.publish(&"tap_ended", {"phone": "555-0100", "person": ""})
	ctx.end_week()
	var r: Dictionary = _reports(ctx)[0]
	check(r.wire.any(func(t): return String(t).contains("555-0100")), "tap ended noted: %s" % [r.wire])
	check(r.desk.any(func(t): return String(t).contains("Wire lines $50")), "wire line cost: %s" % [r.desk])
	JobRules._data = {}


func test_a_tap_signed_this_week_is_noted_as_live_next_week() -> void:
	var ctx := _game()
	var week: int = ctx.state.week
	ctx.state.section(&"wiretap").taps["555-0101"] = {"person": "", "label": "x", "started_week": week + 1,
		"ends_week": week + 4, "status": "active"}
	ctx.bus.publish(&"tap_started", {"phone": "555-0101", "person": ""})
	ctx.end_week()
	var wire: Array = _reports(ctx)[0].wire
	check(wire.any(func(t): return String(t).contains("goes live week %d" % (week + 1))), "live next week: %s" % [wire])
	check(not wire.any(func(t): return String(t).begins_with("Tap up")), "not called up yet")
	JobRules._data = {}


func test_known_names_link_to_their_files() -> void:
	var k := {"people": {"p1": {"label": "?", "facts": {"name": {"value": "Femi Asante"}, "street_name": {"value": "Fem"}}, "evidence": []}},
		"places": {"c1": {"name": "Dock Street and Mast Court", "kind": "corner"}, "c2": {"name": "Dock Street", "kind": "corner"}},
		"items": {}}
	var t := ReportNotes.link_targets(k)
	var segs := ReportNotes.segments("Stopped and ID'd Femi Asante at Dock Street and Mast Court. Femur, Fem.", [], t)
	var links: Array = segs.filter(func(s): return s[1] != null)
	check_eq(links.size(), 3, "name, longest place, street name: %s" % [segs])
	check_eq(links[0][1], {"tab": "suspects", "id": "p1"}, "person")
	check_eq(links[1][0], "Dock Street and Mast Court", "the longer place name wins")
	check_eq(links[2][0], "Fem", "whole words only, not inside Femur")


func test_murders_link_to_the_crime() -> void:
	var ctx := _game()
	var found: Dictionary = {}
	for i in 20:
		ctx.end_week()
		for t in _reports(ctx).back().street:
			if t is Dictionary and String(t.text).begins_with("Murder reported"):
				found = t
		if not found.is_empty():
			break
	check(not found.is_empty(), "a murder within 20 weeks")
	if not found.is_empty():
		check_eq(String(found.links[0][1].tab), "crimes", "links to the crimes tab")
		var rows := ReportNotes.rows(_reports(ctx).back(), 300, ctx.state.section(&"knowledge"))
		var linked := false
		for row: Dictionary in rows:
			for w: Dictionary in row.words:
				if w.link is Dictionary and w.link.tab == "crimes":
					linked = true
		check(linked, "a word in the laid-out notes carries the crime link")
	JobRules._data = {}
