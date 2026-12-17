extends GameModule
## The city simulation. Holds the truth about the gangs (people, roles,
## places, phones) and generates their phone calls each week. One gang is the
## player's target; the others share the city with it.
## The player never sees this state directly: other modules (jobs, wiretap)
## turn it into what the player learns.
##
## State section "city_sim":
##   gang            the target gang: {id, name, discipline}
##   gangs           every gang: id -> {name, discipline, rank_value, bail_threshold}
##   people          id -> {gang, name, alias, rank, boss, runs, works, voice, smarts, home, car, phone, status}
##                   rank is the person's role (see GangBuilder).
##                   runs: the place a corner boss or stash runner is in charge of.
##                   works: the corner a money taker, runner or lookout works.
##                   status: active, in_custody or jailed. Only active people make calls.
##   places          id -> {gang, kind, name, watchable}
##   starting_intel  {gang_name, places, people}: what narcotics hands over at the start
##   calls           every call so far (see CallGenerator)

const SETUP_PATH := "res://content/city/setup.json"
const TOPICS_PATH := "res://content/city/call_topics.json"
const GANGS_DIR := "res://content/gangs"

var _topics: Dictionary = {}


func register(ctx: GameContext) -> void:
	_topics = Content.load_json(TOPICS_PATH)
	ctx.turns.add_handler(TurnRunner.CITY_ACTS, id, _on_city_acts)
	ctx.bus.subscribe(&"person_arrested", func(p: Dictionary): _set_status(ctx, p.person, "in_custody"))
	ctx.bus.subscribe(&"suspect_released", func(p: Dictionary): _set_status(ctx, p.person, "active"))
	ctx.bus.subscribe(&"suspect_charged", func(p: Dictionary): _on_charged(ctx, p.person))


func new_game(ctx: GameContext) -> void:
	var setup: Dictionary = Content.load_json(SETUP_PATH)
	var s := state(ctx)
	s.gangs = {}
	s.people = {}
	s.places = {}
	var used := {}
	var used_phones := {}
	for gang_id: String in [setup.target_gang] + Array(setup.get("other_gangs", [])):
		var gang: Dictionary = Content.load_json("%s/%s.json" % [GANGS_DIR, gang_id])
		s.gangs[gang.id] = {"name": gang.name, "discipline": gang.discipline,
			"rank_value": gang.get("rank_value", {}).duplicate(), "bail_threshold": gang.get("bail_threshold", 0)}
		var built := GangBuilder.build(gang, rng(ctx), used)
		s.places.merge(built.places)
		var ids: Array = built.people.keys()
		ids.sort()
		for person_id: String in ids:
			var entry: Dictionary = built.people[person_id]
			entry.phone = _new_phone(rng(ctx), used_phones)
			entry.status = "active"
			s.people[person_id] = entry
		if gang_id == setup.target_gang:
			s.gang = {"id": gang.id, "name": gang.name, "discipline": gang.discipline}
			s.starting_intel = built.starting_intel
	s.calls = []
	s.next_call = 1


func _on_city_acts(ctx: GameContext) -> void:
	var s := state(ctx)
	_fill_empty_corners(ctx, s)
	var calls := CallGenerator.generate_week(s, _topics, ctx.state.week, rng(ctx))
	s.calls.append_array(calls)
	ctx.bus.publish(&"city_calls_made", {"week": ctx.state.week, "calls": calls})


## Fills posts left empty by jail. A jailed lieutenant is replaced by their
## smartest active corner boss; a corner with no corner boss is taken over by
## its smartest active worker. With nobody left, a corner goes quiet. People
## in custody keep their posts. The gang is a finite list; nobody new is
## recruited yet.
func _fill_empty_corners(ctx: GameContext, s: Dictionary) -> void:
	var ids: Array = s.people.keys()
	ids.sort()
	for lt_id: String in ids:
		var lt: Dictionary = s.people[lt_id]
		if lt.rank != "lieutenant" or lt.status != "jailed":
			continue
		var best := _smartest(s, ids, func(p): return s.people[p].boss == lt_id and s.people[p].rank == "corner_boss")
		if best == "":
			continue
		var promoted: Dictionary = s.people[best]
		var corner: String = promoted.runs
		promoted.rank = "lieutenant"
		promoted.runs = ""
		promoted.boss = lt.boss
		for p: String in ids:
			if s.people[p].boss == lt_id:
				s.people[p].boss = best
		ctx.bus.publish(&"member_promoted", {"person": best, "replaces": lt_id, "place": corner})

	var place_ids: Array = s.places.keys()
	place_ids.sort()
	for place_id: String in place_ids:
		if s.places[place_id].kind != "corner":
			continue
		var old_boss := ""
		for p: String in ids:
			if s.people[p].runs == place_id:
				old_boss = p
		if old_boss != "" and s.people[old_boss].status != "jailed":
			continue
		var best := _smartest(s, ids, func(p): return s.people[p].works == place_id)
		if best == "":
			continue
		var promoted: Dictionary = s.people[best]
		var above: String = promoted.boss
		var lt_id: String = s.people[above].boss if s.people[above].rank == "corner_boss" else above
		promoted.rank = "corner_boss"
		promoted.runs = place_id
		promoted.works = ""
		promoted.boss = lt_id
		if old_boss != "":
			s.people[old_boss].runs = ""
		for p: String in ids:
			if s.people[p].works == place_id:
				s.people[p].boss = best
		ctx.bus.publish(&"member_promoted", {"person": best, "replaces": old_boss, "place": place_id})


func _smartest(s: Dictionary, ids: Array, fits: Callable) -> String:
	var best := ""
	for p: String in ids:
		if s.people[p].status == "active" and fits.call(p) and (best == "" or s.people[p].smarts > s.people[best].smarts):
			best = p
	return best


## The gang bails a charged member it values; anyone else stays in jail.
func _on_charged(ctx: GameContext, person_id: String) -> void:
	var s := state(ctx)
	var gang: Dictionary = s.gangs[s.people[person_id].gang]
	var value: float = gang.rank_value.get(s.people[person_id].rank, 0)
	if value >= gang.bail_threshold:
		_set_status(ctx, person_id, "active")
		ctx.bus.publish(&"suspect_bailed", {"person": person_id})
	else:
		_set_status(ctx, person_id, "jailed")
		ctx.bus.publish(&"suspect_jailed", {"person": person_id})


func _set_status(ctx: GameContext, person_id: String, status: String) -> void:
	state(ctx).people[person_id].status = status


func _new_phone(r: RandomNumberGenerator, used: Dictionary) -> String:
	var phone := ""
	while phone == "" or used.has(phone):
		phone = "555-%04d" % r.randi_range(0, 9999)
	used[phone] = true
	return phone
