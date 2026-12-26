extends GameModule
## Stash house raids (Liam, 2026-12-19). A seizure needs evidence that a
## place is a stash house. With probable cause on the place the unit can put
## up a pole camera or search the garbage, which builds more. With enough, an
## officer writes a search warrant, and then the unit executes it: the raid.
## Rules and numbers in content/raids/raids.json; points per kind of place
## evidence in content/knowledge/probable_cause.json.
##
## Jobs (jobs.json, "module": "raids"), all on a known stash house:
##   pole_camera      needs place PC. Watches for camera_weeks: each week anyone
##                    working the stash is photographed and the footage is evidence.
##   trash_pull       needs place PC. Finds baggies and residue at trash_find_chance.
##   search_warrant   needs warrant_threshold points on the place.
##   execute_warrant  needs a warrant. Seizes the stash, arrests whoever runs it,
##                    and publishes stash_raided {place, gang, week, seized, caution_weeks}: the
##                    gang loses the stash (stash_value) and goes cautious (city_sim).
##
## State section "raids":
##   cameras   place -> last week the camera runs
##   warrants  place -> week the warrant was written
##   raids     [{week, place, arrested}]

const RULES_PATH := "res://content/raids/raids.json"
const JOBS: Array[String] = ["pole_camera", "trash_pull", "search_warrant", "execute_warrant"]

static var _rules: Dictionary = {}


static func rules() -> Dictionary:
	if _rules.is_empty():
		_rules = Content.load_json(RULES_PATH)
	return _rules


func register(ctx: GameContext) -> void:
	ctx.bus.subscribe(&"run_job", func(p: Dictionary): _on_run_job(ctx, p))
	ctx.pipelines.add_filter(&"job_check", id, func(reason: Variant, c: Dictionary): return _check(ctx, reason, c))
	ctx.turns.add_handler(TurnRunner.CONSEQUENCES, id, _cameras)


func new_game(ctx: GameContext) -> void:
	var s := state(ctx)
	s.cameras = {}
	s.warrants = {}
	s.raids = []


func _check(ctx: GameContext, reason: Variant, c: Dictionary) -> Variant:
	if reason != "" or not c.job in JOBS:
		return reason
	var s := state(ctx)
	var pc := KnowledgeQueries.place_probable_cause(ctx.state.section(&"knowledge"), c.target)
	match c.job:
		"pole_camera", "trash_pull":
			if pc < int(rules().place_pc_threshold):
				return "Needs probable cause on the place: %d of %d points." % [pc, int(rules().place_pc_threshold)]
			if c.job == "pole_camera" and s.cameras.get(c.target, -1) >= ctx.state.week:
				return "A camera is already up there."
		"search_warrant":
			if s.warrants.has(c.target):
				return "There's already a warrant for this place."
			if pc < int(rules().warrant_threshold):
				return "A search warrant needs %d points on the place: %d so far." % [int(rules().warrant_threshold), pc]
		"execute_warrant":
			if not s.warrants.has(c.target):
				return "A raid needs a search warrant."
	return reason


func _on_run_job(ctx: GameContext, p: Dictionary) -> void:
	if p.job in JOBS:
		p.summary = call("_do_" + p.job, ctx, p)


func _do_pole_camera(ctx: GameContext, p: Dictionary) -> String:
	state(ctx).cameras[p.target] = ctx.state.week + int(rules().camera_weeks) - 1
	return "A pole camera is up on %s for %d weeks." % [_place_name(ctx, p.target), int(rules().camera_weeks)]


func _do_trash_pull(ctx: GameContext, p: Dictionary) -> String:
	var name := _place_name(ctx, p.target)
	if _runner(ctx, p.target) == "" or rng(ctx).randf() >= float(rules().trash_find_chance):
		return "Searched the garbage at %s. Nothing useful." % name
	ctx.bus.publish(&"evidence_found", {"kind": "trash_evidence", "place": p.target,
		"detail": "Baggies and residue in the garbage", "source": "trash pull, %s" % p.officer_name})
	return "Found baggies and residue in the garbage at %s." % name


func _do_search_warrant(ctx: GameContext, p: Dictionary) -> String:
	state(ctx).warrants[p.target] = ctx.state.week
	return "A judge signed a search warrant for %s." % _place_name(ctx, p.target)


func _do_execute_warrant(ctx: GameContext, p: Dictionary) -> String:
	var s := state(ctx)
	var city: Dictionary = ctx.state.section(&"city_sim")
	var name := _place_name(ctx, p.target)
	s.warrants.erase(p.target)
	var runner := _runner(ctx, p.target)
	var source := "raid, %s" % p.officer_name
	ctx.bus.publish(&"stash_raided", {"place": p.target, "gang": city.places[p.target].gang, "week": ctx.state.week,
		"seized": int(rules().stash_value), "caution_weeks": int(rules().caution_weeks)})
	ctx.bus.publish(&"evidence_found", {"kind": "raided", "place": p.target, "detail": "Raided; stash seized", "source": source})
	s.raids.append({"week": ctx.state.week, "place": p.target, "arrested": runner})
	if runner == "":
		return "Raided %s and seized the stash. Nobody was there." % name
	ctx.bus.publish(&"person_arrested", {"person": runner})
	ctx.bus.publish(&"fact_learned", {"person": runner, "class": "name", "value": city.people[runner].name, "source": source})
	ctx.bus.publish(&"fact_learned", {"person": runner, "class": "photo",
		"value": "Booking photo, week %d" % ctx.state.week, "source": source})
	ctx.bus.publish(&"evidence_found", {"kind": "drugs_seized", "person": runner, "place": p.target,
		"detail": "Arrested in a raid on a stash house", "source": source})
	ctx.bus.publish(&"evidence_found", {"kind": "arrest", "person": runner, "detail": "Arrested", "source": source})
	return "Raided %s, seized the stash and arrested %s. Charge them or let them go from their file." % [name, city.people[runner].name]


## Each week a camera is up: whoever works the stash is caught on it.
func _cameras(ctx: GameContext) -> void:
	var s := state(ctx)
	for place: String in s.cameras.keys():
		if s.cameras[place] < ctx.state.week:
			s.cameras.erase(place)
			continue
		var runner := _runner(ctx, place)
		if runner == "":
			continue
		var name := _place_name(ctx, place)
		ctx.bus.publish(&"fact_learned", {"person": runner, "class": "photo",
			"value": "On camera at %s, week %d" % [name, ctx.state.week], "source": "pole camera"})
		ctx.bus.publish(&"evidence_found", {"kind": "camera_footage", "place": place,
			"detail": "Week %d: people coming and going with bags" % ctx.state.week, "source": "pole camera"})


## The active stash runner of a place, or "".
func _runner(ctx: GameContext, place: String) -> String:
	var city: Dictionary = ctx.state.section(&"city_sim")
	var ids: Array = city.people.keys()
	ids.sort()
	for p: String in ids:
		if city.people[p].runs == place and city.people[p].status == "active":
			return p
	return ""


func _place_name(ctx: GameContext, place: String) -> String:
	return ctx.state.section(&"city_sim").places[place].name
