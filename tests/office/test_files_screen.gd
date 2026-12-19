extends TestCase


func test_history_runs_oldest_first_with_sources() -> void:
	var k := {"people": {"p": {"label": "?", "facts": {
		"street_name": {"value": "Smoke", "source": "starting intel", "week": 1},
		"name": {"value": "Darnell Price", "source": "stop and ID", "week": 3}},
		"evidence": [{"kind": "photographed_buy", "detail": "Photographed selling", "source": "Det. Ruiz", "week": 2}]}}}
	var h := FilesScreen.history(k, "p")
	check_eq(h.size(), 3, "two facts and one piece of evidence")
	check_eq(h[0].week, 1, "oldest first")
	check(String(h[1].text).begins_with("evidence:"), "evidence in its week")
	check(String(h[2].text).contains("stop and ID"), "each line says where it came from")


func test_suspects_sorted_by_name() -> void:
	var k := {"people": {"a": {"label": "?", "facts": {"street_name": {"value": "Zed"}}, "evidence": []},
		"b": {"label": "?", "facts": {"street_name": {"value": "Ace"}}, "evidence": []}}}
	check_eq(FilesScreen.suspect_ids(k), ["b", "a"], "by the name the files use")
