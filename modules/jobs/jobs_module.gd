extends GameModule
## Resolves each officer's job in the resolve_jobs phase. Jobs read the sim's
## truth and report what the unit learns through events, which the knowledge
## module stores:
##   fact_learned    {person, class, value, source}
##   evidence_found  {kind, person?, place?, detail, source}
##
## Jobs (content/jobs/jobs.json):
##   hand_to_hand  at a corner, Street skill. Goes through the money taker and
##                 the runner. Shows criminal activity there. Photographed the
##                 same week, it is evidence against both. Sometimes gets the
##                 money taker's phone number.
##   photos        at a place. Photographs the people seen there, which
##                 identifies them, and shows each corner worker's job.
##   stop_and_id   at a corner. Stops someone seen there and gets their legal name.
##   follow        on a photographed person, Focus skill. Can lead to their home,
##                 a meet (whoever they called about business last week is
##                 photographed with them), or a stash house (for stash runners,
##                 captains and lieutenants: the stash their crew uses),
##                 which counts against them too. It may also catch them in
##                 something criminal with someone else from the gang
##                 (follow_crimes in jobs.json): evidence against both.
##                 Smart suspects may lose the tail.
##   arrest        on a known person with probable cause. Gets their name, and
##                 their phone is seized: its number and recent contacts.
##                 They are held until the player charges or releases them
##                 (JobCommands.charge / release); anyone still held at the end
##                 of the following week is released.
##   ask_narcotics asks narcotics about the gang (a new lieutenant's street name
##                 and a corner their crew works) or about one known person
##                 (their legal name, or for higher ranks only a street name).
##                 Disciplined gangs leave them nothing.
##   pull_records  on a person whose legal name is known. Finds the next
##                 missing record: home, then car, then property.
##   phone_records on a person with a known phone number and probable cause
##                 (evidence of a crime). A subpoena gives the numbers that
##                 phone called or was called by in recent weeks, with counts.
##
## A job marked "module" in jobs.json belongs to that module: the job is
## announced with run_job {officer, officer_name, job, target, summary, paid} and
## the module fills in summary, and sets paid to false if no money changed hands. It can add checks on the "job_check" pipeline
## (value: the reason it can't be done, "" if it can; context {job, target}).
##
## Each officer's actions sit on the weekly schedule (StaffSchedule) and are
## resolved in time order, so an earlier job's findings count for a later one.
## An officer short of sleep works at the schedule's tired effect.
## Jobs with a money_cost publish money_spent when they succeed and someone was
## there to pay; the budget
## module, if on, records it, and JobCommands.plan checks there is money.
##
## State section "jobs":
##   last_results  [{officer, job, target, success, summary, tired}] from the last resolve
##   custody       person id -> {week}: people arrested and not yet charged or released
##   charged       person id -> {week, charges, pc, outcome}: the last time they were
##                 charged (see ChargeRules), their probable cause then, and whether
##                 the gang "bailed" them or they are "jailed"

const RECORD_ORDER: Array[String] = ["home", "car", "property"]


func register(ctx: GameContext) -> void:
	ctx.turns.add_handler(TurnRunner.RESOLVE_JOBS, id, _resolve)
	ctx.turns.add_handler(TurnRunner.CONSEQUENCES, id, _release_overdue)
	# Anyone arrested, by a job here or by another module (a raid), is held.
	ctx.bus.subscribe(&"person_arrested", func(p: Dictionary):
		if not state(ctx).custody.has(p.person):
			state(ctx).custody[p.person] = {"week": ctx.state.week})
	ctx.bus.subscribe(&"custody_extended", func(p: Dictionary):
		if state(ctx).custody.has(p.person):
			state(ctx).custody[p.person].week = ctx.state.week)
	ctx.bus.subscribe(&"suspect_bailed", func(p: Dictionary): _set_outcome(ctx, p.person, "bailed"))
	ctx.bus.subscribe(&"suspect_jailed", func(p: Dictionary): _set_outcome(ctx, p.person, "jailed"))


func new_game(ctx: GameContext) -> void:
	state(ctx).last_results = []
	state(ctx).custody = {}
	state(ctx).charged = {}


func _set_outcome(ctx: GameContext, person_id: String, outcome: String) -> void:
	var charged: Dictionary = state(ctx).get("charged", {})
	if charged.has(person_id):
		charged[person_id].outcome = outcome


func _release_overdue(ctx: GameContext) -> void:
	for person_id: String in state(ctx).custody.keys():
		if state(ctx).custody[person_id].week < ctx.state.week:
			JobCommands.release(ctx, person_id)


func _resolve(ctx: GameContext) -> void:
	var staff: Dictionary = ctx.state.section(&"staff")
	var work := []
	for officer_id: String in staff.assignments:
		var actions: Array = staff.assignments[officer_id]
		for a: Dictionary in actions:
			var j := JobRules.job(a.job)
			if not j.is_empty():
				work.append({"officer": officer_id, "job": j, "target": a.target, "seq": work.size(),
					"start": StaffSchedule.start_of(a), "end": StaffSchedule.end_of(a),
					"effect": StaffSchedule.effectiveness(staff.officers[officer_id], actions, a, bool(staff.get("coffee_machine", false)))})
	# The week plays out in time order. Photos taken while a hand-to-hand is
	# going on at the same place wait for it, so they can catch the sale.
	for w: Dictionary in work:
		w.key = w.start
		if w.job.id == "photos":
			for b: Dictionary in work:
				if b.job.id == "hand_to_hand" and b.target == w.target and b.start < w.end and w.start < b.end:
					w.key = maxi(w.key, b.start)
	work.sort_custom(func(x, y):
		if x.key != y.key:
			return x.key < y.key
		return x.job.order < y.job.order or (x.job.order == y.job.order and x.seq < y.seq))

	var results := []
	var buys := {}  # place id -> dealer ids, for successful hand-to-hands this week (and when)
	for w: Dictionary in work:
		var officer: Dictionary = staff.officers[w.officer]
		var problem := JobRules.check(ctx, w.job.id, w.target)
		var result := {"officer": w.officer, "job": w.job.id, "target": w.target, "success": false, "summary": "",
			"tired": w.effect < 1.0}
		if problem != "":
			result.summary = problem
		elif not w.job.get("never_fails", false) and rng(ctx).randf() >= JobRules.chance(officer, w.job) * w.effect:
			result.summary = "Came back with nothing, too tired to see straight." if w.effect < 1.0 else "Came back with nothing."
		else:
			result.success = true
			if w.job.has("module"):
				var run := {"officer": w.officer, "officer_name": officer.name, "job": w.job.id,
					"target": w.target, "summary": "", "paid": true}
				ctx.bus.publish(&"run_job", run)
				result.summary = run.summary if run.summary != "" else "Nothing came of it."
				w.paid = run.paid
			else:
				result.summary = call("_do_" + w.job.id, ctx, w, buys)
			var money := JobRules.cost(ctx, w.job.id, w.target)
			if money > 0 and w.get("paid", true):
				ctx.bus.publish(&"money_spent", {"amount": money, "reason": w.job.name})
		results.append(result)
	state(ctx).last_results = results
	ctx.bus.publish(&"jobs_resolved", {"week": ctx.state.week, "results": results})


func _do_hand_to_hand(ctx: GameContext, w: Dictionary, buys: Dictionary) -> String:
	var city: Dictionary = ctx.state.section(&"city_sim")
	var sellers := _sellers_at(city, w.target)
	if sellers.is_empty():
		w.paid = false
		return "Nobody is selling at %s right now." % city.places[w.target].name
	var source := "hand-to-hand, %s" % _officer_name(ctx, w.officer)
	ctx.bus.publish(&"evidence_found", {"kind": "buy", "place": w.target,
		"detail": "Bought product on the corner", "source": source})
	buys[w.target] = sellers
	if not buys.has(w.target + ":spans"):
		buys[w.target + ":spans"] = []
	buys[w.target + ":spans"].append(Vector2i(w.get("start", 0), w.get("end", 0)))
	if rng(ctx).randf() < float(JobRules.data().phone_from_buy_chance):
		var dealer: String = sellers[0]
		ctx.bus.publish(&"fact_learned", {"person": dealer, "class": "phone",
			"value": city.people[dealer].phone, "source": source})
		return "Made a buy at %s and got the dealer's number." % city.places[w.target].name
	return "Made a buy at %s." % city.places[w.target].name


func _do_photos(ctx: GameContext, w: Dictionary, buys: Dictionary) -> String:
	var city: Dictionary = ctx.state.section(&"city_sim")
	var place_name: String = city.places[w.target].name
	var source := "photos, %s" % _officer_name(ctx, w.officer)
	var seen := _people_seen_at(ctx, city, w.target, buys.get(w.target, []))
	for person_id: String in seen:
		ctx.bus.publish(&"fact_learned", {"person": person_id, "class": "photo",
			"value": "Photographed at %s, week %d" % [place_name, ctx.state.week], "source": source})
		var person: Dictionary = city.people[person_id]
		if person.works == w.target or person.runs == w.target:
			ctx.bus.publish(&"fact_learned", {"person": person_id, "class": "role",
				"value": "%s at %s" % [KnowledgeQueries.POST_NAMES.get(person.rank, person.rank), place_name], "source": source})
	# A buy is caught on camera when the photos were being taken while it
	# happened. One photographed-buy record per seller per corner per week.
	var caught := false
	for span: Vector2i in buys.get(w.target + ":spans", []):
		caught = caught or (span.x < int(w.get("end", 0)) and int(w.get("start", 0)) < span.y)
	if caught and not buys.has(w.target + ":photographed"):
		buys[w.target + ":photographed"] = true
		for seller: String in buys[w.target]:
			var what := "taking the money" if city.people[seller].rank == "money_taker" else "handing over product"
			ctx.bus.publish(&"evidence_found", {"kind": "photographed_buy", "person": seller, "place": w.target,
				"detail": "Photographed %s in a sale to an undercover officer" % what, "source": source})
	# People coming and going from a stash house: evidence of what it is.
	if city.places[w.target].kind == "stash_house" and not seen.is_empty() and not buys.has(w.target + ":traffic"):
		buys[w.target + ":traffic"] = true
		ctx.bus.publish(&"evidence_found", {"kind": "stash_traffic", "place": w.target,
			"detail": "Photographed people coming and going with bags", "source": source})
	if seen.is_empty():
		return "Nobody worth photographing at %s." % place_name
	return "Photographed %d %s at %s." % [seen.size(), "person" if seen.size() == 1 else "people", place_name]


func _do_stop_and_id(ctx: GameContext, w: Dictionary, buys: Dictionary) -> String:
	var city: Dictionary = ctx.state.section(&"city_sim")
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	var place_name: String = city.places[w.target].name
	var seen := _people_seen_at(ctx, city, w.target, buys.get(w.target, []))
	var unnamed := seen.filter(func(p): return not KnowledgeQueries.knows(knowledge, p, "name"))
	if unnamed.is_empty():
		return "Stopped people at %s; nobody new." % place_name
	# Prefer someone the unit already has on the board.
	var known := unnamed.filter(func(p): return knowledge.people.has(p))
	var person: String = (known if not known.is_empty() else unnamed)[0]
	ctx.bus.publish(&"fact_learned", {"person": person, "class": "name",
		"value": city.people[person].name, "source": "stop and ID, %s" % _officer_name(ctx, w.officer)})
	return "Stopped and ID'd %s at %s." % [city.people[person].name, place_name]


func _do_follow(ctx: GameContext, w: Dictionary, _buys: Dictionary) -> String:
	var city: Dictionary = ctx.state.section(&"city_sim")
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	var person: Dictionary = city.people[w.target]
	var who := KnowledgeQueries.display_name(knowledge, w.target)
	if person.status != "active":
		return "Couldn't find %s on the street." % who
	var r := rng(ctx)
	if r.randf() < float(person.smarts) * float(JobRules.data().follow_lost_per_smarts):
		return "%s spotted the tail and lost us." % who
	var source := "follow, %s" % _officer_name(ctx, w.officer)
	var crime := _catch_crime(ctx, w.target, source)
	var lead := _follow_lead(ctx, w.target, who, source, crime == "")
	if crime == "" and lead == "":
		return "Followed %s all week. Nothing new." % who
	return " ".join([lead, crime].filter(func(t): return t != ""))


## Catches someone being followed in something criminal, if it happens while
## the officer is watching. Returns what was seen, or "".
func _catch_crime(ctx: GameContext, target: String, source: String) -> String:
	var city: Dictionary = ctx.state.section(&"city_sim")
	var rules := JobRules.data()
	var r := rng(ctx)
	if r.randf() >= float(rules.follow_crime_chance):
		return ""
	var leader_shows: bool = r.randf() < float(rules.follow_leader_shows)
	var me: String = city.people[target].rank
	var chances := []
	for other: String in CallGenerator.linked_people(city, target):
		var them: String = city.people[other].rank
		if them == "leader" and not leader_shows:
			continue
		for c: Dictionary in rules.follow_crimes:
			if [me, them] in c.pairs or [them, me] in c.pairs:
				chances.append({"crime": c, "with": other})
	if chances.is_empty():
		return ""
	var pick: Dictionary = GameRng.pick(chances, r)
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	var who := KnowledgeQueries.display_name(knowledge, target)
	ctx.bus.publish(&"fact_learned", {"person": pick.with, "class": "photo",
		"value": "Photographed with %s, week %d" % [who, ctx.state.week], "source": source})
	var detail: String = pick.crime.words.format({"a": who, "b": KnowledgeQueries.display_name(knowledge, pick.with)})
	# The same photo goes in both files.
	for person_id: String in [target, pick.with]:
		ctx.bus.publish(&"evidence_found", {"kind": pick.crime.kind, "person": person_id, "detail": detail, "source": source})
	return detail + ". Evidence against both."


## Where following someone leads: their stash house, a meet or their home.
## Returns what was learned, or "" if there is nothing new.
func _follow_lead(ctx: GameContext, target: String, who: String, source: String, meets: bool) -> String:
	var city: Dictionary = ctx.state.section(&"city_sim")
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	var person: Dictionary = city.people[target]
	var r := rng(ctx)
	var leads := []
	var stash := _stash_of(city, target)
	if stash != "":
		leads.append("stash")
	var partners := _business_partners(city, target, ctx.state.week - 1)
	if meets and not partners.is_empty():
		leads.append("meet")
	if not KnowledgeQueries.knows(knowledge, target, "home") and person.home != "":
		leads.append("home")
	if leads.is_empty():
		return ""
	match GameRng.pick(leads, r):
		"stash":
			var name: String = city.places[stash].name
			ctx.bus.publish(&"evidence_found", {"kind": "stash_traffic", "person": target, "place": stash,
				"detail": "Followed %s to %s; they left with a bag" % [who, name], "source": source})
			return "Followed %s to %s. Looks like a stash house." % [who, name]
		"meet":
			var other: String = GameRng.pick(partners, r)
			ctx.bus.publish(&"fact_learned", {"person": other, "class": "photo",
				"value": "Photographed meeting %s, week %d" % [who, ctx.state.week], "source": source})
			return "Followed %s to a meet and photographed who they met." % who
		_:
			ctx.bus.publish(&"fact_learned", {"person": target, "class": "home", "value": person.home, "source": source})
			return "Followed %s home: %s." % [who, person.home]


## The stash house a person's crew uses, if following them would lead there.
func _stash_of(city: Dictionary, person_id: String) -> String:
	var person: Dictionary = city.people[person_id]
	var head := ""   # a captain, or the right hand in a gang without captains
	match person.rank:
		"stash_runner":
			return person.runs
		"captain", "right_hand":
			head = person_id
		"lieutenant":
			head = person.boss
		_:
			return ""
	var ids: Array = city.people.keys()
	ids.sort()
	for p: String in ids:
		if city.people[p].rank == "stash_runner" and city.people[p].boss == head and city.people[p].runs != "":
			return city.people[p].runs
	return ""


## People this person talked business with (pertinent calls) in a week.
func _business_partners(city: Dictionary, person_id: String, week: int) -> Array:
	var out := []
	for c: Dictionary in CityQueries.calls_in_week(city, week):
		if not c.pertinent:
			continue
		var other: String = c.to if c.from == person_id else (c.from if c.to == person_id else "")
		if other != "" and not other in out and city.people[other].status == "active":
			out.append(other)
	out.sort()
	return out


func _do_arrest(ctx: GameContext, w: Dictionary, _buys: Dictionary) -> String:
	var city: Dictionary = ctx.state.section(&"city_sim")
	var person: Dictionary = city.people[w.target]
	if person.status != "active":
		return "Couldn't find them on the street."
	var thrown_out := _da_review(ctx, w.target)
	if not KnowledgeQueries.has_probable_cause(ctx.state.section(&"knowledge"), w.target):
		w.paid = false
		return thrown_out + "Not enough left to arrest them."
	var source := "arrest, %s" % _officer_name(ctx, w.officer)
	ctx.bus.publish(&"person_arrested", {"person": w.target})
	ctx.bus.publish(&"fact_learned", {"person": w.target, "class": "name", "value": person.name, "source": source})
	ctx.bus.publish(&"fact_learned", {"person": w.target, "class": "phone", "value": person.phone, "source": "seized phone"})
	ctx.bus.publish(&"numbers_learned", {"phone": person.phone,
		"contacts": _contacts(city, person.phone, ctx.state.week), "source": "seized phone"})
	ctx.bus.publish(&"evidence_found", {"kind": "arrest", "person": w.target,
		"detail": "Arrested", "source": source})
	return thrown_out + "Arrested %s and seized their phone. Charge them or let them go from their file." % person.name


func _do_ask_narcotics(ctx: GameContext, w: Dictionary, _buys: Dictionary) -> String:
	if w.target == JobRules.GANG_TARGET:
		return _narcotics_on_gang(ctx)
	return _narcotics_on_person(ctx, w.target)


## Asked about the gang: a lieutenant the unit hasn't heard of, and a corner
## their crew works.
func _narcotics_on_gang(ctx: GameContext) -> String:
	var city: Dictionary = ctx.state.section(&"city_sim")
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	if float(city.gang.discipline) > float(JobRules.data().narcotics_max_discipline):
		return "Narcotics has nothing on this crew."
	for p: String in CityQueries.people_with_rank(city, "lieutenant", city.gang.id):
		if city.people[p].status != "active" or knowledge.people.has(p):
			continue
		ctx.bus.publish(&"fact_learned", {"person": p, "class": "street_name", "value": city.people[p].alias, "source": "narcotics"})
		var corners := CityQueries.corners_of(city, p)
		if corners.is_empty():
			return "Narcotics has heard of a lieutenant called %s." % city.people[p].alias
		ctx.bus.publish(&"evidence_found", {"kind": "tip", "place": corners[0],
			"detail": "Narcotics says %s's crew sells here" % city.people[p].alias, "source": "narcotics"})
		return "Narcotics says %s's crew works %s." % [city.people[p].alias, city.places[corners[0]].name]
	return "Narcotics has nothing new on the gang."


## Asked about a person: their legal name, if they are low enough down for
## narcotics to have dealt with them, otherwise their street name.
func _narcotics_on_person(ctx: GameContext, person_id: String) -> String:
	var city: Dictionary = ctx.state.section(&"city_sim")
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	var person: Dictionary = city.people[person_id]
	var who := KnowledgeQueries.display_name(knowledge, person_id)
	if float(city.gangs[person.gang].discipline) <= float(JobRules.data().narcotics_max_discipline):
		if not KnowledgeQueries.knows(knowledge, person_id, "name") and person.rank in JobRules.data().narcotics_named_ranks:
			ctx.bus.publish(&"fact_learned", {"person": person_id, "class": "name", "value": person.name, "source": "narcotics"})
			return "Narcotics knows %s as %s." % [who, person.name]
		if not KnowledgeQueries.knows(knowledge, person_id, "street_name") and person.alias != "":
			ctx.bus.publish(&"fact_learned", {"person": person_id, "class": "street_name", "value": person.alias, "source": "narcotics"})
			return "Narcotics says %s goes by %s." % [who, person.alias]
	return "Narcotics has nothing new on %s." % who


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
	var thrown_out := _da_review(ctx, w.target)
	if not KnowledgeQueries.has_probable_cause(knowledge, w.target):
		w.paid = false
		return thrown_out + "Not enough left for a subpoena."
	var contacts := _contacts(city, phone, ctx.state.week)
	ctx.bus.publish(&"numbers_learned", {"phone": phone, "contacts": contacts,
		"source": "subpoena, %s" % _officer_name(ctx, w.officer)})
	return thrown_out + "Subpoena on %s's phone: %d numbers in contact." % [KnowledgeQueries.display_name(knowledge, w.target), contacts.size()]


## The DA looks over the evidence before the unit acts on it, and may throw
## some out (evidence_reviewed). Returns what to tell the player, or "".
func _da_review(ctx: GameContext, person_id: String) -> String:
	var review := {"person": person_id, "note": ""}
	ctx.bus.publish(&"evidence_reviewed", review)
	return review.note


## Numbers a phone called or was called by in recent weeks, with counts.
func _contacts(city: Dictionary, phone: String, week: int) -> Dictionary:
	var since: int = week - int(JobRules.data().phone_records_weeks)
	var contacts := {}
	for c: Dictionary in CityQueries.calls_on_phone(city, phone):
		if c.week >= since:
			var other: String = c.to_phone if c.from_phone == phone else c.from_phone
			contacts[other] = contacts.get(other, 0) + 1
	return contacts


## Who is around a place this week: whoever sold at a buy there, its corner
## boss and crew, and people whose calls last week named the place.
func _people_seen_at(ctx: GameContext, city: Dictionary, place_id: String, sellers: Array) -> Array:
	var seen := sellers.duplicate()
	var ids: Array = city.people.keys()
	ids.sort()
	for p: String in ids:
		var person: Dictionary = city.people[p]
		if (person.runs == place_id or person.works == place_id) and person.status == "active" and not p in seen:
			seen.append(p)
	for c: Dictionary in CityQueries.calls_in_week(city, ctx.state.week - 1):
		if place_id in c.mentions:
			for p: String in [c.from, c.to]:
				if not p in seen and city.people[p].status == "active" and not city.people[p].rank in GangBuilder.CIVILIANS:
					seen.append(p)
	return seen.slice(0, int(JobRules.data().max_people_photographed))


## The active money taker and runner on a corner: who a buy goes through.
func _sellers_at(city: Dictionary, place_id: String) -> Array:
	var out := []
	for role in ["money_taker", "runner"]:
		for p: String in CityQueries.on_corner(city, place_id, role):
			if city.people[p].status == "active":
				out.append(p)
	return out


func _officer_name(ctx: GameContext, officer_id: String) -> String:
	return ctx.state.section(&"staff").officers[officer_id].name
