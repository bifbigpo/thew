extends TestCase


func _game(modules: Array = ["city_sim", "staff", "knowledge", "jobs", "budget", "command"]) -> GameContext:
	var ctx := GameContext.create(PackedStringArray(modules))
	ctx.new_game(4)
	return ctx


func _staff(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"staff")


func test_command_mood_moves_with_charges_and_murders() -> void:
	var ctx := _game(["command"])
	var c: Dictionary = ctx.state.section(&"command")
	check_eq(c.satisfaction, 50, "start")
	ctx.bus.publish(&"suspect_charged", {"person": "x"})
	check_eq(c.satisfaction, 55, "charge pleases command")
	ctx.bus.publish(&"murder", {"victim": "x"})
	check_eq(c.satisfaction, 54, "murder angers command (no city sim: every murder counts)")
	check_eq(CommandQueries.mood(c.satisfaction), "Neutral", "mood word")
	check_eq(CommandQueries.mood(85), "Impressed", "mood word high")


func test_a_happy_command_offers_officers_and_an_unhappy_one_does_not() -> void:
	var happy := _game()
	happy.state.section(&"command").satisfaction = 100
	var angry := _game()
	angry.state.section(&"command").satisfaction = 0
	var offered := 0
	for i in 10:
		happy.end_week()
		angry.end_week()
		offered += _staff(happy).candidates.size()
	check(offered > 0, "a happy command offered nobody in 10 weeks")
	check_eq(_staff(angry).candidates.size(), 0, "an angry command offers nobody")


func test_offer_becomes_a_candidate_with_a_wage_and_lapses() -> void:
	var ctx := _game()
	ctx.bus.publish(&"officer_offered", {"quality": 0.8})
	var c: Dictionary = _staff(ctx).candidates[0]
	check(c.name.begins_with("Det. "), "named")
	check_eq(c.wage, StaffRules.wage(c), "wage")
	for skill in ["focus", "investigation", "street"]:
		check(c.skills[skill] >= 1 and c.skills[skill] <= 5, "skill range")
	ctx.state.section(&"command").satisfaction = 0
	for i in int(StaffRules.hiring().offer_weeks) + 1:
		ctx.end_week()
	check(_staff(ctx).candidates.is_empty(), "offer lapsed")


func test_hiring_fills_a_slot_and_wages_come_out_of_the_budget() -> void:
	var ctx := _game()
	ctx.bus.publish(&"officer_offered", {"quality": 0.5})
	var c: Dictionary = _staff(ctx).candidates[0]
	check_eq(StaffCommands.hire(ctx, c.id), "", "hired")
	check(_staff(ctx).officers.has(c.id), "on the team")
	check(_staff(ctx).candidates.is_empty(), "no longer offered")
	var bill := StaffRules.wage_bill(_staff(ctx))
	var before: int = ctx.state.section(&"budget").balance
	ctx.state.section(&"command").satisfaction = 0
	ctx.end_week()
	var funds := int(ctx.pipelines.run(&"weekly_funds", int(Content.load_json("res://content/budget/budget.json").weekly_funds)))
	check_eq(ctx.state.section(&"budget").balance, before - bill + funds, "wages paid")


func test_no_hiring_without_a_free_slot() -> void:
	var ctx := _game()
	_staff(ctx).max_officers = 3
	ctx.bus.publish(&"officer_offered", {"quality": 0.5})
	var c: Dictionary = _staff(ctx).candidates[0]
	check(StaffCommands.hire(ctx, c.id).contains("No free slots"), "slots full")
	ctx.state.section(&"command").satisfaction = 59
	check(StaffCommands.dismiss(ctx, "baptiste").contains("60"), "command must be at 60+")
	ctx.state.section(&"command").satisfaction = 60
	check_eq(StaffCommands.dismiss(ctx, "baptiste"), "", "dismissed")
	check_eq(StaffCommands.hire(ctx, c.id), "", "slot freed")


func test_satisfaction_scales_weekly_funds() -> void:
	var ctx := _game()
	var c: Dictionary = ctx.state.section(&"command")
	for pair: Array in [[0, 450], [50, 900], [100, 1350]]:
		c.satisfaction = pair[0]
		check_eq(ctx.pipelines.run(&"weekly_funds", 900), pair[1], "funds at %d" % pair[0])


func test_command_sets_a_goal_and_rewards_meeting_it() -> void:
	var ctx := _game()
	var c: Dictionary = ctx.state.section(&"command")
	check_eq(c.goal.id, "charge_one", "first goal")
	ctx.bus.publish(&"suspect_charged", {"person": "lt_1_1"})
	var before: int = c.satisfaction
	ctx.end_week()
	check(c.goal.is_empty(), "goal done")
	check_eq(c.goals_done[0].met, true, "met")
	check(c.satisfaction > before, "rewarded")
	ctx.end_week()
	check_eq(c.goal.id, "tap_ready", "next goal")


func test_a_missed_goal_costs_satisfaction() -> void:
	var ctx := _game()
	var c: Dictionary = ctx.state.section(&"command")
	var weeks: int = c.goal.due_week - c.goal.set_week + 1
	for i in weeks:
		ctx.end_week()
	check_eq(c.goals_done.size(), 1, "goal ended at the deadline")
	check_eq(c.goals_done[0].met, false, "missed")
	check(c.history.any(func(h): return h.reason.begins_with("goal missed")), "penalised")


func test_tap_ready_goal_is_met_by_a_number_plus_probable_cause() -> void:
	var ctx := _game()
	var c: Dictionary = ctx.state.section(&"command")
	ctx.bus.publish(&"suspect_charged", {"person": "cb_1_1_1"})
	ctx.end_week()
	ctx.end_week()
	check_eq(c.goal.id, "tap_ready", "tap goal set")
	var city: Dictionary = ctx.state.section(&"city_sim")
	ctx.bus.publish(&"fact_learned", {"person": "lt_1_1", "class": "phone", "value": city.people["lt_1_1"].phone, "source": "test"})
	ctx.bus.publish(&"evidence_found", {"kind": "photographed_buy", "person": "lt_1_1", "detail": "", "source": "test"})
	ctx.end_week()
	check_eq(c.goals_done[-1].id, "tap_ready", "ended")
	check_eq(c.goals_done[-1].met, true, "met")


func test_only_the_target_gangs_murders_anger_command() -> void:
	var ctx := _game(["city_sim", "command"])
	var c: Dictionary = ctx.state.section(&"command")
	ctx.bus.publish(&"murder", {"gang": "kiln_street_crew"})
	check_eq(c.satisfaction, 50, "rival's murder ignored")
	ctx.bus.publish(&"murder", {"gang": "harbour_boys"})
	check_eq(c.satisfaction, 49, "target gang's murder counts")
