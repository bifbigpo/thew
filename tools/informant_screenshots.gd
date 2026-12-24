extends SceneTree
## Saves shots of a held suspect with FLIP planned, a gang informant after a
## few meetings, an addict informant and the staff screen's topic list, to
## /tmp. Needs a display:
##   xvfb-run -a godot --rendering-driver opengl3 --script res://tools/informant_screenshots.gd
const WHO := "cb_1_1_1"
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
			var truth: Dictionary = ctx.state.section(&"city_sim").people[WHO]
			for f in [["photo", "Photographed"], ["name", truth.name], ["phone", truth.phone]]:
				ctx.bus.publish(&"fact_learned", {"person": WHO, "class": f[0], "value": f[1], "source": "arrest, Det. Ana Ruiz"})
			ctx.bus.publish(&"evidence_found", {"kind": "photographed_buy", "person": WHO, "place": "corner_1_1_1", "detail": "Photographed in a sale", "source": "photos, Det. Ana Ruiz"})
			ctx.bus.publish(&"person_arrested", {"person": WHO})
			office.report_popup().visible = false
			office.show_section(&"files")
			files.open_file("suspects", WHO)
		8:
			_press(files, "job", "flip")
		11:
			_shot("held")
			InformantQueries.section(ctx).ties[WHO].never = 1.0   # one who can be flipped
			for n in 100:
				if _run(ctx, "flip", WHO).contains("flipped"):
					break
			for topic in ["roles", "stash"]:
				_run(ctx, "ask_informant", InformantQueries.target(WHO, topic))
			files.queue_redraw()
		14:
			_press(files, "job", "debrief_informant")
		17:
			_shot("gang")
			_run(ctx, "find_informant", "corner_1_1_1")
			var addict: String = InformantQueries.all_active(ctx).filter(func(p): return p != WHO)[0]
			_run(ctx, "debrief_informant", InformantQueries.target(addict, InformantQueries.ALL))
			files.open_file("suspects", addict)
		20:
			_press(files, "job", "ask_informant", false)
		23:
			_shot("addict")
			office.show_section(&"staff")
			var staff: Control = office._sections[&"staff"]
			staff._open_popup(Rect2(300, 60, 40, 10), "WHERE OR WHO?", staff.targets(ctx, "ask_informant"), func(_o): pass)
			staff.queue_redraw()
		26:
			_shot("staff")
			return true
	return false


func _run(ctx: GameContext, job: String, target: String) -> String:
	var p := {"officer": "ruiz", "officer_name": "Det. Ana Ruiz", "job": job, "target": target, "summary": ""}
	ctx.bus.publish(&"run_job", p)
	print(p.summary)
	return p.summary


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
	root.get_texture().get_image().save_png("/tmp/informant_%s.png" % name)
