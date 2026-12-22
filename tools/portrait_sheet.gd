extends SceneTree
## Writes a sheet of generated portraits to a PNG, to eyeball the generator.
##   godot --headless --script res://tools/portrait_sheet.gd -- out.png [first_seed]

const S := PortraitGenerator.S
const COLS := 8

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path := args[0] if args.size() > 0 else "user://portraits.png"
	var first := int(args[1]) if args.size() > 1 else 1
	var specs := [
		[first, "staff", {"sex": "m"}], [first + 1, "staff", {"sex": "f", "mood": "tired"}],
		[first + 2, "staff", {"sex": "m", "age": "old", "flaws": ["alcoholic"]}], [first + 3, "staff", {"mood": "smug"}],
	]
	for k in 28:
		specs.append([first + 10 + k, "suspect", {"mood": "angry"} if k % 4 == 0 else {}])
	var pad := 3
	var sheet := Image.create(COLS * (S + pad) + pad, ceili(float(specs.size()) / COLS) * (S + pad) + pad, false, Image.FORMAT_RGB8)
	sheet.fill(Color8(8, 10, 20))
	var t0 := Time.get_ticks_msec()
	for i in specs.size():
		var p: Image = PortraitGenerator.generate(specs[i][0], specs[i][1], specs[i][2])
		sheet.blit_rect(p, Rect2i(0, 0, S, S), Vector2i(pad + (i % COLS) * (S + pad), pad + (i / COLS) * (S + pad)))
	print("%d portraits in %d ms" % [specs.size(), Time.get_ticks_msec() - t0])
	sheet.save_png(out_path)
	quit()
