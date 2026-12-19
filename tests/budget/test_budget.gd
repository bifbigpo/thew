extends TestCase

const CORNER := "corner_1_1_1"


func _game() -> GameContext:
	JobRules._data = {}
	var d: Dictionary = JobRules.data().duplicate(true)
	d.base_chance = 1.0
	d.max_chance = 1.0
	JobRules._data = d
	var ctx := GameContext.create(ModuleLoader.read_enabled())
	ctx.new_game(4)
	return ctx


func test_buys_cost_money_and_funds_arrive_weekly() -> void:
	var ctx := _game()
	var cfg: Dictionary = Content.load_json("res://content/budget/budget.json")
	var price := int(JobRules.job("hand_to_hand").money_cost)
	check_eq(JobCommands.plan(ctx, "ruiz", "hand_to_hand", CORNER), "", "plan")
	ctx.end_week()
	var wages := StaffRules.wage_bill(ctx.state.section(&"staff"))
	check_eq(ctx.state.section(&"budget").balance, int(cfg.starting_balance) - price - wages + int(ctx.pipelines.run(&"weekly_funds", int(cfg.weekly_funds))), "balance")
	JobRules._data = {}


func test_cannot_plan_beyond_the_money() -> void:
	var ctx := _game()
	ctx.state.section(&"budget").balance = int(JobRules.job("hand_to_hand").money_cost)
	check_eq(JobCommands.plan(ctx, "ruiz", "hand_to_hand", CORNER), "", "first buy")
	check(JobCommands.plan(ctx, "ruiz", "hand_to_hand", CORNER).begins_with("Not enough money"), "second refused")
	JobRules._data = {}


func test_without_budget_module_nothing_costs_money() -> void:
	JobRules._data = {}
	var ctx := GameContext.create(PackedStringArray(["city_sim", "staff", "knowledge", "jobs"]))
	ctx.new_game(4)
	check_eq(JobRules.money_free(ctx), -1, "no limit")
	check_eq(JobCommands.plan(ctx, "ruiz", "hand_to_hand", CORNER), "", "plan")
	ctx.end_week()
	check_eq(ctx.load_errors.size(), 0, "loads without budget")
