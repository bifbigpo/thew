extends TestCase


func test_portrait_is_48_square() -> void:
	var img := PortraitGenerator.generate(7, "suspect")
	check_eq(img.get_width(), 48, "width")
	check_eq(img.get_height(), 48, "height")


func test_same_seed_and_traits_give_the_same_picture() -> void:
	var a := PortraitGenerator.generate(42, "staff", {"mood": "tired"})
	var b := PortraitGenerator.generate(42, "staff", {"mood": "tired"})
	check(a.get_data() == b.get_data(), "same seed should match")


func test_different_seeds_give_different_faces() -> void:
	var a := PortraitGenerator.generate(1, "suspect")
	var b := PortraitGenerator.generate(2, "suspect")
	check(a.get_data() != b.get_data(), "different seeds should differ")


func test_every_hair_style_and_outfit_builds() -> void:
	var styles := {"m": ["short", "messy", "slick", "buzz", "bald", "afro", "cornrows", "receding"], "f": ["bob", "long", "bun", "ponytail", "braids", "afro"]}
	var n := 0
	for sex in styles:
		for style in styles[sex]:
			var img := PortraitGenerator.generate(100 + n, "suspect", {"sex": sex, "hair": style, "hat": "none"})
			check_eq(img.get_width(), 48, "%s %s" % [sex, style])
			n += 1
	for outfit in ["shirt_tie", "shirt", "jacket", "hoodie", "tee", "tracktop", "vest"]:
		check_eq(PortraitGenerator.generate(200 + n, "suspect", {"outfit": outfit}).get_height(), 48, outfit)
		n += 1


func test_alcoholic_flaw_reddens_the_face() -> void:
	var base := {"sex": "m", "skin": "fair", "hair": "bald", "hat": "none", "glasses": false, "facial": "none"}
	var plain := PortraitGenerator.generate(9, "staff", base)
	var drunk_traits := base.duplicate()
	drunk_traits["flaws"] = ["alcoholic"]
	var drunk := PortraitGenerator.generate(9, "staff", drunk_traits)
	var red_plain := 0.0
	var red_drunk := 0.0
	for y in range(20, 28):
		for x in range(15, 33):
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


func test_faces_match_names() -> void:
	check_eq(PortraitGenerator.traits_for_name("Det. Priya Shah"), {"sex": "f"}, "a woman's name")
	check_eq(PortraitGenerator.traits_for_name("Det. Frank Mullen"), {"sex": "m"}, "a man's name")
	check_eq(PortraitGenerator.traits_for_name("Jordan Pike"), {}, "a unisex name leaves it to the seed")
	check_eq(PortraitGenerator.traits_for_name(""), {}, "no name")
	var t := StaffScreen.portrait_traits("officer_1", {"name": "Det. Priya Shah"}, {})
	check_eq(t.get("sex"), "f", "hired officers follow their name")


func test_a_chain_carries_the_initial() -> void:
	var worn := {"sex": "m", "outfit": "tee", "chain": true}
	var plain := PortraitGenerator.generate(3, "suspect", worn).get_data()
	var seen := {}
	for code in range(65, 91):
		var traits := worn.duplicate()
		traits["initial"] = String.chr(code)
		var data := PortraitGenerator.generate(3, "suspect", traits).get_data()
		check(data != plain, "%s hangs from the chain" % String.chr(code))
		check(not seen.has(data), "%s has its own letter" % String.chr(code))
		seen[data] = true


func test_initial_without_a_chain_changes_nothing() -> void:
	var off := {"sex": "m", "chain": false}
	var a := PortraitGenerator.generate(3, "suspect", off)
	off["initial"] = "K"
	check(a.get_data() == PortraitGenerator.generate(3, "suspect", off).get_data(), "no chain, no letter")


func test_hoops_need_both_ears_showing() -> void:
	for hair in ["bun", "afro", "bob", "long", "braids", "ponytail"]:
		var worn := {"sex": "f", "hair": hair, "hat": "none", "earring": false, "hoops": true}
		var off := worn.duplicate()
		off["hoops"] = false
		var shows := PortraitGenerator.generate(3, "suspect", worn).get_data() != PortraitGenerator.generate(3, "suspect", off).get_data()
		check_eq(shows, hair in ["bun", "afro"], "hoops with %s" % hair)


func test_every_part_fits_its_box() -> void:
	var parts: Dictionary = Content.load_json(PortraitGenerator.PARTS_PATH)
	for kind: String in parts:
		if kind.begins_with("_"):
			continue
		for name: String in parts[kind]:
			var rows: Array = parts[kind][name].rows
			for row: String in rows:
				check_eq(row.length(), (rows[0] as String).length(), "%s %s row width" % [kind, name])


func test_every_pooled_part_is_drawn() -> void:
	var parts: Dictionary = Content.load_json(PortraitGenerator.PARTS_PATH)
	for sex in ["m", "f"]:
		for name in PortraitGenerator.HEADS[sex]:
			check(parts.head.has(name), "head " + name)
		for name in PortraitGenerator.NOSES[sex]:
			check(parts.nose.has(name), "nose " + name)
		for mood in PortraitGenerator.EYES[sex]:
			for name in PortraitGenerator.EYES[sex][mood]:
				check(parts.eyes.has(name), "eyes " + name)
			for name in PortraitGenerator.MOUTHS[sex][mood]:
				check(parts.mouth.has(name), "mouth " + name)
	for style in PortraitGenerator.HAIR:
		for name in PortraitGenerator.HAIR[style]:
			check(parts.hair.has(name), "hair " + name)


func test_colours_are_in_the_palette() -> void:
	var pal := {}
	for c in GamePalette._swatch(GamePalette.PATH):
		pal[c.to_html(false)] = true
	var colours: Dictionary = Content.load_json(PortraitGenerator.COLOURS_PATH)
	for group in ["skin", "hair", "cloth", "tie", "eyes"]:
		for name in colours[group]:
			for hex in colours[group][name]:
				check(pal.has(hex), "%s %s %s" % [group, name, hex])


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
