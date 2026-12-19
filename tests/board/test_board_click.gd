extends TestCase
## Clicking a board card opens its file.


func test_card_files() -> void:
	check_eq(BoardScreen.file_for("p_12"), ["suspects", "p_12"], "a person opens their file")
	check_eq(BoardScreen.file_for("crime/3"), ["crimes", ""], "a crime opens the crimes tab")
	check_eq(BoardScreen.file_for("ev/123"), ["evidence", ""], "evidence opens the evidence tab")
	check_eq(BoardScreen.file_for("place/corner_1"), ["evidence", ""], "a place opens the evidence tab")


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
