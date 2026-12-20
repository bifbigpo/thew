class_name WiretapQueries
extends RefCounted
## Read-only questions about the wiretap state section.


## Taps not yet ended: live now, or granted and going live next week.
static func active_taps(wire: Dictionary) -> Array:
	var out: Array = wire.taps.keys().filter(func(p): return wire.taps[p].status == "active")
	out.sort()
	return out


static func intercepts_for_week(wire: Dictionary, week: int) -> Array:
	return wire.intercepts.filter(func(i): return i.week == week)


static func unread_count(wire: Dictionary) -> int:
	return wire.intercepts.filter(func(i): return not i.read).size()


## "out" when the tapped phone made the call, "in" when it took it.
static func direction(i: Dictionary) -> String:
	if i.has("direction"):
		return i.direction
	var lines: Array = i.get("lines", [])
	return "in" if not lines.is_empty() and lines[0].speaker == "b" else "out"


static func intercept(wire: Dictionary, intercept_id: String) -> Dictionary:
	for i: Dictionary in wire.intercepts:
		if i.id == intercept_id:
			return i
	return {}


## Whether a tap is recording this week: granted, started and not ended.
static func is_live(wire: Dictionary, phone: String, week: int) -> bool:
	var t: Dictionary = wire.taps.get(phone, {})
	return not t.is_empty() and t.status == "active" and int(t.started_week) <= week and week <= int(t.ends_week)


## The person's phones that are live this week.
static func live_taps_of(wire: Dictionary, person_id: String, week: int) -> Array:
	var out: Array = wire.taps.keys().filter(func(p): return wire.taps[p].person == person_id and is_live(wire, p, week))
	out.sort()
	return out
