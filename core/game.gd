extends Node
## The one autoload. Builds the game from config/modules.cfg; screens reach the
## game through Game.ctx.

var ctx: GameContext


func _ready() -> void:
	ctx = GameContext.create(ModuleLoader.read_enabled())
	for error in ctx.load_errors:
		push_warning(error)
