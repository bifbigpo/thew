class_name SceneWriter
extends RefCounted
## Works out how a murder happened and words it as a scene report, from
## content/scenes/scenes.json. The colour is made up; every clue is true: the
## shooter's looks match their photo, their voice matches the wire, and the car
## is one their gang owns.

const PATH := "res://content/scenes/scenes.json"
const NUMBERS := ["No", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine"]

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = Content.load_json(PATH)
	return _data


static func time_of_day(minute: int) -> String:
	var hour := minute / 60
	if hour < 5 or hour >= 22:
		return "night"
	if hour < 8:
		return "dawn"
	return "day" if hour < 18 else "evening"


## crime: {minute, victim, shooter} (evidence module). city: city_sim's section.
## Returns {scene, victim, how (texts), witnesses [text], clues [{kind, value, witness (who saw it)}]}.
static func write(crime: Dictionary, city: Dictionary, r: RandomNumberGenerator) -> Dictionary:
	var d := data()
	var shooter: Dictionary = city.people[crime.shooter]
	var victim: Dictionary = city.people[crime.victim]
	var when := time_of_day(int(crime.get("minute", 0)))
	var car := _car_for(city, crime.shooter, r) if r.randf() < float(d.drive_by_chance) else ""
	var shots := r.randi_range(int(d.shots[0]), int(d.shots[1]))
	var words := {"victim": victim.name, "shots": NUMBERS[shots], "car": car, "voice": shooter.voice,
		"gang": city.gangs[shooter.gang].name}
	var clues := []
	var witnesses := []
	var people: Array = d.witnesses.duplicate()
	for kind: String in ["look", "car", "voice", "gang"]:
		var chance := float(d.clue_chance[kind])
		if kind == "look" and when == "night":
			chance *= float(d.night_sight)
		if (kind == "car" and car == "") or r.randf() >= chance:
			continue
		var lines: Array = d[kind]
		if kind == "look":
			var seen := _look(crime.shooter, shooter.name, int(d.max_look), r)
			words.look = seen.text
			if seen.plain:
				lines = d.look_plain
		words.witness = people.pop_at(r.randi_range(0, people.size() - 1))
		clues.append({"kind": kind, "value": words[kind], "witness": words.witness})
		witnesses.append(_pick(lines, r).format(words))
	if witnesses.is_empty():
		witnesses.append(_pick(d.nobody, r))
	return {
		"scene": _pick(d.setting[when], r),
		"victim": _pick(d.victim.get(victim.rank, d.victim.other), r).format(words),
		"how": _sentence_case(_pick(d.drive_by if car != "" else d.on_foot, r), words),
		"witnesses": witnesses, "clues": clues,
	}


## Fills in the words; a number inside a sentence is lower case.
static func _sentence_case(line: String, words: Dictionary) -> String:
	var own := words.duplicate()
	var at := line.find("{shots}")
	if at > 0 and not line.substr(0, at).ends_with(". "):
		own.shots = String(words.shots).to_lower()
	return line.format(own)


## The shooter's own car, or one belonging to someone in their gang; "" if
## the gang has none on the road.
static func _car_for(city: Dictionary, shooter_id: String, r: RandomNumberGenerator) -> String:
	var shooter: Dictionary = city.people[shooter_id]
	if shooter.car != "":
		return shooter.car
	var ids: Array = city.people.keys().filter(func(p):
		var them: Dictionary = city.people[p]
		return them.gang == shooter.gang and them.car != "" and them.status == "active" and not them.rank in GangBuilder.OUTSIDERS)
	ids.sort()
	return "" if ids.is_empty() else city.people[_pick(ids, r)].car


## What a witness remembers: man or woman, and up to `most` things that show
## in the shooter's photo. {text, plain (nothing stood out)}
static func _look(shooter_id: String, name: String, most: int, r: RandomNumberGenerator) -> Dictionary:
	var look := PortraitGenerator.suspect_look(shooter_id, name)
	var features: Array = look.features.duplicate()
	var said := []
	while said.size() < most and not features.is_empty():
		said.append(features.pop_at(r.randi_range(0, features.size() - 1)))
	var who: String = "a woman" if look.sex == "f" else "a man"
	return {"text": who + (" with " + " and ".join(said) if not said.is_empty() else ""), "plain": said.is_empty()}


static func _pick(list: Array, r: RandomNumberGenerator) -> Variant:
	return list[r.randi_range(0, list.size() - 1)]
