extends GameModule
## Witnesses to murders (Liam, 2026-12-24). The game makes them when they are
## needed: when an officer writes up a scene, some of the people who told them
## something get a name and can be gone back to. They have to be won over (job
## "win_witness", over as many visits as it takes). Once won, they give a
## statement against the shooter: witness evidence, tied to the crime.
##
## While the shooter is free their gang may get to an unprotected witness and
## threaten them, or (lazy and dumb gangs) have them killed. A threatened
## witness takes their statement back and won't talk again. A dead witness's
## statement still stands. Protection keeps them safe and costs money every
## week; it ends if the unit can't pay.
##
## Events published besides evidence_found:
##   outsider_wanted     {id, gang, rank, result, person}: city_sim adds them to the city
##   hit_wanted          {gang, victim, place}, hit_called_off {victim}: to gang_war
##   statement_withdrawn {witness}: knowledge drops the evidence
##   witness_lost        {witness, crime, how}: "withdrawn", "scared" (before a statement) or "killed"
##   protection_dropped  {witness}: no money to pay for it
##
## State section "witnesses":
##   witnesses  id -> {crime, seen_as ("A man walking his dog"), saw (clue kind),
##              status (wary, won, scared, dead), visits, protected}

const JOB := "win_witness"


func register(ctx: GameContext) -> void:
	ctx.bus.subscribe(&"scene_report_filed", func(p: Dictionary): _name_witnesses(ctx, p.crime))
	ctx.bus.subscribe(&"run_job", func(p: Dictionary):
		if p.job == JOB:
			p.summary = _win_over(ctx, p))
	ctx.bus.subscribe(&"murder", func(p: Dictionary):
		if WitnessQueries.section(ctx).has(p.victim):
			_lose(ctx, p.victim, "dead", "killed"))
	ctx.pipelines.add_filter(&"job_check", id, func(reason: Variant, c: Dictionary):
		return WitnessQueries.check_win(ctx, c.target) if reason == "" and c.job == JOB else reason)
	# After the week's calls, before gang_war sends anyone out.
	ctx.turns.add_handler(TurnRunner.CITY_ACTS, id, _on_city_acts, 6)


func new_game(ctx: GameContext) -> void:
	state(ctx).witnesses = {}


## Gives names to people in a scene report. A second visit finds nobody new.
func _name_witnesses(ctx: GameContext, crime_id: String) -> void:
	var s := WitnessQueries.section(ctx)
	if not WitnessQueries.of_crime(ctx, crime_id).is_empty():
		return
	var d := WitnessQueries.data()
	var r := rng(ctx)
	var gang: String = _city(ctx).people[_shooter(ctx, crime_id)].gang
	for clue: Dictionary in SceneQueries.report(ctx, crime_id).clues:
		if WitnessQueries.of_crime(ctx, crime_id).size() >= int(d.max_per_crime):
			return
		if clue.witness in d.never_named:
			continue
		var woman: bool = clue.witness in d.women or (not clue.witness in d.men and r.randf() < 0.5)
		var name := ""
		while name == "" or _city(ctx).people.values().any(func(p): return p.name == name):
			name = "%s %s" % [_pick(d.first_f if woman else d.first_m, r), _pick(d.last, r)]
		var new_id := "wit_%d" % (s.size() + 1)
		ctx.bus.publish(&"outsider_wanted", {"id": new_id, "gang": gang, "rank": "witness", "result": {},
			"person": {"name": name, "voice": _pick(d.voices, r), "home": ""}})
		s[new_id] = {"crime": crime_id, "seen_as": clue.witness, "saw": clue.kind, "status": "wary", "visits": 0, "protected": false}


func _win_over(ctx: GameContext, p: Dictionary) -> String:
	var w: Dictionary = WitnessQueries.section(ctx)[p.target]
	var name := WitnessQueries.name_of(ctx, p.target)
	var officer: Dictionary = ctx.state.section(&"staff").officers.get(p.officer, {})
	var chance := WitnessQueries.win_chance(ctx, p.target, officer)
	w.visits = int(w.visits) + 1
	if rng(ctx).randf() >= chance:
		return "%s %s." % [name, _pick(WitnessQueries.data().refusals, rng(ctx))]
	w.status = "won"
	var shooter := _shooter(ctx, w.crime)
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	var victim: String = KnowledgeQueries.incident(knowledge, w.crime).victim_name
	ctx.bus.publish(&"evidence_found", {"kind": "witness", "person": shooter, "crime": w.crime, "witness": p.target,
		"detail": "%s saw them kill %s" % [name, victim], "source": "statement, %s" % p.officer_name})
	return "%s gave a statement on %s's murder. It points to %s." % [name, victim, KnowledgeQueries.display_name(knowledge, shooter)]


# --- The gang ---------------------------------------------------------------

func _on_city_acts(ctx: GameContext) -> void:
	var s := WitnessQueries.section(ctx)
	var d := WitnessQueries.data()
	var city := _city(ctx)
	var ids: Array = s.keys()
	ids.sort()
	for witness: String in ids:
		var w: Dictionary = s[witness]
		if not WitnessQueries.can_protect(ctx, witness):
			continue
		if w.protected and _pay(ctx, witness):
			continue
		var shooter: Dictionary = city.people[_shooter(ctx, w.crime)]
		if not shooter.status in ["active", "in_custody"]:
			continue
		var style := CityQueries.comms_style(city, shooter.gang, ctx.state.week)
		if rng(ctx).randf() >= float(d.danger[w.status]) * float(d.danger_style[style]):
			continue
		if ctx.has_module(&"gang_war") and rng(ctx).randf() < float(d.kill_share[style]):
			ctx.bus.publish(&"hit_wanted", {"gang": shooter.gang, "victim": witness,
				"place": ctx.state.section(&"evidence").crimes[w.crime].place})
			continue
		ctx.bus.publish(&"hit_called_off", {"victim": witness})
		if w.status == "won":
			ctx.bus.publish(&"statement_withdrawn", {"witness": witness})
		_lose(ctx, witness, "scared", "withdrawn" if w.status == "won" else "scared")


## Pays for a week of protection; false if there's no money for it.
func _pay(ctx: GameContext, witness: String) -> bool:
	var cost := int(WitnessQueries.data().protection_cost)
	if ctx.has_module(&"budget") and int(ctx.state.section(&"budget").balance) < cost:
		WitnessQueries.section(ctx)[witness].protected = false
		ctx.bus.publish(&"protection_dropped", {"witness": witness})
		return false
	ctx.bus.publish(&"money_spent", {"amount": cost, "reason": "Protection: %s" % WitnessQueries.name_of(ctx, witness)})
	return true


func _lose(ctx: GameContext, witness: String, status: String, how: String) -> void:
	var w: Dictionary = WitnessQueries.section(ctx)[witness]
	w.status = status
	w.protected = false
	ctx.bus.publish(&"witness_lost", {"witness": witness, "crime": w.crime, "how": how})


func _shooter(ctx: GameContext, crime_id: String) -> String:
	return ctx.state.section(&"evidence").crimes[crime_id].shooter


static func _pick(list: Array, r: RandomNumberGenerator) -> Variant:
	return list[r.randi_range(0, list.size() - 1)]


func _city(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"city_sim")
