class_name ReportNotes
extends RefCounted
## Lays out and draws a week's sergeant's notes (state section weekly_report)
## on a yellow legal pad. Used by the pop-up after End Week and by the
## REPORTS tab in the case files, so both read the same. Scene reports in the
## case files are written on the same pad.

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


## The week's notes as rows that fit width pixels: [{text, kind, x, words}],
## where kind is heading, name, ok, bad or plain, x indents the row, and words
## are [{text, link}] (link {tab, id} or null) for drawing.
## k is the knowledge section: suspects, places and evidence the unit knows
## are linked to their files wherever their names appear (Liam, 2026-12-20).
## A note can also carry its own links: {text, links [[words, link]]}.
static func rows(report: Dictionary, width: int, k: Dictionary = {}) -> Array:
	var out: Array = []
	if report.is_empty():
		return out
	var targets := link_targets(k)
	out.append(_plain_row("THE SQUAD", "heading", 0))
	var squad: Array = report.get("squad", [])
	if squad.is_empty():
		_wrap(out, [["- Nobody on the squad this week.", null]], "plain", 8, width)
	for o: Dictionary in squad:
		out.append(_plain_row(String(o.get("name", "")).to_upper(), "name", 4))
		for l: Dictionary in o.get("lines", []):
			_wrap(out, segments("- " + String(l.get("text", "")), l.get("links", []), targets),
				"ok" if l.get("ok", false) else "bad", 10, width)
	for sec: String in ["street", "wire", "desk"]:
		var lines: Array = report.get(sec, [])
		if lines.is_empty() and sec == "wire":
			continue
		out.append(_plain_row("", "plain", 0))
		out.append(_plain_row(HEADINGS[sec], "heading", 0))
		if lines.is_empty():
			_wrap(out, [["- Quiet. Nothing reported.", null]], "plain", 4, width)
		for t in lines:
			var text := String(t.get("text", "")) if t is Dictionary else String(t)
			var links: Array = t.get("links", []) if t is Dictionary else []
			_wrap(out, segments("- " + text, links, targets), "plain", 4, width)
	return out


## A scene report (scene_reports module) as rows, like rows().
static func scene_rows(report: Dictionary, width: int, k: Dictionary) -> Array:
	var out: Array = []
	var targets := link_targets(k)
	var parts := [["THE SCENE", [report.scene]], ["THE VICTIM", [report.victim]], ["HOW IT HAPPENED", [report.how]],
		["WITNESSES", report.witnesses]]
	var found: Array = report.items.map(func(i): return "%s. %s." % [k.items[i].label, k.items[i].where])
	parts.append(["RECOVERED", found if not found.is_empty() else ["No casings and no gun."]])
	for part: Array in parts:
		if not out.is_empty():
			out.append(_plain_row("", "plain", 0))
		out.append(_plain_row(part[0], "heading", 0))
		for text: String in part[1]:
			_wrap(out, segments("- " + text, [], targets), "plain", 4, width)
	return out


static func _plain_row(text: String, kind: String, x: int) -> Dictionary:
	return {"text": text, "kind": kind, "x": x, "words": [{"text": text, "link": null}]}


## Names the unit knows, each with the file it opens, longest first so
## "Dock Street and Mast Court" wins over "Dock Street".
static func link_targets(k: Dictionary) -> Array:
	var out: Array = []
	var people: Dictionary = k.get("people", {})
	for id: String in people:
		var link := {"tab": "suspects", "id": id}
		var names := {KnowledgeQueries.display_name(k, id): true}
		for c in ["name", "street_name", "aliases"]:
			for n in KnowledgeQueries.fact(k, id, c).split(",", false):
				names[n.strip_edges()] = true
		for n: String in names:
			if n.length() >= 3 and n != "?":
				out.append([n, link])
	var places: Dictionary = k.get("places", {})
	for id: String in places:
		var n := String(places[id].get("name", ""))
		if n.length() >= 3:
			out.append([n, {"tab": "locations", "id": id}])
	var items: Dictionary = k.get("items", {})
	for id: String in items:
		var n := String(items[id].get("label", ""))
		if n.length() >= 3:
			out.append([n, {"tab": "evidence", "id": "item/" + id}])
	out.sort_custom(func(a, b): return String(a[0]).length() > String(b[0]).length())
	return out


## Splits text into [[text, link or null]]: the note's own links first, then
## any known name, matched as whole words.
static func segments(text: String, own: Array, targets: Array) -> Array:
	var out: Array = []
	var plain := ""
	var i := 0
	var all: Array = own + targets
	while i < text.length():
		var hit: Array = []
		if i == 0 or not _is_word_char(text[i - 1]):
			for t: Array in all:
				var n := String(t[0])
				if n != "" and text.substr(i, n.length()) == n and \
						(i + n.length() >= text.length() or not _is_word_char(text[i + n.length()])):
					hit = t
					break
		if hit.is_empty():
			plain += text[i]
			i += 1
		else:
			if plain != "":
				out.append([plain, null])
				plain = ""
			out.append([String(hit[0]), hit[1]])
			i += String(hit[0]).length()
	if plain != "":
		out.append([plain, null])
	return out


static func _is_word_char(c: String) -> bool:
	return c == "_" or c == "'" or (c.to_upper() != c.to_lower()) or c.is_valid_int()


## Splits segments into rows no wider than width (after indent x). Rows after
## the first hang under the text, past the dash. Each word keeps its link.
static func _wrap(out: Array, segs: Array, kind: String, x: int, width: int) -> void:
	# chunks are the words as drawn; a word can be several pieces when a link
	# ends mid-word, e.g. "STREET" + "." keeps the full stop against the link
	var chunks: Array = []   # [[{text, link, glue}]]
	var open_word := false
	for sg: Array in segs:
		var parts := String(sg[0]).to_upper().split(" ")
		for j in parts.size():
			var part: String = parts[j]
			if part == "":
				open_word = false
				continue
			if j == 0 and open_word and not chunks.is_empty():
				chunks.back().append({"text": part, "link": sg[1], "glue": true})
			else:
				chunks.append([{"text": part, "link": sg[1], "glue": false}])
			open_word = true
		if String(sg[0]).ends_with(" "):
			open_word = false
	var row: Array = []
	var row_text := ""
	var first := true
	var hang := UiStyle.text_width("- ", UiStyle.HAND) + 1
	for c: Array in chunks:
		var word := "".join(c.map(func(p): return p.text))
		var indent := x if first else x + hang
		var trial: String = word if row_text == "" else row_text + " " + word
		if row_text != "" and indent + UiStyle.text_width(trial, UiStyle.HAND) > width:
			out.append({"text": row_text, "kind": kind, "x": indent, "words": row})
			first = false
			row = c.duplicate()
			row_text = word
		else:
			row.append_array(c)
			row_text = trial
	if row_text != "":
		out.append({"text": row_text, "kind": kind, "x": x if first else x + hang, "words": row})


## Draws a pad in r: ruled lines, a red margin, and rows from first_row on.
## Returns how many rows fit.
## Links drawn are added to hits as {rect, kind "link", tab, id}; hover lights them.
static func draw_pad(ci: CanvasItem, r: Rect2, title: String, rows_in: Array, first_row: int,
		hits: Array = [], hover := Vector2(-1, -1)) -> int:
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
		var pos := Vector2(left + int(row.x), top + i * LINE + 1)
		var words: Array = row.get("words", [{"text": row.text, "link": null}])
		var space := UiStyle.text_width("A A", font) - 2 * UiStyle.text_width("A", font)
		for wi in words.size():
			var w: Dictionary = words[wi]
			if w.get("glue", false):
				pos.x -= space - 1   # only the letter gap before a piece of the same word
			var ww := UiStyle.text_width(w.text, font)
			var link: Variant = w.get("link")
			if link is Dictionary:
				var hit := Rect2(pos.x, pos.y - 1, ww + 1, 12)
				var lc := FilesScreen.LINK_HOT if hit.has_point(hover) else FilesScreen.LINK
				UiStyle.text(ci, pos, w.text, lc, false, font)
				# underline joins words of the same link
				var joined: bool = wi + 1 < words.size() and words[wi + 1].get("link") is Dictionary and words[wi + 1].link == link \
					and not words[wi + 1].get("glue", false)
				ci.draw_rect(Rect2(pos.x, pos.y + UiStyle.CAP + 1, ww + (space if joined else 0), 1), lc)
				hits.append({"rect": hit, "kind": "link", "tab": link.tab, "id": link.id})
			else:
				UiStyle.text(ci, pos, w.text, col, false, font)
			pos.x += ww + space
	return fit


## The text width rows() should be given for a pad of this width.
static func text_width_for(pad_width: float) -> int:
	return int(pad_width) - 24 - 10
