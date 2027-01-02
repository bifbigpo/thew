extends GameModule
## The city simulation. Holds the truth about the gangs (people, roles,
## places, phones) and generates their phone calls each week. One gang is the
## player's target; the others share the city with it.
## The player never sees this state directly: other modules (jobs, wiretap)
## turn it into what the player learns.
##
## State section "city_sim":
##   gang            the target gang: {id, name, discipline}
##   gangs           every gang: id -> {name, discipline, rank_value, bail_threshold,
##                   aggression, recklessness, money, income_per_corner,
##                   recruit_cost, enforcer_cost, max_enforcers, weekly_costs}
##   gangs[].comms_style  smart, lazy or dumb: how the gang talks about what it does
##   gangs[].cautious_until  after a raid the gang talks one step more carefully
##                   (dumb -> lazy -> smart) until this week
##   spending        [{week, gang, kind, amount}]: every payment a gang makes.
##                   Kept so spending can later leave evidence for the player.
##   people          id -> {gang, name, alias, rank, boss, runs, works, voice, smarts, home, car, phone, status}
##                   rank is the person's role (see GangBuilder).
##                   runs: the place a corner boss or stash runner is in charge of.
##                   works: the corner a money taker, runner or lookout works.
##                   status: active, in_custody, jailed or dead. Only active people make calls.
##   places          id -> {gang, kind, name, watchable}
##   starting_intel  {gang_name, places, people}: what narcotics hands over at the start
##   calls           every call so far (see CallGenerator)
##
## Other modules report what a gang really does with
##   gang_action {kind, gang, from, to, week, day, minute, place?, crime?}
## and the gang decides how to talk about it: a call worded from
## content/city/lingo.json in the gang's comms_style, or no call at all.
## gang_paid {gang, kind, amount} takes money from a gang (e.g. a hit's cost)
## and logs it in spending.
## outsider_wanted {gang, rank, result, id?, person?} adds someone who isn't in a
## gang (GangBuilder.CIVILIANS); result.person is their id. Given an id and a
## person {name, voice, home ("" for a new address)}, they are added as asked.
## call_wanted {call} adds a call other modules worded: a call as from
## CallGenerator without id, week or phones, with the lines said in script.

const SETUP_PATH := "res://content/city/setup.json"
const TOPICS_PATH := "res://content/city/call_topics.json"
const LINGO_PATH := "res://content/city/lingo.json"
const GANGS_DIR := "res://content/gangs"
## Statuses that leave a post empty.
const GONE: Array[String] = ["jailed", "dead"]

var _topics: Dictionary = {}
var _lingo: Dictionary = {}
var _on_phone: Array = []   # who was active when the week's city phase began, so someone killed in it still used their phone


func register(ctx: GameContext) -> void:
	_topics = Content.load_json(TOPICS_PATH)
	_lingo = Content.load_json(LINGO_PATH)
	ctx.bus.subscribe(&"gang_action", func(p: Dictionary): _on_gang_action(ctx, p))
	ctx.bus.subscribe(&"stash_raided", func(p: Dictionary): _on_stash_raided(ctx, p))
	ctx.turns.add_handler(TurnRunner.CITY_ACTS, id, _on_city_acts)
	# After every module that makes calls of its own, to top the week up around them.
	ctx.turns.add_handler(TurnRunner.CITY_ACTS, id, _make_routine_calls, 30)
	ctx.bus.subscribe(&"person_arrested", func(p: Dictionary): _set_status(ctx, p.person, "in_custody"))
	ctx.bus.subscribe(&"suspect_released", func(p: Dictionary): _set_status(ctx, p.person, "active"))
	ctx.bus.subscribe(&"suspect_charged", func(p: Dictionary): _on_charged(ctx, p.person, p.get("no_bail", false)))
	# Changes other modules (such as gang_war) ask the sim to make.
	ctx.bus.subscribe(&"person_killed", func(p: Dictionary): _set_status(ctx, p.person, "dead"))
	ctx.bus.subscribe(&"corner_taken", func(p: Dictionary): _on_corner_taken(ctx, p))
	ctx.bus.subscribe(&"gang_paid", func(p: Dictionary): _pay(ctx, state(ctx), p.gang, p.kind, int(p.amount)))
	ctx.bus.subscribe(&"recruit_enforcer", func(p: Dictionary): _recruit(ctx, p.gang, "enforcer", _leader_of(ctx, p.gang), ""))
	ctx.bus.subscribe(&"outsider_wanted", func(p: Dictionary): p.result.person = _add_outsider(ctx, p))
	ctx.bus.subscribe(&"call_wanted", func(p: Dictionary): _add_call(ctx, p.call))
	ctx.bus.subscribe(&"recruit_corner_crew", func(p: Dictionary): _recruit_crew(ctx, p.gang, p.place, p.lieutenant))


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
		var leader: Dictionary = gang.get("leader", {})
		s.gangs[gang.id] = {"name": gang.name, "discipline": gang.discipline,
			"rank_value": gang.get("rank_value", {}).duplicate(), "bail_threshold": gang.get("bail_threshold", 0),
			"aggression": leader.get("aggression", 0.0), "recklessness": leader.get("recklessness", 0.0),
			"money": int(gang.get("money", 0)), "income_per_corner": int(gang.get("income_per_corner", 0)),
			"recruit_cost": int(gang.get("recruit_cost", 0)), "enforcer_cost": int(gang.get("enforcer_cost", 0)),
			"max_enforcers": int(gang.structure.enforcers[1]), "prefix": gang.get("id_prefix", ""),
			"weekly_costs": gang.get("weekly_costs", {}).duplicate(true),
			"comms_style": gang.get("comms_style", "lazy"), "cautious_until": 0}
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
	s.next_recruit = 1
	s.spending = []


func _on_city_acts(ctx: GameContext) -> void:
	var s := state(ctx)
	_fill_empty_corners(ctx, s)
	_on_phone = CallGenerator.active_ids(s)
	_run_economy(ctx, s)


func _make_routine_calls(ctx: GameContext) -> void:
	var s := state(ctx)
	var calls := CallGenerator.generate_week(s, _topics, ctx.state.week, rng(ctx), _on_phone)
	s.calls.append_array(calls)
	ctx.bus.publish(&"city_calls_made", {"week": ctx.state.week, "calls": calls})


## Fills posts left empty by jail or death. A jailed lieutenant is replaced by their
## smartest active corner boss; a corner with no corner boss is taken over by
## its smartest active worker. With nobody left, a corner goes quiet. People
## in custody keep their posts. The gang is a finite list; nobody new is
## recruited yet.
func _fill_empty_corners(ctx: GameContext, s: Dictionary) -> void:
	var ids: Array = s.people.keys()
	ids.sort()
	for lt_id: String in ids:
		var lt: Dictionary = s.people[lt_id]
		if lt.rank != "lieutenant" or not lt.status in GONE:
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
		if old_boss != "" and not s.people[old_boss].status in GONE:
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


## Each gang earns from its working corners and pays its weekly costs.
## Money can go below zero; debt has no effect yet.
func _run_economy(ctx: GameContext, s: Dictionary) -> void:
	for gang_id: String in s.gangs:
		var gang: Dictionary = s.gangs[gang_id]
		var costs: Dictionary = gang.weekly_costs
		var corners := 0
		for place_id: String in s.places:
			var place: Dictionary = s.places[place_id]
			if place.kind == "corner" and place.gang == gang_id and _corner_working(s, place_id):
				corners += 1
		gang.money += corners * gang.income_per_corner
		var wages := 0
		var lawyers := 0
		var cars := 0
		for p: String in s.people:
			var person: Dictionary = s.people[p]
			if person.gang != gang_id:
				continue
			if person.status == "active":
				wages += int(costs.get("wages", {}).get(person.rank, 0))
				if person.car != "":
					cars += int(costs.get("car_upkeep", 0))
			elif person.status in ["in_custody", "jailed"]:
				lawyers += int(costs.get("lawyer_per_locked_up", 0))
		_pay(ctx, s, gang_id, "wages", wages)
		_pay(ctx, s, gang_id, "product", corners * int(costs.get("product_per_corner", 0)))
		_pay(ctx, s, gang_id, "lawyers", lawyers)
		_pay(ctx, s, gang_id, "cars", cars)


func _pay(ctx: GameContext, s: Dictionary, gang_id: String, kind: String, amount: int) -> void:
	if amount <= 0:
		return
	s.gangs[gang_id].money -= amount
	s.spending.append({"week": ctx.state.week, "gang": gang_id, "kind": kind, "amount": amount})


## A corner earns while someone there can sell.
func _corner_working(s: Dictionary, place_id: String) -> bool:
	for p: String in s.people:
		var person: Dictionary = s.people[p]
		if person.status == "active" and (person.runs == place_id or person.works == place_id):
			return true
	return false


## A corner changes hands. Anyone still posted there (all locked up or dead)
## loses the post.
func _on_corner_taken(ctx: GameContext, p: Dictionary) -> void:
	var s := state(ctx)
	s.places[p.place].gang = p.gang
	for person_id: String in s.people:
		var person: Dictionary = s.people[person_id]
		if person.runs == p.place:
			person.runs = ""
		if person.works == p.place:
			person.works = ""


## Staffs a corner with a new boss and crew, paid from the gang's money.
func _recruit_crew(ctx: GameContext, gang_id: String, place_id: String, lieutenant: String) -> void:
	var s := state(ctx)
	var boss := _recruit(ctx, gang_id, "corner_boss", lieutenant, "")
	if boss == "":
		return
	s.people[boss].runs = place_id
	var gang_file: Dictionary = Content.load_json("%s/%s.json" % [GANGS_DIR, gang_id])
	for role: String in gang_file.structure.corner_crew:
		_recruit(ctx, gang_id, role, boss, place_id)


## Adds a new member, if the gang can pay. Returns the new id or "".
func _recruit(ctx: GameContext, gang_id: String, role: String, boss: String, works: String) -> String:
	var s := state(ctx)
	var gang: Dictionary = s.gangs[gang_id]
	var cost: int = gang.enforcer_cost if role == "enforcer" else gang.recruit_cost
	if gang.money < cost:
		return ""
	_pay(ctx, s, gang_id, "recruit " + role, cost)
	var gang_file: Dictionary = Content.load_json("%s/%s.json" % [GANGS_DIR, gang_id])
	var person := GangBuilder.recruit(gang_file, s.people, role, boss, rng(ctx))
	person.works = works
	person.phone = _new_phone(rng(ctx), _phones_in_use(s))
	person.status = "active"
	var new_id := "%srecruit_%d" % [gang.prefix, s.next_recruit]
	s.next_recruit += 1
	s.people[new_id] = person
	ctx.bus.publish(&"member_recruited", {"person": new_id, "gang": gang_id, "role": role})
	return new_id


## Adds someone who lives around a gang without being in it (an addict who
## buys from it, family, a witness): no boss, no post, no pay. Returns the new id.
func _add_outsider(ctx: GameContext, p: Dictionary) -> String:
	var s := state(ctx)
	var gang_file: Dictionary = Content.load_json("%s/%s.json" % [GANGS_DIR, p.gang])
	var person := {}
	var new_id: String = p.get("id", "")
	if p.has("person"):
		person = {"alias": "", "boss": "", "runs": "", "works": "", "smarts": 0.5, "car": "", "gang": p.gang, "rank": p.rank}.merged(p.person)
		if person.home == "":
			person.home = GangBuilder.new_address(gang_file, rng(ctx))
	else:
		person = GangBuilder.recruit(gang_file, s.people, p.rank, "", rng(ctx))
	if new_id == "":
		new_id = "%s_%d" % [p.rank, s.next_recruit]
		s.next_recruit += 1
	person.phone = _new_phone(rng(ctx), _phones_in_use(s))
	person.status = "active"
	s.people[new_id] = person
	return new_id


func _add_call(ctx: GameContext, call: Dictionary) -> void:
	var s := state(ctx)
	s.calls.append(call.merged({"id": "w%d_c%d" % [ctx.state.week, s.next_call], "week": ctx.state.week,
		"from_phone": s.people[call.from].phone, "to_phone": s.people[call.to].phone}))
	s.next_call += 1


func _leader_of(ctx: GameContext, gang_id: String) -> String:
	for p in CityQueries.people_with_rank(state(ctx), "leader", gang_id):
		return p
	return ""


func _phones_in_use(s: Dictionary) -> Dictionary:
	var used := {}
	for p: String in s.people:
		used[s.people[p].phone] = true
	return used


## The gang bails a charged member it values; anyone else stays in jail.
func _on_charged(ctx: GameContext, person_id: String, no_bail := false) -> void:
	var s := state(ctx)
	var gang: Dictionary = s.gangs[s.people[person_id].gang]
	var value: float = gang.rank_value.get(s.people[person_id].rank, 0)
	if value >= gang.bail_threshold and not no_bail:
		_set_status(ctx, person_id, "active")
		ctx.bus.publish(&"suspect_bailed", {"person": person_id})
	else:
		_set_status(ctx, person_id, "jailed")
		ctx.bus.publish(&"suspect_jailed", {"person": person_id})


## The gang talks about something it did, in its own style. A style with no
## lines for the action means it's handled face to face: no call.
func _on_gang_action(ctx: GameContext, p: Dictionary) -> void:
	var s := state(ctx)
	var action: Dictionary = _lingo.actions.get(p.kind, {})
	if action.is_empty() or p.from == "" or p.to == "" or p.from == p.to:
		return
	for who: String in [p.from, p.to]:
		if s.people[who].status != "active":
			return
	var style := CityQueries.comms_style(s, p.gang, p.week)
	var lines: Array = action.get(style, [])
	if lines.is_empty():
		return
	var r := rng(ctx)
	var line: Dictionary = GameRng.pick(lines, r)
	var minute: int = p.minute
	if action.has("before"):
		minute -= r.randi_range(action.before[0], action.before[1])
	if action.has("after"):
		minute += r.randi_range(action.after[0], action.after[1])
	var place: String = p.get("place", "")
	var place_name: String = s.places[place].name if place != "" else ""
	s.calls.append({
		"id": "w%d_c%d" % [p.week, s.next_call], "week": p.week, "day": p.day, "minute": clampi(minute, 0, 1439),
		"from": p.from, "to": p.to, "from_phone": s.people[p.from].phone, "to_phone": s.people[p.to].phone,
		"topic": action.topic, "pertinent": true, "mentions": [place] if place != "" else [],
		"about": {"kind": p.kind, "crime": p.get("crime", "")}, "style": style,
		"line": line.text.replace("{place}", place_name), "meaning": line.meaning.replace("{place}", place_name),
	})
	s.next_call += 1


## A raid: the gang loses the stash, moves it to a new house, and goes
## cautious for a few weeks (Liam, 2026-12-19).
func _on_stash_raided(ctx: GameContext, p: Dictionary) -> void:
	var s := state(ctx)
	var gang: Dictionary = s.gangs[p.gang]
	gang.money -= int(p.seized)
	s.spending.append({"week": p.week, "gang": p.gang, "kind": "stash seized", "amount": int(p.seized)})
	gang.cautious_until = p.week + int(p.caution_weeks)
	# The gang moves the stash (Liam, 2026-12-19): a new house, same runner.
	var old: Dictionary = s.places[p.place]
	var n := 2
	while s.places.has("%s_m%d" % [p.place, n]):
		n += 1
	var new_id := "%s_m%d" % [p.place, n]
	var gang_file: Dictionary = Content.load_json("%s/%s.json" % [GANGS_DIR, p.gang])
	s.places[new_id] = {"gang": p.gang, "kind": "stash_house", "watchable": true,
		"name": GangBuilder.new_address(gang_file, rng(ctx))}
	old.gang = ""
	old.abandoned = true
	for person_id: String in s.people:
		if s.people[person_id].runs == p.place:
			s.people[person_id].runs = new_id
	ctx.bus.publish(&"stash_moved", {"gang": p.gang, "from": p.place, "to": new_id})


func _set_status(ctx: GameContext, person_id: String, status: String) -> void:
	state(ctx).people[person_id].status = status


func _new_phone(r: RandomNumberGenerator, used: Dictionary) -> String:
	var phone := ""
	while phone == "" or used.has(phone):
		phone = "555-%04d" % r.randi_range(0, 9999)
	used[phone] = true
	return phone
