extends TestCase
## Clicking a board card opens its file.


func test_card_files() -> void:
	check_eq(BoardScreen.file_for("p_12"), ["suspects", "p_12"], "a person opens their file")
	check_eq(BoardScreen.file_for("crime/3"), ["crimes", "crime/3"], "a crime opens its row on the crimes tab")
	check_eq(BoardScreen.file_for("ev/123"), ["evidence", "ev/123"], "evidence opens its row on the evidence tab")
	check_eq(BoardScreen.file_for("place/corner_1"), ["locations", "corner_1"], "a place opens its location file")


func test_probable_cause_parts() -> void:
	var k := {"people": {"p": {"facts": {}, "evidence": [
		{"kind": "photographed_buy", "week": 2, "detail": "sale"},
		{"kind": "arrest", "week": 3, "detail": "no points"},
		{"kind": "witness", "week": 4, "detail": "saw it"}]}}, "places": {}}
	var parts := KnowledgeQueries.probable_cause_parts(k, "p")
	check_eq(parts.size(), 2, "only evidence that scores is listed")
	var total := 0
	for part in parts:
		total += int(part.points)
	check_eq(total, KnowledgeQueries.probable_cause(k, "p"), "parts add up to the score")


func test_location_files() -> void:
	var k := {"people": {"p": {"label": "p", "facts": {}, "evidence": [{"kind": "photographed_buy", "week": 2, "place": "c1", "detail": "sale"}]}},
		"places": {"c1": {"name": "Pier Corner", "kind": "corner", "evidence": []},
			"s1": {"name": "Blue House", "kind": "stash_house", "evidence": [{"kind": "stash_traffic", "week": 3, "detail": "runners"}]}},
		"incidents": [{"kind": "murder", "place": "c1", "place_name": "Pier Corner", "week": 1, "victim_name": "X"}]}
	check_eq(FilesScreen.location_ids(k), ["c1", "s1"], "corners before stash houses")
	check_eq(FilesScreen.people_at(k, "c1"), ["p"], "people tied by evidence at the place")
	check_eq(FilesScreen.crimes_at(k, "c1").size(), 1, "the murder on the corner")
	check_eq(FilesScreen.place_history(k, "c1").size(), 2, "sale and murder in the corner's history")
	check_eq(KnowledgeQueries.place_probable_cause_parts(k, "s1").size(), 1, "stash traffic scores")


func test_links_match_board_ids() -> void:
	var e := {"kind": "photographed_buy", "detail": "sale", "source": "x", "week": 1, "place": "c1"}
	var k := {"people": {"p": {"label": "p", "facts": {}, "evidence": [e]}}, "places": {"c1": {"name": "Pier", "kind": "corner", "evidence": [e]}},
		"incidents": [{"id": "", "kind": "murder", "place_name": "Pier", "victim": "p", "victim_name": "Bob", "week": 1}]}
	var board_ids := {}
	for item in BoardScreen.items(k):
		board_ids[item.id] = true
	check(board_ids.has(KnowledgeQueries.evidence_key(e)), "evidence rows use the board's card id")
	check(board_ids.has(KnowledgeQueries.crime_key(k, k.incidents[0])), "crime rows use the board's card id")
	check_eq(FilesScreen.crime_place(k, k.incidents[0]), "c1", "a crime logged by place name finds its place")
	var segs := FilesScreen.crime_segs(k, k.incidents[0])
	check_eq(segs[2][1], {"tab": "suspects", "id": "p"}, "a known victim links to their file")


func test_murders_board_columns() -> void:
	var k := {"people": {"p1": {"facts": {}, "evidence": []}, "p2": {"facts": {}, "evidence": []}}, "places": {},
		"items": {"gun_1": {"label": "Gun 1", "kind": "gun", "crime": "", "crimes": ["crime_2"], "tags": {}},
			"casing_1": {"label": "Casing 1", "kind": "casing", "crime": "crime_1", "crimes": [], "tags": {}}},
		"incidents": [
			{"id": "crime_1", "kind": "murder", "week": 1, "day": 2, "minute": 60, "victim_name": "A"},
			{"id": "crime_9", "kind": "shooting", "week": 2},
			{"id": "crime_2", "kind": "murder", "week": 3, "day": 1, "minute": 10, "victim_name": "B"}]}
	var links := [["crime/crime_1", "p2"], ["crime/crime_1", "p1"], ["ev/1", "p1"]]
	var cols := BoardScreen.murder_columns(k, links)
	check_eq(cols.size(), 2, "murders only")
	check_eq(cols[0].card, "crime/crime_2", "newest first")
	check_eq(cols[0].evidence, ["item/gun_1"], "ballistics ties the gun")
	check_eq(cols[1].evidence, ["item/casing_1"], "recovered at the scene")
	check_eq(cols[1].suspects, ["p1", "p2"], "people tied by string")
	check(cols[0].weapon_found, "the gun is found for the newest")
	check(not cols[1].weapon_found, "only a casing for the oldest")
	var gang_ids := BoardScreen.items(k).map(func(i): return i.id)
	check(not "item/casing_1" in gang_ids, "scene evidence is off the gang board")
	check("item/gun_1" in gang_ids, "a gun tied only by ballistics stays")
	check("item/casing_1" in BoardScreen.items(k, true).map(func(i): return i.id), "but can be asked for")
	check_eq(BoardScreen.base_id("m1|item/gun_1"), "item/gun_1", "column prefix stripped")
	check_eq(BoardScreen.base_id("p1"), "p1", "plain id kept")
