extends Node
## The one autoload. Builds the game from config/modules.cfg; screens reach the
## game through Game.ctx.

var ctx: GameContext
## True once a game has been started or loaded. The office starts a new game
## itself when opened without one (e.g. run straight from the editor).
var started := false


func _ready() -> void:
	ctx = GameContext.create(ModuleLoader.read_enabled())
	for error in ctx.load_errors:
		push_warning(error)
	Settings.apply()


func new_game(seed_value: int = randi()) -> void:
	ctx.new_game(seed_value)
	started = true


func load_slot(slot: int) -> Error:
	var err := SaveSlots.load_into(ctx, slot)
	if err == OK:
		started = true
	return err
