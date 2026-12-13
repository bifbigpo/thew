extends TestCase

const FIXTURES := "res://tests/fixtures/modules"


func _ids(modules: Array[GameModule]) -> Array:
	return modules.map(func(m): return String(m.id))


func test_dependencies_load_first() -> void:
	var loader := ModuleLoader.new()
	var modules := loader.load_modules(PackedStringArray(["beta", "alpha"]), FIXTURES)
	check_eq(_ids(modules), ["alpha", "beta"], "load order")
	check_eq(loader.errors.size(), 0, "errors")


func test_module_with_missing_dependency_is_skipped() -> void:
	var loader := ModuleLoader.new()
	var modules := loader.load_modules(PackedStringArray(["beta"]), FIXTURES)
	check_eq(_ids(modules), [], "loaded")
	check(loader.errors.size() == 1 and "needs 'alpha'" in loader.errors[0], "error names the missing module: %s" % [loader.errors])


func test_unknown_module_is_reported() -> void:
	var loader := ModuleLoader.new()
	var modules := loader.load_modules(PackedStringArray(["alpha", "nope"]), FIXTURES)
	check_eq(_ids(modules), ["alpha"], "loaded")
	check(loader.errors.size() == 1 and "nope" in loader.errors[0], "error names the unknown module")


func test_game_runs_with_a_module_switched_off() -> void:
	var ctx := GameContext.create(PackedStringArray(["alpha", "needs_missing"]), FIXTURES)
	ctx.new_game(3)
	ctx.end_week()
	check_eq(_ids(ctx.modules), ["alpha"], "loaded")
	check_eq(ctx.state.week, 2, "week")


func test_shipped_module_list_loads_cleanly() -> void:
	var loader := ModuleLoader.new()
	loader.load_modules(ModuleLoader.read_enabled())
	check_eq(loader.errors.size(), 0, "errors %s" % [loader.errors])
