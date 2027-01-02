extends SceneTree
## Plays some weeks of photos and buys, then saves shots of the city map at each
## zoom level and with cards open to /tmp. Needs a display:
##   xvfb-run -a godot --rendering-driver opengl3 --script res://tools/map_screenshots.gd
const SEED := 3
const WEEKS := 9
var frames := 0
var office: Control
var ctx: GameContext
var map: Control


func _initialize() -> void:
	office = load("res://office/office.tscn").instantiate()
	root.add_child(office)


func _process(_d: float) -> bool:
	frames += 1
	match frames:
		5:
			ctx = root.get_node("Game").ctx
			ctx.new_game(SEED)
			for i in WEEKS:
				_week()
			office.report_popup().visible = false
			office.show_section(&"board")
			office._sections[&"board"].set_mode("map")
			map = office._sections[&"board"].city_map()
		8:
			_shot("city")
			map.select(_best("corner"))
		11:
			_shot("corner")
			var spot: Dictionary = map._spots[_best("corner")]
			JobCommands.plan_next(ctx, "photos", spot.place)
			map.zoom_by(1)
			map.pan_to(spot.at - Vector2(300, 150))
		14:
			_shot("zoom300")
			map.zoom_by(1)
			map.pan_to(map._spots[_best("corner")].at - Vector2(200, 100))
		17:
			_shot("zoom400")
			map.zoom_by(-2)
			map.select(_best("murder"))
		20:
			_shot("murder")
			map.select(_best("home"))
		23:
			_shot("home")
			return true
	return false


## The spot of a kind with the most to show.
func _best(kind: String) -> String:
	var best := ""
	var most := -1
	for name: String in map._spots:
		var s: Dictionary = map._spots[name]
		var n: int = s.crew.size() * 2 + s.murders.size() + s.homes.size()
		if s.kind == kind and n > most:
			best = name
			most = n
	return best


## Everyone does whatever the unit can do most usefully, then the week ends.
func _week() -> void:
	var k: Dictionary = ctx.state.section(&"knowledge")
	JobCommands.plan_next(ctx, "ask_narcotics", JobRules.GANG_TARGET)
	for place: String in k.places:
		for job in ["photos", "hand_to_hand", "stop_and_id"]:
			JobCommands.plan_next(ctx, job, place)
	for person: String in k.people:
		for job in ["pull_records", "follow"]:
			JobCommands.plan_next(ctx, job, person)
	ctx.end_week()


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("/tmp/map_%s.png" % name)
