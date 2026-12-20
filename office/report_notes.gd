class_name ReportNotes
extends RefCounted
## Lays out and draws a week's sergeant's notes (state section weekly_report)
## on a yellow legal pad. Used by the pop-up after End Week and by the
## REPORTS tab in the case files, so both read the same.

const LINE := 13   # the pad's ruled line spacing; one row of text per line
const HEADINGS := {"street": "ON THE STREET", "wire": "THE WIRE", "desk": "THE DESK"}

static var PAD := GamePalette.snap(Color("f4e8a4"))
static var PAD_EDGE := GamePalette.snap(Color("b8a050"))
static var RULE := GamePalette.snap(Color("a8c0d8"))
static var MARGIN := GamePalette.snap(Color("d05060"))
static var INK := GamePalette.snap(Color("1a2050"))
static var INK_DIM := GamePalette.snap(Color("5a5a78"))
static var INK_BAD := GamePalette.snap(Color("9e1430"))


static func refresh_colours() -> void:
	PAD = GamePalette.snap(Color("f4e8a4"))
	PAD_EDGE = GamePalette.snap(Color("b8a050"))
	RULE = GamePalette.snap(Color("a8c0d8"))
	MARGIN = GamePalette.snap(Color("d05060"))
	INK = GamePalette.snap(Color("1a2050"))
	INK_DIM = GamePalette.snap(Color("5a5a78"))
	INK_BAD = GamePalette.snap(Color("9e1430"))


## The week's notes as rows that fit width pixels: [{text, kind, x}], where
## kind is heading, name, ok, bad or plain, and x indents the row.
static func rows(report: Dictionary, width: int) -> Array:
	var out: Array = []
	if report.is_empty():
		return out
	out.append({"text": "THE SQUAD", "kind": "heading", "x": 0})
	var squad: Array = report.get("squad", [])
	if squad.is_empty():
		_wrap(out, "Nobody on the squad this week.", "plain", 8, width)
	for o: Dictionary in squad:
		out.append({"text": String(o.get("name", "")).to_upper(), "kind": "name", "x": 4})
		for l: Dictionary in o.get("lines", []):
			_wrap(out, "- " + String(l.get("text", "")), "ok" if l.get("ok", false) else "bad", 10, width)
	for sec: String in ["street", "wire", "desk"]:
		var lines: Array = report.get(sec, [])
		if lines.is_empty() and sec == "wire":
			continue
		out.append({"text": "", "kind": "plain", "x": 0})
		out.append({"text": HEADINGS[sec], "kind": "heading", "x": 0})
		if lines.is_empty():
			_wrap(out, "- Quiet. Nothing reported.", "plain", 4, width)
		for t in lines:
			_wrap(out, "- " + String(t), "plain", 4, width)
	return out


## Splits text into rows no wider than width (after indent x). Rows after the
## first hang under the text, past the dash.
static func _wrap(out: Array, text: String, kind: String, x: int, width: int) -> void:
	var words := text.to_upper().split(" ", false)
	var row := ""
	var first := true
	var hang := UiStyle.text_width("- ", UiStyle.HAND) + 1
	for w in words:
		var indent := x if first else x + hang
		var trial := w if row == "" else row + " " + w
		if row != "" and indent + UiStyle.text_width(trial, UiStyle.HAND) > width:
			out.append({"text": row, "kind": kind, "x": indent})
			first = false
			row = w
		else:
			row = trial
	if row != "":
		out.append({"text": row, "kind": kind, "x": x if first else x + hang})


## Draws a pad in r: ruled lines, a red margin, and rows from first_row on.
## Returns how many rows fit.
static func draw_pad(ci: CanvasItem, r: Rect2, title: String, rows_in: Array, first_row: int) -> int:
	ci.draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(UiStyle.SHADOW, 0.6))
	ci.draw_rect(r, PAD)
	UiStyle.frame(ci, r, PAD_EDGE)
	var top := r.position.y + 24
	ci.draw_rect(Rect2(r.position.x, top - 3, r.size.x, 1), MARGIN)
	UiStyle.text(ci, Vector2(r.position.x + 12, r.position.y + 8), title, INK, false)
	var left := r.position.x + 24
	ci.draw_rect(Rect2(left - 5, r.position.y + 1, 1, r.size.y - 2), MARGIN)
	var fit := int((r.end.y - 4 - top) / LINE)
	for i in fit:
		ci.draw_rect(Rect2(r.position.x + 1, top + (i + 1) * LINE - 2, r.size.x - 2, 1), RULE)
	for i in fit:
		var idx := first_row + i
		if idx >= rows_in.size():
			break
		var row: Dictionary = rows_in[idx]
		var col := INK
		var font: Font = UiStyle.HAND
		match row.kind:
			"heading":
				col = INK_DIM
				font = UiStyle.FONT
			"name":
				font = UiStyle.FONT
			"bad":
				col = INK_BAD
		UiStyle.text(ci, Vector2(left + int(row.x), top + i * LINE + 1), row.text, col, false, font)
	return fit


## The text width rows() should be given for a pad of this width.
static func text_width_for(pad_width: float) -> int:
	return int(pad_width) - 24 - 10
