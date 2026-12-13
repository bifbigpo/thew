class_name TurnRunner
extends RefCounted
## A turn is one week, run as a fixed list of phases. Modules hang handlers on
## the phases they care about; the runner never calls a module by name.
##
## PLAN runs when a week starts: the player assigns jobs and works the wire room.
## The other phases run, in order, when the player ends the week.
## A handler is func(ctx: GameContext) -> void.

const PLAN := &"plan"
const RESOLVE_JOBS := &"resolve_jobs"
const CITY_ACTS := &"city_acts"
const INTERCEPT := &"intercept"
const CONSEQUENCES := &"consequences"
const WEEK_REPORT := &"week_report"

const PHASES: Array[StringName] = [PLAN, RESOLVE_JOBS, CITY_ACTS, INTERCEPT, CONSEQUENCES, WEEK_REPORT]

var _handlers: Dictionary = {}  # phase -> Array of {order, seq, owner, handler}
var _seq: int = 0


func add_handler(phase: StringName, owner: StringName, handler: Callable, order: int = 0) -> void:
	if not phase in PHASES:
		push_error("Module '%s' tried to hook unknown phase '%s'" % [owner, phase])
		return
	var list: Array = _handlers.get(phase, [])
	list.append({"order": order, "seq": _seq, "owner": owner, "handler": handler})
	_seq += 1
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.order < b.order or (a.order == b.order and a.seq < b.seq))
	_handlers[phase] = list


func start_week(ctx: GameContext) -> void:
	ctx.bus.publish(&"week_started", {"week": ctx.state.week})
	_run(PLAN, ctx)


## Runs every phase after PLAN, moves to the next week and starts it.
func end_week(ctx: GameContext) -> void:
	ctx.bus.publish(&"week_ending", {"week": ctx.state.week})
	for phase in PHASES.slice(1):
		_run(phase, ctx)
	ctx.state.week += 1
	start_week(ctx)


func _run(phase: StringName, ctx: GameContext) -> void:
	ctx.bus.publish(&"phase_started", {"phase": phase, "week": ctx.state.week})
	for entry: Dictionary in _handlers.get(phase, []):
		entry.handler.call(ctx)
