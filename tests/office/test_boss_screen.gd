extends TestCase


func test_face_follows_command_mood() -> void:
	check_eq(BossScreen.face_mood("Furious"), "angry", "furious scowls")
	check_eq(BossScreen.face_mood("Impressed"), "smug", "impressed looks smug")
	check_eq(BossScreen.face_mood("Neutral"), "normal", "neutral is plain")


func test_ledger_reasons_read_as_words() -> void:
	check_eq(BossScreen._reason("stash_raided"), "a stash house raided", "known reason")
	check_eq(BossScreen._reason("some_new_thing"), "some new thing", "unknown reasons still read")
