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
