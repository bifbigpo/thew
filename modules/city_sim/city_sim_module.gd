extends GameModule
## The city simulation. Holds the truth about the target gang (people, ranks,
## places, phones) and generates the gang's phone calls each week.
## The player never sees this state directly: other modules (jobs, wiretap)
## turn it into what the player learns.
##
## State section "city_sim":
##   gang            {id, name, discipline}
##   people          id -> {name, alias, rank, boss, runs, voice, smarts, phone, status}
##   places          id -> {kind, name, watchable}
##   starting_intel  {gang_name, places, people}: what narcotics hands over at the start
##   calls           every call so far (see CallGenerator)

const SETUP_PATH := "res://content/city/setup.json"
const TOPICS_PATH := "res://content/city/call_topics.json"
const GANGS_DIR := "res://content/gangs"

var _topics: Dictionary = {}


func register(ctx: GameContext) -> void:
	_topics = Content.load_json(TOPICS_PATH)
	ctx.turns.add_handler(TurnRunner.CITY_ACTS, id, _on_city_acts)


func new_game(ctx: GameContext) -> void:
	var setup: Dictionary = Content.load_json(SETUP_PATH)
	var gang: Dictionary = Content.load_json("%s/%s.json" % [GANGS_DIR, setup.target_gang])
	var s := state(ctx)
	s.gang = {"id": gang.id, "name": gang.name, "discipline": gang.discipline}
	s.places = {}
	for place: Dictionary in gang.places:
		s.places[place.id] = {"kind": place.kind, "name": place.name, "watchable": place.get("watchable", false)}
	s.people = {}
	var used_phones := {}
	for person: Dictionary in gang.people:
		var entry := person.duplicate()
		entry.erase("id")
		entry.runs = person.get("runs", "")
		entry.phone = _new_phone(rng(ctx), used_phones)
		entry.status = "active"
		s.people[person.id] = entry
	s.starting_intel = gang.starting_intel.duplicate(true)
	s.calls = []
	s.next_call = 1


func _on_city_acts(ctx: GameContext) -> void:
	var s := state(ctx)
	var calls := CallGenerator.generate_week(s, _topics, ctx.state.week, rng(ctx))
	s.calls.append_array(calls)
	ctx.bus.publish(&"city_calls_made", {"week": ctx.state.week, "calls": calls})


func _new_phone(r: RandomNumberGenerator, used: Dictionary) -> String:
	var phone := ""
	while phone == "" or used.has(phone):
		phone = "555-%04d" % r.randi_range(0, 9999)
	used[phone] = true
	return phone
