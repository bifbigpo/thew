extends GameModule
## The chain of command and how happy it is with the unit (Liam, 2026-12-19).
## Satisfaction (0-100) moves with what the unit and the city do; the events
## and amounts are in content/command/command.json. Each week command may
## offer the unit an officer, more often and better the happier it is:
##   officer_offered {quality 0-1}
## The staff module turns the offer into a candidate the player can hire.
## Satisfaction also scales the unit's weekly funds (budget_at_0 to
## budget_at_100) through the "weekly_funds" pipeline.
##
## Command sets goals, one at a time: met by the deadline, satisfaction goes up;
## missed, it goes down. Events: goal_set {goal}, goal_ended {goal, met}.
##
## State section "command":
##   satisfaction  0-100
##   history       [{week, change, reason}]
##   goal          the current goal {id, text, progress, needed, set_week, due_week}, or {}
##   goals_done    [{id, text, week, met}]
##   next_goal_week

const RULES_PATH := "res://content/command/command.json"

var _rules: Dictionary = {}


func register(ctx: GameContext) -> void:
	_rules = Content.load_json(RULES_PATH)
	for event: String in _rules.changes:
		ctx.bus.subscribe(StringName(event), func(_p: Dictionary): _change(ctx, int(_rules.changes[event]), event))
	ctx.turns.add_handler(TurnRunner.WEEK_REPORT, id, _maybe_offer)
	ctx.turns.add_handler(TurnRunner.CONSEQUENCES, id, _check_goal)
	ctx.pipelines.add_filter(&"weekly_funds", id, func(amount: Variant, _c: Dictionary): return _scale_funds(ctx, amount))
	var counted := {}
	for g: Dictionary in _rules.goals:
		if g.kind == "count_event" and not counted.has(g.event):
			counted[g.event] = true
			ctx.bus.subscribe(StringName(g.event), func(_p: Dictionary): _count(ctx, g.event))


func new_game(ctx: GameContext) -> void:
	var s := state(ctx)
	s.satisfaction = int(_rules.starting_satisfaction)
	s.history = []
	s.goal = {}
	s.goals_done = []
	s.next_goal_week = ctx.state.week
	_set_goal(ctx, ctx.state.week)


func _scale_funds(ctx: GameContext, amount: Variant) -> int:
	var t := float(state(ctx).satisfaction) / 100.0
	return int(round(float(amount) * lerpf(float(_rules.budget_at_0), float(_rules.budget_at_100), t)))


func _goal_rule(goal_id: String) -> Dictionary:
	for g: Dictionary in _rules.goals:
		if g.id == goal_id:
			return g
	return {}


## first_week: the first week the goal can be worked on.
func _set_goal(ctx: GameContext, first_week: int) -> void:
	var s := state(ctx)
	if not s.goal.is_empty() or first_week < s.next_goal_week or _rules.goals.is_empty():
		return
	# Goals take turns, so the same one doesn't come twice in a row.
	var g: Dictionary = _rules.goals[s.goals_done.size() % _rules.goals.size()]
	s.goal = {"id": g.id, "text": g.text, "progress": 0, "needed": int(g.get("n", 1)),
		"set_week": first_week, "due_week": first_week + int(g.weeks) - 1}
	ctx.bus.publish(&"goal_set", {"goal": s.goal.duplicate()})


func _count(ctx: GameContext, event: String) -> void:
	var s := state(ctx)
	if s.goal.is_empty():
		return
	var g := _goal_rule(s.goal.id)
	if g.kind == "count_event" and g.event == event:
		s.goal.progress += 1


## At the end of each week: is the goal met, or past its deadline?
func _check_goal(ctx: GameContext) -> void:
	var s := state(ctx)
	if s.goal.is_empty():
		# Set at the end of this week, so it starts next week.
		_set_goal(ctx, ctx.state.week + 1)
		return
	var g := _goal_rule(s.goal.id)
	if g.kind == "tap_ready" and _tap_ready(ctx):
		s.goal.progress = 1
	var met: bool = s.goal.progress >= s.goal.needed
	if met or ctx.state.week >= s.goal.due_week:
		_change(ctx, int(g.reward if met else g.penalty), ("goal met: " if met else "goal missed: ") + s.goal.text)
		s.goals_done.append({"id": s.goal.id, "text": s.goal.text, "week": ctx.state.week, "met": met})
		ctx.bus.publish(&"goal_ended", {"goal": s.goal.duplicate(), "met": met})
		s.goal = {}
		s.next_goal_week = ctx.state.week + int(_rules.goal_gap_weeks)


## The unit could get a tap warrant: some suspect's number plus probable cause.
func _tap_ready(ctx: GameContext) -> bool:
	if not ctx.has_module(&"knowledge"):
		return false
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	for person_id: String in knowledge.people:
		if KnowledgeQueries.knows(knowledge, person_id, "phone") and KnowledgeQueries.has_probable_cause(knowledge, person_id):
			return true
	return false


func _change(ctx: GameContext, amount: int, reason: String) -> void:
	var s := state(ctx)
	s.satisfaction = clampi(s.satisfaction + amount, 0, 100)
	s.history.append({"week": ctx.state.week, "change": amount, "reason": reason})
	ctx.bus.publish(&"command_mood_changed", {"satisfaction": s.satisfaction})


func _maybe_offer(ctx: GameContext) -> void:
	var quality := float(state(ctx).satisfaction) / 100.0
	if rng(ctx).randf() < quality * float(_rules.max_offer_chance):
		ctx.bus.publish(&"officer_offered", {"quality": quality})

