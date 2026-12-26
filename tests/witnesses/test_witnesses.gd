extends TestCase

const CORNER := "corner_1_1_1"
const SHOOTER := "enforcer_1"
const CRIME := "crime_1"


## A game with a murder whose scene report named at least one witness.
func _game(style := "lazy") -> GameContext:
	var ctx := GameContext.create(ModuleLoader.read_enabled())
	for seed_value in range(1, 60):
		ctx.new_game(seed_value)
		var when := {"week": 1, "day": 1, "minute": 700, "victim": "ksc_cb_1_1_1", "place": CORNER, "gang": "harbour_boys", "crime": CRIME}
		ctx.state.section(&"gang_war").wars.clear()
		ctx.bus.publish(&"shooting", {"shooter": SHOOTER, "authorised_by": "right_hand", "killed": true}.merged(when))
		ctx.bus.publish(&"person_killed", {"person": "ksc_cb_1_1_1"})
		ctx.bus.publish(&"murder", when)
		_run(ctx, "liaise_scene", CRIME)
		if not WitnessQueries.section(ctx).is_empty():
			break
	ctx.state.section(&"city_sim").gangs.harbour_boys.comms_style = style
	return ctx


func _run(ctx: GameContext, job: String, target: String) -> String:
	var p := {"officer": "ruiz", "officer_name": "Test", "job": job, "target": target, "summary": ""}
	ctx.bus.publish(&"run_job", p)
	return p.summary


func _win(ctx: GameContext) -> String:
	var w: String = WitnessQueries.of_crime(ctx, CRIME)[0]
	for n in 100:
		if _run(ctx, "win_witness", w).contains("gave a statement"):
			break
	return w


func _statements(ctx: GameContext) -> int:
	var person: Dictionary = ctx.state.section(&"knowledge").people.get(SHOOTER, {})
	return person.get("evidence", []).filter(func(e): return e.kind == "witness").size()


func _act(ctx: GameContext, weeks: int) -> void:
	var module: GameModule = load("res://modules/witnesses/witnesses_module.gd").new()
	module.id = &"witnesses"
	for n in weeks:
		module._on_city_acts(ctx)


func test_a_scene_report_names_people_to_go_back_to() -> void:
	var ctx := _game()
	var ids := WitnessQueries.of_crime(ctx, CRIME)
	check(ids.size() in [1, 2], "one or two")
	for id: String in ids:
		check(WitnessQueries.name_of(ctx, id) != "", "with a name")
		check(not ctx.state.section(&"knowledge").people.has(id), "not a suspect")
		check(WitnessQueries.section(ctx)[id].seen_as in SceneWriter.data().witnesses, "someone from the report")
	_run(ctx, "liaise_scene", CRIME)
	check_eq(WitnessQueries.of_crime(ctx, CRIME), ids, "a second visit finds nobody new")


func test_winning_one_over_gives_evidence_on_the_shooter() -> void:
	var ctx := _game()
	var w := _win(ctx)
	check_eq(WitnessQueries.section(ctx)[w].status, "won", "won")
	check_eq(_statements(ctx), 1, "a statement")
	check_eq(KnowledgeQueries.probable_cause(ctx.state.section(&"knowledge"), SHOOTER), 2, "worth 2 points")
	check("murder" in ChargeRules.charges_for(ctx.state.section(&"knowledge"), SHOOTER), "a murder charge")
	check(JobRules.check(ctx, "win_witness", w) != "", "once is enough")


func test_visits_and_protection_help() -> void:
	var ctx := _game()
	var w: String = WitnessQueries.of_crime(ctx, CRIME)[0]
	var first := WitnessQueries.win_chance(ctx, w, {})
	WitnessQueries.section(ctx)[w].visits = 1
	var second := WitnessQueries.win_chance(ctx, w, {})
	WitnessCommands.protect(ctx, w, true)
	check(first < second and second < WitnessQueries.win_chance(ctx, w, {}), "each raises the odds")


func test_a_scared_witness_takes_the_statement_back() -> void:
	var ctx := _game("smart")
	var w := _win(ctx)
	_act(ctx, 100)
	check_eq(WitnessQueries.section(ctx)[w].status, "scared", "smart gangs only threaten")
	check_eq(_statements(ctx), 0, "the evidence is gone")
	check(JobRules.check(ctx, "win_witness", w) != "", "and they won't talk again")


func test_a_gang_can_have_a_witness_killed_and_the_statement_stands() -> void:
	var ctx := _game()
	var w := _win(ctx)
	ctx.bus.publish(&"murder", {"crime": "crime_2", "gang": "harbour_boys", "victim": w, "place": CORNER, "week": 1})
	check_eq(WitnessQueries.section(ctx)[w].status, "dead", "dead")
	check_eq(_statements(ctx), 1, "what they signed still counts")
	var other := _game()
	var id := _win(other)
	var wanted: Dictionary = other.state.section(&"gang_war").wanted
	for tries in 300:
		_act(other, 1)
		if wanted.has(id):
			break
		WitnessQueries.section(other)[id].status = "won"
	check(wanted.has(id), "a lazy gang sometimes wants them dead")
	WitnessCommands.protect(other, id, true)
	check(not wanted.has(id), "protection calls the hit off")


func test_protection_keeps_them_safe_and_costs_100_a_week() -> void:
	var ctx := _game()
	var w := _win(ctx)
	ctx.state.section(&"budget").balance = 5000
	check_eq(WitnessCommands.protect(ctx, w, true), "", "on")
	_act(ctx, 50)
	check_eq(ctx.state.section(&"budget").balance, 0, "50 weeks paid")
	check_eq(WitnessQueries.section(ctx)[w].status, "won", "safe the whole time")
	_act(ctx, 1)
	check(not WitnessQueries.section(ctx)[w].protected, "no money, no protection")
	check(WitnessCommands.protect(ctx, w, true) != "", "and can't be put back")


func test_no_danger_once_the_shooter_is_locked_up() -> void:
	var ctx := _game()
	var w := _win(ctx)
	ctx.state.section(&"city_sim").people[SHOOTER].status = "jailed"
	_act(ctx, 100)
	check_eq(WitnessQueries.section(ctx)[w].status, "won", "left alone")
