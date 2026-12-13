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


static func people_with_rank(city: Dictionary, rank: String) -> Array:
	var out := []
	for person_id: String in city.people:
		if city.people[person_id].rank == rank:
			out.append(person_id)
	out.sort()
	return out
