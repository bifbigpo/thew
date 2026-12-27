class_name CityMap
extends RefCounted
## Where things are in the city, from content/city/map.json. The city is the
## same in every game, so a place's spot follows from its name alone and isn't
## saved: "Dock Street and Pier Road" is where the two streets cross, "14 Ferry
## Road" is that far along Ferry Road, "Flat 3, Dock House" is the block of
## flats called Dock House. Distances are in map pixels.

const PATH := "res://content/city/map.json"
const NOWHERE := Vector2(-1, -1)
const LAST_NUMBER := 120         # the highest house number on a street
const DOOR := 13.0               # how far a house stands from the middle of its street
const SAME_SPOT := 24.0          # corners closer than this are one junction

static var _data: Dictionary = {}
static var _lines: Dictionary = {}
static var _spots: Dictionary = {}
static var _corners: Dictionary = {}   # street names, joined -> their junctions


static func data() -> Dictionary:
	if _data.is_empty():
		_data = Content.load_json(PATH)
	return _data


static func size() -> Vector2:
	return _point(data().size)


## A street as the points it runs through, or an empty line if there's no such street.
static func street(name: String) -> PackedVector2Array:
	if not _lines.has(name):
		var line := PackedVector2Array()
		for p: Array in data().streets.get(name, []):
			line.append(_point(p))
		_lines[name] = line
	return _lines[name]


## The spot of a corner or address, or NOWHERE if its streets aren't on the map.
static func locate(name: String) -> Vector2:
	if not _spots.has(name):
		_spots[name] = _find(name).round()
	return _spots[name]


## How far apart two places are, by name. INF if either isn't on the map.
static func distance(a: String, b: String) -> float:
	var from := locate(a)
	var to := locate(b)
	return INF if NOWHERE in [from, to] else from.distance_to(to)


## Every junction between the streets given, named "A and B", one name each.
static func corners(streets: Array) -> Array[String]:
	var key := "|".join(streets)
	if _corners.has(key):
		return _corners[key].duplicate()
	var out: Array[String] = []
	for i in streets.size():
		for j in range(i + 1, streets.size()):
			var at := _crossing(street(streets[i]), street(streets[j]))
			var name := "%s and %s" % [streets[i], streets[j]]
			if at != NOWHERE and not out.any(func(c): return locate(c).distance_to(at) < SAME_SPOT):
				out.append(name)
	_corners[key] = out
	return out.duplicate()


static func _find(name: String) -> Vector2:
	if name.contains(" and "):
		var a := street(name.get_slice(" and ", 0))
		var b := street(name.get_slice(" and ", 1))
		var at := _crossing(a, b)
		return at if at != NOWHERE else _between(a, b)   # an older save's corner of streets that never meet
	if name.begins_with("Flat "):
		var block: Array = data().flats.get(name.get_slice(", ", 1).trim_suffix(" House"), [])
		var flat := maxi(name.get_slice(",", 0).trim_prefix("Flat ").to_int() - 1, 0)
		return NOWHERE if block.is_empty() else _point(block) + Vector2(flat % 5 * 4 - 8, flat / 5 % 8 * 2 - 7)
	var number := name.get_slice(" ", 0)
	var line := street(name.trim_prefix(number + " "))
	return NOWHERE if line.is_empty() or not number.is_valid_int() else _door(line, number.to_int())


## Where a house stands: along the street by its number, odd numbers on one side.
static func _door(line: PackedVector2Array, number: int) -> Vector2:
	var length := 0.0
	for i in line.size() - 1:
		length += line[i].distance_to(line[i + 1])
	var left := length * clampf(float(number) / (LAST_NUMBER + 1), 0.0, 1.0)
	for i in line.size() - 1:
		var step := line[i].distance_to(line[i + 1])
		if left <= step or i == line.size() - 2:
			var along := line[i].direction_to(line[i + 1])
			var side := Vector2(-along.y, along.x) * (DOOR if number % 2 == 0 else -DOOR)
			var at := line[i] + along * minf(left, step) + side
			return at.clamp(Vector2(6, 6), size() - Vector2(6, 6))
		left -= step
	return line[0]


## Where two streets cross or meet, or NOWHERE.
static func _crossing(a: PackedVector2Array, b: PackedVector2Array) -> Vector2:
	for i in a.size() - 1:
		for j in b.size() - 1:
			var near := Geometry2D.get_closest_points_between_segments(a[i], a[i + 1], b[j], b[j + 1])
			if near[0].distance_to(near[1]) < 1.0:
				return near[0].round()
	return NOWHERE


## Halfway across the gap between two streets, where it is narrowest.
static func _between(a: PackedVector2Array, b: PackedVector2Array) -> Vector2:
	var best := NOWHERE
	var gap := INF
	for i in a.size() - 1:
		for j in b.size() - 1:
			var near := Geometry2D.get_closest_points_between_segments(a[i], a[i + 1], b[j], b[j + 1])
			if near[0].distance_to(near[1]) < gap:
				gap = near[0].distance_to(near[1])
				best = (near[0] + near[1]) / 2.0
	return best


static func _point(p: Array) -> Vector2:
	return Vector2(p[0], p[1])
