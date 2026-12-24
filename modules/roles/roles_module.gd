extends GameModule
## Finding out what someone above the street does in the gang (Liam,
## 2026-12-22). The way people talk on the wire gives roles away: this module
## slips such lines into business calls (the "call_script" pipeline), keeps the
## names heard on calls before the unit has a face for them, and keeps the
## lines the player tagged as role clues. With enough clues pointing the same
## way the confirm_role job settles it: right, and the role goes on the
## person's file; wrong, and the officer says so, the time is wasted and the
## clues that pointed there are thrown out.
## Player commands are in RolesCommands, questions in RolesQueries, numbers
## and wording in content/roles/roles.json.
##
## Events heard:
##   name_heard       {name, call}: a street name said on a call the unit heard
##   role_clue_found  {subject, role, detail, source, call?, line?}: a clue. The
##                    wire's come from RolesCommands.tag; other modules
##                    (informants, flipped suspects) can publish their own.
##
## Publishes role_confirmed {person, role} when the job proves a role right
## (the board puts them in the chart).
##
## State section "roles":
##   names      street name -> {week, calls [intercept ids], matched (person id or "")}
##   clues      [{id, subject, role, detail, source, week, call, line}]; subject
##              is a person id or "name/<name>" (see RolesQueries)
##   confirmed  person id -> the role an officer confirmed
##   next_clue

const JOB := "confirm_role"
const TOP: Array[String] = ["leader", "right_hand", "captain"]


func register(ctx: GameContext) -> void:
	ctx.bus.subscribe(&"name_heard", func(p: Dictionary): _on_name(ctx, p))
	ctx.bus.subscribe(&"role_clue_found", func(p: Dictionary): _on_clue(ctx, p))
	ctx.bus.subscribe(&"fact_learned", func(p: Dictionary): _on_fact(ctx, p))
	ctx.bus.subscribe(&"run_job", func(p: Dictionary):
		if p.job == JOB:
			p.summary = _confirm(ctx, p))
	ctx.pipelines.add_filter(&"job_check", id, func(reason: Variant, c: Dictionary):
		return RolesQueries.check_confirm(ctx, c.target) if reason == "" and c.job == JOB else reason)
	ctx.pipelines.add_filter(&"call_script", id, func(script: Variant, c: Dictionary): return _slip(ctx, script, c))


func new_game(ctx: GameContext) -> void:
	var s := state(ctx)
	s.names = {}
	s.clues = []
	s.confirmed = {}
	s.next_clue = 1


func _on_name(ctx: GameContext, p: Dictionary) -> void:
	if RolesQueries.subject_for_name(ctx, p.name) != RolesQueries.NAME_PREFIX + p.name:
		return  # the unit already knows who that is
	var entry: Dictionary = RolesQueries.section(ctx).names.get_or_add(p.name,
		{"week": ctx.state.week, "calls": [], "matched": ""})
	entry.calls.append(p.call)


func _on_clue(ctx: GameContext, p: Dictionary) -> void:
	var s := RolesQueries.section(ctx)
	s.clues.append({"id": "c%d" % s.next_clue, "subject": p.subject, "role": p.role, "detail": p.detail,
		"source": p.source, "week": ctx.state.week, "call": p.get("call", ""), "line": p.get("line", -1)})
	s.next_clue += 1


## Learning a street name settles whose name it was, whatever the player guessed.
func _on_fact(ctx: GameContext, p: Dictionary) -> void:
	if p.class != "street_name":
		return
	var name := KnowledgeQueries.fact(ctx.state.section(&"knowledge"), p.person, "street_name")
	var guessed := RolesQueries.matched_name(ctx, p.person)
	if guessed != name:
		RolesCommands.unmatch_name(ctx, guessed)
	if RolesQueries.section(ctx).names.has(name):
		RolesQueries.section(ctx).names[name].matched = p.person


func _confirm(ctx: GameContext, p: Dictionary) -> String:
	var s := RolesQueries.section(ctx)
	var lead := RolesQueries.leading(ctx, p.target)
	var who := RolesQueries.subject_name(ctx, p.target)
	var role_name := RolesRules.role_name(lead.role)
	if ctx.state.section(&"city_sim").people[p.target].rank == lead.role:
		s.get_or_add("confirmed", {})[p.target] = lead.role
		ctx.bus.publish(&"fact_learned", {"person": p.target, "class": "role", "value": role_name,
			"source": "confirmed, %s" % p.officer_name})
		ctx.bus.publish(&"role_confirmed", {"person": p.target, "role": lead.role})
		return "Confirmed: %s is the gang's %s." % [who, role_name.to_lower()] if lead.role in ["leader", "right_hand"] \
			else "Confirmed %s's role: %s." % [who, role_name.to_lower()]
	s.clues = s.clues.filter(func(c): return not (c.role == lead.role and RolesQueries.resolve(ctx, c.subject) == p.target))
	return "It doesn't hold up. %s's role isn't %s. The clues saying so were thrown out." % [who, role_name.to_lower()]


# --- What slips out on the phone --------------------------------------------

## Adds an exchange to a routine business call that hints, truthfully, at the
## role of a speaker or of someone they know. c: {call, city, people}; people
## collects the ids of everyone named, for the wire to report.
func _slip(ctx: GameContext, script: Array, c: Dictionary) -> Array:
	var call: Dictionary = c.call
	if not call.pertinent or call.get("line", "") != "":
		return script
	var r := rng(ctx)
	var rules := RolesRules.data()
	if r.randf() >= float(rules.hint_chance):
		return script
	# Who could be hinted at: role -> [{person, side, kind}]; side 0 is the caller.
	var by_role := {}
	var speakers := [call.from, call.to]
	for side in 2:
		var me: Dictionary = c.city.people[speakers[side]]
		if RolesRules.has_role(me.rank):
			by_role.get_or_add(me.rank, []).append({"person": speakers[side], "side": side, "kind": "self"})
		for other: String in _knows(c.city, speakers[side]):
			if not other in speakers:
				by_role.get_or_add(c.city.people[other].rank, []).append({"person": other, "side": side, "kind": "about"})
	if by_role.is_empty():
		return script
	var roles: Array = by_role.keys()
	var weights: Array = roles.map(func(role): return float(rules.role_weights.get(role, 1)))
	var role: String = roles[r.rand_weighted(PackedFloat32Array(weights))]
	var pick: Dictionary = by_role[role][r.randi_range(0, by_role[role].size() - 1)]
	var fits: Array = rules[pick.kind].filter(func(l): return role in l.roles)
	if fits.is_empty():
		return script
	var lines: Array = fits[r.randi_range(0, fits.size() - 1)].lines
	if pick.kind == "about":
		c.people.append(pick.person)
		var alias: String = c.city.people[pick.person].alias
		lines = lines.map(func(t): return t.replace("{person}", alias))
	# Speakers alternate, so the pair goes in where it is that speaker's turn.
	var at := script.size() if script.size() % 2 == pick.side else script.size() - 1
	return script.slice(0, at) + lines + script.slice(at)


## People a member would talk about whose role is worth hiding: their bosses
## up the chain, and for the upper ranks the enforcers, the right hand and the
## people outside the gang's chain. Only those near the top ever name the leader.
func _knows(city: Dictionary, person_id: String) -> Array:
	var me: Dictionary = city.people[person_id]
	var out := []
	var boss: String = me.boss
	while boss != "":
		if city.people[boss].rank != "leader" or me.rank in TOP or me.rank == "enforcer":
			out.append(boss)
		boss = city.people[boss].boss
	var ids: Array = city.people.keys()
	ids.sort()
	for other: String in ids:
		var them: Dictionary = city.people[other]
		if other == person_id or other in out or them.gang != me.gang:
			continue
		if (them.rank in ["enforcer", "right_hand"] and (me.rank in TOP or me.rank == "lieutenant")) \
				or (them.rank in GangBuilder.OUTSIDERS and me.rank in TOP):
			out.append(other)
	return out.filter(func(p): return city.people[p].status == "active" and RolesRules.has_role(city.people[p].rank))
