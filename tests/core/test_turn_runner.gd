extends TestCase

const FIXTURES := "res://tests/fixtures/modules"


func test_week_runs_phases_in_order_and_advances() -> void:
	var ctx := GameContext.create(PackedStringArray(["alpha"]), FIXTURES)
	ctx.new_game(1)
	ctx.end_week()
	check_eq(ctx.state.week, 2, "week")
	check_eq(ctx.state.section(&"alpha").log, [
		"1:plan", "1:resolve_jobs", "1:city_acts", "1:intercept", "1:consequences", "1:week_report", "2:plan",
	], "phase log")


func test_handler_order_within_a_phase() -> void:
	var ctx := GameContext.new()
	var seen := []
	ctx.turns.add_handler(TurnRunner.CONSEQUENCES, &"b", func(_c): seen.append("b"), 5)
	ctx.turns.add_handler(TurnRunner.CONSEQUENCES, &"a", func(_c): seen.append("a"), 0)
	ctx.end_week()
	check_eq(seen, ["a", "b"], "handler order")
