extends GameModule
## Resolves each officer's job in the resolve_jobs phase. Jobs read the sim's
## truth and report what the unit learns through events, which the knowledge
## module stores:
##   fact_learned    {person, class, value, source}
##   evidence_found  {kind, person?, place?, detail, source}
##
## Jobs (content/jobs/jobs.json):
##   hand_to_hand  at a corner, Street skill. Shows criminal activity there
##                 (probable cause). Photographed the same week, it is
##                 evidence against the dealer.
##   photos        at a place. Photographs the people seen there, which
##                 identifies them.
##   pull_records  on a person whose legal name is known. Finds the next
##                 missing record: home, then car, then property.
##   phone_records on a person with a known phone number and probable cause
##                 (evidence of a crime). A subpoena gives the numbers that
##                 phone called or was called by in recent weeks, with counts.
##
## Each officer can take several actions a week, paid in action points.
##
## State section "jobs":
##   last_results  [{officer, job, target, success, summary}] from the last resolve

const RECORD_ORDER: Array[String] = ["home", "car", "property"]


func register(ctx: GameContext) -> void:
	ctx.turns.add_handler(TurnRunner.RESOLVE_JOBS, id, _resolve)


func new_game(ctx: GameContext) -> void:
	state(ctx).last_results = []


func _resolve(ctx: GameContext) -> void:
	var staff: Dictionary = ctx.state.section(&"staff")
	var work := []
	for officer_id: String in staff.assignments:
		for a: Dictionary in staff.assignments[officer_id]:
			var j := JobRules.job(a.job)
			if not j.is_empty():
				work.append({"officer": officer_id, "job": j, "target": a.target, "seq": work.size()})
	# Fixed order: hand-to-hands before photos, so photos can catch them.
	work.sort_custom(func(x, y): return x.job.order < y.job.order or (x.job.order == y.job.order and x.seq < y.seq))

	var results := []
	var buys := {}  # place id -> dealer id, for successful hand-to-hands this week
	for w: Dictionary in work:
		var officer: Dictionary = staff.officers[w.officer]
		var problem := JobRules.check(ctx, w.job.id, w.target)
		var result := {"officer": w.officer, "job": w.job.id, "target": w.target, "success": false, "summary": ""}
		if problem != "":
			result.summary = problem
		elif rng(ctx).randf() >= JobRules.chance(officer, w.job):
			result.summary = "Came back with nothing."
		else:
			result.success = true
			result.summary = call("_do_" + w.job.id, ctx, w, buys)
		results.append(result)
	state(ctx).last_results = results
	ctx.bus.publish(&"jobs_resolved", {"week": ctx.state.week, "results": results})


func _do_hand_to_hand(ctx: GameContext, w: Dictionary, buys: Dictionary) -> String:
	var city: Dictionary = ctx.state.section(&"city_sim")
	var dealer := _runner_of(city, w.target)
	var source := "hand-to-hand, %s" % _officer_name(ctx, w.officer)
	ctx.bus.publish(&"evidence_found", {"kind": "buy", "place": w.target,
		"detail": "Bought product on the corner", "source": source})
	if dealer != "":
		buys[w.target] = dealer
	return "Made a buy at %s." % city.places[w.target].name


func _do_photos(ctx: GameContext, w: Dictionary, buys: Dictionary) -> String:
	var city: Dictionary = ctx.state.section(&"city_sim")
	var place_name: String = city.places[w.target].name
	var source := "photos, %s" % _officer_name(ctx, w.officer)
	var seen := _people_seen_at(ctx, city, w.target, buys.get(w.target, ""))
	for person_id: String in seen:
		ctx.bus.publish(&"fact_learned", {"person": person_id, "class": "photo",
			"value": "Photographed at %s, week %d" % [place_name, ctx.state.week], "source": source})
	# One photographed-buy record per corner per week, however many photo runs.
	if buys.has(w.target) and not buys.has(w.target + ":photographed"):
		buys[w.target + ":photographed"] = true
		ctx.bus.publish(&"evidence_found", {"kind": "photographed_buy", "person": buys[w.target], "place": w.target,
			"detail": "Photographed selling to an undercover officer", "source": source})
	if seen.is_empty():
		return "Nobody worth photographing at %s." % place_name
	return "Photographed %d %s at %s." % [seen.size(), "person" if seen.size() == 1 else "people", place_name]


func _do_pull_records(ctx: GameContext, w: Dictionary, _buys: Dictionary) -> String:
	var city: Dictionary = ctx.state.section(&"city_sim")
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	var truth: Dictionary = city.people[w.target]
	var who := KnowledgeQueries.display_name(knowledge, w.target)
	var source := "records, %s" % _officer_name(ctx, w.officer)
	for info_class in RECORD_ORDER:
		if KnowledgeQueries.knows(knowledge, w.target, info_class):
			continue
		var value: String = truth.get(info_class, "")
		if value == "":
			value = "None on record"
		ctx.bus.publish(&"fact_learned", {"person": w.target, "class": info_class, "value": value, "source": source})
		return "Found %s's %s." % [who, info_class]
	return "Nothing new in the records on %s." % who


func _do_phone_records(ctx: GameContext, w: Dictionary, _buys: Dictionary) -> String:
	var city: Dictionary = ctx.state.section(&"city_sim")
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	var phone := KnowledgeQueries.fact(knowledge, w.target, "phone")
	var since: int = ctx.state.week - int(JobRules.data().phone_records_weeks)
	var contacts := {}
	for c: Dictionary in CityQueries.calls_on_phone(city, phone):
		if c.week >= since:
			var other: String = c.to_phone if c.from_phone == phone else c.from_phone
			contacts[other] = contacts.get(other, 0) + 1
	ctx.bus.publish(&"numbers_learned", {"phone": phone, "contacts": contacts,
		"source": "subpoena, %s" % _officer_name(ctx, w.officer)})
	return "Subpoena on %s's phone: %d numbers in contact." % [KnowledgeQueries.display_name(knowledge, w.target), contacts.size()]


## Who is around a place this week: whoever runs it, the dealer if a buy was
## made there, and people whose calls last week named the place.
func _people_seen_at(ctx: GameContext, city: Dictionary, place_id: String, dealer: String) -> Array:
	var seen := []
	if dealer != "":
		seen.append(dealer)
	var runner := _runner_of(city, place_id)
	if runner != "" and not runner in seen:
		seen.append(runner)
	for c: Dictionary in CityQueries.calls_in_week(city, ctx.state.week - 1):
		if place_id in c.mentions:
			for p: String in [c.from, c.to]:
				if not p in seen and city.people[p].status == "active":
					seen.append(p)
	return seen.slice(0, int(JobRules.data().max_people_photographed))


func _runner_of(city: Dictionary, place_id: String) -> String:
	for person_id: String in city.people:
		var p: Dictionary = city.people[person_id]
		if p.runs == place_id and p.status == "active":
			return person_id
	return ""


func _officer_name(ctx: GameContext, officer_id: String) -> String:
	return ctx.state.section(&"staff").officers[officer_id].name
