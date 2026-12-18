extends TestCase


func test_portrait_is_96_square() -> void:
	var img := PortraitGenerator.generate(7, "suspect")
	check_eq(img.get_width(), 96, "width")
	check_eq(img.get_height(), 96, "height")


func test_same_seed_and_traits_give_the_same_picture() -> void:
	var a := PortraitGenerator.generate(42, "staff", {"mood": "tired"})
	var b := PortraitGenerator.generate(42, "staff", {"mood": "tired"})
	check(a.get_data() == b.get_data(), "same seed should match")


func test_different_seeds_give_different_faces() -> void:
	var a := PortraitGenerator.generate(1, "suspect")
	var b := PortraitGenerator.generate(2, "suspect")
	check(a.get_data() != b.get_data(), "different seeds should differ")


func test_every_hair_style_and_outfit_builds() -> void:
	var styles := {"m": ["short", "messy", "slick", "buzz", "bald", "afro", "cornrows"], "f": ["long", "bun", "ponytail", "braids", "afro"]}
	var n := 0
	for sex in styles:
		for style in styles[sex]:
			var img := PortraitGenerator.generate(100 + n, "suspect", {"sex": sex, "hair": style, "hat": "none"})
			check_eq(img.get_width(), 96, "%s %s" % [sex, style])
			n += 1
	for outfit in ["shirt_tie", "shirt", "jacket", "hoodie", "tee", "tracktop"]:
		check_eq(PortraitGenerator.generate(200 + n, "suspect", {"outfit": outfit}).get_height(), 96, outfit)
		n += 1


func test_alcoholic_flaw_reddens_the_face() -> void:
	var base := {"sex": "m", "skin": "#dfae8a", "hair": "bald", "hat": "none", "glasses": false, "facial": "none"}
	var plain := PortraitGenerator.generate(9, "staff", base)
	var drunk_traits := base.duplicate()
	drunk_traits["flaws"] = ["alcoholic"]
	var drunk := PortraitGenerator.generate(9, "staff", drunk_traits)
	var red_plain := 0.0
	var red_drunk := 0.0
	for y in range(40, 70):
		for x in range(30, 66):
			var p := plain.get_pixel(x, y); var d := drunk.get_pixel(x, y)
			red_plain += p.r - (p.g + p.b) / 2.0
			red_drunk += d.r - (d.g + d.b) / 2.0
	check(red_drunk > red_plain, "alcoholic face should be redder")


func test_staff_and_suspect_backdrops_differ() -> void:
	var staff := PortraitGenerator.generate(5, "staff")
	var suspect := PortraitGenerator.generate(5, "suspect")
	check(staff.get_pixel(3, 3).b > staff.get_pixel(3, 3).r, "staff backdrop is navy")
	check(suspect.get_pixel(2, 16) != staff.get_pixel(2, 16), "suspect backdrop has the height chart")


func test_officer_portrait_traits_follow_personality_and_flaw() -> void:
	var looks := {"officers": {"a": {"seed": 1, "traits": {"sex": "f"}}}, "mood_by_trait": {"uninterested": "tired"}}
	var t := StaffScreen.portrait_traits("a", {"personality": "uninterested", "flaw": "alcoholic"}, looks)
	check_eq(t.get("sex"), "f", "fixed trait kept")
	check_eq(t.get("mood"), "tired", "mood from personality")
	check_eq(t.get("flaws"), ["alcoholic"], "alcoholic flaw")


func test_palette_has_128_colours() -> void:
	check_eq(GamePalette.colors().size(), 128, "palette size")


func test_portraits_use_only_palette_colours() -> void:
	var pal := {}
	for c in GamePalette.colors():
		pal[c.to_rgba32()] = true
	var img := PortraitGenerator.generate(5, "staff", {"flaws": ["alcoholic"]})
	var stray := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			c.a = 1.0
			if not pal.has(c.to_rgba32()):
				stray += 1
	check_eq(stray, 0, "pixels outside the palette")


func test_shown_palette_swaps_base_colours_by_index() -> void:
	var base := Image.load_from_file(ProjectSettings.globalize_path(GamePalette.PATH))
	check_eq(base.get_width() * base.get_height(), GamePalette.colors().size(), "variant matches base size")
	var first := base.get_pixel(0, 0)
	check(GamePalette.snap(first).is_equal_approx(GamePalette.colors()[0]), "base entry 0 shows as variant entry 0")
