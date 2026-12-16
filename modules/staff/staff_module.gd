extends GameModule
## The unit's officers and the actions each takes per week.
##
## State section "staff":
##   officers     id -> {name, skills {focus, investigation, street}, personality, flaw, experience}
##   assignments  officer id -> [{job, target}], cleared after jobs resolve
##
## Each officer has action points per week (StaffRules.action_points): base 5
## plus experience, changed by personality and flaw. The jobs module prices
## each action and checks it fits.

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
		entry.experience = int(entry.get("experience", 0))
		s.officers[officer.id] = entry
	s.assignments = {}
