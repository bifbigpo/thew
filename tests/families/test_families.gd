extends TestCase

const CORNER := "corner_1_1_1"
const KID := "lo_1_1_1_1"
const LT := "lt_1_1"


func _game(seed_value := 11) -> GameContext:
	var ctx := GameContext.create(ModuleLoader.read_enabled())
	ctx.new_game(seed_value)
	return ctx


func _city(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"city_sim")


func _members(ctx: GameContext) -> Array:
	return _city(ctx).people.keys().filter(func(p): return not _city(ctx).people[p].rank in GangBuilder.CIVILIANS)


## Sends an officer to talk until they get something.
func _talk(ctx: GameContext, relative: String) -> String:
	for n in 100:
		var p := {"officer": "ruiz", "officer_name": "Test", "job": "talk_family", "target": relative, "summary": ""}
		ctx.bus.publish(&"run_job", p)
		if p.summary.contains(" talked"):
			return p.summary
	return ""


func _relatives(ctx: GameContext, person: String) -> Array:
	return FamilyQueries.family(ctx, person).filter(func(f): return FamilyQueries.section(ctx).relatives.has(f.id) and f.kind != "kid")


func _know_all(ctx: GameContext, person: String) -> void:
	for f: Dictionary in FamilyQueries.family(ctx, person):
		FamilyQueries.section(ctx).known["%s|%s" % [person, f.id]] = 1


func test_every_member_has_family_and_corner_kids_only_parents_or_siblings() -> void:
	for n in 3:
		var ctx := _game(n)
		for week in 5:   # recruits too
			ctx.end_week()
		for m: String in _members(ctx):
			check(not FamilyQueries.family(ctx, m).is_empty(), "%s has a relative" % m)
			for f: Dictionary in FamilyQueries.family(ctx, m):
				if _city(ctx).people[f.id].rank != "family":
					continue
				var record: Dictionary = FamilyQueries.section(ctx).relatives[f.id]
				if f.kind in ["partner", "kid"]:
					check(record.lives_with != "", "a partner or kid lives with someone")
		var fresh := _game(n)
		for m: String in _members(fresh):
			if _city(fresh).people[m].rank in FamilyQueries.data().young:
				check(FamilyQueries.family(fresh, m).all(func(f): return f.kind in ["mother", "father", "sibling", "cousin"]), "%s is a kid" % m)


func test_some_members_are_related_and_share_parents() -> void:
	var ctx := _game()
	var kin: Dictionary = FamilyQueries.section(ctx).kin
	check(not kin.is_empty(), "some are")
	var siblings := 0
	for a: String in kin:
		for b: String in kin[a]:
			check_eq(kin[b][a], kin[a][b], "both ways")
			check_eq(_city(ctx).people[a].gang, _city(ctx).people[b].gang, "same gang")
			if kin[a][b] == "sibling":
				siblings += 1
				check_eq(_relatives(ctx, a).filter(func(f): return f.kind == "mother"), _relatives(ctx, b).filter(func(f): return f.kind == "mother"), "same mother")
	check(siblings > 0, "brothers or sisters among them")


func test_the_reason_behind_loyalty_matches_real_family() -> void:
	var ctx := _game()
	for m: String in _members(ctx):
		var needs: String = InformantQueries.data().family[int(InformantQueries.section(ctx).ties[m].family)].get("needs", "")
		if needs != "":
			check(FamilyQueries.family(ctx, m).any(func(f): return f.kind == needs), "%s has a %s" % [m, needs])


func test_family_calls_are_true_and_civilians_make_no_others() -> void:
	var ctx := _game()
	var kinds := {}
	for week in 10:
		ctx.end_week()
	var city := _city(ctx)
	for c: Dictionary in city.calls:
		var outsider: bool = city.people[c.from].rank in GangBuilder.CIVILIANS or city.people[c.to].rank in GangBuilder.CIVILIANS
		check_eq(outsider, c.topic == "family", "only family calls involve family")
		check(c.mentions.all(func(m): return not city.people.has(m) or not city.people[m].rank in GangBuilder.CIVILIANS), "nobody names a civilian")
		if c.topic != "family":
			continue
		check(not " ".join(c.script).contains("{"), "every word is filled in")
		kinds["clue" if c.script.size() > 3 or not c.mentions.is_empty() else "story"] = true
	check_eq(kinds.size(), 2, "some are story, some give something away")


func test_family_heard_on_a_tapped_phone_is_known_and_named() -> void:
	var ctx := _game()
	var relative: String = _relatives(ctx, LT)[0].id
	ctx.bus.publish(&"call_heard", {"call": {"topic": "family", "from": relative, "to": LT}, "owner": LT})
	check(FamilyQueries.is_known(ctx, LT, relative), "known")
	check(FamilyQueries.voice(ctx, relative).contains("'s "), "named by who they are to the suspect")
	check_eq(FamilyQueries.voice(ctx, LT), "", "a member's own voice still has to be worked out")
	check(not ctx.state.section(&"knowledge").people.has(relative), "never a suspect")


func test_an_address_gives_up_who_lives_there() -> void:
	var ctx := _game()
	ctx.bus.publish(&"fact_learned", {"person": KID, "class": "home", "value": _city(ctx).people[KID].home, "source": "test"})
	check(not FamilyQueries.known(ctx, KID).is_empty(), "a corner kid lives with family")


func test_a_corner_kid_with_a_grown_sibling_still_lives_at_home() -> void:
	for n in 12:
		var ctx := _game(n + 1)
		for m: String in _members(ctx):
			if _city(ctx).people[m].rank in FamilyQueries.data().young:
				check(FamilyQueries.family(ctx, m).any(func(f): return _city(ctx).people[f.id].home == _city(ctx).people[m].home), "%s lives with family" % m)


func test_relatives_tell_the_truth_a_piece_at_a_time() -> void:
	var ctx := _game()
	_know_all(ctx, LT)
	var relative: String = _relatives(ctx, LT)[0].id
	check_eq(JobRules.check(ctx, "talk_family", relative), "", "can be visited")
	check(_talk(ctx, relative).contains("lieutenant"), "role first")
	check_eq(RolesQueries.leading(ctx, LT).role, "lieutenant", "as a role clue")
	var second := _talk(ctx, relative)
	check(second.contains("always at"), "then where they are")
	var last := ""
	for n in 4:
		last = _talk(ctx, relative)
	check(last.contains("nothing more"), "then nothing more")


func test_a_murder_victims_family_can_be_asked_about_it() -> void:
	var ctx := _game()
	var victim := "ksc_cb_1_1_1"
	ctx.state.section(&"gang_war").hits.append({"crime": "crime_9", "week": 1, "day": 1, "minute": 0, "gang": "harbour_boys",
		"victim_gang": "kiln_street_crew", "enforcer": "enforcer_1", "authorised_by": "right_hand", "victim": victim, "place": CORNER, "killed": true})
	ctx.bus.publish(&"murder", {"crime": "crime_9", "gang": "harbour_boys", "victim": victim, "place": CORNER, "week": 1})
	check(not FamilyQueries.known(ctx, victim).is_empty(), "next of kin are known")
	var relative: String = _relatives(ctx, victim)[0].id
	check(_talk(ctx, relative).contains(_city(ctx).gangs.harbour_boys.name), "who they were scared of")
	var named := false
	for f: Dictionary in _relatives(ctx, victim):
		for n in 4:
			named = named or _talk(ctx, f.id).contains(_city(ctx).people.enforcer_1.alias)
	var held: Array = ctx.state.section(&"knowledge").people.get("enforcer_1", {}).get("evidence", [])
	check_eq(held.any(func(e): return e.kind == "family_word" and e.crime == "crime_9"), named, "a name is evidence")


func test_kids_are_left_alone() -> void:
	var ctx := _game()
	for id: String in FamilyQueries.section(ctx).relatives:
		if FamilyQueries.section(ctx).relatives[id].kind == "kid":
			_know_all(ctx, FamilyQueries.section(ctx).relatives[id].of[0])
			check(JobRules.check(ctx, "talk_family", id) != "", "no visits to kids")
			check(not id in FamilyQueries.talkable(ctx), "not offered")
	for c: Dictionary in _city(ctx).calls:
		check(FamilyQueries.section(ctx).relatives.get(c.from, {}).get("kind", "") != "kid", "they don't ring")


func test_an_old_save_gets_families() -> void:
	var ctx := _game()
	ctx.state.section(&"families").clear()
	ctx.end_week()
	check(not FamilyQueries.section(ctx).relatives.is_empty(), "made on the next week")
