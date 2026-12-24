extends SceneTree
## Saves shots of a suspect's file with family found, the family page, a scene
## report with people to talk to, a family call on the wire and the sergeant's
## notes, to /tmp. Needs a display:
##   xvfb-run -a godot --rendering-driver opengl3 --script res://tools/family_screenshots.gd
const WHO := "lt_1_1"
const VICTIM := "ksc_cb_1_1_1"
const CORNER := "corner_1_1_1"
var frames := 0
var office: Control


func _initialize() -> void:
	office = load("res://office/office.tscn").instantiate()
	root.add_child(office)


func _process(_d: float) -> bool:
	frames += 1
	var ctx: GameContext = root.get_node("Game").ctx
	var files: Control = office._sections[&"files"] if frames > 4 else null
	match frames:
		5:
			_set_up(ctx)
			office.report_popup().visible = false
			office.show_section(&"files")
			files.open_file("suspects", WHO)
		8:
			_shot("file")
			files.open_file("family", WHO)
		11:
			_press(files, "job", "talk_family")
		14:
			_shot("page")
			files.open_file("scene", "crime_1")
		17:
			_press(files, "protect", "")
		20:
			_press(files, "job", "win_witness")
		23:
			_shot("scene")
			office.show_section(&"wire")
		26:
			_shot("wire")
			office.show_section(&"staff")
			var staff: Control = office._sections[&"staff"]
			staff._open_popup(Rect2(300, 60, 40, 10), "WHO?", staff.targets(ctx, "talk_family"), func(_o): pass)
			staff.queue_redraw()
		29:
			_shot("staff")
			ctx.end_week()
			office.show_section(&"files")
			files.open_file("reports")
			office.report_popup().visible = false
		32:
			_shot("report")
			return true
	return false


## A lieutenant whose family is known, a call from one of them, and a murder
## whose scene has two witnesses.
func _set_up(ctx: GameContext) -> void:
	var city := {}
	for n in range(1, 80):
		ctx.new_game(n)
		var when := {"crime": "crime_1", "gang": "harbour_boys", "victim": VICTIM, "place": CORNER, "week": 1, "day": 3, "minute": 700}
		ctx.bus.publish(&"shooting", {"shooter": "enforcer_1", "authorised_by": "right_hand", "killed": true}.merged(when))
		ctx.bus.publish(&"person_killed", {"person": VICTIM})
		ctx.bus.publish(&"murder", when)
		ctx.bus.publish(&"run_job", {"officer": "ruiz", "officer_name": "Det. Ana Ruiz", "job": "liaise_scene", "target": "crime_1", "summary": ""})
		if WitnessQueries.of_crime(ctx, "crime_1").size() == 2:
			break
	city = ctx.state.section(&"city_sim")
	for f in [["photo", "Photographed"], ["name", city.people[WHO].name], ["phone", city.people[WHO].phone], ["home", city.people[WHO].home]]:
		ctx.bus.publish(&"fact_learned", {"person": WHO, "class": f[0], "value": f[1], "source": "arrest, Det. Ana Ruiz"})
	var wire: Dictionary = ctx.state.section(&"wiretap")
	wire.taps[city.people[WHO].phone] = {"person": WHO, "label": KnowledgeQueries.display_name(ctx.state.section(&"knowledge"), WHO), "started_week": 1, "ends_week": 40, "status": "active"}
	for n in 12:
		wire.monitored[WHO] = ctx.state.week
		ctx.state.section(&"budget").balance = 5000
		ctx.end_week()
		if ctx.state.section(&"wiretap").intercepts.any(func(i): return i.speakers.b.begins_with("rel_")):
			break
	for i: Dictionary in wire.intercepts:
		if i.speakers.b.begins_with("rel_"):
			office._sections[&"wire"]._selected = i.id


func _press(files: Control, kind: String, id: String) -> void:
	for h: Dictionary in files._hits:
		if h.kind == kind and id in ["", h.id]:
			var at: Vector2 = (h.rect as Rect2).get_center()
			var move := InputEventMouseMotion.new()
			move.position = at
			files._gui_input(move)
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.position = at
			ev.pressed = true
			files._gui_input(ev)
			return
	push_error("no %s button for %s" % [kind, id])


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("/tmp/family_%s.png" % name)
