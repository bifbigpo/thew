extends GameModule
## Physical evidence. Gang actions can leave evidence behind, and every piece
## carries hidden tags: whose prints are on it, which crimes it was used in,
## which gun fired it. The player learns a tag only by working for it: each
## tag has its own step (a job). Rules (Liam, 2026-12-18) and placeholder
## numbers are in content/evidence/evidence.json.
##
## First slice: guns and shootings.
## - Each enforcer carries a gun. Their prints are on it, and each shooting
##   adds the crime to its tags.
## - A murder can leave shell casings (fired by that gun, sometimes with the
##   shooter's prints) and, rarely, the gun itself at the scene.
## - Afterwards the shooter gets rid of the gun by their smarts: the ocean
##   (gone), a drain near the scene (a weapon search can find it), or they keep it.
## - The shooter reports where the gun went (gang_action gun_dumped_sewer or
##   gun_dumped_ocean); city_sim words it in the gang's style, or makes no call.
## - A gun found on someone the unit arrests is seized.
##
## Player side (jobs in content/jobs/jobs.json marked "module": "evidence"):
##   liaise_scene   on a murder the police know of: the officer liaises with
##                  the officers on scene and gets what was recovered there
##                  ("Visit the scene"; scene_reports writes up the rest).
##   search_weapon  on a murder the police know of: searches the drains near
##                  the scene. A gun dumped there is found at sewer_find_chance;
##                  a gun thrown in the ocean never is, and the result reads the same.
##   lab_prints     on an item: are there prints on it, and how many sets.
##   print_match    on an item with prints: matches them against people whose
##                  prints are on file (anyone the unit has arrested). A match
##                  is evidence on that person (prints_on_gun or prints_on_casing),
##                  which counts towards probable cause.
##   ballistics     on a gun or casing: which other recovered items the same
##                  gun fired, and so which crimes it is tied to.
## Results reach the player only through events the knowledge module stores:
##   item_found         {item, kind, where, source, person?, crime?}: crime when recovered at a scene or found searching for its weapon
##   item_tag_learned   {item, tag, value, source, crimes?}: ballistics names the crimes it ties the item to
##   scene_searched     {crime}
##   evidence_found     {kind, person, detail, source}
##
## State section "evidence" (the truth; never shown to the player):
##   items   id -> {kind (gun, casing), location (carried, scene, sewer, ocean, police),
##           holder (person id while carried), place (scene or drain), crime (where it was left),
##           gun (the gun that fired it; a gun's own id), prints [person ids], crimes [crime ids]}
##   crimes  id -> {kind, week, day, minute, place, victim, shooter, gun}
##   guns    person id -> the gun item they carry
##   next_item

const RULES_PATH := "res://content/evidence/evidence.json"
const JOBS: Array[String] = ["liaise_scene", "search_weapon", "lab_prints", "print_match", "ballistics"]

var _rules: Dictionary = {}


func register(ctx: GameContext) -> void:
	_rules = Content.load_json(RULES_PATH)
	ctx.bus.subscribe(&"shooting", func(p: Dictionary): _on_shooting(ctx, p))
	ctx.bus.subscribe(&"person_arrested", func(p: Dictionary): _on_arrested(ctx, p.person))
	ctx.bus.subscribe(&"run_job", func(p: Dictionary): _on_run_job(ctx, p))
	ctx.pipelines.add_filter(&"job_check", id, func(reason: Variant, c: Dictionary): return _check(ctx, reason, c))


func new_game(ctx: GameContext) -> void:
	var s := state(ctx)
	s.items = {}
	s.crimes = {}
	s.guns = {}
	s.next_item = 1


# --- The sim side -----------------------------------------------------------

func _on_shooting(ctx: GameContext, p: Dictionary) -> void:
	var s := state(ctx)
	var city := _city(ctx)
	var shooter: Dictionary = city.people[p.shooter]
	var gun_id := _gun_of(ctx, p.shooter)
	var gun: Dictionary = s.items[gun_id]
	gun.crimes.append(p.crime)
	s.crimes[p.crime] = {"kind": "murder" if p.killed else "shooting", "week": p.week,
		"day": p.get("day", 1), "minute": p.get("minute", 0),
		"place": p.place, "victim": p.victim, "shooter": p.shooter, "gun": gun_id}
	var careless := 1.0 - float(shooter.smarts)
	var r := rng(ctx)
	# Only murders bring officers to the scene, so only they leave evidence to find.
	if p.killed:
		var scene: Dictionary = _rules.scene
		if r.randf() < float(scene.casings_chance):
			var prints := [p.shooter] if r.randf() < float(scene.casing_prints_chance) * careless else []
			_new_item(s, {"kind": "casing", "location": "scene", "holder": "", "place": p.place,
				"crime": p.crime, "gun": gun_id, "prints": prints, "crimes": [p.crime]})
		if r.randf() < float(scene.gun_dropped_chance) * careless:
			_drop(s, p.shooter, gun_id, "scene", p.place)
			gun.crime = p.crime
			return
	var disposal: Dictionary = _rules.disposal
	var dumped := ""
	if float(shooter.smarts) >= float(disposal.ocean_min_smarts):
		_drop(s, p.shooter, gun_id, "ocean", "")
		dumped = "gun_dumped_ocean"
	elif float(shooter.smarts) >= float(disposal.sewer_min_smarts):
		_drop(s, p.shooter, gun_id, "sewer", p.place)
		dumped = "gun_dumped_sewer"
	if dumped != "":
		# The shooter tells whoever sent them, in the gang's own style.
		ctx.bus.publish(&"gang_action", {"kind": dumped, "gang": shooter.gang, "from": p.shooter,
			"to": p.get("authorised_by", shooter.boss), "week": p.week, "day": p.get("day", 1),
			"minute": p.get("minute", 0), "place": p.place, "crime": p.crime})


## The gun this person carries; a fresh one if they have none.
func _gun_of(ctx: GameContext, person_id: String) -> String:
	var s := state(ctx)
	if not s.guns.has(person_id):
		s.guns[person_id] = _new_item(s, {"kind": "gun", "location": "carried", "holder": person_id,
			"place": "", "crime": "", "gun": "", "prints": [person_id], "crimes": []})
		s.items[s.guns[person_id]].gun = s.guns[person_id]
	return s.guns[person_id]


func _drop(s: Dictionary, person_id: String, gun_id: String, location: String, place: String) -> void:
	s.items[gun_id].location = location
	s.items[gun_id].holder = ""
	s.items[gun_id].place = place
	s.guns.erase(person_id)


func _new_item(s: Dictionary, item: Dictionary) -> String:
	var item_id := "item_%d" % s.next_item
	s.next_item += 1
	s.items[item_id] = item
	return item_id


func _on_arrested(ctx: GameContext, person_id: String) -> void:
	var s := state(ctx)
	if not s.guns.has(person_id):
		return
	var gun_id: String = s.guns[person_id]
	_drop(s, person_id, gun_id, "police", "")
	ctx.bus.publish(&"item_found", {"item": gun_id, "kind": "gun", "person": person_id,
		"where": "Seized on arrest", "source": "arrest"})
	ctx.bus.publish(&"evidence_found", {"kind": "gun_seized", "person": person_id,
		"detail": "Carrying a gun when arrested", "source": "arrest"})


# --- The player side: jobs --------------------------------------------------

## Extra checks for this module's jobs; returns why not, or "".
func _check(ctx: GameContext, reason: Variant, c: Dictionary) -> Variant:
	if reason != "" or not c.job in JOBS:
		return reason
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	match c.job:
		"liaise_scene":
			var incident := KnowledgeQueries.incident(knowledge, c.target)
			if incident.get("searched", false):
				return "The unit already has what was found at that scene."
		"print_match":
			if not knowledge.items[c.target].tags.has("prints"):
				return "Test the item for prints first."
			if knowledge.items[c.target].tags.get("prints_count", 0) == 0:
				return "There are no prints on it to match."
		"ballistics":
			if not knowledge.items[c.target].kind in ["gun", "casing"]:
				return "Ballistics needs a gun or a casing."
	return reason


func _on_run_job(ctx: GameContext, p: Dictionary) -> void:
	if p.job in JOBS:
		p.summary = call("_do_" + p.job, ctx, p)


func _do_liaise_scene(ctx: GameContext, p: Dictionary) -> String:
	var s := state(ctx)
	var city := _city(ctx)
	var crime: Dictionary = s.crimes.get(p.target, {})
	var source := "scene officers, via %s" % p.officer_name
	var found := 0
	for item_id: String in _sorted(s.items):
		var item: Dictionary = s.items[item_id]
		if item.location == "scene" and item.crime == p.target:
			item.location = "police"
			found += 1
			ctx.bus.publish(&"item_found", {"item": item_id, "kind": item.kind, "crime": p.target,
				"where": "Recovered at the scene of %s's murder" % city.people[crime.victim].name, "source": source})
	ctx.bus.publish(&"scene_searched", {"crime": p.target})
	if found == 0:
		return "The officers on scene recovered nothing useful."
	return "The officers on scene handed over %d item%s." % [found, "" if found == 1 else "s"]


func _do_search_weapon(ctx: GameContext, p: Dictionary) -> String:
	var s := state(ctx)
	var city := _city(ctx)
	var place: String = s.crimes[p.target].place
	var place_name: String = city.places[place].name
	for item_id: String in _sorted(s.items):
		var item: Dictionary = s.items[item_id]
		if item.location == "sewer" and item.place == place:
			if rng(ctx).randf() < float(_rules.search.sewer_find_chance):
				item.location = "police"
				ctx.bus.publish(&"item_found", {"item": item_id, "kind": item.kind, "crime": p.target,
					"where": "Found in a drain near %s" % place_name, "source": "weapon search, %s" % p.officer_name})
				return "Found a gun in a drain near %s." % place_name
			break
	return "Searched the drains near %s. No weapon found." % place_name


func _do_lab_prints(ctx: GameContext, p: Dictionary) -> String:
	var item: Dictionary = state(ctx).items[p.target]
	var n: int = item.prints.size()
	var value := "No usable prints" if n == 0 else "%d set%s of prints" % [n, "" if n == 1 else "s"]
	var source := "lab, via %s" % p.officer_name
	ctx.bus.publish(&"item_tag_learned", {"item": p.target, "tag": "prints_count", "value": n, "source": source})
	ctx.bus.publish(&"item_tag_learned", {"item": p.target, "tag": "prints", "value": value, "source": source})
	return "Lab: %s." % value.to_lower()


func _do_print_match(ctx: GameContext, p: Dictionary) -> String:
	var item: Dictionary = state(ctx).items[p.target]
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	var source := "print match, via %s" % p.officer_name
	var label: String = knowledge.items[p.target].label
	var names := []
	for person_id: String in item.prints:
		if not KnowledgeQueries.prints_on_file(knowledge, person_id):
			continue
		var name := KnowledgeQueries.display_name(knowledge, person_id)
		names.append(name)
		var kind: String = "prints_on_" + item.kind
		# Matching the same prints again (say, once another set is on file) is not new evidence.
		if knowledge.people[person_id].evidence.any(func(e): return e.kind == kind and e.get("item", "") == p.target):
			continue
		ctx.bus.publish(&"evidence_found", {"kind": kind, "person": person_id,
			"detail": "Prints on %s" % label, "source": source, "item": p.target})
	var unmatched: int = item.prints.size() - names.size()
	var value := ""
	if not names.is_empty():
		value = "Matches " + ", ".join(names)
	if unmatched > 0:
		value += ("; " if value != "" else "") + "%d set%s not on file" % [unmatched, "" if unmatched == 1 else "s"]
	ctx.bus.publish(&"item_tag_learned", {"item": p.target, "tag": "print_match", "value": value, "source": source})
	return "Print match on %s: %s." % [label, value.to_lower() if names.is_empty() else value]


## Matches the item against every other item the police hold that the same
## gun fired, and names the crimes those items came from.
func _do_ballistics(ctx: GameContext, p: Dictionary) -> String:
	var s := state(ctx)
	var city := _city(ctx)
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	var item: Dictionary = s.items[p.target]
	var source := "ballistics, via %s" % p.officer_name
	var crimes := []
	var matches := []
	for other_id: String in _sorted(s.items):
		var other: Dictionary = s.items[other_id]
		if other.location != "police" or other.gun != item.gun:
			continue
		if other_id != p.target:
			matches.append(knowledge.items[other_id].label)
		# A casing ties its gun to the crime it came from; a gun alone does not.
		if other.kind == "casing" or other.crime != "":
			for crime_id: String in (other.crimes if other.kind == "casing" else [other.crime]):
				if not crime_id in crimes:
					crimes.append(crime_id)
	var described := []
	for crime_id: String in crimes:
		var crime: Dictionary = s.crimes[crime_id]
		described.append("the %s of %s (week %d)" % [crime.kind, city.people[crime.victim].name, crime.week])
	var value := "No match on file"
	if not crimes.is_empty():
		value = "Tied to " + ", ".join(described)
	if not matches.is_empty():
		value += ". Same gun as " + ", ".join(matches)
	ctx.bus.publish(&"item_tag_learned", {"item": p.target, "tag": "ballistics", "value": value,
		"crimes": crimes, "source": source})
	return "Ballistics on %s: %s." % [knowledge.items[p.target].label, value]


func _sorted(d: Dictionary) -> Array:
	var keys := d.keys()
	keys.sort_custom(func(a, b): return int(a.split("_")[1]) < int(b.split("_")[1]))
	return keys


func _city(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"city_sim")
