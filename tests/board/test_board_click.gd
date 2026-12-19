extends TestCase
## Clicking a board card opens its file.


func test_card_files() -> void:
	check_eq(BoardScreen.file_for("p_12"), ["suspects", "p_12"], "a person opens their file")
	check_eq(BoardScreen.file_for("crime/3"), ["crimes", ""], "a crime opens the crimes tab")
	check_eq(BoardScreen.file_for("ev/123"), ["evidence", ""], "evidence opens the evidence tab")
	check_eq(BoardScreen.file_for("place/corner_1"), ["evidence", ""], "a place opens the evidence tab")
