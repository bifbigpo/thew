class_name GameContext
extends RefCounted
## One running game: the core services plus the loaded modules.
## Plain script with no scene nodes, so a whole game can run headless in tests.

var state := GameState.new()
var bus := EventBus.new()
var pipelines := Pipelines.new()
var turns := TurnRunner.new()
var rng := GameRng.new()
var modules: Array[GameModule] = []
var load_errors: PackedStringArray = []


static func create(enabled: PackedStringArray, modules_root: String = ModuleLoader.DEFAULT_ROOT) -> GameContext:
	var ctx := GameContext.new()
	var loader := ModuleLoader.new()
	ctx.modules = loader.load_modules(enabled, modules_root)
	ctx.load_errors = loader.errors
	for module in ctx.modules:
		module.register(ctx)
	return ctx


func new_game(seed_value: int) -> void:
	state = GameState.new()
	rng = GameRng.new(seed_value)
	for module in modules:
		module.new_game(self)
	bus.publish(&"game_started", {"seed": seed_value})
	turns.start_week(self)


func end_week() -> void:
	turns.end_week(self)


func has_module(id: StringName) -> bool:
	return get_module(id) != null


func get_module(id: StringName) -> GameModule:
	for module in modules:
		if module.id == id:
			return module
	return null


func save_to(path: String) -> Error:
	var data := {"version": GameState.SAVE_VERSION, "state": state.to_dict(), "rng": rng.to_dict()}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	# from_native keeps Godot types (ints stay ints) inside readable JSON.
	file.store_string(JSON.stringify(JSON.from_native(data), "\t"))
	return OK


func load_from(path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed == null:
		return ERR_PARSE_ERROR
	var data: Dictionary = JSON.to_native(parsed)
	if data.get("version", 0) > GameState.SAVE_VERSION:
		return ERR_FILE_UNRECOGNIZED
	state.load_dict(data.get("state", {}))
	rng.load_dict(data.get("rng", {}))
	bus.publish(&"game_loaded", {"week": state.week})
	return OK
