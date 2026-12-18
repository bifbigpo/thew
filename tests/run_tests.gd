extends SceneTree
## Headless test runner. From the repo root:
##   godot --headless --script res://tests/run_tests.gd
## Runs every test_* method in every tests/**/test_*.gd file and exits non-zero
## if any fail.

## Counts script and engine errors, so a test that crashes part-way fails
## instead of passing with no failed checks.
class ErrorCounter:
	extends Logger
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		count += 1


func _initialize() -> void:
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	var passed := 0
	var failed := 0
	for path in _find_tests("res://tests"):
		var script: Script = load(path)
		if script == null or not script.can_instantiate():
			failed += 1
			printerr("FAIL %s: script did not load" % path.get_file())
			continue
		for method: Dictionary in script.get_script_method_list():
			var name: String = method.name
			if not name.begins_with("test_"):
				continue
			var test: TestCase = script.new()
			var errors_before := errors.count
			test.call(name)
			if errors.count > errors_before:
				test.failures.append("%d script or engine error(s), see above" % (errors.count - errors_before))
			if test.failures.is_empty():
				passed += 1
			else:
				failed += 1
				for failure in test.failures:
					printerr("FAIL %s %s: %s" % [path.get_file(), name, failure])
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _find_tests(dir_path: String) -> PackedStringArray:
	var found: PackedStringArray = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return found
	for sub in dir.get_directories():
		if sub != "fixtures":
			found.append_array(_find_tests(dir_path.path_join(sub)))
	for file in dir.get_files():
		if file.begins_with("test_") and file.ends_with(".gd"):
			found.append(dir_path.path_join(file))
	return found
