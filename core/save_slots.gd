class_name SaveSlots
extends RefCounted
## Numbered save slots in user://saves/. Each slot is one GameContext save file.

const COUNT := 3
const DIR := "user://saves"

static var dir := DIR   # tests point this elsewhere


static func path(slot: int) -> String:
	return dir.path_join("slot_%d.json" % slot)


static func exists(slot: int) -> bool:
	return FileAccess.file_exists(path(slot))


static func save(ctx: GameContext, slot: int) -> Error:
	DirAccess.make_dir_recursive_absolute(dir)
	return ctx.save_to(path(slot))


static func load_into(ctx: GameContext, slot: int) -> Error:
	return ctx.load_from(path(slot))


## A one-line description of what's in a slot, e.g. "WEEK 4  19 DEC 13:10".
static func describe(slot: int) -> String:
	if not exists(slot):
		return "EMPTY"
	var week := "?"
	var file := FileAccess.open(path(slot), FileAccess.READ)
	if file:
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if parsed is Dictionary:
			var data: Dictionary = JSON.to_native(parsed)
			week = str(data.get("state", {}).get("week", "?"))
	var t := Time.get_datetime_dict_from_unix_time(FileAccess.get_modified_time(path(slot)) + _utc_offset())
	const MONTHS := ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
	return "WEEK %s  %d %s %02d:%02d" % [week, t.day, MONTHS[t.month - 1], t.hour, t.minute]


static func _utc_offset() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60
