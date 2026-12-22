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
	if frames != 69:
		office.report_popup().visible = false  # the end-of-week notes would cover every screen
	var steps := {5: [&"office", "office"], 15: [&"staff", "staff"], 28: [&"wire", "wire"], 35: [&"board", "board"], 70: [&"boss", "boss"], 60: [&"files", "files"]}
	for f in steps:
		if frames == f:
			office.show_section(steps[f][0])
		if frames == f + 4:
			root.get_texture().get_image().save_png("/tmp/shot_%s.png" % steps[f][1])
	if frames == 10:
		office.show_section(&"wire")  # no tap yet: the how-to
	if frames == 13:
		root.get_texture().get_image().save_png("/tmp/shot_wire_howto.png")
		office.show_section(&"office")
	if frames == 12:
		_demo_staff()
	if frames == 20:
		var staff: Control = office._sections[&"staff"]
		for h: Dictionary in staff._hits:
			if h.kind == "add":
				staff._act(h)
				staff._hover = (staff._popup.rect as Rect2).position + Vector2(20, 16 + 2 * 10)
				staff.queue_redraw()
	if frames == 22:
		root.get_texture().get_image().save_png("/tmp/shot_staff_jobs.png")
	if frames == 23:
		var staff: Control = office._sections[&"staff"]
		staff._popup = {}
		staff._mode = "hire"
		staff.queue_redraw()
	if frames == 26:
		root.get_texture().get_image().save_png("/tmp/shot_staff_hire.png")
		var staff: Control = office._sections[&"staff"]
		staff._mode = "plan"
		staff._status = ""
		staff.queue_redraw()
	if frames == 27:
		_demo_wire()
	if frames == 33:
		# open the decode list on the first coded word, and save that too
		var wire: Control = office._sections[&"wire"]
		for h: Dictionary in wire._hits:
			if h.kind == "phrase":
				wire._act(h)
				wire._hover = (h.rect as Rect2).end + Vector2(4, 16)
				wire.queue_redraw()
				break
	if frames == 34:
		root.get_texture().get_image().save_png("/tmp/shot_wire_decode.png")
		office._sections[&"wire"]._popup = {}
		_demo_board()
	if frames == 38:
		var board: Control = office._sections[&"board"]
		board.pan_to(Vector2(330, 0))
	if frames == 41:
		root.get_texture().get_image().save_png("/tmp/shot_board_top.png")
		var board: Control = office._sections[&"board"]
		board.pan_to(Vector2(0, 340))
	if frames == 44:
		root.get_texture().get_image().save_png("/tmp/shot_board_bottom.png")
		var board: Control = office._sections[&"board"]
		board.pan_to(Vector2(900, 0))
	if frames == 47:
		root.get_texture().get_image().save_png("/tmp/shot_board_evidence.png")
		var board: Control = office._sections[&"board"]
		board.pan_to(Vector2.ZERO)
	if frames == 49:
		root.get_texture().get_image().save_png("/tmp/shot_board_left.png")
	if frames == 50:
		# hover over the cork board in the hub
		office.show_section(&"office")
	if frames == 52:
		var ev := InputEventMouseMotion.new(); ev.position = Vector2(60, 90); ev.global_position = ev.position
		root.push_input(ev)
	if frames == 57:
		root.get_texture().get_image().save_png("/tmp/shot_hover.png")
		# open the file with the most history
		var k: Dictionary = root.get_node("Game").ctx.state.section(&"knowledge")
		var files: Control = office._sections[&"files"]
		var best := ""
		for id in files.suspect_ids(k):
			if best == "" or files.history(k, id).size() > files.history(k, best).size():
				best = id
		files._selected = best
	if frames == 66:
		office._on_end_week()
		office.show_section(&"wire")
	if frames == 69:
		root.get_texture().get_image().save_png("/tmp/shot_wire2.png")
	if frames == 75:
		office._sections[&"files"]._tab = "evidence"
		office.show_section(&"files")
	if frames == 78:
		root.get_texture().get_image().save_png("/tmp/shot_files_evidence.png")
	if frames == 79:
		office._sections[&"files"]._tab = "crimes"
		office._sections[&"files"].queue_redraw()
	if frames == 82:
		root.get_texture().get_image().save_png("/tmp/shot_files_crimes.png")
	if frames == 84:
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
	var k: Dictionary = ctx.state.section(&"knowledge")
	var place: String = k.places.keys()[0]
	ctx.bus.publish(&"evidence_found", {"kind": "photographed_buy", "person": ids[4], "place": place,
		"detail": "Photographed selling to an undercover officer", "source": "demo"})
	ctx.bus.publish(&"evidence_found", {"kind": "buy", "place": place, "detail": "Bought product on the corner", "source": "demo"})
	k["incidents"] = [{"kind": "murder", "place": place, "week": 1, "detail": "Man shot dead on the corner"}]
	var slots := ["leader", "right_hand", "captain_1", "lt_1_1", "cb_1_1_1", "crew_1_1_1_1", "crew_1_1_1_2"]
	for i in slots.size():
		BoardCommands.place(ctx, slots[i], ids[i])
	var board: Control = office._sections[&"board"]
	for item: Dictionary in board.items(k):
		if item.kind == "evidence" and item.title == "sale photo":
			BoardCommands.add_link(ctx, ids[4], item.id)
			BoardCommands.move(ctx, item.id, Vector2(14, 400))
		if item.kind == "place":
			BoardCommands.add_link(ctx, ids[4], item.id)
			BoardCommands.add_link(ctx, ids[5], item.id)
			BoardCommands.place(ctx, "corner_1_1_1", item.id)
		if item.kind == "crime":
			BoardCommands.add_link(ctx, ids[1], item.id)
			BoardCommands.move(ctx, item.id, Vector2(470, 40))
	board.refresh()


## Taps a suspect and runs two weeks so the wire room has calls, then decodes
## a word and names a voice for the shots.
func _demo_wire() -> void:
	var ctx: GameContext = root.get_node("Game").ctx
	var city: Dictionary = ctx.state.section(&"city_sim")
	var k: Dictionary = ctx.state.section(&"knowledge")
	var target := ""
	for id: String in city.people:
		if city.people[id].get("rank", "") == "right_hand":
			target = id
	if target == "":
		target = k.people.keys()[0]
	ctx.bus.publish(&"fact_learned", {"person": target, "class": "street_name", "value": city.people[target].alias, "source": "demo"})
	ctx.bus.publish(&"fact_learned", {"person": target, "class": "phone", "value": city.people[target].phone, "source": "demo"})
	ctx.bus.publish(&"evidence_found", {"kind": "photographed_buy", "person": target, "detail": "demo", "source": "demo"})
	var rng := RandomNumberGenerator.new()
	var filed: Dictionary = WiretapWarrants.file(ctx, target, rng)
	if not filed.granted:
		push_warning("demo tap: " + filed.summary)
	office._on_end_week()
	ctx.bus.publish(&"run_job", {"officer": "demo", "officer_name": "Demo", "job": "monitor_wire", "target": target, "summary": ""})
	office._on_end_week()
	var wire: Dictionary = ctx.state.section(&"wiretap")
	for c: Dictionary in wire.intercepts:
		if not c.phrases.is_empty():
			WiretapCommands.decode(ctx, c.id, c.phrases[0].id, 0)
			WiretapCommands.attribute(ctx, c.id, "a", target)
			var screen: Control = office._sections[&"wire"]
			screen._selected = c.id
			WiretapCommands.mark_read(ctx, c.id)
			break


## Plans a few actions and opens the job list for the staff shots.
func _demo_staff() -> void:
	var ctx: GameContext = root.get_node("Game").ctx
	var k: Dictionary = ctx.state.section(&"knowledge")
	var staff: Control = office._sections[&"staff"]
	var place: String = k.places.keys()[0] if not k.places.is_empty() else ""
	JobCommands.plan(ctx, "ruiz", "hand_to_hand", place)
	JobCommands.plan(ctx, "ruiz", "stop_and_id", place)
	JobCommands.plan(ctx, "ruiz", "photos", place, 1, 14)    # Tuesday into the evening: overtime
	JobCommands.plan(ctx, "ruiz", "stop_and_id", place, 1, 22)  # late after a long day: tired
	JobCommands.plan(ctx, "ruiz", "hand_to_hand", place, 5, 19)  # Saturday night
	JobCommands.plan(ctx, "doherty", "ask_narcotics", JobRules.GANG_TARGET)
	staff._selected = "ruiz"
	# two offers from command (demo only), and hire the first
	var st: Dictionary = ctx.state.section(&"staff")
	var offers := [
		{"id": "officer_1", "name": "Det. Maya Cole", "skills": {"focus": 4, "investigation": 3, "street": 2}, "personality": "driven", "flaw": "", "experience": 2},
		{"id": "officer_2", "name": "Det. Frank Mullen", "skills": {"focus": 2, "investigation": 2, "street": 5}, "personality": "normal", "flaw": "alcoholic", "experience": 3},
		{"id": "officer_3", "name": "Det. Priya Shah", "skills": {"focus": 3, "investigation": 5, "street": 1}, "personality": "uninterested", "flaw": "lazy", "experience": 1}]
	for c: Dictionary in offers:
		c.wage = StaffRules.wage(c)
		c.expires_week = ctx.state.week + 2
		st.candidates.append(c)
	StaffCommands.hire(ctx, "officer_1")
	staff.queue_redraw()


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
