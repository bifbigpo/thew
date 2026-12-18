extends SceneTree
## Opens the office, steps through sections and saves screenshots to /tmp.
## Needs a display (e.g. xvfb-run):
##   xvfb-run -a godot --rendering-driver opengl3 --script res://tools/office_screenshots.gd
var frames := 0
var office: Control
func _initialize() -> void:
	var scene: PackedScene = load("res://office/office.tscn")
	office = scene.instantiate()
	root.add_child(office)
func _process(_d: float) -> bool:
	frames += 1
	var steps := {5: [&"office", "office"], 15: [&"staff", "staff"], 25: [&"wire", "wire"], 35: [&"board", "board"]}
	for f in steps:
		if frames == f:
			office.show_section(steps[f][0])
		if frames == f + 4:
			root.get_texture().get_image().save_png("/tmp/shot_%s.png" % steps[f][1])
	if frames == 33:
		_demo_board()
	if frames == 41:
		# drag a string from the first card's pin toward the right
		var board: Control = office._sections[&"board"]
		var cards: Dictionary = board.layout()
		var first: Rect2 = cards[cards.keys()[0]]
		_mouse(board, board.pin_point(first), true, true)
		_mouse(board, Vector2(330, 200), false, false)
	if frames == 43:
		root.get_texture().get_image().save_png("/tmp/shot_board_drag.png")
		var board: Control = office._sections[&"board"]
		_mouse(board, Vector2(330, 200), true, false)
	if frames == 45:
		# hover over the cork board in the hub
		office.show_section(&"office")
	if frames == 47:
		var ev := InputEventMouseMotion.new(); ev.position = Vector2(60, 90); ev.global_position = ev.position
		root.push_input(ev)
	if frames == 52:
		root.get_texture().get_image().save_png("/tmp/shot_hover.png")
	if frames == 54:
		office._on_end_week()
		office.show_section(&"wire")
	if frames == 60:
		root.get_texture().get_image().save_png("/tmp/shot_wire2.png")
		return true
	return false


## Fills the board with a few known people, photos and strings for the shots.
func _demo_board() -> void:
	var ctx: GameContext = root.get_node("Game").ctx
	var city: Dictionary = ctx.state.section(&"city_sim")
	var ids: Array = city.people.keys()
	ids.sort()
	ids = ids.slice(0, 9)
	for i in ids.size():
		var p: Dictionary = city.people[ids[i]]
		ctx.bus.publish(&"fact_learned", {"person": ids[i], "class": "street_name", "value": p.alias, "source": "demo"})
		if i % 3 != 2:
			ctx.bus.publish(&"fact_learned", {"person": ids[i], "class": "photo", "value": "yes", "source": "demo"})
		if i % 2 == 0:
			ctx.bus.publish(&"fact_learned", {"person": ids[i], "class": "name", "value": p.name, "source": "demo"})
	for pair in [[0, 1], [0, 2], [1, 3], [1, 4], [2, 5], [5, 6], [3, 7]]:
		if pair[1] < ids.size():
			BoardCommands.add_link(ctx, ids[pair[0]], ids[pair[1]])
	office._sections[&"board"].refresh()


func _mouse(target: Control, pos: Vector2, button: bool, pressed: bool) -> void:
	var ev: InputEvent
	if button:
		ev = InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
	else:
		ev = InputEventMouseMotion.new()
	ev.position = pos
	target._gui_input(ev)
