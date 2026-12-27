class_name GameRng
extends RefCounted
## One random stream per module, all derived from the save's seed. A week
## replays the same way from a save, and adding or removing a module does not
## change the numbers the other modules get.

var seed_value: int = 0
var _streams: Dictionary = {}  # StringName -> RandomNumberGenerator


func _init(p_seed: int = 0) -> void:
	seed_value = p_seed


func stream(module_id: StringName) -> RandomNumberGenerator:
	if not _streams.has(module_id):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%d:%s" % [seed_value, module_id])
		_streams[module_id] = rng
	return _streams[module_id]


## One entry of a list, picked evenly.
static func pick(list: Array, r: RandomNumberGenerator) -> Variant:
	return list[r.randi_range(0, list.size() - 1)]


func to_dict() -> Dictionary:
	var states := {}
	for id: StringName in _streams:
		states[String(id)] = _streams[id].state
	return {"seed": seed_value, "streams": states}


func load_dict(data: Dictionary) -> void:
	seed_value = data.get("seed", 0)
	_streams.clear()
	var states: Dictionary = data.get("streams", {})
	for id: String in states:
		stream(StringName(id)).state = states[id]
