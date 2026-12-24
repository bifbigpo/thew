extends TestCase


func test_every_picture_exists() -> void:
	var names: Array = EvidencePictures.BY_KIND.values()
	for n in EvidencePictures.GUNS:
		names.append_array(["gun_%d" % (n + 1), "gun_%d_drain" % (n + 1)])
	for name: String in names:
		check(ResourceLoader.exists(EvidencePictures.DIR % name), "%s has a picture" % name)
		check_eq(EvidencePictures.texture(name).get_size(), EvidencePictures.SIZE, "%s is the right size" % name)


func test_guns_keep_their_looks() -> void:
	var gun := {"kind": "gun", "source": "arrest", "week": 3, "person": "p"}
	var e := {"kind": "gun_seized", "week": 3, "detail": "Carrying a gun when arrested", "source": "arrest"}
	var k := {"items": {"item_7": gun}, "people": {"p": {"evidence": [e]}}}
	var picture := EvidencePictures.for_item("item_7", gun)
	check(picture.begins_with("gun_"), "a gun gets a gun")
	check_eq(EvidencePictures.for_evidence(k, e), picture, "the arrest shows the gun that was seized")
	check_eq(EvidencePictures.for_item("item_7", {"kind": "gun", "source": "weapon search, Det. Ruiz"}), picture + "_drain",
		"out of a drain it is the same gun, rusty")


func test_casings_give_nothing_away() -> void:
	check_eq(EvidencePictures.for_item("item_1", {"kind": "casing"}), EvidencePictures.for_item("item_2", {"kind": "casing"}),
		"casings all look alike")


func test_unknown_kinds_stay_text() -> void:
	check_eq(EvidencePictures.for_item("item_1", {"kind": "spoon"}), "", "no picture for a new kind of item")
	check_eq(EvidencePictures.for_evidence({}, {"kind": "horoscope"}), "", "no picture for a new kind of evidence")
	check_eq(BoardScreen.item_size({"kind": "evidence", "picture": ""}), BoardChart.ITEM, "its card stays the small one")


func test_loose_cards_stay_on_the_board() -> void:
	var board := BoardScreen.new()
	var ids: Array[String] = []
	for n in 40:
		ids.append("item/%d" % n)
		board._items[ids[n]] = {"picture": "casing" if n < 30 else ""}
	var out := {}
	board._layout_pool(out, ids)
	var tops := {}
	for id in ids:
		check((out[id] as Rect2).end.y <= BoardChart.canvas_size().y, "%s is on the board" % id)
		tops[(out[id] as Rect2).position.y] = true
	check_eq(tops.size(), 20, "no two rows sit on top of each other")
	board.free()


func test_clicking_a_row_picks_it() -> void:
	var files := FilesScreen.new()
	files._hits = [{"rect": Rect2(0, 0, 100, 13), "kind": "evidence", "id": "item/item_1"}] as Array[Dictionary]
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(5, 5)
	files._gui_input(click)
	check_eq(files._focus, "item/item_1", "the clicked piece of evidence is the one shown")
	files.free()
