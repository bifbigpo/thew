extends SceneTree
## Plays the right hand's tap for a few weeks, tags role clues and saves shots of the
## wire, board, files and staff screens to /tmp. Needs a display:
##   xvfb-run -a godot --rendering-driver opengl3 --script res://tools/roles_screenshots.gd
const SEED := 3   # a game where the enforcer's name comes up on the wire
var frames := 0
var office: Control
var ctx: GameContext
var target := "right_hand"
var call_id := ""
var line := 0


func _initialize() -> void:
	office = load("res://office/office.tscn").instantiate()
	root.add_child(office)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 5:
		ctx = root.get_node("Game").ctx
		ctx.new_game(SEED)
		_play()
		office.report_popup().visible = false
	if frames == 8:
		office.show_section(&"wire")
		var wire: Control = office._sections[&"wire"]
		wire._selected = call_id
		wire.refresh()
	if frames == 12:
		_shot("wire_tagged")
		var wire: Control = office._sections[&"wire"]
		for h: Dictionary in wire._hits:
			if h.kind == "line" and h.line == line:
				_click(wire, (h.rect as Rect2).position + Vector2(300, 6))
				break
	if frames == 15:
		_shot("wire_who")
		var wire: Control = office._sections[&"wire"]
		_click(wire, (wire._popup.rect as Rect2).position + Vector2(20, 20))   # the first name
	if frames == 18:
		_shot("wire_role")
		office.show_section(&"board")
	if frames == 20:
		_drag_name_onto("enforcer_1")
	if frames == 23:
		_shot("board_names")
		office._sections[&"board"].pan_to(Vector2(620, 0))
	if frames == 26:
		_shot("board_outside")
		office._sections[&"files"].open_file("suspects", "enforcer_1")
		office.show_section(&"files")
	if frames == 29:
		_shot("files_clues")
		office.show_section(&"staff")
		var staff: Control = office._sections[&"staff"]
		staff._open_popup(Rect2(200, 40, 10, 10), "CONFIRM ROLE: WHO?", staff.targets(ctx, "confirm_role"), func(_t): pass)
		staff.queue_redraw()
	if frames == 32:
		_shot("staff_confirm")
		return true
	return false


## Drops the tagged name's card on a suspect with the mouse, as a player would.
func _drag_name_onto(person: String) -> void:
	var board: Control = office._sections[&"board"]
	var name: String = ctx.state.section(&"city_sim").people[person].alias
	board.pan_to(Vector2(0, 60))
	var cards: Dictionary = board.layout()
	var points := [cards["name/" + name].get_center(), cards[person].get_center()]
	for n in 2:
		var move := InputEventMouseMotion.new()
		move.position = (points[n] - board._pan) * board.zoom()
		board._on_input(move)
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.position = move.position
		button.pressed = n == 0
		board._on_input(button)
	print("matched: ", RolesQueries.matched_name(ctx, person) == name)


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("/tmp/roles_%s.png" % name)


func _click(screen: Control, at: Vector2) -> void:
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.position = at
	button.pressed = true
	screen._gui_input(button)


func _play() -> void:
	var city: Dictionary = ctx.state.section(&"city_sim")
	_learn(target, "street_name", city.people[target].alias)
	_learn("enforcer_1", "photo", "yes")
	_learn("enforcer_2", "photo", "yes")
	var phone: String = city.people[target].phone
	var wire: Dictionary = ctx.state.section(&"wiretap")
	wire.taps[phone] = {"person": target, "label": city.people[target].alias, "started_week": 1, "ends_week": 9, "status": "active"}
	for n in 6:
		wire.monitored[target] = ctx.state.week
		ctx.end_week()
	var alias: String = city.people["enforcer_1"].alias
	for i: Dictionary in wire.intercepts:
		for n in i.lines.size():
			if alias in i.names and String(i.lines[n].text).contains(alias):
				WiretapCommands.attribute(ctx, i.id, "a", target)
				RolesCommands.tag(ctx, i.id, n, "name/" + alias, "enforcer")
				call_id = i.id
				line = n


func _learn(person: String, info_class: String, value: String) -> void:
	ctx.bus.publish(&"fact_learned", {"person": person, "class": info_class, "value": value, "source": "demo"})
