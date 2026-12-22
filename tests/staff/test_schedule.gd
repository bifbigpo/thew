extends TestCase

const CORNER := "corner_1_1_1"
const MT := "mt_1_1_1"


func _game(always_succeed: bool = true) -> GameContext:
	JobRules._data = {}
	if always_succeed:
		var d: Dictionary = JobRules.data().duplicate(true)
		d.base_chance = 1.0
		d.max_chance = 1.0
		JobRules._data = d
	var ctx := GameContext.create(ModuleLoader.read_enabled())
	ctx.new_game(11)
	return ctx


func _done() -> void:
	JobRules._data = {}


func _officer(personality: String = "normal", shift: String = "day") -> Dictionary:
	return {"name": "Test", "wage": 500, "personality": personality, "flaw": "", "shift": shift, "skills": {}}


func test_day_shift_is_ten_hours_on_weekdays() -> void:
	var on := StaffSchedule.shift_hours(_officer())
	check_eq(StaffSchedule.shift_length(_officer()), 50, "five ten-hour days")
	check(on[8] and on[17] and not on[18] and not on[7], "Monday 8:00 to 18:00")
	check(not on[5 * 24 + 10], "Saturday off")


func test_night_shift_runs_past_midnight_and_pays_more() -> void:
	var o := _officer("normal", "night")
	var on := StaffSchedule.shift_hours(o)
	check(on[20] and on[24 + 5] and not on[24 + 6], "Monday 20:00 to Tuesday 06:00")
	check(on[5 * 24 + 5], "Friday's night ends on Saturday morning")
	check_eq(StaffSchedule.shift_length(o), 50, "same hours as days")
	check_eq(StaffSchedule.shift_premium(o), 50, "10% on a 500 wage")
	check_eq(StaffSchedule.shift_premium(_officer()), 0, "no premium by day")


func test_hours_off_shift_are_overtime_at_time_and_a_half() -> void:
	var o := _officer()
	var actions := [{"day": 0, "start": 16, "hours": 4}]   # 16:00-20:00, two hours past the shift
	check_eq(StaffSchedule.overtime_hours(o, actions), 2, "two hours overtime")
	check_eq(StaffSchedule.overtime_pay(o, actions), 30, "2h x (500/50) x 1.5")
	actions.append({"day": 5, "start": 10, "hours": 3})   # Saturday
	check_eq(StaffSchedule.overtime_hours(o, actions), 5, "weekends are overtime")


func test_driven_officers_give_an_hour_a_day_free() -> void:
	var actions := [{"day": 0, "start": 16, "hours": 4}, {"day": 1, "start": 6, "hours": 2}]
	check_eq(StaffSchedule.overtime_hours(_officer(), actions), 4, "normal pays for all four")
	check_eq(StaffSchedule.overtime_hours(_officer("driven"), actions), 2, "driven: one free each day")


func test_too_little_sleep_makes_an_officer_tired() -> void:
	var o := _officer()
	var rested := {"day": 0, "start": 8, "hours": 4}
	check(not StaffSchedule.is_tired(o, [rested], rested), "a normal day is fine")
	# a ten-hour shift, then eight more hours: 18 hours in a day
	var double := {"day": 0, "start": 18, "hours": 8}
	check(StaffSchedule.is_tired(o, [double], double), "a double shift is tired")
	check_eq(StaffSchedule.effectiveness(o, [double], double, false), float(StaffSchedule.data().tired_effect), "tired effect")
	check_eq(StaffSchedule.effectiveness(o, [double], double, true), float(StaffSchedule.data().tired_effect_coffee), "coffee helps")


func test_planning_at_a_time_and_moving() -> void:
	var ctx := _game()
	check_eq(JobCommands.plan(ctx, "ruiz", "photos", CORNER, 2, 20), "", "Wednesday evening")
	var a: Dictionary = ctx.state.section(&"staff").assignments.ruiz[0]
	check_eq(Vector2i(a.day, a.start), Vector2i(2, 20), "where it was put")
	check(JobCommands.plan(ctx, "ruiz", "stop_and_id", CORNER, 2, 22) != "", "can't overlap")
	check(JobCommands.plan(ctx, "ruiz", "photos", CORNER, 6, 20) != "", "can't run past Sunday midnight")
	check_eq(JobCommands.move(ctx, "ruiz", 0, 1, 9), "", "moved")
	check_eq(Vector2i(a.day, a.start), Vector2i(1, 9), "now Tuesday morning")
	_done()


func test_overtime_and_night_premium_are_paid_with_wages() -> void:
	var ctx := _game()
	var staff: Dictionary = ctx.state.section(&"staff")
	StaffCommands.set_shift(ctx, "doherty", "night")
	JobCommands.plan(ctx, "ruiz", "ask_narcotics", JobRules.GANG_TARGET, 5, 10)   # Saturday
	var ruiz_ot := StaffSchedule.overtime_pay(staff.officers.ruiz, staff.assignments.ruiz)
	check(ruiz_ot > 0, "Saturday is overtime")
	ctx.end_week()
	var ledger: Array = ctx.state.section(&"budget").ledger
	var reasons := ledger.filter(func(e): return e.week == 1).map(func(e): return String(e.reason))
	check(reasons.has("overtime, %s" % staff.officers.ruiz.name), "overtime on the ledger")
	var night_wage := 0
	for e: Dictionary in ledger:
		if e.reason == "wage, %s" % staff.officers.doherty.name:
			night_wage = -int(e.amount)
	check_eq(night_wage, int(staff.officers.doherty.wage) + StaffSchedule.shift_premium(staff.officers.doherty), "night wage")
	_done()


func test_coffee_machine_costs_money_once() -> void:
	var ctx := _game()
	var before := int(ctx.state.section(&"budget").balance)
	check_eq(StaffCommands.buy_coffee_machine(ctx), "", "bought")
	check_eq(int(ctx.state.section(&"budget").balance), before - int(StaffSchedule.data().coffee_machine_cost), "paid")
	check(StaffCommands.buy_coffee_machine(ctx) != "", "only one")
	_done()


func test_photos_catch_a_buy_only_when_taken_at_the_same_time() -> void:
	var ctx := _game()
	JobCommands.plan(ctx, "ruiz", "hand_to_hand", CORNER, 0, 10)
	JobCommands.plan(ctx, "baptiste", "photos", CORNER, 3, 10)   # Thursday: too late
	ctx.end_week()
	var k: Dictionary = ctx.state.section(&"knowledge")
	var caught := func(): return k.people.get(MT, {}).get("evidence", []).any(func(e): return e.kind == "photographed_buy")
	check(not caught.call(), "photos days later miss the sale")
	JobCommands.plan(ctx, "ruiz", "hand_to_hand", CORNER, 0, 12)
	JobCommands.plan(ctx, "baptiste", "photos", CORNER, 0, 8)   # covering the buy, started first
	ctx.end_week()
	check(caught.call(), "photos during the buy catch it")
	_done()


func test_the_week_plays_out_in_time_order() -> void:
	var ctx := _game()
	JobCommands.plan(ctx, "ruiz", "stop_and_id", CORNER, 3, 8)
	JobCommands.plan(ctx, "doherty", "ask_narcotics", JobRules.GANG_TARGET, 0, 8)
	ctx.end_week()
	var results: Array = ctx.state.section(&"jobs").last_results
	check_eq(results.map(func(r): return r.job), ["ask_narcotics", "stop_and_id"], "Monday before Thursday")
	_done()
