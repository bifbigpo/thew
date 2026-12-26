extends GameModule
## The sergeant's notes on each week (Liam, 2026-12-20): what each officer's
## actions came to, big events such as murders, and feedback on anything the
## player did. Shown as a pop-up after End Week and kept in the case files,
## every week back to the start.
##
## It only listens: every other module is optional, and a module that is off
## simply adds nothing to the notes. It reports what the unit knows, never the
## sim's truth (murders count: police hear of them anyway).
##
## Notes are gathered through the week (player actions in the plan phase, then
## each phase of End Week) and written up last thing in the week_report phase,
## then published as week_report_ready {week}.
##
## State section "weekly_report":
##   reports  [{week, squad [{name, lines [{text, ok}]}], street [], wire [], desk []}], oldest first.
##            A street/wire/desk note is a String, or {text, links [[words, {tab, id}]]}
##            where it links words to a case file of its own (a crime). Names of
##            suspects, places and items are linked when the notes are shown.
##   draft    the week being gathered: {week, events [{section, text}], officers {id -> name},
##            satisfaction, results [{officer, job, success, summary}]}

const SECTIONS: Array[String] = ["street", "wire", "desk"]


func register(ctx: GameContext) -> void:
	ctx.bus.subscribe(&"week_started", func(_p: Dictionary): _start_draft(ctx))
	ctx.turns.add_handler(TurnRunner.WEEK_REPORT, id, _write_up, 1000)
	var b := ctx.bus
	b.subscribe(&"jobs_resolved", func(p: Dictionary):
		_draft(ctx).results = (p.get("results", []) as Array).duplicate(true))
	# The player's own moves in the plan phase
	b.subscribe(&"suspect_charged", func(p: Dictionary):
		_note(ctx, "street", "Charged %s%s." % [_who(ctx, p.person),
			" with " + ChargeRules.names(p.charges) if p.has("charges") else ""]))
	b.subscribe(&"suspect_released", func(p: Dictionary):
		_note(ctx, "street", "Let %s go without charge." % _who(ctx, p.person)))
	b.subscribe(&"suspect_bailed", func(p: Dictionary):
		_note(ctx, "street", "The gang bailed %s out. Back on the street." % _who(ctx, p.person)))
	b.subscribe(&"suspect_jailed", func(p: Dictionary):
		_note(ctx, "street", "Nobody posted bail for %s. Sitting in jail." % _who(ctx, p.person)))
	b.subscribe(&"scene_report_filed", func(p: Dictionary):
		var victim := String(KnowledgeQueries.incident(ctx.state.section(&"knowledge"), p.crime).get("victim_name", ""))
		_note(ctx, "street", {"text": "Scene report on %s's murder is in the files." % victim,
			"links": [["Scene report", {"tab": "scene", "id": p.crime}]]}))
	b.subscribe(&"informant_lost", func(p: Dictionary):
		var who := _who(ctx, p.person)
		_note(ctx, "street", {"killed": "%s talked to us, and their own gang killed them for it.",
			"shot": "We lost an informant: %s was shot by a rival gang.",
			"missing": "Nobody has seen %s all week. No body, no blood, nothing."}[p.how] % who))
	b.subscribe(&"family_found", func(p: Dictionary):
		var member := FamilyQueries.member_name(ctx, p.person)
		var names := ", ".join(p.relatives.map(func(r): return FamilyQueries.short_label(ctx, p.person, r)))
		var text: String = {"home": "At %s's address: %s.", "wire": "Heard family on %s's phone: %s.", "kin": "%s's next of kin: %s."}[p.how] % [member, names]
		_note(ctx, "wire" if p.how == "wire" else "street", {"text": text, "links": [] if p.how == "kin" else [[member, {"tab": "family", "id": p.person}]]}))
	b.subscribe(&"witness_lost", func(p: Dictionary):
		var link := {"tab": "scene", "id": p.crime}
		_note(ctx, "street", {"text": {"withdrawn": "%s was threatened and took their statement back.",
			"scared": "%s was threatened. They won't open the door to us now.",
			"killed": "%s saw a murder, and the gang killed them for it."}[p.how] % WitnessQueries.name_of(ctx, p.witness),
			"links": [[WitnessQueries.name_of(ctx, p.witness), link]]}))
	b.subscribe(&"protection_dropped", func(p: Dictionary):
		_note(ctx, "desk", "No money left to protect %s. Nobody is watching their door." % WitnessQueries.name_of(ctx, p.witness)))
	b.subscribe(&"officer_hired", func(p: Dictionary):
		var name := _officer_name(ctx, p.officer)
		_draft(ctx).officers[p.officer] = name
		_note(ctx, "desk", "%s joined the unit." % name))
	b.subscribe(&"officer_dismissed", func(p: Dictionary):
		_note(ctx, "desk", "%s was let go." % _draft(ctx).officers.get(p.officer, "An officer")))
	b.subscribe(&"candidate_offered", func(p: Dictionary):
		_note(ctx, "desk", "Command sent over a candidate: %s. See the staff board." % _candidate_name(ctx, p.candidate)))
	# The wire
	b.subscribe(&"tap_started", func(p: Dictionary):
		# A tap from a warrant signed this week goes live the week after.
		var tap: Dictionary = ctx.state.section(&"wiretap").get("taps", {}).get(p.phone, {})
		var start := int(tap.get("started_week", ctx.state.week))
		var who := "%s (%s)" % [_who(ctx, p.get("person", "")), p.phone]
		if start > ctx.state.week:
			_note(ctx, "wire", "Tap on %s goes live week %d." % [who, start])
		else:
			_note(ctx, "wire", "Tap up on %s." % who))
	b.subscribe(&"tap_ended", func(p: Dictionary):
		_note(ctx, "wire", "Warrant ran out. The tap on %s (%s) is down." % [_who(ctx, p.get("person", "")), p.phone]))
	b.subscribe(&"intercepts_ready", func(p: Dictionary):
		var n := int(p.get("count", 0))
		if n > 0:
			_note(ctx, "wire", "%d new call%s on the wire to go through." % [n, "" if n == 1 else "s"]))
	# Command
	b.subscribe(&"goal_set", func(p: Dictionary):
		_note(ctx, "desk", "New orders from command: %s" % p.goal.get("text", "")))
	b.subscribe(&"request_set", func(p: Dictionary):
		_note(ctx, "desk", "Command wants a favour: %s" % p.request.get("text", "")))


func new_game(ctx: GameContext) -> void:
	state(ctx).reports = []
	_start_draft(ctx)


func _start_draft(ctx: GameContext) -> void:
	var names := {}
	if ctx.has_module(&"staff"):
		var officers: Dictionary = ctx.state.section(&"staff").get("officers", {})
		for o: String in officers:
			names[o] = String(officers[o].get("name", o))
	state(ctx).draft = {"week": ctx.state.week, "events": [], "officers": names, "results": [],
		"satisfaction": int(ctx.state.section(&"command").get("satisfaction", 0)) if ctx.has_module(&"command") else 0}


func _draft(ctx: GameContext) -> Dictionary:
	var s := state(ctx)
	if not s.has("draft") or int(s.draft.get("week", -1)) != ctx.state.week:
		_start_draft(ctx)   # a save from before this module, or a week it missed
	return s.draft


func _note(ctx: GameContext, section: String, text: Variant) -> void:
	_draft(ctx).events.append({"section": section, "text": text})


func _write_up(ctx: GameContext) -> void:
	var d := _draft(ctx)
	var week := ctx.state.week
	var r := {"week": week, "squad": _squad(ctx, d), "street": [], "wire": [], "desk": []}
	for m: Dictionary in _murders(ctx, week):
		r.street.append(m)
	for e: Dictionary in d.events:
		r[e.section].append(e.text)
	r.desk.append_array(_command(ctx, d, week))
	r.desk.append_array(_money(ctx, week))
	var s := state(ctx)
	if not s.has("reports"):
		s.reports = []
	s.reports.append(r)
	ctx.bus.publish(&"week_report_ready", {"week": week})


## Each officer, and what each of their actions came to.
func _squad(ctx: GameContext, d: Dictionary) -> Array:
	var by_officer := {}
	var order: Array = []
	for o: String in d.officers:
		order.append(o)
	if ctx.has_module(&"staff"):
		for o: String in ctx.state.section(&"staff").get("officers", {}):
			if not o in order:
				order.append(o)
	for res: Dictionary in d.results:
		var o := String(res.get("officer", ""))
		if not o in order:
			order.append(o)
		if not by_officer.has(o):
			by_officer[o] = []
		var job := JobRules.job(String(res.get("job", ""))) if ctx.has_module(&"jobs") else {}
		var job_name := String(job.get("name", String(res.get("job", "")).replace("_", " ").capitalize()))
		by_officer[o].append({"text": "%s: %s" % [job_name, res.get("summary", "")], "ok": bool(res.get("success", false))})
	var out: Array = []
	for o: String in order:
		var name: String = d.officers.get(o, _officer_name(ctx, o))
		var lines: Array = by_officer.get(o, [])
		if lines.is_empty():
			# someone who joined or left this week and had nothing planned isn't listed
			if not ctx.state.section(&"staff").get("officers", {}).has(o) or not d.officers.has(o):
				continue
			lines = [{"text": "Nothing assigned. Sat at the desk all week.", "ok": false}]
		out.append({"name": name, "lines": lines})
	return out


## Murders reported this week (knowledge keeps them as incidents).
func _murders(ctx: GameContext, week: int) -> Array:
	var out: Array = []
	if not ctx.has_module(&"knowledge"):
		return out
	var k: Dictionary = ctx.state.section(&"knowledge")
	for i: Dictionary in k.get("incidents", []):
		if int(i.get("week", 0)) != week:
			continue
		var victim := String(i.get("victim_name", ""))
		var where := String(i.get("place_name", ""))
		var kind := String(i.get("kind", "crime")).capitalize()
		var id := String(i.get("id", ""))
		var key := "crime/" + (id if id != "" else str(k.incidents.find(i)))   # as the case files key it
		out.append({"text": "%s reported%s.%s" % [kind, (" at " + where) if where != "" else "",
			(" Victim: %s." % victim) if victim != "" else ""],
			"links": [[kind, {"tab": "crimes", "id": key}]]})
	return out


func _command(ctx: GameContext, d: Dictionary, week: int) -> Array:
	var out: Array = []
	if not ctx.has_module(&"command"):
		return out
	var c: Dictionary = ctx.state.section(&"command")
	for h: Dictionary in c.get("history", []):
		if int(h.get("week", 0)) != week:
			continue
		var reason := String(h.get("reason", ""))
		if reason.begins_with("goal met: "):
			out.append("Command's goal met: %s" % reason.trim_prefix("goal met: "))
		elif reason.begins_with("goal missed: "):
			out.append("Missed command's goal: %s" % reason.trim_prefix("goal missed: "))
		elif reason.begins_with("request done: "):
			out.append("Did what command asked: %s" % reason.trim_prefix("request done: "))
		elif reason.begins_with("request ignored: "):
			out.append("Didn't do what command asked: %s" % reason.trim_prefix("request ignored: "))
	var now := int(c.get("satisfaction", 0))
	var change := now - int(d.get("satisfaction", now))
	var mood := CommandQueries.mood(now)
	if change == 0:
		out.append("Command: %s, no change (%d)." % [mood, now])
	else:
		out.append("Command: %s, %s%d this week (%d)." % [mood, "+" if change > 0 else "", change, now])
	return out


func _money(ctx: GameContext, week: int) -> Array:
	if not ctx.has_module(&"budget"):
		return []
	var b: Dictionary = ctx.state.section(&"budget")
	var wages := 0
	var lines := 0
	var spent := 0
	var funds := 0
	for e: Dictionary in b.get("ledger", []):
		if int(e.get("week", 0)) != week:
			continue
		var amount := int(e.get("amount", 0))
		if amount > 0:
			funds += amount
		elif String(e.get("reason", "")).begins_with("wage"):
			wages -= amount
		elif String(e.get("reason", "")).begins_with("Wiretap line"):
			lines -= amount
		else:
			spent -= amount
	var out: Array = []
	var costs := "Wages $%d." % wages
	if lines > 0:
		costs += " Wire lines $%d." % lines
	out.append("%s Buys and other costs $%d. Funds in $%d." % [costs, spent, funds])
	out.append("Balance: $%d." % int(b.get("balance", 0)))
	return out


func _who(ctx: GameContext, person_id: String) -> String:
	if person_id == "" or not ctx.has_module(&"knowledge"):
		return "an unknown suspect"
	var k: Dictionary = ctx.state.section(&"knowledge")
	if not k.get("people", {}).has(person_id):
		return "an unknown suspect"
	return KnowledgeQueries.display_name(k, person_id)


func _officer_name(ctx: GameContext, officer_id: String) -> String:
	return String(ctx.state.section(&"staff").get("officers", {}).get(officer_id, {}).get("name", officer_id))


func _candidate_name(ctx: GameContext, candidate_id: String) -> String:
	for c: Dictionary in ctx.state.section(&"staff").get("candidates", []):
		if c.get("id", "") == candidate_id:
			return String(c.get("name", "someone"))
	return "someone"
