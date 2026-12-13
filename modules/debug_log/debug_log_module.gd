extends GameModule
## Example module: prints each phase of the week. It shows the least a module
## needs and is safe to remove from config/modules.cfg.


func register(ctx: GameContext) -> void:
	for phase in TurnRunner.PHASES:
		ctx.turns.add_handler(phase, id, _on_phase.bind(phase))


func new_game(ctx: GameContext) -> void:
	state(ctx)["phases_seen"] = 0


func _on_phase(ctx: GameContext, phase: StringName) -> void:
	state(ctx)["phases_seen"] += 1
	print("[debug_log] week %d: %s" % [ctx.state.week, phase])
