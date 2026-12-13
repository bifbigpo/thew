class_name ModuleLoader
extends RefCounted
## Reads the enabled list, loads each module's manifest, checks dependencies and
## returns the modules in dependency order. A module whose dependency is not
## enabled is skipped, and errors says why.

const DEFAULT_CONFIG := "res://config/modules.cfg"
const DEFAULT_ROOT := "res://modules"

var errors: PackedStringArray = []


static func read_enabled(config_path: String = DEFAULT_CONFIG) -> PackedStringArray:
	var cfg := ConfigFile.new()
	if cfg.load(config_path) != OK:
		push_error("Could not read module list at %s" % config_path)
		return PackedStringArray()
	return PackedStringArray(cfg.get_value("modules", "enabled", []))


func load_modules(enabled: PackedStringArray, root: String = DEFAULT_ROOT) -> Array[GameModule]:
	errors.clear()
	var defs := {}  # String id -> ModuleDef
	for id in enabled:
		var def := _load_def(id, root)
		if def != null:
			defs[id] = def

	# Drop modules with a missing dependency. Repeat, because one drop can cascade.
	var changed := true
	while changed:
		changed = false
		for id: String in defs.keys():
			for dep: StringName in defs[id].depends_on:
				if not defs.has(String(dep)):
					errors.append("Module '%s' needs '%s', which is not enabled. Skipped." % [id, dep])
					defs.erase(id)
					changed = true
					break

	var ordered: Array[GameModule] = []
	var done := {}
	for id in enabled:
		if defs.has(id):
			_visit(id, defs, {}, done, ordered)
	return ordered


func _load_def(id: String, root: String) -> ModuleDef:
	var path := "%s/%s/module.tres" % [root, id]
	if not ResourceLoader.exists(path):
		errors.append("Module '%s' has no manifest at %s. Skipped." % [id, path])
		return null
	var def := load(path) as ModuleDef
	if def == null or def.module_script == null:
		errors.append("Module '%s' has a broken manifest at %s. Skipped." % [id, path])
		return null
	if String(def.id) != id:
		errors.append("Manifest at %s says its id is '%s', not '%s'. Skipped." % [path, def.id, id])
		return null
	return def


func _visit(id: String, defs: Dictionary, visiting: Dictionary, done: Dictionary, out: Array[GameModule]) -> void:
	if done.has(id):
		return
	if visiting.has(id):
		errors.append("Module dependency cycle at '%s'." % id)
		return
	visiting[id] = true
	for dep: StringName in defs[id].depends_on:
		_visit(String(dep), defs, visiting, done, out)
	visiting.erase(id)
	done[id] = true
	var module: GameModule = defs[id].module_script.new()
	module.id = defs[id].id
	module.def = defs[id]
	out.append(module)
