extends TestCase

const MODULES := ["city_sim", "staff", "knowledge", "jobs", "evidence", "scene_reports", "weekly_report"]
const SHOOTER := "enforcer_1"
const VICTIM := "ksc_mt_1_1_1"


func _game(seed_value: int = 5) -> GameContext:
	var ctx := GameContext.create(PackedStringArray(MODULES))
	ctx.new_game(seed_value)
	return ctx


func _visit(ctx: GameContext) -> Dictionary:
	var city: Dictionary = ctx.state.section(&"city_sim")
	var when := {"week": 1, "day": 2, "minute": 600}
	var place: String = city.people[VICTIM].works
	ctx.bus.publish(&"shooting", {"crime": "crime_1", "gang": "harbour_boys", "shooter": SHOOTER, "victim": VICTIM,
		"place": place, "killed": true}.merged(when))
	ctx.bus.publish(&"murder", {"crime": "crime_1", "victim": VICTIM, "place": place}.merged(when))
	check(SceneQueries.report(ctx, "crime_1").is_empty(), "no report until someone goes")
	ctx.bus.publish(&"run_job", {"officer": "x", "officer_name": "Test", "job": "liaise_scene", "target": "crime_1", "summary": ""})
	return SceneQueries.report(ctx, "crime_1")


func test_a_visit_files_a_report_with_what_was_recovered() -> void:
	var with_items := 0
	for s in 12:
		var ctx := _game(s + 1)
		var got := _visit(ctx)
		var k: Dictionary = ctx.state.section(&"knowledge")
		check_eq(got.officer, "Test", "who wrote it")
		check_eq(got.items.size(), k.items.size(), "everything recovered is listed")
		with_items += int(got.items.size() > 0)
		var rows := ReportNotes.scene_rows(got, 540, k)
		check(rows.size() >= 14, "all five parts")
		for row: Dictionary in rows:
			check(not row.text.contains("{"), "filled in: " + row.text)
		ctx.end_week()
		var notes: Array = ctx.state.section(&"weekly_report").reports[0].street
		check(notes.any(func(n): return n is Dictionary and n.links[0][1].tab == "scene"), "the sergeant's notes link to it")
	check(with_items > 0, "some scenes had something to recover")


func test_every_clue_is_true() -> void:
	var ctx := _game()
	var city: Dictionary = ctx.state.section(&"city_sim")
	var shooter: Dictionary = city.people[SHOOTER]
	var look := PortraitGenerator.suspect_look(SHOOTER, shooter.name)
	var r := RandomNumberGenerator.new()
	r.seed = 1
	var kinds := {}
	for n in 200:
		var got := SceneWriter.write({"minute": n * 7, "victim": VICTIM, "shooter": SHOOTER}, city, r)
		check_eq(got.witnesses.size(), maxi(1, got.clues.size()), "one witness a clue, or nobody saw")
		for c: Dictionary in got.clues:
			kinds[c.kind] = true
			check(" ".join(got.witnesses).contains(c.value), "said in the report")
			match c.kind:
				"voice": check_eq(c.value, shooter.voice, "the voice on the wire")
				"gang": check_eq(c.value, "Harbour Boys", "the gang")
				"car": check(city.people.values().any(func(p): return p.gang == shooter.gang and p.car == c.value), "a car the gang owns")
				"look":
					var said: String = c.value.trim_prefix("a woman").trim_prefix("a man").trim_prefix(" with ")
					for f in (said.split(" and ", false)):
						check(f in look.features, "%s is in the photo %s" % [f, look.features])
	check_eq(kinds.size(), 4, "every kind of clue turns up: %s" % [kinds.keys()])


func test_time_of_day() -> void:
	check_eq([0, 299, 300, 480, 1080, 1320].map(func(m): return SceneWriter.time_of_day(m)),
		["night", "night", "dawn", "day", "evening", "night"], "bands")
