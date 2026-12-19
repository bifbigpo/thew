class_name FilesScreen
extends CloseupScreen
## The case files: a manila folder with three tabs.
##   SUSPECTS  everyone the unit knows of. Pick one for their file: mugshot (or
##             NO PHOTO), each detail and where it came from, probable cause,
##             custody, wiretap, where the player put them on the board, then a
##             history of everything learned about them, week by week.
##   EVIDENCE  every piece of evidence, newest first.
##   CRIMES    every crime the unit has heard of.
## Everything comes from what the player knows (knowledge, and the jobs,
## wiretap and board sections), never the sim's truth.

const TABS := ["suspects", "evidence", "crimes"]
const LIST_W := 150
const ROW := 13
const PC_LINES := 4   # evidence lines under the PC score before "+N MORE"
const DETAIL_CLASSES := ["name", "street_name", "aliases", "role", "phone", "home", "car", "property"]

var _tab := "suspects"
var _selected := ""
var _list_scroll := 0
var _page_scroll := 0
var _hits: Array[Dictionary] = []
var _hover := Vector2(-1, -1)


func _ready() -> void:
	super()
	title = "CASE FILES"
	mouse_filter = Control.MOUSE_FILTER_STOP
	refresh()


func refresh() -> void:
	placeholder = ""
	subtitle = ""
	if not Game.ctx.has_module(&"knowledge"):
		placeholder = "Knowledge module is switched off."
	else:
		var gang: String = _k().get("gang_name", "")
		subtitle = "CASE: " + (gang.to_upper() if gang != "" else "UNKNOWN GANG")
		var ids := suspect_ids(_k())
		if not ids.has(_selected):
			_selected = ids[0] if not ids.is_empty() else ""
	queue_redraw()


## Opens a tab, and for suspects that person's file (used by the cork board).
func open_file(tab: String, person_id := "") -> void:
	if not TABS.has(tab):
		return
	_tab = tab
	_page_scroll = 0
	if tab == "suspects" and person_id != "":
		_selected = person_id
		var i := suspect_ids(_k()).find(person_id)
		var rows := int((content_rect().size.y - 18) / ROW)   # rows the list shows
		if i < _list_scroll or i >= _list_scroll + rows:
			_list_scroll = maxi(0, i - rows / 2)
	queue_redraw()


func _k() -> Dictionary:
	return Game.ctx.state.section(&"knowledge")


## Known people, sorted by how the files name them.
static func suspect_ids(k: Dictionary) -> Array:
	var ids: Array = k.get("people", {}).keys()
	ids.sort_custom(func(a, b): return KnowledgeQueries.display_name(k, a).to_lower() < KnowledgeQueries.display_name(k, b).to_lower())
	return ids


## Everything learned about a person, oldest first: facts and evidence.
## Each: {week, text}
static func history(k: Dictionary, person_id: String) -> Array:
	var out: Array = []
	var p: Dictionary = k.get("people", {}).get(person_id, {})
	for c: String in p.get("facts", {}):
		var f: Dictionary = p.facts[c]
		var v := "on file" if c == "photo" else String(f.get("value", ""))
		out.append({"week": int(f.get("week", 0)), "text": "%s: %s (%s)" % [c.replace("_", " "), v, f.get("source", "")]})
	for e: Dictionary in p.get("evidence", []):
		out.append({"week": int(e.get("week", 0)), "text": "evidence: %s (%s)" % [e.get("detail", e.get("kind", "")), e.get("source", "")]})
	out.sort_custom(func(a, b): return a.week < b.week)
	return out


# ---------------------------------------------------------------- input

func _gui_input(event: InputEvent) -> void:
	if placeholder != "":
		return
	if event is InputEventMouseMotion:
		_hover = event.position
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		var p: Vector2 = event.position
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				for h in _hits:
					if (h.rect as Rect2).has_point(p):
						match h.kind:
							"tab":
								_tab = h.id
								_page_scroll = 0
							"suspect":
								_selected = h.id
								_page_scroll = 0
						break
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var d := -1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1
				if _tab == "suspects" and p.x < content_rect().position.x + LIST_W:
					_list_scroll = maxi(0, _list_scroll + d)
				else:
					_page_scroll = maxi(0, _page_scroll + d)
		queue_redraw()


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	super()
	_hits.clear()
	if placeholder != "":
		return
	var r := content_rect()
	# folder tabs along the top, then the manila folder itself
	var manila := GamePalette.snap(Color("e0c070"))
	var manila_dark := GamePalette.snap(Color("b07c48"))
	var tx := r.position.x + 4
	for t: String in TABS:
		var label := t.to_upper()
		var tr := Rect2(tx, r.position.y, UiStyle.text_width(label) + 16, 12)
		var on := t == _tab
		draw_rect(tr, manila if on else manila_dark)
		UiStyle.text(self, tr.position + Vector2(8, 3), label, GamePalette.snap(Color("1a1a2a")) if on else GamePalette.snap(Color("3a2414")), false)
		_hits.append({"rect": tr, "kind": "tab", "id": t})
		tx = tr.end.x + 3
	var folder := Rect2(r.position.x, r.position.y + 12, r.size.x, r.size.y - 12)
	draw_rect(folder, manila)
	draw_rect(Rect2(folder.position.x, folder.end.y - 2, folder.size.x, 2), manila_dark)
	var page := folder.grow(-4)
	match _tab:
		"suspects":
			_draw_suspects(page)
		"evidence":
			_draw_evidence(page)
		"crimes":
			_draw_crimes(page)


func _paper(r: Rect2) -> void:
	draw_rect(Rect2(r.position + Vector2(1, 1), r.size), GamePalette.snap(Color("9c6a3c")))
	draw_rect(r, GamePalette.snap(Color("f0ecdc")))


func _ink() -> Color:
	return GamePalette.snap(Color("1a1a2a"))


func _ink_dim() -> Color:
	return GamePalette.snap(Color("6e4424"))


func _draw_suspects(r: Rect2) -> void:
	var k := _k()
	var ids := suspect_ids(k)
	# the index of suspects
	var list := Rect2(r.position, Vector2(LIST_W, r.size.y))
	_paper(list)
	UiStyle.text(self, list.position + Vector2(4, 3), "SUSPECTS (%d)" % ids.size(), _ink_dim(), false)
	var y := list.position.y + 16
	_list_scroll = clampi(_list_scroll, 0, maxi(0, ids.size() - 1))
	for i in range(_list_scroll, ids.size()):
		if y + ROW > list.end.y - 2:
			break
		var id: String = ids[i]
		var row := Rect2(list.position.x + 1, y, list.size.x - 2, ROW)
		if id == _selected:
			draw_rect(row, GamePalette.snap(Color("e0c070")))
		elif row.has_point(_hover):
			draw_rect(row, GamePalette.snap(Color("e8e2cc")))
		var name := KnowledgeQueries.display_name(k, id).to_upper()
		UiStyle.text(self, row.position + Vector2(4, 2), _fit(name, 18), _ink(), false)
		if KnowledgeQueries.has_probable_cause(k, id):
			UiStyle.text(self, Vector2(row.end.x - 16, row.position.y + 2), "PC", UiStyle.RED_DARK, false)
		_hits.append({"rect": row, "kind": "suspect", "id": id})
		y += ROW
	if ids.is_empty() or _selected == "":
		return
	var file := Rect2(list.end.x + 4, r.position.y, r.size.x - LIST_W - 4, r.size.y)
	_paper(file)
	_draw_file(file, k, _selected)


func _draw_file(r: Rect2, k: Dictionary, id: String) -> void:
	var ink := _ink()
	var dim := _ink_dim()
	# mugshot paper-clipped to the corner
	var photo := Rect2(r.position + Vector2(6, 6), Vector2(96, 96))
	if KnowledgeQueries.is_identified(k, id):
		draw_texture(PortraitGenerator.texture(BoardScreen.photo_seed(id), "suspect"), photo.position)
	else:
		draw_rect(photo, GamePalette.snap(Color("2a2f45")))
		UiStyle.text_centered(self, photo, photo.get_center().y - 4, "NO PHOTO", UiStyle.TEXT_DIM, false)
	UiStyle.frame(self, photo.grow(1), dim)
	draw_rect(Rect2(photo.position + Vector2(10, -3), Vector2(3, 12)), GamePalette.snap(Color("9ec2ff")))
	# status stamps under the photo
	var sy := photo.end.y + 5
	var pc := KnowledgeQueries.probable_cause(k, id)
	var need := int(KnowledgeQueries.pc_rules().threshold)
	UiStyle.text(self, Vector2(photo.position.x, sy), "PC %d/%d" % [pc, need], UiStyle.RED_DARK if pc >= need else dim, false)
	sy += 12
	# what the score is made of: one line per piece of evidence that counts
	var parts := KnowledgeQueries.probable_cause_parts(k, id)
	if parts.is_empty():
		UiStyle.text(self, Vector2(photo.position.x, sy), "NO EVIDENCE YET", dim, false)
		sy += 11
	for i in mini(parts.size(), PC_LINES):
		var part: Dictionary = parts[i]
		if i == PC_LINES - 1 and parts.size() > PC_LINES:
			UiStyle.text(self, Vector2(photo.position.x, sy), "+%d MORE (%d)" % [parts.size() - i,
				parts.slice(i).reduce(func(t, q): return t + int(q.points), 0)], dim, false)
		else:
			var line := "%+d %s" % [int(part.points), BoardScreen.evidence_title(part.kind).to_upper()]
			if UiStyle.text_width(line + " WK%d" % int(part.week)) <= photo.size.x + 4:
				line += " WK%d" % int(part.week)
			UiStyle.text(self, Vector2(photo.position.x, sy), _fit(line, 18), ink, false)
		sy += 11
	sy += 4
	for stamp in _stamps(id, k):
		UiStyle.frame(self, Rect2(photo.position.x - 1, sy - 2, UiStyle.text_width(stamp) + 4, 13), UiStyle.RED_DARK)
		UiStyle.text(self, Vector2(photo.position.x + 1, sy), stamp, UiStyle.RED_DARK, false)
		sy += 15
	# details, each with where it came from
	var x := photo.end.x + 10
	var y := r.position.y + 6
	UiStyle.text(self, Vector2(x, y), KnowledgeQueries.display_name(k, id).to_upper(), ink, false)
	y += 14
	var chars := int((r.end.x - x - 6) / 6)
	for c: String in DETAIL_CLASSES:
		var v := KnowledgeQueries.fact(k, id, c)
		var label := c.replace("_", " ").to_upper()
		UiStyle.text(self, Vector2(x, y), label, dim, false)
		var shown := v.to_upper() if v != "" else "-"
		if v != "":
			var f: Dictionary = k.people[id].facts[c]
			shown += "  (WK %d, %s)" % [int(f.get("week", 0)), String(f.get("source", "")).to_upper()]
		UiStyle.text(self, Vector2(x + 72, y), _fit(shown, chars - 12), ink if v != "" else dim, false)
		y += 12
	y += 3
	draw_rect(Rect2(x, y, r.end.x - x - 6, 1), dim)
	y += 4
	UiStyle.text(self, Vector2(x, y), "HISTORY", dim, false)
	y += 13
	var hist := history(k, id)
	hist.reverse()  # newest at the top
	_page_scroll = clampi(_page_scroll, 0, maxi(0, hist.size() - 1))
	for i in range(_page_scroll, hist.size()):
		if y + 12 > r.end.y - 3:
			break
		var h: Dictionary = hist[i]
		UiStyle.text(self, Vector2(x, y), "WK %d" % h.week, dim, false)
		UiStyle.text(self, Vector2(x + 36, y), _fit(String(h.text).to_upper(), chars - 6), ink, false)
		y += 12


## Short stamps for the file: custody, tap, place on the board.
func _stamps(id: String, k: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var ctx := Game.ctx
	if ctx.has_module(&"jobs") and ctx.state.section(&"jobs").get("custody", {}).has(id):
		out.append("IN CUSTODY")
	if ctx.has_module(&"wiretap"):
		var phone := KnowledgeQueries.fact(k, id, "phone")
		var taps: Dictionary = ctx.state.section(&"wiretap").get("taps", {})
		if phone != "" and taps.has(phone) and taps[phone].status == "active":
			out.append("TAPPED")
	if ctx.has_module(&"board"):
		var slot := BoardCommands.slot_of(ctx, id)
		if slot != "":
			for s in BoardChart.slots():
				if s.id == slot:
					out.append(_fit(BoardChart.tier_label(s.tier), 15))
	return out


func _draw_evidence(r: Rect2) -> void:
	_paper(r)
	var k := _k()
	var rows: Array = []
	var people: Dictionary = k.get("people", {})
	var places: Dictionary = k.get("places", {})
	for id: String in people:
		for e: Dictionary in people[id].get("evidence", []):
			rows.append([int(e.get("week", 0)), BoardScreen.evidence_title(String(e.get("kind", ""))),
				KnowledgeQueries.display_name(k, id), String(e.get("detail", ""))])
	for id: String in places:
		for e: Dictionary in places[id].get("evidence", []):
			if String(e.get("person", "")) == "":
				rows.append([int(e.get("week", 0)), BoardScreen.evidence_title(String(e.get("kind", ""))),
					String(places[id].name), String(e.get("detail", ""))])
	var items: Dictionary = k.get("items", {})
	for id: String in items:
		var it: Dictionary = items[id]
		var tags: Array[String] = []
		for t: String in it.get("tags", {}):
			tags.append("%s %s" % [t.replace("_", " "), it.tags[t]])
		rows.append([int(it.get("week", 0)), String(it.get("label", "item")), String(it.get("where", "")),
			", ".join(tags) if not tags.is_empty() else "no tests run yet"])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	_table(r, "EVIDENCE (%d)" % rows.size(), ["WK", "WHAT", "WHO / WHERE", "DETAIL"], [24, 92, 120, 0], rows)


func _draw_crimes(r: Rect2) -> void:
	_paper(r)
	var rows: Array = []
	for c: Dictionary in _k().get("incidents", []):
		rows.append([int(c.get("week", 0)), String(c.get("kind", "crime")), String(c.get("place_name", "")),
			"victim %s%s" % [c.get("victim_name", "unknown"), ", scene searched" if c.get("searched", false) else ""]])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	_table(r, "CRIMES (%d)" % rows.size(), ["WK", "CRIME", "WHERE", "DETAIL"], [24, 60, 150, 0], rows)


## A simple ruled table. widths of 0 take the rest of the row.
func _table(r: Rect2, heading: String, cols: Array, widths: Array, rows: Array) -> void:
	var ink := _ink()
	var dim := _ink_dim()
	UiStyle.text(self, r.position + Vector2(6, 4), heading, dim, false)
	var y := r.position.y + 18
	var x0 := r.position.x + 6
	var xs: Array = []
	var x := x0
	for w in widths:
		xs.append(x)
		x += int(w) + 6
	for i in cols.size():
		UiStyle.text(self, Vector2(xs[i], y), cols[i], dim, false)
	y += 12
	draw_rect(Rect2(x0, y, r.size.x - 12, 1), dim)
	y += 3
	if rows.is_empty():
		UiStyle.text(self, Vector2(x0, y + 2), "NOTHING ON FILE YET", dim, false)
		return
	_page_scroll = clampi(_page_scroll, 0, maxi(0, rows.size() - 1))
	for ri in range(_page_scroll, rows.size()):
		if y + 13 > r.end.y - 3:
			break
		var row: Array = rows[ri]
		for i in row.size():
			var w := int(widths[i]) if int(widths[i]) > 0 else int(r.end.x - 6 - xs[i])
			var text := str(row[i]).to_upper()
			UiStyle.text(self, Vector2(xs[i], y), _fit(text, maxi(1, int(w / 6))), ink, false)
		y += 13
		draw_rect(Rect2(x0, y - 1, r.size.x - 12, 1), GamePalette.snap(Color("e8e2cc")))


static func _fit(s: String, chars: int) -> String:
	return s if s.length() <= chars else s.left(maxi(chars - 1, 1)) + "."
