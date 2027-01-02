class_name WiretapWarrants
extends RefCounted
## How the unit gets a wiretap (Liam, 2026-12-19). The warrant is on a
## suspect, not a phone. An officer writes the affidavit (job tap_warrant),
## which takes the week; then:
##   exhaustion  the court's check that other methods were tried and failed.
##               A placeholder for now: it always passes, but it is shown.
##   the DA      throws out wire calls that don't hold up (WiretapEvidence), then backs it at da_sure_pc probable cause; at da_maybe_pc only
##               with da_maybe_chance. Below that the job can't be given.
##   a judge     drawn at random from content/wiretap/judges.json, sets the
##               length: base_weeks + PC strength (points over da_sure_pc)
##               + the judge's modifier.
## The tap goes live the next week. While a warrant runs, a new number for the
## same suspect needs another affidavit (a week) but no new DA or judge.
## Rules in content/wiretap/wiretap.json.

const JUDGES_PATH := "res://content/wiretap/judges.json"

static var _judges: Array = []


static func judges() -> Array:
	if _judges.is_empty():
		_judges = Content.load_json(JUDGES_PATH).judges
	return _judges


## The live warrant on a person, or {} (none, or it has run out).
static func live_warrant(wire: Dictionary, person_id: String, week: int) -> Dictionary:
	var w: Dictionary = wire.get("warrants", {}).get(person_id, {})
	if w.is_empty() or int(w.ends_week) < week:
		return {}
	return w


## Why an affidavit can't be written on this person, or "".
static func check(ctx: GameContext, person_id: String) -> String:
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	var wire: Dictionary = ctx.state.section(&"wiretap")
	var phone := KnowledgeQueries.fact(knowledge, person_id, "phone")
	if phone == "":
		return "A tap needs their phone number."
	var tap: Dictionary = wire.taps.get(phone, {})
	if tap.get("status", "") == "active":
		return "That phone is already tapped."
	if not live_warrant(wire, person_id, ctx.state.week).is_empty():
		return ""  # a new number on a running warrant: no DA or judge
	var rules := WiretapRules.data()
	var pc := KnowledgeQueries.probable_cause(knowledge, person_id)
	if pc < int(rules.da_maybe_pc):
		return "The DA won't look at it below %d points of probable cause: %d so far." % [int(rules.da_maybe_pc), pc]
	return ""


## The paperwork is done: runs the checks and, if granted, sets up the tap.
## Returns {granted, summary}.
static func file(ctx: GameContext, person_id: String, r: RandomNumberGenerator) -> Dictionary:
	var why := check(ctx, person_id)
	if why != "":
		return {"granted": false, "summary": why}
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	var wire: Dictionary = ctx.state.section(&"wiretap")
	var week: int = ctx.state.week
	var name := KnowledgeQueries.display_name(knowledge, person_id)
	var phone := KnowledgeQueries.fact(knowledge, person_id, "phone")
	var running := live_warrant(wire, person_id, week)
	if not running.is_empty():
		if int(running.ends_week) < week + 1:
			return {"granted": false, "summary": "The warrant on %s runs out before the new number could go live." % name}
		_add_tap(ctx, phone, person_id, name, week + 1, int(running.ends_week))
		return {"granted": true, "summary": "Added %s's new number %s to the warrant. Live next week, until week %d." % [
			name, phone, int(running.ends_week)]}
	var rules := WiretapRules.data()
	var thrown_out := WiretapEvidence.review_note(WiretapEvidence.review(ctx, person_id))
	var pc := KnowledgeQueries.probable_cause(knowledge, person_id)
	if pc < int(rules.da_maybe_pc):
		ctx.bus.publish(&"tap_refused", {"person": person_id, "pc": pc})
		return {"granted": false, "summary": "%s%d points of probable cause left on %s: no affidavit." % [thrown_out, pc, name]}
	var exhaustion := thrown_out + "Exhaustion: passed."
	if pc < int(rules.da_sure_pc) and r.randf() >= float(rules.da_maybe_chance):
		ctx.bus.publish(&"tap_refused", {"person": person_id, "pc": pc})
		return {"granted": false, "summary": "%s The DA turned down the affidavit on %s: %d points of probable cause is too thin." % [
			exhaustion, name, pc]}
	var judge: Dictionary = GameRng.pick(judges(), r)
	var strength := maxi(pc - int(rules.da_sure_pc), 0)
	var weeks := maxi(int(rules.base_weeks) + strength + int(judge.weeks), int(rules.min_weeks))
	var start := week + 1
	var ends := start + weeks - 1
	wire.get_or_add("warrants", {})[person_id] = {"judge": judge.id, "judge_name": judge.name, "judge_trait": judge.trait,
		"pc": pc, "weeks": weeks, "written_week": week, "started_week": start, "ends_week": ends}
	_add_tap(ctx, phone, person_id, name, start, ends)
	ctx.bus.publish(&"tap_granted", {"person": person_id, "weeks": weeks, "judge": judge.id})
	# Only explain the length when PC or the judge changed it.
	var sum := length_sum(int(rules.base_weeks), strength, int(judge.weeks))
	var explained := (" (%s)" % sum) if sum != str(weeks) else ""
	return {"granted": true, "summary": "%s The DA backed it. %s (%s) signed %d weeks%s on %s. Live next week." % [
		exhaustion, judge.name, judge.trait, weeks, explained, name]}


## How the length adds up, e.g. "4 + 2 PC + 2 judge".
static func length_sum(base: int, strength: int, judge_weeks: int) -> String:
	var s := "%d" % base
	if strength > 0:
		s += " + %d PC" % strength
	if judge_weeks != 0:
		s += " %s %d judge" % ["+" if judge_weeks > 0 else "-", absi(judge_weeks)]
	return s


static func _add_tap(ctx: GameContext, phone: String, person_id: String, label: String, start: int, ends: int) -> void:
	ctx.state.section(&"wiretap").taps[phone] = {"person": person_id, "label": label,
		"started_week": start, "ends_week": ends, "status": "active"}
	ctx.bus.publish(&"tap_started", {"phone": phone, "person": person_id})
