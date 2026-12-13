extends TestCase

const FIXTURES := "res://tests/fixtures/modules"
const PATH := "user://test_save.json"


func test_save_and_load_round_trip_keeps_types() -> void:
	var ctx := GameContext.create(PackedStringArray(["alpha"]), FIXTURES)
	ctx.new_game(99)
	ctx.state.section(&"alpha")["count"] = 3
	ctx.end_week()
	check_eq(ctx.save_to(PATH), OK, "save")

	var other := GameContext.create(PackedStringArray(["alpha"]), FIXTURES)
	check_eq(other.load_from(PATH), OK, "load")
	check_eq(other.state.week, 2, "week")
	check_eq(other.state.section(&"alpha").count, 3, "int stays int")
	check_eq(other.state.section(&"alpha").log, ctx.state.section(&"alpha").log, "log")


func test_switched_off_module_keeps_its_saved_data() -> void:
	var ctx := GameContext.create(PackedStringArray(["alpha", "beta"]), FIXTURES)
	ctx.new_game(5)
	ctx.state.section(&"beta")["kept"] = true
	ctx.save_to(PATH)

	var without_beta := GameContext.create(PackedStringArray(["alpha"]), FIXTURES)
	without_beta.load_from(PATH)
	without_beta.end_week()
	without_beta.save_to(PATH)

	var with_beta := GameContext.create(PackedStringArray(["alpha", "beta"]), FIXTURES)
	with_beta.load_from(PATH)
	check_eq(with_beta.state.section(&"beta").get("kept"), true, "beta data survived")
