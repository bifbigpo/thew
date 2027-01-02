extends TestCase

const LT := "lt_1_1"
const RH := "right_hand"
const ENF := "enforcer_1"


func _game(seed_value: int = 3) -> GameContext:
	var ctx := GameContext.create(PackedStringArray(["city_sim", "gang_war", "staff", "knowledge", "jobs", "wiretap", "roles"]))
	ctx.new_game(seed_value)
	return ctx


func _city(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"city_sim")


func _know(ctx: GameContext, person: String, info_class := "photo") -> void:
	var value: String = {"photo": "yes", "street_name": _city(ctx).people[person].alias}[info_class]
	ctx.bus.publish(&"fact_learned", {"person": person, "class": info_class, "value": value, "source": "test"})


## A heard call with one line per text, all said by the tapped phone.
func _call(ctx: GameContext, texts: Array, names: Array = []) -> String:
	var wire: Dictionary = ctx.state.section(&"wiretap")
	var id := "i%d" % wire.next_intercept
	wire.next_intercept += 1
	wire.intercepts.append({"id": id, "week": 1, "day": 1, "minute": 0, "phrases": [], "decoded": {}, "names": names,
		"lines": texts.map(func(t): return {"speaker": "a", "text": t, "phrase_ids": []}), "attributed": {"a": "", "b": ""}, "read": false})
	for n: String in names:
		ctx.bus.publish(&"name_heard", {"name": n, "call": id})
	return id


func _run(ctx: GameContext, person: String) -> String:
	var p := {"officer": "x", "officer_name": "Test", "job": "confirm_role", "target": person, "summary": ""}
	ctx.bus.publish(&"run_job", p)
	return p.summary


func _role(ctx: GameContext, person: String) -> String:
	return KnowledgeQueries.fact(ctx.state.section(&"knowledge"), person, "role")


func test_two_calls_are_needed_and_a_right_role_is_confirmed() -> void:
	var ctx := _game()
	_know(ctx, ENF)
	var a := _call(ctx, ["one", "two"])
	check_eq(RolesCommands.tag(ctx, a, 0, ENF, "enforcer"), "", "tagged")
	RolesCommands.tag(ctx, a, 1, ENF, "enforcer")
	check(JobRules.check(ctx, "confirm_role", ENF).contains("1 so far"), "one call is one piece of evidence")
	RolesCommands.tag(ctx, _call(ctx, ["three"]), 0, ENF, "enforcer")
	check_eq(JobRules.check(ctx, "confirm_role", ENF), "", "two calls are enough")
	check(_run(ctx, ENF).begins_with("Confirmed"), "confirmed")
	check_eq(_role(ctx, ENF), "Enforcer", "on file")
	check(JobRules.check(ctx, "confirm_role", ENF).begins_with("Already"), "only once")


func test_a_wrong_role_says_so_and_drops_only_those_clues() -> void:
	var ctx := _game()
	_know(ctx, ENF)
	for i in 2:
		RolesCommands.tag(ctx, _call(ctx, ["x"]), 0, ENF, "captain")
	RolesCommands.tag(ctx, _call(ctx, ["y"]), 0, ENF, "enforcer")
	check(_run(ctx, ENF).contains("doesn't hold up"), "told it's wrong")
	check_eq(_role(ctx, ENF), "", "nothing on file")
	check_eq(RolesQueries.tally(ctx, ENF), {"enforcer": 1}, "the bad clues are gone, the other stays")


func test_retagging_replaces_and_untagging_removes() -> void:
	var ctx := _game()
	_know(ctx, ENF)
	var id := _call(ctx, ["x"])
	RolesCommands.tag(ctx, id, 0, ENF, "captain")
	RolesCommands.tag(ctx, id, 0, ENF, "enforcer")
	check_eq(RolesQueries.tally(ctx, ENF), {"enforcer": 1}, "retagged")
	RolesCommands.untag(ctx, id, 0, ENF)
	check_eq(RolesQueries.tally(ctx, ENF), {}, "off")
	check(RolesCommands.tag(ctx, id, 5, ENF, "captain") != "", "no such line")
	check(RolesCommands.tag(ctx, id, 0, "nobody", "captain") != "", "unknown person")
	check(RolesCommands.tag(ctx, id, 0, "name/Nobody", "captain") != "", "a name nobody said")


func test_a_heard_name_carries_its_clues_to_whoever_it_is_matched_to() -> void:
	var ctx := _game()
	var alias: String = _city(ctx).people[RH].alias
	for i in 2:
		RolesCommands.tag(ctx, _call(ctx, ["ask " + alias], [alias]), 0, "name/" + alias, "right_hand")
	check_eq(RolesQueries.open_names(ctx), [alias], "on the board as a name")
	_know(ctx, RH)
	_know(ctx, ENF)
	check_eq(RolesQueries.tally(ctx, RH), {}, "a photo alone doesn't join them")
	check_eq(RolesCommands.match_name(ctx, alias, ENF), "", "a wrong guess is accepted")
	check_eq(RolesQueries.tally(ctx, ENF), {"right_hand": 2}, "clues follow the guess")
	RolesCommands.unmatch_name(ctx, alias)
	RolesCommands.match_name(ctx, alias, RH)
	check_eq(RolesQueries.tally(ctx, ENF), {}, "taken back")
	check(_run(ctx, RH).begins_with("Confirmed"), "confirmed through the matched name")


func test_learning_the_street_name_settles_a_wrong_match() -> void:
	var ctx := _game()
	var alias: String = _city(ctx).people[RH].alias
	_call(ctx, ["x"], [alias])
	_know(ctx, ENF)
	RolesCommands.match_name(ctx, alias, ENF)
	_know(ctx, RH, "street_name")
	check_eq(RolesQueries.matched_name(ctx, RH), alias, "the real owner has it")
	check_eq(RolesQueries.matched_name(ctx, ENF), "", "the guess is gone")
	_know(ctx, LT, "street_name")
	check(RolesCommands.match_name(ctx, alias, LT) != "", "someone with a known street name can't take another")
	_call(ctx, ["x"], [_city(ctx).people[LT].alias])
	check_eq(RolesQueries.open_names(ctx), [], "a known street name isn't a new name")


func test_hints_on_the_wire_are_true_and_keep_the_speakers_in_turn() -> void:
	var ctx := _game()
	var city := _city(ctx)
	var data := RolesRules.data()
	var mod: GameModule = ctx.get_module(&"roles")
	var seen := {}
	# The rival gang is the one with captains.
	for pair: Array in [["ksc_captain_1", "ksc_right_hand"], ["right_hand", "lt_1_2"], ["lt_1_1", "right_hand"], ["lawyer", "right_hand"], ["enforcer_1", "right_hand"]]:
		var from: String = pair[0]
		var to: String = pair[1]
		for n in 120:
			var info := {"call": {"pertinent": true, "from": from, "to": to, "line": ""}, "city": city, "people": []}
			var script: Array = ctx.pipelines.run(&"call_script", ["a", "b", "c"], info)
			if script.size() == 3:
				continue
			check_eq(script.size(), 5, "one exchange added")
			for kind: String in ["about", "self"]:
				for l: Dictionary in data[kind]:
					for i in script.size():
						for who: String in (info.people if kind == "about" else [from, to]):
							if script[i] != l.lines[0].replace("{person}", city.people[who].alias):
								continue
							if kind == "self" and who != (from if i % 2 == 0 else to):
								continue
							check(city.people[who].rank in l.roles, "%s said of a %s" % [script[i], city.people[who].rank])
							seen[city.people[who].rank] = true
	check_eq(seen.size(), data.roles.size(), "every role slips out somewhere: %s" % [seen.keys()])
	check(mod != null, "module on")


func test_routine_talk_and_real_orders_are_left_alone() -> void:
	var ctx := _game()
	for call: Dictionary in [{"pertinent": false, "from": RH, "to": LT, "line": ""}, {"pertinent": true, "from": RH, "to": LT, "line": "Go."}]:
		for n in 20:
			check_eq(ctx.pipelines.run(&"call_script", ["a", "b"], {"call": call, "city": _city(ctx), "people": []}), ["a", "b"], "unchanged")


func test_the_leader_hardly_touches_a_phone() -> void:
	var leader := 0
	var right_hand := 0
	for seed_value in 4:
		var ctx := _game(seed_value + 1)
		for n in 4:
			ctx.end_week()
		for c: Dictionary in _city(ctx).calls:
			leader += int("leader" in [c.from, c.to])
			right_hand += int(RH in [c.from, c.to])
			check(c.from != "leader" or c.line != "", "makes no routine calls")
	check(leader * 4 < right_hand, "leader %d calls, the right hand %d" % [leader, right_hand])


func test_a_line_offers_names_said_then_voices() -> void:
	var ctx := _game()
	_know(ctx, LT, "street_name")
	var id := _call(ctx, ["hi", "ask Zed"], ["Kez", "Zed"])
	var c := WiretapQueries.intercept(ctx.state.section(&"wiretap"), id)
	c.attributed.a = LT
	var got := WireScreen.tag_subjects(ctx, c, 1)
	check_eq(got[0].id, "name/Zed", "the name in the line comes first")
	check_eq(got[2].id, LT, "then the speaker")
	check_eq(got[3].side, "b", "an unnamed voice must be named first")
	RolesCommands.tag(ctx, id, 1, "name/Zed", "captain")
	check_eq(WireScreen.tag_subjects(ctx, c, 1)[-1].remove, "name/Zed", "a tag can be taken off")


func test_roles_survive_save_and_old_saves_load() -> void:
	var ctx := _game()
	_call(ctx, ["x"], ["Zed"])
	ctx.save_to("user://roles_test.json")
	var other := _game(9)
	other.load_from("user://roles_test.json")
	check_eq(RolesQueries.open_names(other), ["Zed"], "saved")
	other.state.section(&"roles").clear()
	check_eq(RolesQueries.open_names(other), [], "a save from before roles")
	check_eq(RolesQueries.leading(other, LT), {}, "no clues")
	DirAccess.remove_absolute("user://roles_test.json")
