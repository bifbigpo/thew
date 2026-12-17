extends SceneTree
## Writes a sheet of generated portraits to a PNG, to eyeball the generator.
##   godot --headless --script res://tools/portrait_sheet.gd -- out.png [first_seed]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path := args[0] if args.size() > 0 else "user://portraits.png"
	var first := int(args[1]) if args.size() > 1 else 1
	var specs := [
		[first, "staff", {"sex": "m"}], [first + 1, "staff", {"sex": "f", "mood": "tired"}],
		[first + 2, "staff", {"sex": "m", "age": "old", "flaws": ["alcoholic"]}], [first + 3, "staff", {"mood": "smug"}],
	]
	for k in 8:
		specs.append([first + 10 + k, "suspect", {"mood": "angry"} if k % 4 == 0 else {}])
	var pad := 6
	var sheet := Image.create(4 * (96 + pad) + pad, 3 * (96 + pad) + pad, false, Image.FORMAT_RGB8)
	sheet.fill(Color8(8, 10, 20))
	var t0 := Time.get_ticks_msec()
	for i in specs.size():
		var p: Image = PortraitGenerator.generate(specs[i][0], specs[i][1], specs[i][2])
		sheet.blit_rect(p, Rect2i(0, 0, 96, 96), Vector2i(pad + (i % 4) * (96 + pad), pad + (i / 4) * (96 + pad)))
	print("%d portraits in %d ms" % [specs.size(), Time.get_ticks_msec() - t0])
	sheet.save_png(out_path)
	quit()
