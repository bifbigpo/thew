extends GameModule
## The unit's officers and the one job each is given per week.
##
## State section "staff":
##   officers     id -> {name, skills {focus, investigation, street}, personality, flaw}
##   assignments  officer id -> {job, target}, cleared after jobs resolve
##
## Other modules read assignments in the resolve_jobs phase. Personality and
## flaws are stored but have no effect yet.

const OFFICERS_PATH := "res://content/staff/officers.json"


func register(ctx: GameContext) -> void:
	# Clear assignments at the end of the week, after every job has resolved.
	ctx.turns.add_handler(TurnRunner.WEEK_REPORT, id, func(c: GameContext): state(c).assignments = {})


func new_game(ctx: GameContext) -> void:
	var data: Dictionary = Content.load_json(OFFICERS_PATH)
	var s := state(ctx)
	s.officers = {}
	for officer: Dictionary in data.officers:
		var entry := officer.duplicate(true)
		entry.erase("id")
		s.officers[officer.id] = entry
	s.assignments = {}

