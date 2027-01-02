extends GameModule
## Wars between gangs. Switch this module off and the gangs live side by side.
##
## Rules (Liam, 2026-12-17, hit rules 2026-12-20; values in
## content/city/setup.json "hits" and the gang files):
## - The gangs listed in setup.json "wars" start the game at war.
## - Each week each side may order one hit, if its leader or right hand is
##   free, it has an enforcer who isn't lying low, and it can pay hit_cost.
##   The chance (HitOdds.chance) starts from base_chance, scaled up by the
##   leader's aggression and recklessness; it rises by retaliation_bonus for a
##   few weeks after one of its own people is shot, so murders come in
##   clusters; and it drops while the gang lies low: after its own murders
##   (police activity), after arrests of its people (heat), and while it is
##   cautious after a raid. Aim: about 1-3 murders a month across the city.
## - The enforcer who carried out a hit lies low for enforcer_rest_weeks.
## - Enforcers carry out hits on people working the rival corner their gang is
##   trying to take over: the one nearest its own (CityMap). A hit kills its
##   target at hit_chance.
## - A corner with nobody left on it is taken over. The attacker staffs it
##   with a new crew if it can pay, under a lieutenant with room (up to 3
##   corners); otherwise the corner stays quiet.
## - An aggressive leader with money replaces lost enforcers, up to the
##   gang's structure limit (no extra muscle for now). Income and weekly
##   costs belong to city_sim.
## - A side that has lost give_up_corner_loss of its starting corners gives up
##   and the war ends. (To be made more detailed later.)
##
## The sim's truth lives in city_sim; this module asks it for changes with
## events (person_killed, corner_taken, recruit_corner_crew, recruit_enforcer)
## and publishes for the rest of the game:
##   shooting     {crime, gang, shooter, authorised_by, victim, place, week, day, minute, killed}: every hit
##   murder       {crime, gang, victim, place, week, day, minute}: hits that kill (gang: the killers')
##   gang_action  hit_ordered (who authorised it -> the enforcer, before the hit)
##                and hit_done (enforcer -> who authorised it, after a kill), so
##                the gang can talk about it in its own style
##
## State section "gang_war":
##   wars    [{sides [a, b], active, start_corners {gang -> n}, targets {gang -> place}, loser, ended_week}]
##   hits    [{crime, week, day, minute, gang, victim_gang, enforcer, authorised_by, victim, place, killed}]
##   arrests [{week, gang}]: the gang's people arrested (heat)
##   resting enforcer -> last week they lie low
##   wanted  person id -> {gang, place}: someone a gang wants dead for its own
##           reasons (hit_wanted, an informant it found out about or a
##           witness; hit_called_off {victim} ends it). Done as soon
##           as it has someone to order it, a free enforcer and the money.

const SETUP_PATH := "res://content/city/setup.json"
const MAX_CORNERS_PER_LIEUTENANT := 3

var _setup: Dictionary = {}


func register(ctx: GameContext) -> void:
	_setup = Content.load_json(SETUP_PATH)
	# After city_sim has made the week's calls.
	ctx.turns.add_handler(TurnRunner.CITY_ACTS, id, _on_city_acts, 10)
	ctx.bus.subscribe(&"hit_wanted", func(p: Dictionary): state(ctx).get_or_add("wanted", {})[p.victim] = {"gang": p.gang, "place": p.place})
	ctx.bus.subscribe(&"hit_called_off", func(p: Dictionary): state(ctx).get_or_add("wanted", {}).erase(p.victim))
	ctx.bus.subscribe(&"person_arrested", func(p: Dictionary): _on_arrested(ctx, p))


func new_game(ctx: GameContext) -> void:
	var s := state(ctx)
	var city := _city(ctx)
	s.wars = []
	s.hits = []
	s.arrests = []
	s.resting = {}
	s.wanted = {}
	for pair: Array in _setup.get("wars", []):
		var start := {}
		for g: String in pair:
			start[g] = _corners_held(city, g).size()
		s.wars.append({"sides": pair.duplicate(), "active": true, "start_corners": start,
			"targets": {}, "loser": "", "ended_week": 0})


func _on_city_acts(ctx: GameContext) -> void:
	_kill_wanted(ctx)
	for war: Dictionary in state(ctx).wars:
		if not war.active:
			continue
		for i in 2:
			_attack(ctx, war, war.sides[i], war.sides[1 - i])
		_check_give_up(ctx, war)


func _on_arrested(ctx: GameContext, p: Dictionary) -> void:
	var person: Dictionary = _city(ctx).people.get(p.person, {})
	if not person.is_empty():
		state(ctx).get_or_add("arrests", []).append({"week": ctx.state.week, "gang": person.gang})


func _rules() -> Dictionary:
	return _setup.get("hits", {})


func _attack(ctx: GameContext, war: Dictionary, gang_id: String, rival: String) -> void:
	var city := _city(ctx)
	var gang: Dictionary = city.gangs[gang_id]
	var r := rng(ctx)
	var rules := _rules()
	var boss := _authoriser(city, gang_id)
	var target := _target_corner(city, war, gang_id, rival)
	var enforcers := _free_enforcers(ctx, gang_id)
	var cost := int(rules.get("hit_cost", 0))
	var victims := _people_on(city, target) if target != "" else []
	var able: bool = boss != "" and not enforcers.is_empty() and not victims.is_empty() and gang.money >= cost
	if able and r.randf() < HitOdds.chance(rules, gang, _pressure(ctx, gang_id)):
		var enforcer: String = GameRng.pick(enforcers, r)
		var victim: String = GameRng.pick(victims, r)
		_hit(ctx, gang_id, rival, boss, enforcer, victim, target, r)
		if cost > 0:
			ctx.bus.publish(&"gang_paid", {"gang": gang_id, "kind": "hit", "amount": cost})
		state(ctx).get_or_add("resting", {})[enforcer] = ctx.state.week + int(rules.get("enforcer_rest_weeks", 0))
	if target != "" and _people_on(city, target).is_empty() and _nobody_can_fill(city, target):
		_take_corner(ctx, gang_id, target)
		war.targets.erase(gang_id)
	_hire_muscle(ctx, gang_id)


func _hit(ctx: GameContext, gang_id: String, rival: String, boss: String, enforcer: String, victim: String,
		target: String, r: RandomNumberGenerator, certain := false) -> void:
	var killed := certain or r.randf() < float(_setup.get("hit_chance", 0.5))
	var crime := "crime_%d" % (state(ctx).hits.size() + 1)
	var when := {"week": ctx.state.week, "day": r.randi_range(1, 7), "minute": r.randi_range(0, 1439)}
	state(ctx).hits.append({"crime": crime, "gang": gang_id, "victim_gang": rival, "enforcer": enforcer,
		"authorised_by": boss, "victim": victim, "place": target, "killed": killed}.merged(when))
	var action := {"gang": gang_id, "place": target, "crime": crime}.merged(when)
	ctx.bus.publish(&"gang_action", {"kind": "hit_ordered", "from": boss, "to": enforcer}.merged(action))
	ctx.bus.publish(&"shooting", {"crime": crime, "gang": gang_id, "shooter": enforcer, "authorised_by": boss,
		"victim": victim, "place": target, "killed": killed}.merged(when))
	if killed:
		ctx.bus.publish(&"person_killed", {"person": victim})
		ctx.bus.publish(&"murder", {"crime": crime, "gang": gang_id, "victim": victim, "place": target}.merged(when))
		ctx.bus.publish(&"gang_action", {"kind": "hit_done", "from": enforcer, "to": boss}.merged(action))


func _kill_wanted(ctx: GameContext) -> void:
	var city := _city(ctx)
	var wanted: Dictionary = state(ctx).get_or_add("wanted", {})
	var cost := int(_rules().get("hit_cost", 0))
	var ids: Array = wanted.keys()
	ids.sort()
	for victim: String in ids:
		var w: Dictionary = wanted[victim]
		if city.people[victim].status in ["dead", "jailed"]:
			wanted.erase(victim)
			continue
		var boss := _authoriser(city, w.gang)
		var enforcers := _free_enforcers(ctx, w.gang).filter(func(e): return e != victim)
		if city.people[victim].status != "active" or boss in ["", victim] or enforcers.is_empty() or city.gangs[w.gang].money < cost:
			continue
		var r := rng(ctx)
		var enforcer: String = GameRng.pick(enforcers, r)
		_hit(ctx, w.gang, "", boss, enforcer, victim, w.place, r, true)
		ctx.bus.publish(&"gang_paid", {"gang": w.gang, "kind": "hit", "amount": cost})
		state(ctx).get_or_add("resting", {})[enforcer] = ctx.state.week + int(_rules().get("enforcer_rest_weeks", 0))
		wanted.erase(victim)


## What a gang weighs this week before ordering a hit (see HitOdds.chance).
func _pressure(ctx: GameContext, gang_id: String) -> Dictionary:
	var s := state(ctx)
	var rules := _rules()
	var week: int = ctx.state.week
	var shot := false
	var own_murders := 0
	for h: Dictionary in s.hits:
		var ago := week - int(h.week)
		if h.get("victim_gang", "") == gang_id and ago < int(rules.get("retaliation_weeks", 0)):
			shot = true
		if h.gang == gang_id and h.killed and ago < int(rules.get("murder_lay_low_weeks", 0)):
			own_murders += 1
	var arrests := 0
	for a: Dictionary in s.get("arrests", []):
		if a.gang == gang_id and week - int(a.week) < int(rules.get("arrest_heat_weeks", 0)):
			arrests += 1
	var cautious := week <= int(_city(ctx).gangs[gang_id].get("cautious_until", 0))
	return {"shot_at": shot, "own_murders": own_murders, "arrests": arrests, "cautious": cautious}


## Active enforcers not lying low after a hit.
func _free_enforcers(ctx: GameContext, gang_id: String) -> Array:
	var resting: Dictionary = state(ctx).get("resting", {})
	return _active(_city(ctx), CityQueries.people_with_rank(_city(ctx), "enforcer", gang_id)).filter(
		func(e): return int(resting.get(e, 0)) < ctx.state.week)


## Who authorises hits: the right hand if free, otherwise the leader, or "".
func _authoriser(city: Dictionary, gang_id: String) -> String:
	for role in ["right_hand", "leader"]:
		var free := _active(city, CityQueries.people_with_rank(city, role, gang_id))
		if not free.is_empty():
			return free[0]
	return ""


## The rival corner this gang is going after: kept until taken, otherwise the
## one nearest the gang's own corners (Liam, 2026-12-27: distance decides who
## holds what and where the murders are). Corners about as near as each other,
## in steps of "distance_step", go by who has the fewest people on them.
func _target_corner(city: Dictionary, war: Dictionary, gang_id: String, rival: String) -> String:
	var current: String = war.targets.get(gang_id, "")
	if current != "" and city.places[current].gang == rival:
		return current
	var held := _corners_held(city, gang_id).map(func(p): return city.places[p].name)
	var step := float(_setup.get("distance_step", 60))
	var best := ""
	var best_rank := []
	for place_id: String in _corners_held(city, rival):
		var gaps := held.map(func(h): return CityMap.distance(city.places[place_id].name, h))
		var gap: float = gaps.min() if not gaps.is_empty() else 0.0
		var rank := [floorf(gap / step), _people_on(city, place_id).size()]
		if best == "" or rank < best_rank:
			best = place_id
			best_rank = rank
	war.targets[gang_id] = best
	return best


func _take_corner(ctx: GameContext, gang_id: String, place_id: String) -> void:
	var city := _city(ctx)
	ctx.bus.publish(&"corner_taken", {"place": place_id, "gang": gang_id})
	var lieutenant := ""
	for lt in _active(city, CityQueries.people_with_rank(city, "lieutenant", gang_id)):
		var n := CityQueries.corners_of(city, lt).size()
		if n < MAX_CORNERS_PER_LIEUTENANT and (lieutenant == "" or n < CityQueries.corners_of(city, lieutenant).size()):
			lieutenant = lt
	if lieutenant != "":
		ctx.bus.publish(&"recruit_corner_crew", {"gang": gang_id, "place": place_id, "lieutenant": lieutenant})


func _hire_muscle(ctx: GameContext, gang_id: String) -> void:
	var city := _city(ctx)
	var gang: Dictionary = city.gangs[gang_id]
	var limit: int = gang.max_enforcers
	var have := _active(city, CityQueries.people_with_rank(city, "enforcer", gang_id)).size()
	if have < limit and gang.money >= gang.enforcer_cost and rng(ctx).randf() < gang.aggression:
		ctx.bus.publish(&"recruit_enforcer", {"gang": gang_id})


func _check_give_up(ctx: GameContext, war: Dictionary) -> void:
	var city := _city(ctx)
	for g: String in war.sides:
		var start: int = war.start_corners[g]
		var lost := start - _corners_held(city, g).size()
		if start > 0 and lost >= float(_setup.get("give_up_corner_loss", 0.4)) * start:
			war.active = false
			war.loser = g
			war.ended_week = ctx.state.week
			ctx.bus.publish(&"war_ended", {"sides": war.sides, "loser": g, "week": ctx.state.week})
			return


func _corners_held(city: Dictionary, gang_id: String) -> Array:
	var out := []
	for place_id: String in city.places:
		if city.places[place_id].kind == "corner" and city.places[place_id].gang == gang_id:
			out.append(place_id)
	out.sort()
	return out


## Active people posted on a corner.
func _people_on(city: Dictionary, place_id: String) -> Array:
	var out := []
	for p: String in city.people:
		var person: Dictionary = city.people[p]
		if person.status == "active" and (person.runs == place_id or person.works == place_id):
			out.append(p)
	out.sort()
	return out


## True when nobody posted there is merely in custody (and might come back).
func _nobody_can_fill(city: Dictionary, place_id: String) -> bool:
	for p: String in city.people:
		var person: Dictionary = city.people[p]
		if (person.runs == place_id or person.works == place_id) and person.status == "in_custody":
			return false
	return true


func _active(city: Dictionary, ids: Array) -> Array:
	return ids.filter(func(p): return city.people[p].status == "active")


func _city(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"city_sim")
