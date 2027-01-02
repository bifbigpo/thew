extends SceneTree
## Files some evidence of every kind and saves shots of the cork board and the
## evidence tab to /tmp. Needs a display:
##   xvfb-run -a godot --rendering-driver opengl3 --script res://tools/evidence_screenshots.gd
var frames := 0
var office: Control
var ctx: GameContext


func _initialize() -> void:
	office = load("res://office/office.tscn").instantiate()
	root.add_child(office)


func _process(_d: float) -> bool:
	frames += 1
	var board: Control = office._sections[&"board"] if frames >= 5 else null
	match frames:
		5:
			ctx = root.get_node("Game").ctx
			_file_evidence()
			office.report_popup().visible = false
			office.show_section(&"board")
			board.pan_to(Vector2(9999, 0))
		9:
			_shot("board_gang")
			board.pan_to(Vector2(9999, 170))
		12:
			_shot("board_gang_2")
			board.zoom_by(-2, Vector2.ZERO)
			board.pan_to(Vector2(9999, 0))
		15:
			_shot("board_gang_200")
			board.set_mode("murders")
		18:
			_shot("board_murders_200")
			board.zoom_by(1, Vector2.ZERO)
		21:
			_shot("board_murders_300")
			board.zoom_by(1, Vector2.ZERO)
		24:
			_shot("board_murders")
			office._sections[&"files"].open_file("evidence", "item/item_901")
			office.show_section(&"files")
		27:
			_shot("files_gun")
			office._sections[&"files"].open_file("evidence", "item/item_902")
		30:
			_shot("files_casing")
			office._sections[&"files"].open_file("evidence")
		33:
			_shot("files_latest")
			return true
	return false


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("/tmp/evidence_%s.png" % name)


func _file_evidence() -> void:
	var city: Dictionary = ctx.state.section(&"city_sim")
	var people: Array = city.people.keys()
	var places: Dictionary = ctx.state.section(&"knowledge").places
	var place: String = places.keys()[0]
	for n in 3:
		ctx.bus.publish(&"murder", {"crime": "demo_%d" % n, "week": n + 1, "day": 3, "minute": 700, "place": place, "victim": people[n + 4]})
	var finds := [["item_901", "gun", "demo_0", "Found in a drain near Pier Corner", "weapon search, Det. Ruiz"],
		["item_902", "casing", "demo_0", "Recovered at the scene", "scene officers, via Det. Ruiz"],
		["item_903", "casing", "demo_1", "Recovered at the scene", "scene officers, via Det. Ruiz"],
		["item_904", "gun", "demo_1", "Recovered at the scene", "scene officers, via Det. Ruiz"],
		["item_905", "gun", "demo_2", "Found in a drain near Pier Corner", "weapon search, Det. Ruiz"]]
	for f: Array in finds:
		ctx.bus.publish(&"item_found", {"item": f[0], "kind": f[1], "crime": f[2], "where": f[3], "source": f[4]})
	ctx.bus.publish(&"item_found", {"item": "item_907", "kind": "gun", "person": people[2], "where": "Seized on arrest", "source": "arrest"})
	ctx.bus.publish(&"item_tag_learned", {"item": "item_901", "tag": "prints_count", "value": 1, "source": "lab"})
	ctx.bus.publish(&"item_tag_learned", {"item": "item_901", "tag": "prints", "value": "1 set of prints", "source": "lab"})
	ctx.bus.publish(&"item_tag_learned", {"item": "item_901", "tag": "ballistics", "crimes": ["demo_0"], "source": "lab",
		"value": "Tied to the murder of %s (week 1). Same gun as Casing 1" % city.people[people[4]].name})
	for kind: String in ["gun_seized", "prints_on_gun", "photographed_buy", "drugs_seized", "arrest", "criminal_meeting", "cash_handover"]:
		ctx.bus.publish(&"evidence_found", {"kind": kind, "person": people[2], "detail": "Demo " + kind.replace("_", " "), "source": "demo"})
	for kind: String in ["buy", "stash_traffic", "camera_footage", "trash_evidence", "raided", "tip"]:
		ctx.bus.publish(&"evidence_found", {"kind": kind, "place": place, "detail": "Demo " + kind.replace("_", " "), "source": "demo"})
