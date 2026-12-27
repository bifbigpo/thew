extends GameModule
## What the player knows, kept apart from the truth in city_sim. The cork
## board shows only this. Other modules add to it by publishing events:
##   fact_learned     {person, class, value, source}
##   evidence_found   {kind, person?, place?, item?, crime?, witness?, call?, detail, source}
##   evidence_dropped {call}: a wire call no longer counts, and its evidence goes
##   statement_withdrawn {witness}: a witness takes back what they said, and the evidence goes
##   numbers_learned  {phone, contacts {phone -> call count}, source}
##   murder           {crime, victim, place, week, day, minute}: murders across the city are reported to police
##   item_found       {item, kind, where, source, person?, crime?}: a physical item the unit now holds
##   item_tag_learned {item, tag, value, source, crimes?}: something a test showed about an item
##   scene_searched   {crime}: the unit has what was recovered at that murder scene
##   place_heard      {place, source}: a place named on the wire is now known
## Facts pass through the "intel_fact" pipeline first, so a later module (for
## example lying informants) can change or drop them. A filter that returns
## null drops the fact.
##
## State section "knowledge":
##   gang_name   the target gang's name, once known
##   people      city person id -> {label, facts {class -> {value, source, week}}, evidence []}
##   places      city place id -> {name, kind, evidence []}
##   incidents   [{id, week, day, minute, kind, place_name, victim_name, searched}]: what the police hear about
##   items       sim item id -> {label, kind, where, source, week, person, crime, crimes, tags {tag -> value}}:
##               physical evidence the unit holds. Tags are filled in one test at a time.
##               crime: the murder scene it was recovered at; crimes: murders ballistics tied it to.
##   numbers     phone -> {contacts {phone -> call count}, source, week}: the
##               network of numbers from phone records. A number is not tied to
##               a person until the player learns that person's phone.
##
## People are keyed by the sim's ids so jobs can find them, but screens must
## show only label and facts, never the id.

const INFO_CLASSES: Array[String] = ["street_name", "photo", "role", "name", "home", "car", "property", "phone", "aliases"]


func register(ctx: GameContext) -> void:
	ctx.bus.subscribe(&"fact_learned", func(p: Dictionary): _add_fact(ctx, p))
	ctx.bus.subscribe(&"evidence_found", func(p: Dictionary): _on_evidence(ctx, p))
	ctx.bus.subscribe(&"statement_withdrawn", func(p: Dictionary): _remove_evidence(ctx, "witness", p.witness))
	ctx.bus.subscribe(&"evidence_dropped", func(p: Dictionary): _remove_evidence(ctx, "call", p.call))
	ctx.bus.subscribe(&"numbers_learned", func(p: Dictionary): _on_numbers(ctx, p))
	ctx.bus.subscribe(&"murder", func(p: Dictionary): _on_murder(ctx, p))
	ctx.bus.subscribe(&"item_found", func(p: Dictionary): _on_item_found(ctx, p))
	ctx.bus.subscribe(&"item_tag_learned", func(p: Dictionary): _on_item_tag(ctx, p))
	ctx.bus.subscribe(&"scene_searched", func(p: Dictionary): _on_scene_searched(ctx, p))
	ctx.bus.subscribe(&"place_heard", func(p: Dictionary):
		_ensure_place(state(ctx), ctx.state.section(&"city_sim"), p.place)
		ctx.bus.publish(&"knowledge_changed", {"place": p.place}))


## Takes the evidence from one witness or one call off everyone it was against.
func _remove_evidence(ctx: GameContext, key: String, id: String) -> void:
	var people: Dictionary = state(ctx).people
	for person_id: String in people:
		people[person_id].evidence = people[person_id].evidence.filter(func(e): return e.get(key, "") != id)
	ctx.bus.publish(&"knowledge_changed", {})


func new_game(ctx: GameContext) -> void:
	var s := state(ctx)
	s.gang_name = ""
	s.people = {}
	s.places = {}
	s.numbers = {}
	s.incidents = []
	s.items = {}
	s.next_label = 1
	s.next_item_label = {}
	# Starting intel handed over at the start of the case.
	var city: Dictionary = ctx.state.section(&"city_sim")
	var intel: Dictionary = city.starting_intel
	if intel.get("gang_name", false):
		s.gang_name = city.gang.name
	for place_id: String in intel.get("places", []):
		_ensure_place(s, city, place_id)
	for person_id: String in intel.get("people", []):
		_add_fact(ctx, {"person": person_id, "class": "street_name",
			"value": city.people[person_id].alias, "source": "starting intel"})
		var runs: String = city.people[person_id].runs
		if runs != "":
			_ensure_place(s, city, runs)


func _add_fact(ctx: GameContext, fact: Dictionary) -> void:
	var filtered: Variant = ctx.pipelines.run(&"intel_fact", fact, {"ctx": ctx})
	if filtered == null:
		return
	if not filtered.class in INFO_CLASSES:
		push_error("Unknown info class '%s'" % filtered.class)
		return
	var person := _ensure_person(state(ctx), filtered.person)
	person.facts[filtered.class] = {"value": filtered.value, "source": filtered.source, "week": ctx.state.week}
	ctx.bus.publish(&"knowledge_changed", {"person": filtered.person})


func _on_evidence(ctx: GameContext, ev: Dictionary) -> void:
	var s := state(ctx)
	var city: Dictionary = ctx.state.section(&"city_sim")
	var entry := {"kind": ev.kind, "detail": ev.get("detail", ""), "source": ev.source, "week": ctx.state.week}
	for key in ["item", "crime", "witness", "call"]:
		if ev.get(key, "") != "":
			entry[key] = ev[key]
	if ev.get("place", "") != "":
		entry.place = ev.place
		_ensure_place(s, city, ev.place).evidence.append(entry)
	if ev.get("person", "") != "":
		_ensure_person(s, ev.person).evidence.append(entry)
	ctx.bus.publish(&"knowledge_changed", {"person": ev.get("person", ""), "place": ev.get("place", "")})


## The body is found and identified; the police don't learn who did it.
func _on_murder(ctx: GameContext, p: Dictionary) -> void:
	var city: Dictionary = ctx.state.section(&"city_sim")
	state(ctx).incidents.append({"id": p.get("crime", ""), "week": p.week, "day": p.get("day", 0),
		"minute": p.get("minute", -1), "kind": "murder", "place": p.place, "victim": p.victim,
		"place_name": city.places[p.place].name, "victim_name": city.people[p.victim].name, "searched": false})
	ctx.bus.publish(&"knowledge_changed", {})


func _on_item_found(ctx: GameContext, p: Dictionary) -> void:
	var s := state(ctx)
	if s.items.has(p.item):
		return
	var n: int = s.next_item_label.get(p.kind, 0) + 1
	s.next_item_label[p.kind] = n
	s.items[p.item] = {"label": "%s %d" % [p.kind.capitalize(), n], "kind": p.kind, "where": p.where,
		"source": p.source, "week": ctx.state.week, "person": p.get("person", ""), "tags": {},
		"crime": p.get("crime", ""), "crimes": []}
	ctx.bus.publish(&"knowledge_changed", {"item": p.item})


func _on_item_tag(ctx: GameContext, p: Dictionary) -> void:
	var s := state(ctx)
	if not s.items.has(p.item):
		return
	s.items[p.item].tags[p.tag] = p.value
	for crime_id: String in p.get("crimes", []):
		var tied: Array = s.items[p.item].get_or_add("crimes", [])
		if not crime_id in tied:
			tied.append(crime_id)
	ctx.bus.publish(&"knowledge_changed", {"item": p.item})


func _on_scene_searched(ctx: GameContext, p: Dictionary) -> void:
	for incident: Dictionary in state(ctx).incidents:
		if incident.id == p.crime:
			incident.searched = true
	ctx.bus.publish(&"knowledge_changed", {})


func _on_numbers(ctx: GameContext, p: Dictionary) -> void:
	var s := state(ctx)
	s.numbers[p.phone] = {"contacts": p.contacts.duplicate(), "source": p.source, "week": ctx.state.week}
	for other: String in p.contacts:
		if not s.numbers.has(other):
			s.numbers[other] = {"contacts": {}, "source": p.source, "week": ctx.state.week}
		s.numbers[other].contacts[p.phone] = p.contacts[other]
	ctx.bus.publish(&"knowledge_changed", {"phone": p.phone})


func _ensure_person(s: Dictionary, person_id: String) -> Dictionary:
	if not s.people.has(person_id):
		s.people[person_id] = {"label": "Unknown %d" % s.next_label, "facts": {}, "evidence": []}
		s.next_label += 1
	return s.people[person_id]


func _ensure_place(s: Dictionary, city: Dictionary, place_id: String) -> Dictionary:
	if not s.places.has(place_id):
		var place: Dictionary = city.places[place_id]
		s.places[place_id] = {"name": place.name, "kind": place.kind, "evidence": []}
	return s.places[place_id]
