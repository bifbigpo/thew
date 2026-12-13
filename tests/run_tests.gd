extends SceneTree
## Headless test runner. From the repo root:
##   godot --headless --script res://tests/run_tests.gd
## Runs every test_* method in every tests/**/test_*.gd file and exits non-zero
## if any fail.

func _initialize() -> void:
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
			test.call(name)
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
