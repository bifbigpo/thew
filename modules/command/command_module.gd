extends GameModule
## The chain of command and how happy it is with the unit (Liam, 2026-12-19).
## Satisfaction (0-100) moves with what the unit and the city do; the events
## and amounts are in content/command/command.json. Each week command may
## offer the unit an officer, more often and better the happier it is:
##   officer_offered {quality 0-1}
## The staff module turns the offer into a candidate the player can hire.
##
## State section "command":
##   satisfaction  0-100
##   history       [{week, change, reason}]

const RULES_PATH := "res://content/command/command.json"

var _rules: Dictionary = {}


func register(ctx: GameContext) -> void:
	_rules = Content.load_json(RULES_PATH)
	for event: String in _rules.changes:
		ctx.bus.subscribe(StringName(event), func(_p: Dictionary): _change(ctx, int(_rules.changes[event]), event))
	ctx.turns.add_handler(TurnRunner.WEEK_REPORT, id, _maybe_offer)


func new_game(ctx: GameContext) -> void:
	state(ctx).satisfaction = int(_rules.starting_satisfaction)
	state(ctx).history = []


func _change(ctx: GameContext, amount: int, reason: String) -> void:
	var s := state(ctx)
	s.satisfaction = clampi(s.satisfaction + amount, 0, 100)
	s.history.append({"week": ctx.state.week, "change": amount, "reason": reason})
	ctx.bus.publish(&"command_mood_changed", {"satisfaction": s.satisfaction})


func _maybe_offer(ctx: GameContext) -> void:
	var quality := float(state(ctx).satisfaction) / 100.0
	if rng(ctx).randf() < quality * float(_rules.max_offer_chance):
		ctx.bus.publish(&"officer_offered", {"quality": quality})

