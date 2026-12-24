extends GameModule
## Gang members' families (Liam, 2026-12-24). Everyone in a gang has some of a
## mother, a father, a partner, siblings and kids; corner kids only parents
## and siblings. Some members are brothers or cousins of each other. The
## relatives are people in the city (rank "family") who are never suspects.
##
## The unit finds a member's family by finding their home (whoever lives
## there), by hearing them on the wire, or when the member is murdered (next
## of kin). Calls with family are mostly story, but some give away something
## true: their role, a place they work, or what they did this week. An officer
## can talk to a relative (job "talk_family"); each may give a detail, and a
## murder victim's family may say what they know about the killing.
##
## Events published besides the usual evidence_found, role_clue_found,
## place_heard and name_heard:
##   outsider_wanted {id, person}: city_sim adds a relative to the city
##   call_wanted     {call}: city_sim adds a call, with its own script
##   family_found    {person, relatives [ids], how}
##
## State section "families":
##   relatives  id -> {kind, of [member ids], lives_with, visits, told [keys]}
##   kin        member id -> {member id -> "sibling" or "cousin"}
##   known      "<member>|<relative>" -> week the unit found out

const JOB := "talk_family"


func register(ctx: GameContext) -> void:
	ctx.bus.subscribe(&"member_recruited", func(p: Dictionary): _make_family(ctx, [p.person]))
	ctx.bus.subscribe(&"week_started", func(_p: Dictionary):   # a save from before this module
		if FamilyQueries.section(ctx).relatives.is_empty():
			_make_families(ctx, false))
	ctx.bus.subscribe(&"fact_learned", func(p: Dictionary):
		if p.class == "home":
			_find(ctx, p.person, _household(ctx, p.person), "home"))
	ctx.bus.subscribe(&"murder", func(p: Dictionary):
		_find(ctx, p.victim, FamilyQueries.family(ctx, p.victim).map(func(f): return f.id), "kin"))
	ctx.bus.subscribe(&"call_heard", func(p: Dictionary): _on_heard(ctx, p))
	ctx.bus.subscribe(&"run_job", func(p: Dictionary):
		if p.job == JOB:
			p.summary = _talk(ctx, p))
	ctx.pipelines.add_filter(&"job_check", id, func(reason: Variant, c: Dictionary):
		return FamilyQueries.check_talk(ctx, c.target) if reason == "" and c.job == JOB else reason)
	# After gang_war, so calls can be about this week's killings.
	ctx.turns.add_handler(TurnRunner.CITY_ACTS, id, _family_calls, 20)


func new_game(ctx: GameContext) -> void:
	var s := state(ctx)
	s.relatives = {}
	s.kin = {}
	s.known = {}
	s.next_relative = 1
	_make_families(ctx, true)


## with_kin: some members are related, and brothers may change their surname to
## match, so only before the player knows any names.
func _make_families(ctx: GameContext, with_kin: bool) -> void:
	var city := _city(ctx)
	var gangs: Array = city.gangs.keys()
	gangs.sort()
	for gang: String in gangs:
		var ids: Array = city.people.keys().filter(func(p): return city.people[p].gang == gang and not city.people[p].rank in GangBuilder.CIVILIANS)
		ids.sort()
		for household: Array in (_pair_kin(ctx, ids) if with_kin else ids.map(func(p): return [p])):
			_make_family(ctx, household)


# --- Making families --------------------------------------------------------

## Makes some members brothers, sisters or cousins. Returns every member in
## groups that share their parents: siblings together, everyone else alone.
func _pair_kin(ctx: GameContext, ids: Array) -> Array:
	var s := FamilyQueries.section(ctx)
	var city := _city(ctx)
	var r := rng(ctx)
	var left := ids.duplicate()
	var out := []
	for n in int(ids.size() * float(FamilyQueries.data().kin_share) / 2.0):
		var a: String = left.pop_at(r.randi_range(0, left.size() - 1))
		var b: String = left.pop_at(r.randi_range(0, left.size() - 1))
		var kind := "sibling" if n % 2 == 0 else "cousin"
		s.kin.get_or_add(a, {})[b] = kind
		s.kin.get_or_add(b, {})[a] = kind
		if kind == "cousin":
			out.append_array([[a], [b]])
			continue
		var shared: String = "%s %s" % [city.people[b].name.get_slice(" ", 0), city.people[a].name.get_slice(" ", 1)]
		if not city.people.values().any(func(p): return p.name == shared):
			city.people[b].name = shared
		if _young(ctx, a) and _young(ctx, b):
			city.people[b].home = city.people[a].home
		out.append([a, b])
	return out + left.map(func(p): return [p])


## Gives a member, or siblings together, the rest of their family.
func _make_family(ctx: GameContext, members: Array) -> void:
	var d := FamilyQueries.data()
	var r := rng(ctx)
	var first: String = members[0]
	# parents and siblings are shared; partners and kids are each member's own
	var all_young := members.all(func(m): return _young(ctx, m))
	var chances: Dictionary = d.chance["young" if all_young else "adult"]
	var made := 0
	for kind in ["mother", "father", "sibling"]:
		var must: bool = members.any(func(m): return _needs(ctx, m) == kind)
		if r.randf() < float(chances[kind]) or must or (kind == "father" and all_young and made == 0):
			_add_relative(ctx, kind, members, first if all_young else "")
			made += 1
	for m: String in members:
		if _young(ctx, m):
			continue
		if r.randf() < float(d.chance.adult.partner) or _needs(ctx, m) == "partner":
			_add_relative(ctx, "partner", [m], m)
			made += 1
		var kids := r.randi_range(1, int(d.max_kids)) if r.randf() < float(d.chance.adult.kid) else 0
		if _needs(ctx, m) == "kid":   # "two kids to think about"
			kids = 2
		for k in kids:
			_add_relative(ctx, "kid", [m], m)
		made += kids
	if made == 0:
		_add_relative(ctx, "mother", members, "")


## The relative that the reason behind a member's loyalty speaks of, or "".
func _needs(ctx: GameContext, person_id: String) -> String:
	var ties: Dictionary = InformantQueries.section(ctx).ties.get(person_id, {})
	return "" if ties.is_empty() else InformantQueries.data().family[int(ties.family)].get("needs", "")


func _add_relative(ctx: GameContext, kind: String, of: Array, lives_with: String) -> void:
	var d := FamilyQueries.data()
	var city := _city(ctx)
	var s := FamilyQueries.section(ctx)
	var r := rng(ctx)
	var member: Dictionary = city.people[of[0]]
	var women: bool = kind == "mother" or (kind in ["sibling", "kid"] and r.randf() < 0.5)
	if kind == "partner":
		women = FamilyQueries.sex(member.name) == "m"
	var last: String = member.name.get_slice(" ", 1)
	if kind == "partner":
		var others: Array = city.people.keys()
		others.sort()
		last = city.people[others[r.randi_range(0, others.size() - 1)]].name.get_slice(" ", 1)
	var names: Array = d.women if women else d.men
	var name := ""
	var tries := 0
	while name == "" or (tries < 40 and city.people.values().any(func(p): return p.name == name)):
		name = "%s %s" % [names[r.randi_range(0, names.size() - 1)], last]
		tries += 1
	var id := "rel_%d" % s.get_or_add("next_relative", 1)
	s.next_relative += 1
	ctx.bus.publish(&"outsider_wanted", {"id": id, "gang": member.gang, "rank": "family", "result": {}, "person": {
		"name": name, "voice": d.voices[r.randi_range(0, d.voices.size() - 1)],
		"home": city.people[lives_with].home if lives_with != "" else ""}})
	s.relatives[id] = {"kind": kind, "of": of.duplicate(), "lives_with": lives_with, "visits": 0, "told": []}


func _young(ctx: GameContext, person_id: String) -> bool:
	return _city(ctx).people[person_id].rank in FamilyQueries.data().young


# --- Finding them -----------------------------------------------------------

## Whoever lives at a member's home.
func _household(ctx: GameContext, person_id: String) -> Array:
	var home: String = _city(ctx).people[person_id].home
	return FamilyQueries.family(ctx, person_id).filter(func(f):
		return _city(ctx).people[f.id].home == home).map(func(f): return f.id)


func _find(ctx: GameContext, person_id: String, ids: Array, how: String) -> void:
	var known: Dictionary = FamilyQueries.section(ctx).known
	var found := []
	for relative: String in ids:
		if not FamilyQueries.is_known(ctx, person_id, relative):
			known["%s|%s" % [person_id, relative]] = ctx.state.week
			found.append(relative)
			if FamilyQueries.section(ctx).kin.get(person_id, {}).has(relative) and not KnowledgeQueries.knows(_k(ctx), relative, "name"):
				# a relative in the gang is a suspect too
				ctx.bus.publish(&"fact_learned", {"person": relative, "class": "name", "value": _city(ctx).people[relative].name,
					"source": "family of %s" % FamilyQueries.member_name(ctx, person_id)})
	if not found.is_empty():
		ctx.bus.publish(&"family_found", {"person": person_id, "relatives": found, "how": how})


## A call with family gives away who they are to the person whose phone it is.
func _on_heard(ctx: GameContext, p: Dictionary) -> void:
	if p.call.topic != "family":
		return
	for pair: Array in [[p.call.from, p.call.to], [p.call.to, p.call.from]]:
		if FamilyQueries.section(ctx).relatives.has(pair[1]) and p.owner == pair[0]:
			_find(ctx, pair[0], [pair[1]], "wire")


# --- Calls ------------------------------------------------------------------

func _family_calls(ctx: GameContext) -> void:
	var d := FamilyQueries.data()
	var city := _city(ctx)
	var s := FamilyQueries.section(ctx)
	var r := rng(ctx)
	var callers := {}   # member -> relatives who might ring them
	for id: String in s.relatives:
		if s.relatives[id].kind != "kid":
			for m: String in s.relatives[id].of:
				callers.get_or_add(m, []).append(id)
	var members: Array = callers.keys()
	members.sort()
	for m: String in members:
		var person: Dictionary = city.people[m]
		if person.status != "active" or r.randf() >= float(d.leader_call_chance if person.rank == "leader" else d.call_chance):
			continue
		var relative: String = callers[m][r.randi_range(0, callers[m].size() - 1)]
		var said := _script(ctx, m, relative)
		ctx.bus.publish(&"call_wanted", {"call": {"day": r.randi_range(1, 7), "minute": r.randi_range(480, 1380),
			"from": relative, "to": m, "topic": "family", "pertinent": false, "mentions": said.mentions,
			"about": {}, "style": "", "line": "", "meaning": "", "script": said.lines}})


## What is said: {lines (the relative first), mentions [places]}.
func _script(ctx: GameContext, member: String, relative: String) -> Dictionary:
	var d := FamilyQueries.data()
	var city := _city(ctx)
	var r := rng(ctx)
	var kind: String = FamilyQueries.section(ctx).relatives[relative].kind
	var words := {"name": city.people[member].name.get_slice(" ", 0)}
	var opening: Array = _pick(d.story[kind], r)
	var out := {"lines": opening, "mentions": []}
	if r.randf() < float(d.clue_chance):
		var options := _clues(ctx, member)
		if not options.is_empty():
			var clue: Dictionary = _pick(options, r)
			words.merge(clue.words)
			# their greeting first, so it's plain who is ringing
			out.lines = opening.slice(0, 2) + clue.lines
			out.mentions = clue.mentions
	out.lines = out.lines.map(func(t): return t.format(words))
	return out


## The true things a call could give away: [{lines, words, mentions}].
func _clues(ctx: GameContext, member: String) -> Array:
	var d := FamilyQueries.data()
	var city := _city(ctx)
	var r := rng(ctx)
	var me: Dictionary = city.people[member]
	var out := []
	var roles: Array = d.role.filter(func(l): return me.rank in l.roles)
	if not roles.is_empty():
		out.append({"lines": _pick(roles, r).lines, "words": {}, "mentions": []})
	var place := _haunt(city, member)
	if place != "":
		out.append({"lines": _pick(d.location, r), "words": {"place": city.places[place].name}, "mentions": [place]})
	for hit: Dictionary in ctx.state.section(&"gang_war").get("hits", []):
		if hit.week != ctx.state.week or not hit.killed:
			continue
		if hit.enforcer == member:
			out.append({"lines": _pick(d.activity.killed, r), "mentions": [hit.place],
				"words": {"day": ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][int(hit.day) - 1],
					"place": city.places[hit.place].name}})
		elif city.people[hit.victim].gang == me.gang and not city.people[hit.victim].rank in GangBuilder.CIVILIANS and hit.gang != me.gang:
			out.append({"lines": _pick(d.activity.lost, r), "words": {"victim": city.people[hit.victim].name.get_slice(" ", 0)}, "mentions": []})
	return out


## Somewhere the member works: their own post, else one of the corners or the
## stash house under them, or "".
func _haunt(city: Dictionary, member: String) -> String:
	var me: Dictionary = city.people[member]
	for at: String in [me.works, me.runs]:
		if at != "":
			return at
	var ids: Array = city.people.keys()
	ids.sort()
	for p: String in ids:
		if city.people[p].boss == member and city.people[p].runs != "":
			return city.people[p].runs
	return ""


# --- Talking to them --------------------------------------------------------

func _talk(ctx: GameContext, p: Dictionary) -> String:
	var d := FamilyQueries.data()
	var record: Dictionary = FamilyQueries.section(ctx).relatives[p.target]
	var member := FamilyQueries.through(ctx, p.target)
	var who := FamilyQueries.label(ctx, p.target)
	var officer: Dictionary = ctx.state.section(&"staff").officers.get(p.officer, {})
	var murder := FamilyQueries.murder_of(ctx, member)
	var chance: float = float(d.talk.base) + float(d.talk.per_skill) * int(officer.get("skills", {}).get("street", 0)) \
		+ float(d.talk.per_visit) * int(record.visits) + (float(d.talk.grieving) if not murder.is_empty() else 0.0)
	record.visits = int(record.visits) + 1
	if rng(ctx).randf() >= minf(chance, float(d.talk.max)):
		return "%s %s." % [who, _pick(d.refusals, rng(ctx))]
	var source := "%s, via %s" % [who, p.officer_name]
	var said := _tell_murder(ctx, murder, record, source) if not murder.is_empty() else _tell_life(ctx, member, record, source)
	return "%s talked, but had nothing more to tell." % who if said == "" else "%s talked. %s" % [who, said]


func _first_time(record: Dictionary, key: String) -> bool:
	if key in record.told:
		return false
	record.told.append(key)
	return true


## One thing about a member: their role, a killing they came home from, where
## they spend their time, or where they live.
func _tell_life(ctx: GameContext, member: String, record: Dictionary, source: String) -> String:
	var city := _city(ctx)
	var me: Dictionary = city.people[member]
	if RolesRules.has_role(me.rank) and _first_time(record, "role/" + me.rank):
		var role: String = RolesRules.role_name(me.rank).to_lower()
		ctx.bus.publish(&"role_clue_found", {"subject": member, "role": me.rank, "detail": "Family says they are the %s" % role, "source": source})
		return "Says %s is a %s." % [me.name.get_slice(" ", 0), role]
	for hit: Dictionary in ctx.state.section(&"gang_war").get("hits", []):
		if hit.enforcer == member and hit.killed and _first_time(record, "hit/" + hit.crime):
			var victim: String = city.people[hit.victim].name
			ctx.bus.publish(&"evidence_found", {"kind": "family_word", "person": member, "crime": hit.crime,
				"detail": "Family says they came home shaking the night %s died" % victim, "source": source})
			return "Says %s came home shaking the night %s died." % [me.name.get_slice(" ", 0), victim]
	var place := _haunt(city, member)
	if place != "" and _first_time(record, "place/" + place):
		ctx.bus.publish(&"place_heard", {"place": place, "source": source})
		return "Says %s is always at %s." % [me.name.get_slice(" ", 0), city.places[place].name]
	if not KnowledgeQueries.knows(_k(ctx), member, "home") and _first_time(record, "home"):
		ctx.bus.publish(&"fact_learned", {"person": member, "class": "home", "value": me.home, "source": source})
		return "Says they live at %s." % me.home
	return ""


## One thing about a murder: who they worked for, which gang it was, and
## sometimes a name.
func _tell_murder(ctx: GameContext, murder: Dictionary, record: Dictionary, source: String) -> String:
	var city := _city(ctx)
	var victim: Dictionary = city.people[murder.victim]
	var first: String = victim.name.get_slice(" ", 0)
	var hit := {}
	for h: Dictionary in ctx.state.section(&"gang_war").get("hits", []):
		if h.crime == murder.id:
			hit = h
	if not hit.is_empty() and _first_time(record, "gang"):
		return "Says %s was scared of %s." % [first, "their own people" if hit.gang == victim.gang else city.gangs[hit.gang].name]
	if not hit.is_empty() and _first_time(record, "shooter") and rng(ctx).randf() < float(FamilyQueries.data().named_shooter_chance):
		var alias: String = city.people[hit.enforcer].alias
		if not KnowledgeQueries.knows(_k(ctx), hit.enforcer, "street_name"):
			ctx.bus.publish(&"fact_learned", {"person": hit.enforcer, "class": "street_name", "value": alias, "source": source})
		ctx.bus.publish(&"evidence_found", {"kind": "family_word", "person": hit.enforcer, "crime": murder.id,
			"detail": "%s's family says %s had been looking for them" % [victim.name, alias], "source": source})
		return "Says someone called %s had been looking for %s." % [alias, first]
	var boss: String = victim.boss
	if boss != "" and _first_time(record, "boss"):
		var name: String = city.people[boss].alias
		if not KnowledgeQueries.knows(_k(ctx), boss, "street_name"):
			ctx.bus.publish(&"fact_learned", {"person": boss, "class": "street_name", "value": name, "source": source})
		return "Says %s worked for someone called %s." % [first, name]
	return ""


static func _pick(list: Array, r: RandomNumberGenerator) -> Variant:
	return list[r.randi_range(0, list.size() - 1)]


func _k(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"knowledge")


func _city(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"city_sim")
