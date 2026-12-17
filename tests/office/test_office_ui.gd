extends TestCase


func test_strip_has_office_first_then_close_ups() -> void:
	check_eq(ControlStrip.SECTIONS[0], &"office", "office first")
	check_eq(ControlStrip.SECTIONS.size(), 6, "six sections")


func test_every_hotspot_opens_a_known_section() -> void:
	for h in OfficeHub.HOTSPOTS:
		check(h[0] in ControlStrip.SECTIONS, "hotspot %s" % h[0])
		var r: Rect2 = h[2]
		check(r.end.x <= 640 and r.end.y <= 288, "hotspot %s inside the room" % h[0])


func test_hub_has_a_background_for_level_one() -> void:
	check(ResourceLoader.exists(OfficeHub.BACKGROUNDS[1]), "level 1 background")
	var tex: Texture2D = load(OfficeHub.BACKGROUNDS[1])
	check_eq(tex.get_size(), Vector2(640, 288), "background fills the top 80%")
