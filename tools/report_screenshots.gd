extends SceneTree
## Plays a few weeks, then saves the End Week pop-up and the REPORTS tab to /tmp.
##   xvfb-run -a godot --rendering-driver opengl3 --script res://tools/report_screenshots.gd
var frames := 0
var office: Control


func _initialize() -> void:
	office = (load("res://office/office.tscn") as PackedScene).instantiate()
	root.add_child(office)


func _process(_d: float) -> bool:
	frames += 1
	var ctx: GameContext = root.get_node("Game").ctx
	if frames == 5:
		for i in 3:
			ctx.end_week()
		JobCommands.plan(ctx, "ruiz", "hand_to_hand", "corner_1_1_1")
		JobCommands.plan(ctx, "baptiste", "photos", "corner_1_1_1")
		JobCommands.plan(ctx, "baptiste", "stop_and_id", "corner_1_1_1")
		office._on_end_week()
	if frames == 9:
		root.get_texture().get_image().save_png("/tmp/shot_report_popup.png")
		office.report_popup()._scroll_by(30)
	if frames == 12:
		root.get_texture().get_image().save_png("/tmp/shot_report_popup2.png")
		office.report_popup().close()
		office._files.open_file("reports", "2")
		office.show_section(&"files")
	if frames == 16:
		root.get_texture().get_image().save_png("/tmp/shot_files_reports.png")
		return true
	return false
