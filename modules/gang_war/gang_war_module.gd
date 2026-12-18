extends GameModule
## Wars between gangs. Switch this module off and the gangs live side by side.
##
## Rules (Liam, 2026-12-17; values in content/city/setup.json and the gang files):
## - The gangs listed in setup.json "wars" start the game at war.
## - Each week each side's leader or right hand (if either is free) may
##   authorise hits: one if a roll beats the leader's aggression, and another
##   if a roll beats their recklessness.
## - Enforcers carry out hits on people working the rival corner their gang is
##   trying to take over. A hit kills its target at hit_chance.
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
##   shooting  {crime, gang, shooter, victim, place, week, killed}: every hit
##   murder    {crime, victim, place, week}: hits that kill
##
## State section "gang_war":
##   wars    [{sides [a, b], active, start_corners {gang -> n}, targets {gang -> place}, loser, ended_week}]
##   hits    [{crime, week, gang, enforcer, victim, place, killed}]

const SETUP_PATH := "res://content/city/setup.json"
const MAX_CORNERS_PER_LIEUTENANT := 3

var _setup: Dictionary = {}


func register(ctx: GameContext) -> void:
	_setup = Content.load_json(SETUP_PATH)
	# After city_sim has made the week's calls.
	ctx.turns.add_handler(TurnRunner.CITY_ACTS, id, _on_city_acts, 10)


func new_game(ctx: GameContext) -> void:
	var s := state(ctx)
	var city := _city(ctx)
	s.wars = []
	s.hits = []
	for pair: Array in _setup.get("wars", []):
		var start := {}
		for g: String in pair:
			start[g] = _corners_held(city, g).size()
		s.wars.append({"sides": pair.duplicate(), "active": true, "start_corners": start,
			"targets": {}, "loser": "", "ended_week": 0})


func _on_city_acts(ctx: GameContext) -> void:
	for war: Dictionary in state(ctx).wars:
		if not war.active:
			continue
		for i in 2:
			_attack(ctx, war, war.sides[i], war.sides[1 - i])
		_check_give_up(ctx, war)


func _attack(ctx: GameContext, war: Dictionary, gang_id: String, rival: String) -> void:
	var city := _city(ctx)
	var gang: Dictionary = city.gangs[gang_id]
	var r := rng(ctx)
	if not _can_authorise(city, gang_id):
		return
	var hits := (1 if r.randf() < gang.aggression else 0) + (1 if r.randf() < gang.recklessness else 0)
	var target := _target_corner(city, war, gang_id, rival)
	if target == "":
		return
	for i in hits:
		var enforcers := _active(city, CityQueries.people_with_rank(city, "enforcer", gang_id))
		var victims := _people_on(city, target)
		if enforcers.is_empty() or victims.is_empty():
			break
		var enforcer: String = enforcers[r.randi_range(0, enforcers.size() - 1)]
		var victim: String = victims[r.randi_range(0, victims.size() - 1)]
		var killed := r.randf() < float(_setup.get("hit_chance", 0.5))
		var crime := "crime_%d" % (state(ctx).hits.size() + 1)
		state(ctx).hits.append({"crime": crime, "week": ctx.state.week, "gang": gang_id, "enforcer": enforcer,
			"victim": victim, "place": target, "killed": killed})
		ctx.bus.publish(&"shooting", {"crime": crime, "gang": gang_id, "shooter": enforcer, "victim": victim,
			"place": target, "week": ctx.state.week, "killed": killed})
		if killed:
			ctx.bus.publish(&"person_killed", {"person": victim})
			ctx.bus.publish(&"murder", {"crime": crime, "victim": victim, "place": target, "week": ctx.state.week})
	if _people_on(city, target).is_empty() and _nobody_can_fill(city, target):
		_take_corner(ctx, gang_id, target)
		war.targets.erase(gang_id)
	_hire_muscle(ctx, gang_id)


func _can_authorise(city: Dictionary, gang_id: String) -> bool:
	for role in ["leader", "right_hand"]:
		if not _active(city, CityQueries.people_with_rank(city, role, gang_id)).is_empty():
			return true
	return false


## The rival corner this gang is going after: kept until taken, otherwise the
## rival corner with the fewest people on it.
func _target_corner(city: Dictionary, war: Dictionary, gang_id: String, rival: String) -> String:
	var current: String = war.targets.get(gang_id, "")
	if current != "" and city.places[current].gang == rival:
		return current
	var best := ""
	for place_id: String in _corners_held(city, rival):
		if best == "" or _people_on(city, place_id).size() < _people_on(city, best).size():
			best = place_id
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
