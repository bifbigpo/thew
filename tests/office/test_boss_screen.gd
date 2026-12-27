extends TestCase


func test_face_follows_command_mood() -> void:
	check_eq(BossScreen.face_mood("Furious"), "angry", "furious scowls")
	check_eq(BossScreen.face_mood("Impressed"), "smug", "impressed looks smug")
	check_eq(BossScreen.face_mood("Neutral"), "normal", "neutral is plain")


func test_ledger_reasons_read_as_words() -> void:
	check_eq(BossScreen._reason("stash_raided"), "a stash house raided", "known reason")
	check_eq(BossScreen._reason("some_new_thing"), "some new thing", "unknown reasons still read")


func test_ledger_lists_each_thing_once_newest_first() -> void:
	var cmd := {"history": [{"week": 2, "change": -10, "reason": "murder"}, {"week": 2, "change": 8, "reason": "goal met: Charge a suspect"}],
		"goals_done": [{"id": "g", "text": "Charge a suspect", "week": 2, "met": true}], "requests_done": []}
	var rows := BossScreen.ledger(cmd)
	check_eq(rows.size(), 2, "a met goal is one line, not two")
	check_eq(rows[0].text, "+8  goal met: Charge a suspect", "newest first")
	check(not rows[1].good, "a murder is bad news")
