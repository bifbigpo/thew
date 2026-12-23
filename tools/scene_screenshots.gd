extends SceneTree
## Plays until a murder, visits the scene and saves shots of its report, the
## crimes list and the murders board to /tmp. Needs a display:
##   xvfb-run -a godot --rendering-driver opengl3 --script res://tools/scene_screenshots.gd
var frames := 0
var office: Control


func _initialize() -> void:
	office = load("res://office/office.tscn").instantiate()
	root.add_child(office)


func _process(_d: float) -> bool:
	frames += 1
	var ctx: GameContext = root.get_node("Game").ctx
	if frames == 5:
		ctx.new_game(4)
		var k: Dictionary = ctx.state.section(&"knowledge")
		while k.incidents.size() < 3 and ctx.state.week < 60:
			ctx.end_week()
		for n in 2:
			ctx.bus.publish(&"run_job", {"officer": "ruiz", "officer_name": "Det. Ana Ruiz", "job": "liaise_scene", "target": k.incidents[n].id, "summary": ""})
		office.report_popup().visible = false
		office.show_section(&"board")
		office._sections[&"board"].set_mode("murders")
	if frames == 8:
		_shot("board")
		# click the first visited murder's card
		var board: Control = office._sections[&"board"]
		var k: Dictionary = ctx.state.section(&"knowledge")
		var cards: Dictionary = board.layout()
		for id: String in cards:
			if id.ends_with("|crime/" + String(k.incidents[0].id)):
				for pressed in [true, false]:
					var ev := InputEventMouseButton.new()
					ev.button_index = MOUSE_BUTTON_LEFT
					ev.position = (cards[id].get_center() - board._pan) * board.zoom()
					ev.pressed = pressed
					board._on_input(ev)
				break
	if frames == 11:
		_shot("report_1")
		office._sections[&"files"].open_file("scene", ctx.state.section(&"knowledge").incidents[1].id)
	if frames == 14:
		_shot("report_2")
		office._sections[&"files"].open_file("crimes")
	if frames == 17:
		_shot("crimes")
		return true
	return false


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("/tmp/scene_%s.png" % name)
