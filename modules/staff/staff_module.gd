extends GameModule
## The unit's officers and the actions each takes per week.
##
## State section "staff":
##   officers     id -> {name, skills {focus, investigation, street}, personality, flaw, experience, wage}
##   assignments  officer id -> [{job, target, hours, day, start}], cleared after jobs resolve
##   coffee_machine  whether the office has one
##   candidates   [{id, name, skills, personality, flaw, experience, wage, expires_week}]:
##                officers command has offered (officer_offered events). Everything
##                about them is shown for now (Liam, 2026-12-19). Hire with
##                StaffCommands.hire; an offer lapses after expires_week.
##   max_officers team slots
##   next_officer
##
## Wages: every officer's weekly wage is paid at the end of the week through
## money_spent (the budget module records it, if on). Rules and name pools
## in content/staff/hiring.json.
##
## Time: each officer works a day or night shift (officer.shift) and the
## week is a diary (StaffSchedule, content/staff/schedule.json). Jobs take
## hours; hours off shift are overtime, paid with the wages at the end of the
## week, and the night shift is paid a little extra. coffee_machine (bought
## with StaffCommands.buy_coffee_machine) makes tired officers lose less.

const OFFICERS_PATH := "res://content/staff/officers.json"


func register(ctx: GameContext) -> void:
	# Clear assignments at the end of the week, after every job has resolved.
	ctx.turns.add_handler(TurnRunner.WEEK_REPORT, id, _end_of_week, -10)
	ctx.bus.subscribe(&"officer_offered", func(p: Dictionary): _on_offer(ctx, float(p.get("quality", 0.5))))


func new_game(ctx: GameContext) -> void:
	var data: Dictionary = Content.load_json(OFFICERS_PATH)
	var s := state(ctx)
	s.officers = {}
	for officer: Dictionary in data.officers:
		var entry := officer.duplicate(true)
		entry.erase("id")
		entry.experience = int(entry.get("experience", 0))
		if not entry.has("shift"):
			entry.shift = String(StaffSchedule.data().default_shift)
		if not entry.has("wage"):
			entry.wage = StaffRules.wage(entry)
		s.officers[officer.id] = entry
	s.assignments = {}
	s.candidates = []
	s.max_officers = int(StaffRules.hiring().max_officers)
	s.next_officer = 1
	s.coffee_machine = false


func _end_of_week(ctx: GameContext) -> void:
	var s := state(ctx)
	var ids: Array = s.officers.keys()
	ids.sort()
	for officer_id: String in ids:
		var o: Dictionary = s.officers[officer_id]
		var wage := int(o.get("wage", 0)) + StaffSchedule.shift_premium(o)
		if wage > 0:
			ctx.bus.publish(&"money_spent", {"amount": wage, "reason": "wage, %s" % o.name})
		var overtime := StaffSchedule.overtime_pay(o, s.assignments.get(officer_id, []))
		if overtime > 0:
			ctx.bus.publish(&"money_spent", {"amount": overtime, "reason": "overtime, %s" % o.name})
	s.assignments = {}
	s.candidates = s.candidates.filter(func(c): return c.expires_week > ctx.state.week)


## Command offers an officer: make a candidate. Better quality, better officer.
func _on_offer(ctx: GameContext, quality: float) -> void:
	var s := state(ctx)
	var h := StaffRules.hiring()
	var r := rng(ctx)
	var name := ""
	var taken := {}
	for o: Dictionary in s.officers.values() + s.candidates:
		taken[o.name] = true
	for attempt in 20:
		name = "Det. %s %s" % [h.first_names[r.randi_range(0, h.first_names.size() - 1)],
			h.last_names[r.randi_range(0, h.last_names.size() - 1)]]
		if not taken.has(name):
			break
	var skills := {}
	for skill in ["focus", "investigation", "street"]:
		skills[skill] = clampi(r.randi_range(1, 5) + int(round(quality * float(h.quality_skill_bonus) * r.randf())), 1, 5)
	var c := {
		"id": "officer_%d" % s.next_officer, "name": name, "skills": skills,
		"personality": h.personalities[r.randi_range(0, h.personalities.size() - 1)],
		"flaw": h.flaws[r.randi_range(0, h.flaws.size() - 1)] if r.randf() < float(h.flaw_chance) * (1.0 - quality) else "",
		"experience": int(round(quality * float(h.max_experience) * r.randf())),
		"expires_week": ctx.state.week + int(h.offer_weeks),
		"shift": String(StaffSchedule.data().default_shift),
	}
	c.wage = StaffRules.wage(c)
	s.next_officer += 1
	s.candidates.append(c)
	ctx.bus.publish(&"candidate_offered", {"candidate": c.id})
