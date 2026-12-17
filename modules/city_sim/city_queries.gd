class_name CityQueries
extends RefCounted
## Read-only questions other modules can ask about the city_sim state section.
## Modules that use this declare city_sim in depends_on.


static func calls_in_week(city: Dictionary, week: int) -> Array:
	return city.calls.filter(func(c): return c.week == week)


static func calls_on_phone(city: Dictionary, phone: String) -> Array:
	return city.calls.filter(func(c): return c.from_phone == phone or c.to_phone == phone)


static func person_with_phone(city: Dictionary, phone: String) -> String:
	for person_id: String in city.people:
		if city.people[person_id].phone == phone:
			return person_id
	return ""


## People with a role, in one gang if gang is given.
static func people_with_rank(city: Dictionary, rank: String, gang: String = "") -> Array:
	var out := []
	for person_id: String in city.people:
		if city.people[person_id].rank == rank and (gang == "" or city.people[person_id].gang == gang):
			out.append(person_id)
	out.sort()
	return out


## The corners under a lieutenant: those run by their corner bosses.
static func corners_of(city: Dictionary, lieutenant_id: String) -> Array:
	var out := []
	for p: String in city.people:
		var person: Dictionary = city.people[p]
		if person.boss == lieutenant_id and person.rank == "corner_boss" and person.runs != "":
			out.append(person.runs)
	out.sort()
	return out


## Who holds a role on a corner (active or not).
static func on_corner(city: Dictionary, place_id: String, role: String) -> Array:
	var out := []
	for p: String in city.people:
		var person: Dictionary = city.people[p]
		if person.rank == role and (person.runs == place_id or person.works == place_id):
			out.append(p)
	out.sort()
	return out
