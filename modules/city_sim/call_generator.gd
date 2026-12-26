class_name CallGenerator
extends RefCounted
## Makes one week of the gang's phone calls from the topic table in
## content/city/call_topics.json. Calls are structured facts; the wiretap module
## turns them into coded, slangy intercept text later.
##
## A call: {id, week, day, minute, from, to, from_phone, to_phone, topic, pertinent, mentions,
##          about, style, line, meaning}
## minute is the time of day (0-1439). Calls made here are routine traffic:
## about is {} and line is "". Calls about something the gang really did come
## from city_sim's gang_action handler instead, worded from content/city/lingo.json.
## mentions lists other people or places the call names, which is how a call
## links the player to someone new to watch. People only call their own
## gang; talk about other gangs can name someone in a rival gang.

const SAME_CREW_WEIGHT := 3.0


static func generate_week(city: Dictionary, topics: Dictionary, week: int, rng: RandomNumberGenerator) -> Array:
	var drafts := []
	for caller_id: String in _active_ids(city):
		var count := int(topics.calls_per_week.get(city.people[caller_id].rank, 0))
		for i in count:
			var call := _make_call(city, topics, caller_id, rng)
			if not call.is_empty():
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


static func _make_call(city: Dictionary, topics: Dictionary, caller_id: String, rng: RandomNumberGenerator) -> Dictionary:
	var options := []
	var weights := []
	for topic: Dictionary in topics.topics:
		var partners := _partners_for(city, caller_id, topic)
		if not partners.is_empty():
			options.append({"topic": topic, "partners": partners})
			weights.append(float(topic.weight))
	if options.is_empty():
		return {}
	var pick: Dictionary = options[_weighted_index(weights, rng)]
	var partner_id := _pick_partner(city, caller_id, pick.partners, topics.get("partner_weights", {}), rng)
	var topic: Dictionary = pick.topic
	return {
		"from": caller_id,
		"to": partner_id,
		"from_phone": city.people[caller_id].phone,
		"to_phone": city.people[partner_id].phone,
		"topic": topic.id,
		"pertinent": topic.pertinent,
		"mentions": _mentions(city, topic.get("mentions", ""), caller_id, partner_id, rng),
		"about": {}, "style": "", "line": "", "meaning": "",
	}


## Who the caller could talk to about this topic.
static func _partners_for(city: Dictionary, caller_id: String, topic: Dictionary) -> Array:
	if topic.pairs is String and topic.pairs == "linked":
		return linked_people(city, caller_id)
	var rank: String = city.people[caller_id].rank
	var gang: String = city.people[caller_id].gang
	var wanted := {}
	for pair: Array in topic.pairs:
		if pair[0] == rank:
			wanted[pair[1]] = true
		if pair[1] == rank:
			wanted[pair[0]] = true
	var out := []
	for other: String in _active_ids(city):
		if other != caller_id and city.people[other].gang == gang and wanted.has(city.people[other].rank):
			out.append(other)
	return out


## The caller's boss, the people they boss, and people with the same boss.
static func linked_people(city: Dictionary, person_id: String) -> Array:
	var me: Dictionary = city.people[person_id]
	var out := []
	for other: String in _active_ids(city):
		if other == person_id:
			continue
		var them: Dictionary = city.people[other]
		if other == me.boss or them.boss == person_id or (me.boss != "" and them.boss == me.boss):
			out.append(other)
	return out


## A captain's crew is everyone under them; the top level is its own crew.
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
			var others := _active_ids(city).filter(func(p): return p != a and p != b and city.people[p].gang == gang)
			return _random_of(others, rng)
		"rival":
			var rivals := _active_ids(city).filter(func(p): return city.people[p].gang != gang)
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
	return [items[rng.randi_range(0, items.size() - 1)]]


## Active gang members in a fixed order, so the same seed always gives the same calls.
static func _active_ids(city: Dictionary) -> Array:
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
