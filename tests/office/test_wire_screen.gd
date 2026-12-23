extends TestCase


func test_coded_words_are_found_and_unmarked() -> void:
	var p := WireScreen.parse_line("need you to [fix the car]. today, [the usual]", ["p1", "p2"])
	check_eq(p.text, "need you to fix the car. today, the usual", "brackets removed")
	check_eq(p.spans.size(), 2, "two coded phrases")
	check_eq(p.text.substr(p.spans[0].from, p.spans[0].to - p.spans[0].from), "fix the car", "first span")
	check_eq(p.spans[1].phrase, "p2", "second span keeps its phrase id")


func test_wrap_keeps_offsets() -> void:
	var text := "one two three four five six"
	var rows := WireScreen.wrap_text(text, 10)
	check(rows.size() > 1, "wraps")
	for r: Dictionary in rows:
		check(String(r.text).length() <= 10, "row fits")
		check_eq(text.substr(r.start, String(r.text).length()), r.text, "offset points at the row's words")


func test_times_read_like_a_call_log() -> void:
	check_eq(WireScreen.clock(21 * 60 + 5), "21:05", "clock")
	check_eq(WireScreen.length_text(92), "1:32", "length")


func test_long_lists_stay_on_the_screen() -> void:
	var s := Rect2(30, 18, 580, 244)
	for anchor: Rect2 in [Rect2(570, 60, 36, 13), Rect2(230, 140, 300, 15), Rect2(210, 240, 300, 13)]:
		for n: int in [1, 9, 17, 18, 40, 75, 100]:
			var popup := WireScreen.popup_layout(s, anchor, 130, n)
			check(s.encloses(popup.rect), "%d options at %s fit: %s" % [n, anchor, popup.rect])
			for i in n:
				var at: Vector2 = popup.rect.position + Vector2((i / popup.rows) * popup.col_w + 5, 15 + (i % popup.rows) * WireScreen.POPUP_ROW + 6)
				check_eq(WireScreen.popup_index(popup, at), i, "click lands on its option")
	check_eq(WireScreen.popup_index(WireScreen.popup_layout(s, Rect2(230, 60, 20, 13), 130, 5), Vector2(240, 80)), -1, "the heading picks nothing")
