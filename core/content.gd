class_name Content
extends RefCounted
## Helpers for reading content files (gangs, templates, balance) from content/.


## Parses a JSON file. Returns null, with an error, if it is missing or broken.
## Note: JSON numbers come back as floats; wrap counts in int().
static func load_json(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Content file missing: %s" % path)
		return null
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		push_error("Content file %s, line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return null
	return json.data
