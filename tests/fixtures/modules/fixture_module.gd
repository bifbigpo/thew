extends GameModule
## Test module: records the phases it sees in its own state section.


func register(ctx: GameContext) -> void:
	for phase in TurnRunner.PHASES:
		ctx.turns.add_handler(phase, id, _on_phase.bind(phase))


func new_game(ctx: GameContext) -> void:
	state(ctx)["log"] = []


func _on_phase(ctx: GameContext, phase: StringName) -> void:
	state(ctx)["log"].append("%d:%s" % [ctx.state.week, phase])
