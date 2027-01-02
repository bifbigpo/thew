class_name CallGenerator
extends RefCounted
## Makes one week of the gang's phone calls from the topic table in
## content/city/call_topics.json. Calls are structured facts; the wiretap module
## turns them into coded, slangy intercept text later.
##
## A call: {id, week, day, minute, from, to, from_phone, to_phone, medium, topic, pertinent,
##          mentions, about, style, line, meaning}
## medium is "call" or "text" (a text exchange); calls other modules make leave it out.
## minute is the time of day (0-1439). Calls made here are routine traffic:
## about is {} and line is "". Calls about something the gang really did come
## from city_sim's gang_action handler instead, worded from content/city/lingo.json.
## mentions lists other people or places the call names, which is how a call
## links the player to someone new to watch. People only call their own
## gang; talk about other gangs can name someone in a rival gang.

const SAME_CREW_WEIGHT := 3.0


## Fills the week's phone traffic up to what each gang member should have.
## "traffic" in the topic table gives, for each comms_style, how many calls and
## texts a member's phone sees in a week and how many of those are evidence
## (pertinent). Calls already made this week (hits, family) count towards it.
## on_phone: who is using a phone this week; everyone active if left out.
static func generate_week(city: Dictionary, topics: Dictionary, week: int, rng: RandomNumberGenerator, on_phone: Array = []) -> Array:
	var ids := on_phone if not on_phone.is_empty() else active_ids(city)
	var goals := {}
	var count := {}
	var options := {}
	for p: String in ids:
		goals[p] = _goal(city, topics, p, week, rng)
		count[p] = {"calls": 0, "evidence": 0}
		options[p] = _options_for(city, topics, p, ids)
	for call: Dictionary in CityQueries.calls_in_week(city, week):
		for p: String in [call.from, call.to]:
			if count.has(p):
				count[p].calls += 1
				count[p].evidence += int(call.pertinent)

	var drafts := []
	for kind: String in ["evidence", "calls"]:
		# In rounds, so everyone has their first call before anyone has their last.
		for level in range(1, int(topics.traffic.most[kind]) + 1):
			for p: String in ids:
				if goals[p].answers_only or count[p][kind] >= mini(level, goals[p][kind]):
					continue
				var call := _make_call(city, topics, p, kind == "evidence", options[p], goals, count, rng)
				if call.is_empty():
					continue
				for who: String in [call.from, call.to]:
					count[who].calls += 1
					count[who].evidence += int(call.pertinent)
				call.week = week
				call.day = rng.randi_range(1, 7)
				call.minute = rng.randi_range(0, 1439)
				call.seq = drafts.size()
				drafts.append(call)
	drafts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return [a.day, a.minute, a.seq] < [b.day, b.minute, b.seq])
	for call: Dictionary in drafts:
		call.erase("seq")
		call.id = "w%d_c%d" % [week, city.next_call]
		city.next_call += 1
	return drafts


## How much one member's phone should be used this week: {calls, evidence,
## max_calls, max_evidence, answers_only}. The max is only reached when others
## have nobody else to ring.
static func _goal(city: Dictionary, topics: Dictionary, person_id: String, week: int, rng: RandomNumberGenerator) -> Dictionary:
	var person: Dictionary = city.people[person_id]
	var t: Dictionary = topics.traffic
	var quiet: bool = t.answers_only.has(person.rank)
	var span: Dictionary = t.answers_only[person.rank] if quiet else t[CityQueries.comms_style(city, person.gang, week)]
	return {
		"calls": rng.randi_range(int(span.calls[0]), int(span.calls[1])),
		"evidence": rng.randi_range(int(span.evidence[0]), int(span.evidence[1])),
		"max_calls": int(span.calls[1] if quiet else t.most.calls),
		"max_evidence": int(span.evidence[1] if quiet else t.most.evidence),
		"answers_only": quiet,
	}


## What someone could talk about and with whom: [{topic, partners}].
static func _options_for(city: Dictionary, topics: Dictionary, person_id: String, ids: Array) -> Array:
	var out := []
	for topic: Dictionary in topics.topics:
		var partners := _partners_for(city, person_id, topic, ids)
		if not partners.is_empty():
			out.append({"topic": topic, "partners": partners})
	return out


static func _make_call(city: Dictionary, topics: Dictionary, person_id: String, evidence: bool, all_options: Array,
		goals: Dictionary, count: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var fitting := all_options.filter(func(o): return o.topic.pertinent == evidence)
	var options := []
	# People who still have calls to come first, then anyone with room left.
	for limit: String in ["", "max_"]:
		for o: Dictionary in fitting:
			var free: Array = o.partners.filter(func(p):
				return count[p].calls < goals[p][limit + "calls"] and (not evidence or count[p].evidence < goals[p][limit + "evidence"]))
			if not free.is_empty():
				options.append({"topic": o.topic, "partners": free})
		if not options.is_empty():
			break
	if options.is_empty():
		return {}
	var pick: Dictionary = options[_weighted_index(options.map(func(o): return float(o.topic.weight)), rng)]
	var partner_id := _pick_partner(city, person_id, pick.partners, topics.get("partner_weights", {}), rng)
	var from := person_id
	var to := partner_id
	if not goals[partner_id].answers_only and rng.randf() < 0.5:
		from = partner_id
		to = person_id
	var topic: Dictionary = pick.topic
	return {
		"from": from,
		"to": to,
		"from_phone": city.people[from].phone,
		"to_phone": city.people[to].phone,
		"medium": "text" if rng.randf() < float(topics.text_share) else "call",
		"topic": topic.id,
		"pertinent": topic.pertinent,
		"mentions": _mentions(city, topic.get("mentions", ""), from, to, rng),
		"about": {}, "style": "", "line": "", "meaning": "",
	}


## Who the caller could talk to about this topic.
static func _partners_for(city: Dictionary, caller_id: String, topic: Dictionary, ids: Array) -> Array:
	if topic.pairs is String and topic.pairs == "linked":
		return linked_people(city, caller_id).filter(func(p): return p in ids)
	var rank: String = city.people[caller_id].rank
	var gang: String = city.people[caller_id].gang
	var wanted := {}
	for pair: Array in topic.pairs:
		if pair[0] == rank:
			wanted[pair[1]] = true
		if pair[1] == rank:
			wanted[pair[0]] = true
	var out := []
	for other: String in ids:
		if other != caller_id and city.people[other].gang == gang and wanted.has(city.people[other].rank):
			out.append(other)
	if topic.get("linked", false):   # only within the same crew
		var linked := linked_people(city, caller_id)
		out = out.filter(func(p): return p in linked)
	return out


## The caller's boss, the people they boss, and people with the same boss.
static func linked_people(city: Dictionary, person_id: String) -> Array:
	var me: Dictionary = city.people[person_id]
	var out := []
	for other: String in active_ids(city):
		if other == person_id:
			continue
		var them: Dictionary = city.people[other]
		if other == me.boss or them.boss == person_id or (me.boss != "" and them.boss == me.boss):
			out.append(other)
	return out


## A captain's crew is everyone under them; the top level is its own crew,
## and so is a whole gang without captains.
static func crew_of(city: Dictionary, person_id: String) -> String:
	var current := person_id
	while current != "":
		if city.people[current].rank == "captain":
			return current
		current = city.people[current].boss
	return "top"


static func _pick_partner(city: Dictionary, caller_id: String, partners: Array, by_rank: Dictionary, rng: RandomNumberGenerator) -> String:
	var crew := crew_of(city, caller_id)
	var weights := []
	for partner: String in partners:
		var weight := SAME_CREW_WEIGHT if crew_of(city, partner) == crew else 1.0
		weights.append(weight * float(by_rank.get(city.people[partner].rank, 1.0)))
	return partners[_weighted_index(weights, rng)]


static func _mentions(city: Dictionary, kind: String, a: String, b: String, rng: RandomNumberGenerator) -> Array:
	var gang: String = city.people[a].gang
	match kind:
		"corner", "stash_house":
			for who in [a, b]:
				for at: String in [city.people[who].runs, city.people[who].works]:
					if at != "" and city.places[at].kind == kind:
						return [at]
			return _random_of(_places_of_kind(city, kind, gang), rng)
		"place":
			var ids: Array = city.places.keys().filter(func(p): return city.places[p].gang == gang)
			ids.sort()
			return _random_of(ids, rng)
		"person":
			var others := active_ids(city).filter(func(p): return p != a and p != b and city.people[p].gang == gang)
			return _random_of(others, rng)
		"rival":
			var rivals := active_ids(city).filter(func(p): return city.people[p].gang != gang)
			return _random_of(rivals, rng)
	return []


static func _places_of_kind(city: Dictionary, kind: String, gang: String) -> Array:
	var out := []
	for place_id: String in city.places:
		if city.places[place_id].kind == kind and city.places[place_id].gang == gang:
			out.append(place_id)
	out.sort()
	return out


static func _random_of(items: Array, rng: RandomNumberGenerator) -> Array:
	if items.is_empty():
		return []
	return [GameRng.pick(items, rng)]


## Active gang members in a fixed order, so the same seed always gives the same calls.
static func active_ids(city: Dictionary) -> Array:
	var ids: Array = city.people.keys().filter(func(p): return city.people[p].status == "active" and not city.people[p].rank in GangBuilder.CIVILIANS)
	ids.sort()
	return ids


static func _weighted_index(weights: Array, rng: RandomNumberGenerator) -> int:
	var total := 0.0
	for w: float in weights:
		total += w
	var roll := rng.randf() * total
	for i in weights.size():
		roll -= weights[i]
		if roll < 0.0:
			return i
	return weights.size() - 1
