extends TestCase

const LO := "lo_1_1_1_1"
const LT := "lt_1_1"
const CORNER := "corner_1_1_1"
const ENF := "enforcer_1"


func _game() -> GameContext:
	var ctx := GameContext.create(ModuleLoader.read_enabled())
	ctx.new_game(11)
	return ctx


func _k(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"knowledge")


func _city(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"city_sim")


func _run(ctx: GameContext, job: String, target: String) -> String:
	var p := {"officer": "ruiz", "officer_name": "Test", "job": job, "target": target, "summary": ""}
	ctx.bus.publish(&"run_job", p)
	return p.summary


func _evidence(ctx: GameContext, person: String, kind: String, more := {}) -> void:
	ctx.bus.publish(&"evidence_found", {"kind": kind, "person": person, "detail": "", "source": "test"}.merged(more))


## Makes sure someone flips, or never does.
func _set_ties(ctx: GameContext, person: String, never: float, softest := true) -> void:
	var d := InformantQueries.data()
	InformantQueries.section(ctx).ties[person] = {"family": d.family.size() - 1 if softest else 0,
		"money": d.money.size() - 1 if softest else 0, "temper": d.temper.size() - 1 if softest else 0, "never": never}


## Holds someone caught selling and flips them, trying as often as it takes.
func _flip(ctx: GameContext, person: String, evidence := "photographed_buy", more := {}) -> String:
	_evidence(ctx, person, evidence, more)
	ctx.bus.publish(&"person_arrested", {"person": person})
	_set_ties(ctx, person, 1.0)
	for n in 200:
		var said := _run(ctx, "flip", person)
		if said.contains("flipped"):
			return said
	return ""


func _murder(ctx: GameContext, shooter := ENF) -> Dictionary:
	var hit := {"crime": "crime_9", "week": 1, "day": 1, "minute": 0, "gang": "harbour_boys", "victim_gang": "kiln_street_crew",
		"enforcer": shooter, "authorised_by": "right_hand", "victim": "ksc_cb_1_1_1", "place": CORNER, "killed": true}
	ctx.state.section(&"gang_war").hits.append(hit)
	ctx.bus.publish(&"murder", {"crime": "crime_9", "gang": "harbour_boys", "victim": hit.victim, "place": CORNER, "week": 1})
	return hit


func test_charges_family_money_and_temper_wear_loyalty_down() -> void:
	var ctx := _game()
	_set_ties(ctx, LO, 1.0, false)
	var start: int = InformantQueries.loyalty(ctx, LO).score
	_set_ties(ctx, LO, 1.0)
	var tied: int = InformantQueries.loyalty(ctx, LO).score
	check(tied < start, "ties count")
	_evidence(ctx, LO, "photographed_buy")
	check_eq(InformantQueries.loyalty(ctx, LO).score, tied, "evidence alone doesn't, on the street")
	ctx.bus.publish(&"person_arrested", {"person": LO})
	check(InformantQueries.loyalty(ctx, LO).score < tied, "charges count once held")
	_set_ties(ctx, "right_hand", 1.0)
	check(InformantQueries.loyalty(ctx, "right_hand").score > tied, "higher ranks are more loyal")
	_set_ties(ctx, "leader", 0.99)
	check(InformantQueries.never_flips(ctx, "leader"), "a leader never flips")


func test_everyone_in_a_gang_has_ties_and_recruits_get_them() -> void:
	var ctx := _game()
	for n in 6:
		ctx.end_week()
	for p: String in _city(ctx).people:
		if _city(ctx).people[p].rank in GangBuilder.CIVILIANS:
			continue
		check(InformantQueries.section(ctx).ties.has(p), "ties for " + p)


func test_flipping_needs_an_arrest_and_a_refusal_can_be_tried_again() -> void:
	var ctx := _game()
	check(JobRules.check(ctx, "flip", LT).contains("under arrest"), JobRules.check(ctx, "flip", LT))
	ctx.bus.publish(&"person_arrested", {"person": LT})
	ctx.state.week += 1
	_set_ties(ctx, LT, 0.0)
	check(_run(ctx, "flip", LT).contains("never talk"), "never")
	check_eq(ctx.state.section(&"jobs").custody[LT].week, ctx.state.week, "held another week")
	check(JobRules.check(ctx, "flip", LT).contains("never"), "no use trying again")
	InformantQueries.section(ctx).refused.clear()
	check_eq(JobRules.check(ctx, "flip", LT), "", "anyone else can be tried again")


func test_a_drug_flip_goes_back_to_the_street_and_tells_the_truth() -> void:
	var ctx := _game()
	check(_flip(ctx, "cb_1_1_1").contains("Back on the street"), "flipped")
	check_eq(_city(ctx).people["cb_1_1_1"].status, "active", "on the street")
	check(InformantQueries.active(ctx, "cb_1_1_1"), "an informant")
	var ask := func(topic): return _run(ctx, "ask_informant", InformantQueries.target("cb_1_1_1", topic))
	check(ask.call("roles").contains(_city(ctx).people[LT].alias), "names their lieutenant")
	check_eq(RolesQueries.leading(ctx, LT).role, "lieutenant", "a role clue")
	check(ask.call("roles").contains(_city(ctx).people["right_hand"].alias), "then the right hand")
	check(ask.call("roles").contains("nothing new"), "and no further up")
	check(ask.call("stash").contains(_city(ctx).places["stash_house_1"].name), "the stash")
	check(_k(ctx).places.has("stash_house_1"), "now known")
	check(ask.call("murders").contains("nothing new"), "no murders yet")
	_murder(ctx)
	check(ask.call("murders").contains(_city(ctx).people[ENF].alias), "who did it")
	check_eq(KnowledgeQueries.probable_cause(_k(ctx), ENF), 2, "a witness")
	check_eq(ChargeRules.murder_crimes(_k(ctx), ENF), ["crime_9"], "tied to the crime")


func test_a_murder_flip_names_who_ordered_it_and_still_goes_to_prison() -> void:
	var ctx := _game()
	_murder(ctx)
	_city(ctx).gangs["harbour_boys"].bail_threshold = 0
	var said := _flip(ctx, ENF, "prints_on_casing", {"crime": "crime_9"})
	check(said.contains("ordered the hit") and said.contains("prison"), said)
	check_eq(_city(ctx).people[ENF].status, "jailed", "no bail, whatever the gang would pay")
	check(not InformantQueries.active(ctx, ENF), "not an informant")
	check(KnowledgeQueries.has_probable_cause(_k(ctx), "right_hand"), "evidence on who ordered it")
	check_eq(ChargeRules.charges_for(_k(ctx), "right_hand"), ["murder"], "enough for murder")


func test_an_addict_is_found_on_a_corner_and_paid() -> void:
	var ctx := _game()
	check(_run(ctx, "find_informant", CORNER).contains("for money"), "found")
	var who: String = InformantQueries.all_active(ctx)[0]
	check(JobRules.check(ctx, "find_informant", CORNER).contains("already"), "one to a corner")
	var all := InformantQueries.target(who, InformantQueries.ALL)
	check(JobRules.cost(ctx, "debrief_informant", all) > 0, "costs money")
	var said := _run(ctx, "debrief_informant", all)
	check(said.contains("works") and said.contains("sells at") and said.contains("runs that corner"), said)
	_flip(ctx, "cb_1_1_1")
	check_eq(JobRules.cost(ctx, "debrief_informant", InformantQueries.target("cb_1_1_1", "all")), 0, "gang informants aren't paid")
	for n in 5:
		ctx.end_week()
	check(InformantQueries.loyalty(ctx, who).is_empty(), "no loyalty score outside the gang")


## Runs the week the gang acts on an informant it has found out.
func _found_out(style: String) -> GameContext:
	var ctx := _game()
	_flip(ctx, "cb_1_1_1")
	for g: String in _city(ctx).gangs:
		_city(ctx).gangs[g].comms_style = style
		_city(ctx).gangs[g].money = 100000
	InformantQueries.section(ctx).exposed["cb_1_1_1"] = true
	ctx.end_week()
	return ctx


func test_a_lazy_gang_kills_and_a_smart_one_leaves_nothing() -> void:
	var ctx := _found_out("lazy")
	check_eq(InformantQueries.informant(ctx, "cb_1_1_1").status, "killed", "lazy")
	check(_k(ctx).incidents.any(func(i): return i.victim == "cb_1_1_1"), "a murder to investigate")
	ctx = _found_out("smart")
	check_eq(InformantQueries.informant(ctx, "cb_1_1_1").status, "missing", "smart")
	check(not _k(ctx).incidents.any(func(i): return i.victim == "cb_1_1_1"), "no murder on file")
	check_eq(_city(ctx).people["cb_1_1_1"].status, "dead", "gone all the same")
	check(JobRules.check(ctx, "ask_informant", "cb_1_1_1|roles").contains("gone"), "can't be met")


## Liam, 2026-12-27: only gang members who turn are murdered.
func test_gangs_leave_addict_informants_alone() -> void:
	for style: String in CityQueries.STYLES:
		var ctx := _game()
		_run(ctx, "find_informant", CORNER)
		var addict: String = InformantQueries.all_active(ctx)[0]
		for g: String in _city(ctx).gangs:
			_city(ctx).gangs[g].comms_style = style
			_city(ctx).gangs[g].money = 100000
		# as in a save from before the change: found out, with the hit ordered
		InformantQueries.section(ctx).exposed[addict] = true
		ctx.bus.publish(&"hit_wanted", {"gang": "harbour_boys", "victim": addict, "place": CORNER})
		for n in 4:
			InformantQueries.informant(ctx, addict).asked = 1000   # sure to be noticed, if anyone cared
			ctx.end_week()
		check_eq(_city(ctx).people[addict].status, "active", "alive, %s gang" % style)
		check(InformantQueries.active(ctx, addict), "still talking, %s gang" % style)


func test_dumb_gangs_are_half_as_likely_to_find_out() -> void:
	var d := InformantQueries.data()
	check_eq(float(d.found_out_style.dumb), float(d.found_out_style.lazy) / 2, "half")


func test_informant_jobs_show_on_the_file_and_the_staff_screen() -> void:
	var ctx := _game()
	check(FilesScreen.informant_jobs(ctx, "cb_1_1_1").is_empty(), "not an informant yet")
	_flip(ctx, "cb_1_1_1")
	var jobs := FilesScreen.informant_jobs(ctx, "cb_1_1_1")
	check_eq(jobs.size(), 4, "three topics and everything")
	check_eq(StaffScreen.targets(ctx, "ask_informant").size(), 3, "a target for each topic")
	check(FilesScreen.press_job(ctx, jobs[3].id, jobs[3].target).begins_with("Added."), "planned")
	ctx.end_week()
	var results: Array = ctx.state.section(&"jobs").last_results
	check(results.any(func(r): return r.job == "debrief_informant" and r.success), "%s" % [results])


func test_an_addict_who_does_not_show_is_not_paid() -> void:
	JobRules._data = JobRules.data().duplicate(true)
	JobRules._data.base_chance = 1.0
	JobRules._data.max_chance = 1.0
	var ctx := _game()
	_run(ctx, "find_informant", CORNER)
	var addict: String = InformantQueries.all_active(ctx)[0]
	var target := InformantQueries.target(addict, InformantQueries.ALL)
	check_eq(JobCommands.plan(ctx, "ruiz", "debrief_informant", target), "", "plan the meeting")
	_city(ctx).people[addict].status = "jailed"
	ctx.end_week()
	var result: Dictionary = ctx.state.section(&"jobs").last_results[0]
	check(result.summary.contains("didn't show"), "nobody there: %s" % result.summary)
	var name: String = JobRules.job("debrief_informant").name
	check(not ctx.state.section(&"budget").ledger.any(func(e): return e.reason == name), "so nobody is paid")
	JobRules._data = {}
