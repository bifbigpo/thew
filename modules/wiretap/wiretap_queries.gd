class_name WiretapQueries
extends RefCounted
## Read-only questions about the wiretap state section.


static func active_taps(wire: Dictionary) -> Array:
	var out: Array = wire.taps.keys().filter(func(p): return wire.taps[p].status == "active")
	out.sort()
	return out


static func intercepts_for_week(wire: Dictionary, week: int) -> Array:
	return wire.intercepts.filter(func(i): return i.week == week)


static func unread_count(wire: Dictionary) -> int:
	return wire.intercepts.filter(func(i): return not i.read).size()


static func intercept(wire: Dictionary, intercept_id: String) -> Dictionary:
	for i: Dictionary in wire.intercepts:
		if i.id == intercept_id:
			return i
	return {}
