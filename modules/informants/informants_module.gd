extends GameModule
## Turning people into sources (Liam, 2026-12-24).
##
## Every gang member has a loyalty score. Their family, money and temper wear
## it down, and once they are held so do the charges and the evidence. An
## officer can try to flip anyone who is held (job "flip"); a refusal keeps
## them another week, so the player can try again or charge them. Some never
## flip, more of them the higher the rank.
##  - Facing murder: they give a statement against whoever ordered the hit, or
##    else name their boss's role, and still go to prison.
##  - Facing anything less: they go back to the street as an informant.
## Addict informants are found on a corner (job "find_informant"), know street
## things, and are paid. Officers meet informants to ask about one topic
## (ask_informant) or everything (debrief_informant). They tell the truth.
##
## Every topic a gang member is asked risks the gang finding out. Addicts are
## left alone (Liam, 2026-12-27: only members who turn are killed). Dumb gangs are half as likely
## to. Dumb and lazy gangs have the informant killed (gang_war carries it out,
## leaving evidence like any hit); smart gangs make them disappear.
##
## Events published besides the usual evidence_found, fact_learned,
## place_heard and role_clue_found:
##   custody_extended {person}: a failed flip, held another week
##   outsider_wanted  {gang, rank, result {person}}: city_sim adds someone to the city
##   hit_wanted       {gang, victim, place}: gang_war kills them when it can
##   person_killed    {person}: a smart gang made them disappear
##   informant_lost   {person, how}: "killed" (found out),
##                                   "missing" (found out) or "shot" (by a rival gang)
##
## State section "informants":
##   ties        person id -> {family, money, temper (which entry in the
##               content list), never (0-1)}: the truth behind loyalty
##   informants  person id -> {kind, place, week, status, told [keys of things
##               already said], asked (topics this week)}
##   refused     person id -> true: showed they will never flip
##   exposed     person id -> true: the gang knows, and will act

const JOBS: Array[String] = ["flip", "find_informant", "ask_informant", "debrief_informant"]


func register(ctx: GameContext) -> void:
	ctx.bus.subscribe(&"run_job", func(p: Dictionary):
		if p.job in JOBS:
			p.summary = call("_do_" + p.job, ctx, p))
	ctx.bus.subscribe(&"member_recruited", func(p: Dictionary): _give_ties(ctx, p.person))
	ctx.bus.subscribe(&"week_started", func(_p: Dictionary): _give_missing_ties(ctx))
	ctx.bus.subscribe(&"murder", func(p: Dictionary):
		if InformantQueries.active(ctx, p.victim):
			# a rival's bullet says nothing about being found out
			_lose(ctx, p.victim, "killed" if p.gang == _city(ctx).people[p.victim].gang else "shot"))
	ctx.pipelines.add_filter(&"job_check", id, func(reason: Variant, c: Dictionary): return _check(ctx, reason, c))
	ctx.pipelines.add_filter(&"job_cost", id, func(cost: Variant, c: Dictionary): return _cost(ctx, cost, c))
	# After the week's calls, before gang_war sends anyone out.
	ctx.turns.add_handler(TurnRunner.CITY_ACTS, id, _gangs_notice, 5)


func new_game(ctx: GameContext) -> void:
	var s := state(ctx)
	s.ties = {}
	s.informants = {}
	s.refused = {}
	s.exposed = {}
	_give_missing_ties(ctx)


func _give_missing_ties(ctx: GameContext) -> void:
	var ids: Array = _city(ctx).people.keys()
	ids.sort()
	for person_id: String in ids:
		if not _city(ctx).people[person_id].rank in GangBuilder.CIVILIANS and not InformantQueries.section(ctx).ties.has(person_id):
			_give_ties(ctx, person_id)


func _give_ties(ctx: GameContext, person_id: String) -> void:
	var d := InformantQueries.data()
	var r := rng(ctx)
	# corner kids have no partner or children of their own
	var young: bool = _city(ctx).people[person_id].rank in d.young
	var family: Array = range(d.family.size()).filter(func(i): return not young or not d.family[i].get("needs", "") in ["partner", "kid"])
	InformantQueries.section(ctx).ties[person_id] = {"family": GameRng.pick(family, r),
		"money": r.randi_range(0, d.money.size() - 1), "temper": r.randi_range(0, d.temper.size() - 1), "never": r.randf()}


func _check(ctx: GameContext, reason: Variant, c: Dictionary) -> Variant:
	if reason != "":
		return reason
	match c.job:
		"flip":
			return InformantQueries.check_flip(ctx, c.target)
		"find_informant":
			for p: String in InformantQueries.all_active(ctx):
				var i := InformantQueries.informant(ctx, p)
				if i.kind == "addict" and i.place == c.target:
					return "%s already talks to us there." % _who(ctx, p)
		"ask_informant", "debrief_informant":
			return InformantQueries.check_meet(ctx, c.job, c.target)
	return reason


func _cost(ctx: GameContext, cost: Variant, c: Dictionary) -> Variant:
	if InformantQueries.informant(ctx, InformantQueries.parse(c.target).person).get("kind", "") != "addict":
		return cost
	return int(InformantQueries.data().addict_pay.get(c.job, cost))


# --- Flipping ---------------------------------------------------------------

func _do_flip(ctx: GameContext, p: Dictionary) -> String:
	var who := _who(ctx, p.target)
	var officer: Dictionary = ctx.state.section(&"staff").officers.get(p.officer, {})
	if InformantQueries.never_flips(ctx, p.target):
		InformantQueries.section(ctx).refused[p.target] = true
		ctx.bus.publish(&"custody_extended", {"person": p.target})
		return "%s will never talk. Held another week: charge them or let them go." % who
	if rng(ctx).randf() >= InformantQueries.flip_chance(ctx, p.target, officer):
		ctx.bus.publish(&"custody_extended", {"person": p.target})
		return "%s wouldn't talk. Held another week, so we can try again." % who
	var why: String = InformantQueries.loyalty(ctx, p.target).why
	var opening := "%s flipped. %s" % [who, why + " " if why != "" else ""]
	if "murder" in ChargeRules.charges_for(_k(ctx), p.target):
		return opening + _statement(ctx, p.target, "%s's statement, %s" % [who, p.officer_name])
	InformantQueries.section(ctx).informants[p.target] = {"kind": "gang", "place": "", "week": ctx.state.week,
		"status": "active", "told": [], "asked": 0}
	JobCommands.release(ctx, p.target)
	return opening + "Back on the street, and talking to us."


## Someone facing murder gives up whoever is above them, and is still charged.
func _statement(ctx: GameContext, person_id: String, source: String) -> String:
	var who := _who(ctx, person_id)
	var crimes := ChargeRules.murder_crimes(_k(ctx), person_id)
	var named := ""
	for hit: Dictionary in ctx.state.section(&"gang_war").get("hits", []):
		if hit.enforcer != person_id or not hit.killed or not hit.crime in crimes:
			continue
		var victim: String = _city(ctx).people[hit.victim].name
		ctx.bus.publish(&"evidence_found", {"kind": "ordered_hit", "person": hit.authorised_by, "crime": hit.crime,
			"detail": "%s says they ordered the murder of %s" % [who, victim], "source": source})
		if named != hit.authorised_by:
			_name_role(ctx, hit.authorised_by, "%s says they give the orders" % who, source)
		named = hit.authorised_by
	var said := ""
	if named != "":
		said = "Says %s ordered the hit." % _who(ctx, named)
	else:
		var boss: String = _city(ctx).people[person_id].boss
		if boss != "":
			_name_role(ctx, boss, "%s says who they answer to" % who, source)
			said = "Named %s as the one they answer to." % _who(ctx, boss)
		else:
			said = "Nobody is above them to give up."
	JobCommands.charge(ctx, person_id, true)
	return said + " Charged with murder all the same, and in prison."


## Puts a name to someone and adds a clue to their role, if it's one to confirm.
func _name_role(ctx: GameContext, person_id: String, detail: String, source: String) -> void:
	_name(ctx, person_id, source)
	var rank: String = _city(ctx).people[person_id].rank
	if RolesRules.has_role(rank):
		ctx.bus.publish(&"role_clue_found", {"subject": person_id, "role": rank, "detail": detail, "source": source})


func _name(ctx: GameContext, person_id: String, source: String) -> void:
	if not KnowledgeQueries.knows(_k(ctx), person_id, "street_name"):
		ctx.bus.publish(&"fact_learned", {"person": person_id, "class": "street_name",
			"value": _city(ctx).people[person_id].alias, "source": source})


# --- Informants -------------------------------------------------------------

func _do_find_informant(ctx: GameContext, p: Dictionary) -> String:
	var place: Dictionary = _city(ctx).places[p.target]
	var wanted := {"gang": place.gang, "rank": "addict", "result": {}}
	ctx.bus.publish(&"outsider_wanted", wanted)
	var found: String = wanted.result.get("person", "")
	if found == "":
		p.paid = false
		return "Nobody at %s would talk." % place.name
	_name(ctx, found, "found at %s, %s" % [place.name, p.officer_name])
	InformantQueries.section(ctx).informants[found] = {"kind": "addict", "place": p.target, "week": ctx.state.week,
		"status": "active", "told": [], "asked": 0}
	return "%s buys at %s and will talk for money." % [_who(ctx, found), place.name]


func _do_ask_informant(ctx: GameContext, p: Dictionary) -> String:
	var t := InformantQueries.parse(p.target)
	return _meet(ctx, p, t.person, [t.topic])


func _do_debrief_informant(ctx: GameContext, p: Dictionary) -> String:
	var person: String = InformantQueries.parse(p.target).person
	return _meet(ctx, p, person, InformantQueries.topics(ctx, person).map(func(t): return t.id))


func _meet(ctx: GameContext, p: Dictionary, person_id: String, topics: Array) -> String:
	var who := _who(ctx, person_id)
	var record := InformantQueries.informant(ctx, person_id)
	if _city(ctx).people[person_id].status != "active":
		p.paid = false
		return "%s didn't show." % who
	record.asked = int(record.asked) + topics.size()
	var source := "%s, informant, via %s" % [who, p.officer_name]
	var said := []
	for topic: String in topics:
		var answer: String = call("_tell_" + topic, ctx, person_id, record, source)
		if answer != "":
			said.append(answer)
	return "%s had nothing new." % who if said.is_empty() else "%s says %s." % [who, "; ".join(said)]


## Remembers that an informant has said something, true the first time.
func _first_time(record: Dictionary, key: String) -> bool:
	if key in record.told:
		return false
	record.told.append(key)
	return true


## The next person up their chain whose role is worth knowing.
func _tell_roles(ctx: GameContext, person_id: String, record: Dictionary, source: String) -> String:
	var city := _city(ctx)
	var above: String = city.people[person_id].boss
	for step in int(InformantQueries.data().chain_up):
		if above == "":
			break
		var rank: String = city.people[above].rank
		if city.people[above].status == "active" and _first_time(record, "role/%s/%s" % [above, rank]):
			var role: String = RolesRules.role_name(rank).to_lower()
			_name_role(ctx, above, "%s says this is their %s" % [_who(ctx, person_id), role], source)
			if not RolesRules.has_role(rank):   # corner jobs need no confirming
				ctx.bus.publish(&"fact_learned", {"person": above, "class": "role", "value": role.capitalize(), "source": source})
			return "%s is their %s" % [city.people[above].alias, role]
		above = city.people[above].boss
	return ""


## The stash house their captain's crew uses, or the gang's if they have no captain.
func _tell_stash(ctx: GameContext, person_id: String, record: Dictionary, source: String) -> String:
	var city := _city(ctx)
	var captain := person_id
	while captain != "" and city.people[captain].rank != "captain":
		captain = city.people[captain].boss
	var ids: Array = city.people.keys()
	ids.sort()
	for p: String in ids:
		var keeper: Dictionary = city.people[p]
		if keeper.rank != "stash_runner" or keeper.runs == "" or keeper.gang != city.people[person_id].gang \
				or (captain != "" and keeper.boss != captain):
			continue
		if _first_time(record, "stash/" + keeper.runs):
			var name: String = city.places[keeper.runs].name
			ctx.bus.publish(&"evidence_found", {"kind": "informant_tip", "place": keeper.runs,
				"detail": "%s says the stash is kept here" % _who(ctx, person_id), "source": source})
			return "the stash is at %s" % name
	return ""


## Who pulled the trigger in one of their gang's murders, newest first.
func _tell_murders(ctx: GameContext, person_id: String, record: Dictionary, source: String) -> String:
	var city := _city(ctx)
	var me: Dictionary = city.people[person_id]
	if not me.rank in InformantQueries.data().murder_ranks:
		return ""
	var hits: Array = ctx.state.section(&"gang_war").get("hits", []).duplicate()
	hits.reverse()
	for hit: Dictionary in hits:
		if hit.gang != me.gang or not hit.killed or hit.enforcer == person_id or not _first_time(record, "murder/" + hit.crime):
			continue
		var victim: String = city.people[hit.victim].name
		_name(ctx, hit.enforcer, source)
		ctx.bus.publish(&"evidence_found", {"kind": "witness", "person": hit.enforcer, "crime": hit.crime,
			"detail": "%s says they killed %s" % [_who(ctx, person_id), victim], "source": source})
		return "%s killed %s" % [city.people[hit.enforcer].alias, victim]
	return ""


## Someone who works the addict's corner.
func _tell_dealers(ctx: GameContext, _person_id: String, record: Dictionary, source: String) -> String:
	var city := _city(ctx)
	var place: String = record.place
	for role in ["money_taker", "runner", "corner_boss", "lookout"]:
		for p: String in CityQueries.on_corner(city, place, role):
			if city.people[p].status == "active" and _first_time(record, "dealer/" + p):
				_name(ctx, p, source)
				ctx.bus.publish(&"evidence_found", {"kind": "tip", "place": place,
					"detail": "%s works here" % city.people[p].alias, "source": source})
				return "%s works %s" % [city.people[p].alias, city.places[place].name]
	return ""


## Another corner the same gang sells on.
func _tell_corners(ctx: GameContext, person_id: String, record: Dictionary, source: String) -> String:
	var city := _city(ctx)
	var gang: String = city.places[record.place].gang
	var ids: Array = city.places.keys()
	ids.sort()
	for place_id: String in ids:
		var place: Dictionary = city.places[place_id]
		if place.kind == "corner" and place.gang == gang and not _k(ctx).places.has(place_id) and _first_time(record, "corner/" + place_id):
			ctx.bus.publish(&"evidence_found", {"kind": "tip", "place": place_id,
				"detail": "%s buys here too" % _who(ctx, person_id), "source": source})
			return "the same crew sells at %s" % place.name
	return ""


## The lieutenant over the addict's corner.
func _tell_boss(ctx: GameContext, person_id: String, record: Dictionary, source: String) -> String:
	var city := _city(ctx)
	for cb: String in CityQueries.on_corner(city, record.place, "corner_boss"):
		var lt: String = city.people[cb].boss
		if city.people[cb].status == "active" and lt != "" and _first_time(record, "boss/" + lt):
			_name_role(ctx, lt, "%s says they run %s" % [_who(ctx, person_id), city.places[record.place].name], source)
			return "%s runs that corner" % city.people[lt].alias
	return ""


# --- The gang finds out -----------------------------------------------------

func _gangs_notice(ctx: GameContext) -> void:
	var city := _city(ctx)
	var d := InformantQueries.data()
	var s := InformantQueries.section(ctx)
	for person_id: String in InformantQueries.all_active(ctx):
		var record: Dictionary = s.informants[person_id]
		if record.kind == "addict":
			record.asked = 0
			if s.exposed.erase(person_id):   # a save from when gangs went after addicts
				ctx.bus.publish(&"hit_called_off", {"victim": person_id})
			continue
		var person: Dictionary = city.people[person_id]
		var style := CityQueries.comms_style(city, person.gang, ctx.state.week)
		var asked := int(record.asked)
		record.asked = 0
		if asked > 0 and not s.exposed.has(person_id):
			var chance := float(d.found_out_per_topic) * float(d.found_out_style[style])
			if rng(ctx).randf() < 1.0 - pow(1.0 - chance, asked):
				s.exposed[person_id] = true
		if not s.exposed.has(person_id) or person.status != "active":
			continue
		if style == "smart":
			ctx.bus.publish(&"person_killed", {"person": person_id})
			_lose(ctx, person_id, "missing")
		else:
			var place := _haunt(city, person_id, record)
			if place != "":   # a gang with no corners left has nowhere to do it
				ctx.bus.publish(&"hit_wanted", {"gang": person.gang, "victim": person_id, "place": place})


func _lose(ctx: GameContext, person_id: String, how: String) -> void:
	InformantQueries.informant(ctx, person_id).status = how
	InformantQueries.section(ctx).exposed.erase(person_id)
	ctx.bus.publish(&"informant_lost", {"person": person_id, "how": how})


## A corner to find them on: their own, else one of their gang's.
func _haunt(city: Dictionary, person_id: String, record: Dictionary) -> String:
	var person: Dictionary = city.people[person_id]
	for place_id: String in [record.place, person.works, person.runs]:
		if place_id != "" and city.places[place_id].kind == "corner":
			return place_id
	var ids: Array = city.places.keys()
	ids.sort()
	for place_id: String in ids:
		if city.places[place_id].kind == "corner" and city.places[place_id].gang == person.gang:
			return place_id
	return ""


func _who(ctx: GameContext, person_id: String) -> String:
	return KnowledgeQueries.display_name(_k(ctx), person_id)


func _k(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"knowledge")


func _city(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"city_sim")
