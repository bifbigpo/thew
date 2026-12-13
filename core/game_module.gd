class_name GameModule
extends RefCounted
## Base class for every feature module. A module touches the game only through
## the context: its own state section, phase handlers, events and pipeline
## filters. It never calls another module directly.

var id: StringName
var def: ModuleDef


## Called once when the game is built: hook phases, subscribe to events, add filters.
func register(_ctx: GameContext) -> void:
	pass


## Called for a fresh game: fill this module's state section.
func new_game(_ctx: GameContext) -> void:
	pass


## This module's own saved data.
func state(ctx: GameContext) -> Dictionary:
	return ctx.state.section(id)


## This module's random stream.
func rng(ctx: GameContext) -> RandomNumberGenerator:
	return ctx.rng.stream(id)
