class_name GangBuilder
extends RefCounted
## Builds the target gang's people and places from the structure and name
## pools in its content file, using the save's seed.
##
## Roles: leader, right_hand, enforcer, captain, lieutenant, stash_runner,
## corner_boss, money_taker (takes money and signals), runner (fetches caps
## from the street stash), lookout (runs off with cash or drugs if cops come).
## Outside the chain, as placeholders for now: lawyer, money_man, supplier. They
## only talk on the phone to the top of the gang.
##
## Ids follow the chain of command, so tests and tools can find people
## (a rival gang's ids carry its id_prefix, such as ksc_lt_1_1):
##   captain_1, lt_1_2, corner_1_2_1 (place), cb_1_2_1, mt_1_2_1, rn_1_2_1,
##   lo_1_2_1_1, stash_house_1 (place), stash_1, enforcer_2. The first number is
##   the captain's, and is 1 in a gang without captains.

const OUTSIDERS: Array[String] = ["lawyer", "money_man", "supplier"]
## Ranks of people who live around a gang without being in it. Their "gang" is
## the one that touches their life. They run and work nothing, and only talk on
## the phone when another module has them do so (call_wanted).
const CIVILIANS: Array[String] = ["addict", "family", "witness"]
const NEAR_CHOICES := 3   # how many of the closest free corners a gang picks its next from


## Returns {people, places, starting_intel}. People have every field the
## sim uses; status is left for the caller. A gang's id_prefix goes in front
## of every id. used is shared between gangs so names and corner names
## don't repeat across the city.
static func build(gang: Dictionary, rng: RandomNumberGenerator, used: Dictionary = {}) -> Dictionary:
	var b := _Builder.new(gang.pools, rng, used)
	var st: Dictionary = gang.structure

	b.person("leader", "leader", "", rng.randf_range(0.7, 0.9), true)
	b.person("right_hand", "right_hand", "leader", rng.randf_range(0.7, 0.95), true)
	for e in rng.randi_range(int(st.enforcers[0]), int(st.enforcers[1])):
		b.person("enforcer_%d" % (e + 1), "enforcer", "leader", rng.randf_range(0.2, 0.6), false)

	# A crew is a stash house and some lieutenants, each with corners. Every
	# captain has one; a gang too small for captains has one, under the right hand.
	for c in range(1, maxi(1, int(st.captains)) + 1):
		var head := "right_hand"
		if int(st.captains) > 0:
			head = "captain_%d" % c
			b.person(head, "captain", "leader", rng.randf_range(0.5, 0.8), true)
		b.place("stash_house_%d" % c, "stash_house", b.address())
		b.person("stash_%d" % c, "stash_runner", head, rng.randf_range(0.4, 0.8), false).runs = "stash_house_%d" % c
		for l in range(1, st.corners.size() + 1):
			var lt := "lt_%d_%d" % [c, l]
			b.person(lt, "lieutenant", head, rng.randf_range(0.4, 0.7), true)
			for k in range(1, int(st.corners[l - 1]) + 1):
				var tag := "%d_%d_%d" % [c, l, k]
				var corner := "corner_" + tag
				b.place(corner, "corner", b.corner_name())
				var boss := b.person("cb_" + tag, "corner_boss", lt, rng.randf_range(0.3, 0.7), false)
				boss.runs = corner
				var lookouts := 0
				for role: String in st.corner_crew:
					var pid := ""
					match role:
						"money_taker": pid = "mt_" + tag
						"runner": pid = "rn_" + tag
						_:
							lookouts += 1
							pid = "lo_%s_%d" % [tag, lookouts]
					var worker := b.person(pid, role, "cb_" + tag, rng.randf_range(0.2, 0.6), false)
					worker.works = corner

	for role: String in st.get("outsiders", []):
		b.person(role, role, "leader", rng.randf_range(0.5, 0.8), true)

	var intel: Dictionary = gang.get("starting_intel", {})
	var lts := []
	var corners := []
	if int(intel.get("lieutenants", 0)) > 0:
		lts.append("lt_1_1")
		for k in int(intel.get("corners_of_that_lieutenant", 0)):
			corners.append("corner_1_1_%d" % (k + 1))
	var prefix: String = gang.get("id_prefix", "")
	var people := {}
	for pid: String in b.people:
		var p: Dictionary = b.people[pid]
		p.gang = gang.id
		for key in ["boss", "runs", "works"]:
			if p[key] != "":
				p[key] = prefix + p[key]
		people[prefix + pid] = p
	var places := {}
	for place_id: String in b.places:
		b.places[place_id].gang = gang.id
		places[prefix + place_id] = b.places[place_id]
	return {
		"people": people,
		"places": places,
		"starting_intel": {"gang_name": intel.get("gang_name", false),
			"places": corners.map(func(c): return prefix + c), "people": lts.map(func(l): return prefix + l)},
	}


## A fresh address from the gang's street pool (for a stash house that moves).
static func new_address(gang: Dictionary, rng: RandomNumberGenerator) -> String:
	return _Builder.new(gang.pools, rng, {}).address()


## A new member for an existing gang, with a name and alias nobody in the
## city has. Fields as from build(), without phone and status.
static func recruit(gang: Dictionary, people: Dictionary, role: String, boss: String, rng: RandomNumberGenerator) -> Dictionary:
	var used := {"names": {}, "corners": {}}
	var aliases := {}
	for p: String in people:
		used.names[people[p].name] = true
		aliases[people[p].alias] = true
	var pools: Dictionary = gang.pools.duplicate()
	pools.alias = gang.pools.alias.filter(func(a): return not aliases.has(a))
	if pools.alias.is_empty():
		pools.alias = gang.pools.alias
	var b := _Builder.new(pools, rng, used)
	var p := b.person("new", role, boss, rng.randf_range(0.2, 0.6), role == "enforcer")
	if aliases.has(p.alias):
		p.alias = "%s %d" % [p.alias, people.size()]
	p.gang = gang.id
	return p


class _Builder:
	var people: Dictionary = {}
	var places: Dictionary = {}
	var _pools: Dictionary
	var _rng: RandomNumberGenerator
	var _aliases: Array
	var _names_used: Dictionary
	var _corner_names_used: Dictionary

	func _init(pools: Dictionary, rng: RandomNumberGenerator, used: Dictionary) -> void:
		_pools = pools
		_rng = rng
		_aliases = pools.alias.duplicate()
		if not used.has("names"):
			used.names = {}
			used.corners = {}
		_names_used = used.names
		_corner_names_used = used.corners

	func person(id: String, rank: String, boss: String, smarts: float, may_drive: bool) -> Dictionary:
		var name := ""
		while name == "" or _names_used.has(name):
			name = "%s %s" % [_pick(_pools.first), _pick(_pools.last)]
		_names_used[name] = true
		var alias := ""
		if not _aliases.is_empty():
			alias = _aliases.pop_at(_rng.randi_range(0, _aliases.size() - 1))
		else:
			alias = "%s %d" % [_pick(_pools.alias), people.size()]
		var p := {
			"name": name, "alias": alias, "rank": rank, "boss": boss, "runs": "", "works": "",
			"voice": _pick(_pools.voice), "smarts": snappedf(smarts, 0.01),
			"home": address(), "car": _pick(_pools.cars) if may_drive and _rng.randf() < 0.8 else "",
		}
		people[id] = p
		return p

	func place(id: String, kind: String, place_name: String) -> void:
		places[id] = {"kind": kind, "name": place_name, "watchable": true}

	func address() -> String:
		if _rng.randf() < 0.4:
			return "Flat %d, %s House" % [_rng.randi_range(1, 40), _pick(_pools.streets).split(" ")[0]]
		return "%d %s" % [_rng.randi_range(1, 120), _pick(_pools.streets)]

	## A free junction of the gang's streets. A gang holds ground together: the
	## first corner can be anywhere on its streets, and each one after that is
	## among the NEAR_CHOICES closest to those it has.
	func corner_name() -> String:
		var free := CityMap.corners(_pools.streets).filter(func(c): return not _corner_names_used.has(c))
		if free.is_empty():   # more corners than junctions, or streets that aren't on the map
			return _any_corner_name()
		var held: Array = places.values().filter(func(p): return p.kind == "corner").map(func(p): return p.name)
		if not held.is_empty():
			var gap := {}
			for c: String in free:
				gap[c] = held.map(func(h): return CityMap.distance(c, h)).min()
			free.sort_custom(func(a, b): return gap[a] < gap[b] or (gap[a] == gap[b] and a < b))
			free = free.slice(0, NEAR_CHOICES)
		var n: String = _pick(free)
		_corner_names_used[n] = true
		return n

	func _any_corner_name() -> String:
		var n := ""
		while n == "" or _corner_names_used.has(n):
			var a: String = _pick(_pools.streets)
			var b: String = _pick(_pools.streets)
			if a != b:
				n = "%s and %s" % [a, b]
		_corner_names_used[n] = true
		return n

	func _pick(list: Array) -> Variant:
		return GameRng.pick(list, _rng)
