extends SceneTree
## Saves shots of a suspect's file with its job buttons, held, and charged, to
## /tmp, pressing the buttons with the mouse. Needs a display:
##   xvfb-run -a godot --rendering-driver opengl3 --script res://tools/file_actions_screenshots.gd
const WHO := "lt_1_1"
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
			ctx.new_game(4)
			for f in [["photo", "Photographed"], ["name", "Test Suspect"], ["phone", "555-0134"]]:
				ctx.bus.publish(&"fact_learned", {"person": WHO, "class": f[0], "value": f[1], "source": "test"})
			ctx.bus.publish(&"evidence_found", {"kind": "photographed_buy", "person": WHO, "detail": "Photographed in a sale", "source": "test"})
			office.report_popup().visible = false
			office.show_section(&"files")
			files.open_file("suspects", WHO)
		8:
			_press(files, "job", "arrest")
		11:
			_shot("planned")
			_press(files, "job", "follow", false)
		14:
			_shot("hover")
			ctx.bus.publish(&"person_arrested", {"person": WHO})
			files.queue_redraw()
		17:
			_press(files, "charge", WHO, false)
		20:
			_shot("held")
			_press(files, "charge", WHO)
		23:
			_shot("charged")
			return true
	return false


func _press(files: Control, kind: String, id: String, click := true) -> void:
	for h: Dictionary in files._hits:
		if h.kind == kind and h.id == id:
			var at: Vector2 = (h.rect as Rect2).get_center()
			var move := InputEventMouseMotion.new()
			move.position = at
			files._gui_input(move)
			if click:
				var ev := InputEventMouseButton.new()
				ev.button_index = MOUSE_BUTTON_LEFT
				ev.position = at
				ev.pressed = true
				files._gui_input(ev)
			return
	push_error("no %s button for %s" % [kind, id])


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("/tmp/file_%s.png" % name)
