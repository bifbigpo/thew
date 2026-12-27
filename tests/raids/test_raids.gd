extends TestCase

const STASH := "stash_house_1"
const RUNNER := "stash_1"


func _game() -> GameContext:
	JobRules._data = {}
	var d: Dictionary = JobRules.data().duplicate(true)
	d.base_chance = 1.0
	d.max_chance = 1.0
	JobRules._data = d
	var ctx := GameContext.create(PackedStringArray(["city_sim", "staff", "knowledge", "jobs", "raids", "command"]))
	ctx.new_game(6)
	ctx.bus.publish(&"place_heard", {"place": STASH, "source": "test"})
	return ctx


func _done() -> void:
	JobRules._data = {}


func _plan(ctx: GameContext, job: String, officer: String = "ruiz") -> void:
	check_eq(JobCommands.plan(ctx, officer, job, STASH), "", "plan " + job)


func _pc(ctx: GameContext) -> int:
	return KnowledgeQueries.place_probable_cause(ctx.state.section(&"knowledge"), STASH)


func test_the_chain_from_photos_to_raid() -> void:
	var ctx := _game()
	var city: Dictionary = ctx.state.section(&"city_sim")
	check(JobRules.check(ctx, "pole_camera", STASH).contains("0 of 5"), "camera needs PC")
	check(JobRules.check(ctx, "execute_warrant", STASH).contains("warrant"), "raid needs a warrant")
	_plan(ctx, "photos")
	ctx.end_week()
	_plan(ctx, "photos")
	ctx.end_week()
	check_eq(_pc(ctx), 6, "two weeks of stash traffic")
	check(JobRules.check(ctx, "search_warrant", STASH).contains("10 points"), "warrant needs more")
	_plan(ctx, "pole_camera")
	ctx.end_week()
	check_eq(_pc(ctx), 9, "camera footage")
	ctx.end_week()
	check_eq(_pc(ctx), 12, "another week of footage")
	_plan(ctx, "search_warrant")
	ctx.end_week()
	var money_before: int = city.gangs.harbour_boys.money
	var mood_before: int = ctx.state.section(&"command").satisfaction
	_plan(ctx, "execute_warrant")
	ctx.end_week()
	check_eq(city.people[RUNNER].status, "in_custody", "stash runner arrested")
	check(ctx.state.section(&"jobs").custody.has(RUNNER), "held for charging")
	check(city.gangs.harbour_boys.money < money_before, "stash seized")
	check(ctx.state.section(&"command").satisfaction > mood_before, "command likes a seizure")
	check_eq(CityQueries.comms_style(city, "harbour_boys", ctx.state.week), "smart", "lazy gang goes cautious")
	check_eq(CityQueries.comms_style(city, "harbour_boys", ctx.state.week + 10), "lazy", "caution wears off")
	check(KnowledgeQueries.has_probable_cause(ctx.state.section(&"knowledge"), RUNNER), "drugs seized is PC on the runner")
	check(JobRules.check(ctx, "execute_warrant", STASH) != "", "the warrant is used up")
	var moved: String = city.people[RUNNER].runs
	check(moved != STASH and city.places[moved].kind == "stash_house", "the stash moved to a new house")
	check_eq(city.places[STASH].gang, "", "the old house is abandoned")
	JobCommands.charge(ctx, RUNNER)
	check_eq(city.people[RUNNER].status, "active", "the gang bails its stash runner")
	_done()


func test_trash_pull_needs_pc_and_finds_evidence() -> void:
	var ctx := _game()
	check(JobRules.check(ctx, "trash_pull", STASH).contains("probable cause"), "needs PC")
	ctx.bus.publish(&"evidence_found", {"kind": "stash_traffic", "place": STASH, "detail": "", "source": "test"})
	ctx.bus.publish(&"evidence_found", {"kind": "stash_traffic", "place": STASH, "detail": "", "source": "test"})
	RaidsRulesHelper.set_trash_chance(1.0)
	_plan(ctx, "trash_pull")
	ctx.end_week()
	check_eq(_pc(ctx), 10, "trash evidence added")
	RaidsRulesHelper.reset()
	_done()


func test_command_asks_for_a_raid_and_rewards_it() -> void:
	var ctx := _game()
	var c: Dictionary = ctx.state.section(&"command")
	for i in 30:
		if not c.request.is_empty():
			break
		ctx.end_week()
	check(not c.request.is_empty(), "no request in 30 weeks")
	check_eq(c.request.place, STASH, "about the known stash house")
	ctx.get_module(&"raids").state(ctx).warrants[STASH] = ctx.state.week
	_plan(ctx, "execute_warrant")
	ctx.end_week()
	check(c.request.is_empty(), "request closed")
	check_eq(c.requests_done[-1].met, true, "met")
	_done()


func test_a_raided_house_cannot_be_raided_again() -> void:
	var ctx := _game()
	var city: Dictionary = ctx.state.section(&"city_sim")
	var money: int = city.gangs.harbour_boys.money
	var warrants: Dictionary = ctx.get_module(&"raids").state(ctx).warrants
	warrants[STASH] = ctx.state.week
	var raid := {"officer": "ruiz", "officer_name": "Test", "job": "execute_warrant", "target": STASH, "summary": ""}
	ctx.bus.publish(&"run_job", raid)
	check_eq(city.gangs.harbour_boys.money, money - int(ctx.get_module(&"raids").rules().stash_value), "loses the stash_value in raids.json")
	warrants[STASH] = ctx.state.week   # a warrant left over in an older save
	for job in ["photos", "pole_camera", "trash_pull", "search_warrant", "execute_warrant"]:
		check(JobRules.check(ctx, job, STASH).contains("raided"), "%s refused at an empty house" % job)
	var place: Dictionary = ctx.state.section(&"knowledge").places[STASH]
	check_eq(FilesScreen.place_kind(place), "abandoned stash house", "the files say so")
	var cards := BoardScreen.items(ctx.state.section(&"knowledge")).filter(func(i): return i.id == "place/" + STASH)
	check_eq(cards[0].title, "abandoned", "and the board")
	_done()
