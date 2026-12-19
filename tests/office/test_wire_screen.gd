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
