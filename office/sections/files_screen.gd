class_name FilesScreen
extends CloseupScreen
## The case files: a manila folder with tabs.
##   SUSPECTS  everyone the unit knows of. Pick one for their file: mugshot (or
##             NO PHOTO), each detail and where it came from, probable cause,
##             custody, wiretap, where the player put them on the board, the
##             jobs that can be aimed at them (a press puts one in the squad's
##             next free shift space, another takes it off), CHARGE and LET GO
##             while they are held, then a
##             history of everything learned about them, week by week. Relatives
##             the unit has found are on a FAMILY page of the file, with a
##             button to send an officer to talk to each.
##   LOCATIONS every place the unit knows of (corners, stash houses, hangouts):
##             type, probable cause, people and crimes tied to it, history.
##   EVIDENCE  every piece of evidence, newest first.
##   CRIMES    every crime the unit has heard of. A murder whose scene an
##             officer has visited has a scene report to open, with the people
##             to talk to beside it: witnesses (win over, protect) and the
##             victim's family.
##   REPORTS   the sergeant's notes on every week so far, newest first
##             (weekly_report module); the same notes pop up after End Week.
## Everything comes from what the player knows (knowledge, and the jobs,
## wiretap and board sections), never the sim's truth.
## Anything that has a file of its own (a suspect, a place, a crime, a piece of
## evidence) is drawn as a link: underlined in LINK colour; clicking it opens
## that file (open_file). Text with links is an Array of segments, each
## [text, link or null], link = {tab, id}.

const TABS := ["suspects", "locations", "evidence", "crimes", "reports"]
const LIST_W := 150
const REPORT_LIST_W := 70
const ROW := 13
const PEOPLE_W := 176     # the people to talk to beside a scene report
const EVIDENCE_H := 76   # the evidence tab's sheet with the picture
const PC_LINES := 4   # evidence lines under the PC score before "+N MORE"
const DETAIL_CLASSES := ["name", "street_name", "aliases", "role", "phone", "home", "car", "property"]

var _tab := "suspects"
var _selected := ""
var _selected_place := ""
var _selected_week := 0     # reports tab: 0 = the latest
var _scene := ""            # crimes tab: crime id whose scene report is open
var _family := false        # suspects tab: showing the file's family page
var _focus := ""          # evidence or crime row a link pointed at, highlighted
var _focus_scroll := false  # scroll _focus into view on the next draw
var _list_scroll := 0
var _page_scroll := 0
var _note := ""             # what the last press on a suspect's file did
var _note_at := Rect2()     # the button that was pressed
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
		var place_ids := location_ids(_k())
		if not place_ids.has(_selected_place):
			_selected_place = place_ids[0] if not place_ids.is_empty() else ""
	queue_redraw()


## Opens a tab, and for suspects or locations that person's or place's file
## (used by the cork board). Tab "scene" opens a crime's scene report, and "family"
## the family page of a suspect's file.
func open_file(tab: String, id := "") -> void:
	_scene = ""
	_family = tab == "family"
	if _family:
		tab = "suspects"
	if tab == "scene":
		_scene = id.trim_prefix("crime/")
		tab = "crimes"
	if not TABS.has(tab):
		return
	if tab != _tab:
		_list_scroll = 0
	_tab = tab
	_page_scroll = 0
	var ids: Array = []
	if tab == "suspects" and id != "":
		_selected = id
		ids = suspect_ids(_k())
	elif tab == "locations" and id != "":
		_selected_place = id
		ids = location_ids(_k())
	elif tab == "reports":
		_selected_week = int(id) if id != "" else 0
		ids = report_weeks()
		id = str(_selected_week)
		ids = ids.map(func(w): return str(w))
	_focus = id if tab == "evidence" or tab == "crimes" else ""
	_focus_scroll = _focus != ""
	if not ids.is_empty():
		var i := ids.find(id)
		var rows := int((content_rect().size.y - 18) / ROW)   # rows the list shows
		if i < _list_scroll or i >= _list_scroll + rows:
			_list_scroll = maxi(0, i - rows / 2)
	queue_redraw()


func _k() -> Dictionary:
	return Game.ctx.state.section(&"knowledge")


## Weeks with notes, newest first.
static func report_weeks() -> Array:
	var out: Array = []
	for r: Dictionary in Game.ctx.state.section(&"weekly_report").get("reports", []):
		out.append(int(r.week))
	out.sort()
	out.reverse()
	return out


static func report_for(week: int) -> Dictionary:
	for r: Dictionary in Game.ctx.state.section(&"weekly_report").get("reports", []):
		if int(r.week) == week:
			return r
	return {}


## Known people, sorted by how the files name them.
static func suspect_ids(k: Dictionary) -> Array:
	var ids: Array = k.get("people", {}).keys()
	ids.sort_custom(func(a, b): return KnowledgeQueries.display_name(k, a).to_lower() < KnowledgeQueries.display_name(k, b).to_lower())
	return ids


## How the files head a suspect: with both names known, the alias goes in the
## middle, as in Darnell "Smoke" Price (Liam, 2027-01-01). width > 0: in a
## narrower space the first name shrinks to its initial.
static func full_name(k: Dictionary, person_id: String, width := 0.0) -> String:
	var name := KnowledgeQueries.fact(k, person_id, "name")
	var alias := KnowledgeQueries.fact(k, person_id, "street_name")
	if name == "" or alias == "":
		return KnowledgeQueries.display_name(k, person_id).to_upper()
	var first := name.get_slice(" ", 0)
	var last := name.trim_prefix(first).strip_edges()
	var full := ('%s "%s" %s' % [first, alias, last]).strip_edges().to_upper()
	if width > 0.0 and UiStyle.text_width(full) > width:
		full = ('%s. "%s" %s' % [first.left(1), alias, last]).strip_edges().to_upper()
	return full


# ---------------------------------------------------------------- links

static func person_link(k: Dictionary, person_id: String) -> Array:
	if not k.get("people", {}).has(person_id):
		return []
	return [KnowledgeQueries.display_name(k, person_id), {"tab": "suspects", "id": person_id}]


static func place_link(k: Dictionary, place_id: String) -> Array:
	var places: Dictionary = k.get("places", {})
	if not places.has(place_id):
		return []
	return [String(places[place_id].get("name", "?")), {"tab": "locations", "id": place_id}]


## The place id of a crime, also for crimes logged with only a place name.
static func crime_place(k: Dictionary, c: Dictionary) -> String:
	var places: Dictionary = k.get("places", {})
	if places.has(String(c.get("place", ""))):
		return String(c.place)
	for id: String in places:
		if String(places[id].get("name", "")) == String(c.get("place_name", "")):
			return id
	return ""


## Segments for a crime: "MURDER of <victim>", each part linked where it can be.
static func crime_segs(k: Dictionary, c: Dictionary) -> Array:
	var segs: Array = [[String(c.get("kind", "crime")).replace("_", " "), {"tab": "crimes", "id": KnowledgeQueries.crime_key(k, c)}]]
	if c.has("victim_name"):
		segs.append([" of ", null])
		var v := person_link(k, String(c.get("victim", "")))
		segs.append(v if not v.is_empty() else [String(c.victim_name), null])
	return segs


## Plain text of segments.
static func seg_text(segs: Array) -> String:
	var out := ""
	for sg: Array in segs:
		out += String(sg[0])
	return out


## Known places, sorted by type then name.
static func location_ids(k: Dictionary) -> Array:
	var places: Dictionary = k.get("places", {})
	var ids: Array = places.keys()
	ids.sort_custom(func(a, b):
		var ka := "%s %s" % [places[a].get("kind", ""), places[a].get("name", "")]
		var kb := "%s %s" % [places[b].get("kind", ""), places[b].get("name", "")]
		return ka.to_lower() < kb.to_lower())
	return ids


static func place_kind(place: Dictionary) -> String:
	var kind := String(place.get("kind", "place")).replace("_", " ")
	return "abandoned " + kind if KnowledgeQueries.is_raided(place) else kind


## People the unit has tied to a place through evidence there.
static func people_at(k: Dictionary, place_id: String) -> Array:
	var out: Array = []
	var people: Dictionary = k.get("people", {})
	for id: String in people:
		for e: Dictionary in people[id].get("evidence", []):
			if String(e.get("place", "")) == place_id and not out.has(id):
				out.append(id)
	for e: Dictionary in k.get("places", {}).get(place_id, {}).get("evidence", []):
		var who := String(e.get("person", ""))
		if who != "" and people.has(who) and not out.has(who):
			out.append(who)
	return out


## Crimes the unit knows happened at a place.
static func crimes_at(k: Dictionary, place_id: String) -> Array:
	var out: Array = []
	for c: Variant in k.get("incidents", []):
		if c is Dictionary and crime_place(k, c) == place_id:
			out.append(c)
	return out


## Rows in week order, keeping the order given within a week (sort_custom
## doesn't). week_of says which week a row is from.
static func by_week(rows: Array, week_of: Callable) -> Array:
	var weeks := {}
	for row: Dictionary in rows:
		weeks.get_or_add(int(week_of.call(row)), []).append(row)
	var order := weeks.keys()
	order.sort()
	var out: Array = []
	for week: int in order:
		out.append_array(weeks[week])
	return out


## Everything learned at a place, oldest first. Each: {week, text}
static func place_history(k: Dictionary, place_id: String) -> Array:
	var out: Array = []
	var people: Dictionary = k.get("people", {})
	for e: Dictionary in k.get("places", {}).get(place_id, {}).get("evidence", []):
		if people.values().any(func(p): return p.get("evidence", []).has(e)):
			continue  # on a person too: listed below, with their name
		var segs: Array = [[BoardScreen.evidence_title(String(e.get("kind", ""))), {"tab": "evidence", "id": KnowledgeQueries.evidence_key(e)}],
			[": %s (%s)" % [e.get("detail", ""), e.get("source", "")], null]]
		out.append({"week": int(e.get("week", 0)), "text": seg_text(segs), "segs": segs})
	for id: String in people:
		for e: Dictionary in people[id].get("evidence", []):
			if String(e.get("place", "")) == place_id:
				var segs: Array = [[BoardScreen.evidence_title(String(e.get("kind", ""))), {"tab": "evidence", "id": KnowledgeQueries.evidence_key(e)}],
					[", ", null], person_link(k, id), [": %s" % e.get("detail", ""), null]]
				out.append({"week": int(e.get("week", 0)), "text": seg_text(segs), "segs": segs})
	for c: Dictionary in crimes_at(k, place_id):
		var segs := crime_segs(k, c)
		out.append({"week": int(c.get("week", 0)), "text": seg_text(segs), "segs": segs})
	return by_week(out, func(row): return row.week)


## Everything learned about a person, oldest first: facts and evidence.
## Each: {week, text}
static func history(k: Dictionary, person_id: String) -> Array:
	var out: Array = []
	var p: Dictionary = k.get("people", {}).get(person_id, {})
	for c: String in p.get("facts", {}):
		var f: Dictionary = p.facts[c]
		var v := "on file" if c == "photo" else String(f.get("value", ""))
		var line := "%s: %s (%s)" % [c.replace("_", " "), v, f.get("source", "")]
		out.append({"week": int(f.get("week", 0)), "text": line, "segs": [[line, null]]})
	for e: Dictionary in p.get("evidence", []):
		var segs: Array = [["evidence: ", null], [BoardScreen.evidence_title(String(e.get("kind", ""))), {"tab": "evidence", "id": KnowledgeQueries.evidence_key(e)}]]
		var at := place_link(k, String(e.get("place", "")))
		if not at.is_empty():
			segs.append([" at ", null])
			segs.append(at)
		segs.append([", %s (%s)" % [e.get("detail", ""), e.get("source", "")], null])
		out.append({"week": int(e.get("week", 0)), "text": seg_text(segs), "segs": segs})
	return by_week(out, func(row): return row.week)


# ---------------------------------------------------------------- input

func _gui_input(event: InputEvent) -> void:
	if placeholder != "":
		return
	if event is InputEventMouseButton and event.pressed:
		_note = ""
	if event is InputEventMouseMotion:
		_hover = event.position
		# the last press's message makes way when the mouse reaches another button
		if not _note_at.has_point(_hover) and _hits.any(func(h): return h.kind in ["job", "charge", "release", "protect"] and (h.rect as Rect2).has_point(_hover)):
			_note = ""
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		var p: Vector2 = event.position
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				for h in _hits:
					if (h.rect as Rect2).has_point(p):
						_note_at = h.rect
						match h.kind:
							"tab":
								_scene = ""
								_family = false
								if _tab != h.id:
									_list_scroll = 0
									_focus = ""
								_tab = h.id
								_page_scroll = 0
							"suspect":
								_selected = h.id
								_family = false
								_page_scroll = 0
							"place":
								_selected_place = h.id
								_page_scroll = 0
							"week":
								_selected_week = int(h.id)
								_page_scroll = 0
							"job":
								_note = press_job(Game.ctx, h.id, h.target)
							"charge":
								_note = charge_note(Game.ctx, _selected)
							"release":
								_note = JobCommands.release(Game.ctx, _selected)
								if _note == "":
									_note = "Let go without charge."
							"protect":
								_note = press_protect(Game.ctx, h.id)
							"unmatch":
								RolesCommands.unmatch_name(Game.ctx, h.id)
							"link":
								open_file(h.tab, h.id)
							"evidence":
								_focus = h.id
						break
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var d := -1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1
				if (_tab == "suspects" or _tab == "locations" or _tab == "reports") and p.x < content_rect().position.x + _list_w():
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
		"locations":
			_draw_locations(page)
		"evidence":
			_draw_evidence(page)
		"crimes":
			_draw_crimes(page)
		"reports":
			_draw_reports(page)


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
		var room := row.size.x - 8
		if KnowledgeQueries.has_probable_cause(k, id):
			UiStyle.text(self, Vector2(row.end.x - 16, row.position.y + 2), "PC", UiStyle.RED_DARK, false)
			room = row.size.x - 24
		if Game.ctx.has_module(&"informants") and InformantQueries.active(Game.ctx, id):
			UiStyle.text(self, Vector2(row.end.x - 30, row.position.y + 2), "CI", _ink_dim(), false)
			room = row.size.x - 38
		UiStyle.text(self, row.position + Vector2(4, 2), UiStyle.fit_px(full_name(k, id, room), room), _ink(), false)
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
		draw_texture_rect(BoardScreen.suspect_photo(id), photo, false)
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
			var title := BoardScreen.evidence_title(part.kind)
			var wk := " WK%d" % int(part.week)
			if UiStyle.text_width("%+d %s%s" % [int(part.points), title.to_upper(), wk]) > photo.size.x + 4:
				wk = ""
			_rich(Vector2(photo.position.x, sy), [["%+d " % int(part.points), null],
				[title, {"tab": "evidence", "id": part.key}], [wk, null]], photo.size.x + 6, ink)
		sy += 11
	sy += 4
	for stamp in _stamps(id, k):
		UiStyle.frame(self, Rect2(photo.position.x - 1, sy - 2, UiStyle.text_width(stamp) + 4, 13), UiStyle.RED_DARK)
		UiStyle.text(self, Vector2(photo.position.x + 1, sy), stamp, UiStyle.RED_DARK, false)
		sy += 15
	# details, each with where it came from
	var x := photo.end.x + 10
	var y := r.position.y + 6
	UiStyle.text(self, Vector2(x, y), full_name(k, id), ink, false)
	y += 14
	var chars := int((r.end.x - x - 6) / 6)
	var missing: Array[String] = []
	for c: String in DETAIL_CLASSES:
		var v := KnowledgeQueries.fact(k, id, c)
		if v == "":
			missing.append(c.replace("_", " "))
			continue
		var label := c.replace("_", " ").to_upper()
		UiStyle.text(self, Vector2(x, y), label, dim, false)
		var f: Dictionary = k.people[id].facts[c]
		var shown := "%s  (WK %d, %s)" % [v.to_upper(), int(f.get("week", 0)), String(f.get("source", "")).to_upper()]
		UiStyle.text(self, Vector2(x + 72, y), UiStyle.fit(shown, chars - 12), ink, false)
		y += 12
	if not missing.is_empty():
		UiStyle.text(self, Vector2(x, y), "UNKNOWN", dim, false)
		UiStyle.text(self, Vector2(x + 72, y), UiStyle.fit_px(", ".join(missing).to_upper(), r.end.x - 6 - x - 72), dim, false)
		y += 12
	var loyalty := InformantQueries.loyalty(Game.ctx, id) if Game.ctx.has_module(&"informants") else {}
	if not loyalty.is_empty():
		UiStyle.text(self, Vector2(x, y), "LOYALTY", dim, false)
		UiStyle.text(self, Vector2(x + 72, y), "%d/100%s" % [loyalty.score, ", WILL NEVER TALK" if InformantQueries.section(Game.ctx).refused.has(id) else ""], ink, false)
		y += 12
	var family := FamilyQueries.known(Game.ctx, id) if Game.ctx.has_module(&"families") else []
	if not family.is_empty():
		UiStyle.text(self, Vector2(x, y), "FAMILY", dim, false)
		var names := ", ".join(family.map(func(f): return FamilyQueries.short_label(Game.ctx, id, f.id)))
		_rich(Vector2(x + 72, y), [[names, {"tab": "family", "id": id}]], r.end.x - 6 - x - 72, ink)
		y += 12
	y += 3
	draw_rect(Rect2(x, y, r.end.x - x - 6, 1), dim)
	y += 4
	if _family and not family.is_empty():
		_draw_family(id, family, Rect2(x, y, r.end.x - 6 - x, r.end.y - 3 - y))
		return
	if Game.ctx.has_module(&"jobs") and Game.ctx.has_module(&"staff"):
		y = _draw_actions(id, x, y, r.end.x - 6, ink, dim)
	if Game.ctx.has_module(&"roles"):
		y = _draw_roles(id, x, y, r.end.x - 6, ink, dim)
	UiStyle.text(self, Vector2(x, y), "HISTORY", dim, false)
	y += 13
	var hist := history(k, id)
	if Game.ctx.has_module(&"roles"):
		hist.append_array(role_history(Game.ctx, id))
		hist = by_week(hist, func(row): return row.week)
	hist.reverse()  # newest at the top
	_page_scroll = clampi(_page_scroll, 0, maxi(0, hist.size() - 1))
	for i in range(_page_scroll, hist.size()):
		if y + 12 > r.end.y - 3:
			break
		var h: Dictionary = hist[i]
		UiStyle.text(self, Vector2(x, y), "WK %d" % h.week, dim, false)
		_rich(Vector2(x + 36, y), h.get("segs", [[h.text, null]]), r.end.x - 6 - (x + 36), ink)
		y += 12


## The jobs that can be aimed at a person, in schedule order.
## Each: {id, target, name, short, reason ("" if it can be done), planned ({officer, index} or {})}
static func person_jobs(ctx: GameContext, id: String) -> Array:
	var jobs: Array = JobRules.data().jobs.filter(func(j): return j.target in ["person", "gang_or_person"] \
		and (not j.has("module") or ctx.has_module(StringName(j.module))))
	jobs = jobs.filter(func(j): return j.id != "flip")   # beside CHARGE while they are held
	jobs.sort_custom(func(a, b): return int(a.order) < int(b.order))
	return jobs.map(func(j): return {"id": j.id, "target": id, "name": j.name, "short": j.short,
		"reason": JobRules.check(ctx, j.id, id), "planned": JobCommands.planned(ctx, j.id, id)})


## What an informant can be asked, and everything at once: as person_jobs,
## with the job's target. [] for anyone else.
static func informant_jobs(ctx: GameContext, id: String) -> Array:
	if not ctx.has_module(&"informants") or not InformantQueries.active(ctx, id):
		return []
	var out := InformantQueries.topics(ctx, id).map(func(t): return ["ask_informant", t.id, t.short, "Ask: " + t.name])
	out.append(["debrief_informant", InformantQueries.ALL, "EVERYTHING", "Ask everything"])
	return out.map(func(o):
		var target := InformantQueries.target(id, o[1])
		return {"id": o[0], "target": target, "name": o[3], "short": o[2],
			"reason": JobRules.check(ctx, o[0], target), "planned": JobCommands.planned(ctx, o[0], target)})


## Plans a job on a person in the next free shift space, or takes it off if it
## is planned already. Returns what happened, for the file.
static func press_job(ctx: GameContext, job_id: String, id: String) -> String:
	var was := JobCommands.planned(ctx, job_id, id)
	if not was.is_empty():
		StaffCommands.remove_action(ctx, was.officer, was.index)
		return "Taken off the schedule."
	var why := JobCommands.plan_next(ctx, job_id, id)
	return why if why != "" else "Added. " + planned_label(ctx, JobCommands.planned(ctx, job_id, id))


## "Det. Ana Ruiz, MON 08:00-13:00", with any overtime.
static func planned_label(ctx: GameContext, at: Dictionary) -> String:
	var staff: Dictionary = ctx.state.section(&"staff")
	var officer: Dictionary = staff.officers[at.officer]
	var a: Dictionary = staff.assignments[at.officer][at.index]
	var overtime := StaffSchedule.action_overtime(officer, a)
	return "%s, %s%s" % [officer.name, StaffSchedule.when_label(a), ", %dH overtime" % overtime if overtime > 0 else ""]


static func charge_note(ctx: GameContext, id: String) -> String:
	var why := JobCommands.charge(ctx, id)
	if why != "":
		return why
	var r := ChargeRules.record(ctx, id)
	return "Charged with %s. %s" % [ChargeRules.names(r.charges), "In jail." if r.outcome == "jailed" else "The gang paid their bail."]


## CHARGE and LET GO for someone in custody, then a button for each job that
## can be aimed at them, and a line saying what the mouse is over or what the
## last press did. Returns where the next row goes.
func _draw_actions(id: String, x: float, y: float, end: float, ink: Color, dim: Color) -> float:
	var ctx := Game.ctx
	var hint := _note
	var w := floorf((end - x - 9) / 4)
	if ctx.state.section(&"jobs").custody.has(id):
		var held := {"charge": ["CHARGE", "The DA picks the charges from your evidence."],
			"release": ["LET GO", "They go back to the street."]}
		var bx := x
		for kind: String in held:
			var b := Rect2(bx, y, w, 13)
			if _button(b, held[kind][0], UiStyle.RED_DARK, kind == "charge"):
				hint = held[kind][1]
			_hits.append({"rect": b, "kind": kind, "id": id})
			bx = b.end.x + 3
		if ctx.has_module(&"informants"):
			var flip := {"id": "flip", "target": id, "name": "Flip", "short": "FLIP", "reason": JobRules.check(ctx, "flip", id),
				"planned": JobCommands.planned(ctx, "flip", id)}
			if _job_button(Rect2(bx, y, w, 13), flip, ink) and _note == "":
				hint = job_hint(Game.ctx, flip)
			bx += w + 3
		if hint == "":
			hint = "Held until the week ends"
		y += 16
	var jobs := informant_jobs(ctx, id) + person_jobs(ctx, id)
	for i in jobs.size():
		var j: Dictionary = jobs[i]
		if _job_button(Rect2(x + (i % 4) * (w + 3), y + (i / 4) * 16, w, 13), j, ink) and _note == "":
			hint = job_hint(Game.ctx, j)
	y += ceilf(jobs.size() / 4.0) * 16
	UiStyle.text(self, Vector2(x, y), UiStyle.fit_px(hint.to_upper() if hint != "" else "A PRESS FILLS THE NEXT FREE SHIFT SPACE", end - x), ink if hint != "" else dim, false)
	y += 13
	draw_rect(Rect2(x, y, end - x, 1), dim)
	return y + 4


## A job's button: filled once planned, faint when it can't be done. True
## while the mouse is over it.
func _job_button(b: Rect2, j: Dictionary, ink: Color) -> bool:
	var on: bool = not j.planned.is_empty()
	_hits.append({"rect": b, "kind": "job", "id": j.id, "target": j.target})
	return _button(b, j.short, ink if on or j.reason == "" else GamePalette.snap(Color("a89878")), on)


static func job_hint(ctx: GameContext, j: Dictionary) -> String:
	if not j.planned.is_empty():
		return "Planned: %s" % planned_label(ctx, j.planned)
	if j.reason != "":
		return j.reason
	var slot := JobCommands.next_slot(ctx, j.id, j.target)
	if slot.has("why"):
		return slot.why
	var job := JobRules.job(j.id)
	var officer: Dictionary = ctx.state.section(&"staff").officers[slot.officer]
	var cost := JobRules.cost(ctx, j.id, j.target)
	return "%s %dH%s: %s, %s %02d:00" % [j.name, JobRules.hours(job), " $%d" % cost if cost > 0 else "", String(officer.name).get_slice(" ", String(officer.name).count(" ")),
		StaffSchedule.DAY_NAMES[slot.day], slot.start]


## A button on paper, filled when on. True while the mouse is over it.
func _button(r: Rect2, label: String, col: Color, on: bool) -> bool:
	var hot := r.has_point(_hover)
	if on:
		draw_rect(r, col)
	elif hot:
		draw_rect(r, GamePalette.snap(Color("e0c070")))
	UiStyle.frame(self, r, col)
	UiStyle.text_centered(self, r, r.position.y + 2, label, GamePalette.snap(Color("f0ecdc")) if on else col, false)
	return hot


## The name the player matched to them (click to undo) and what their role
## clues point to. Returns where the next row goes.
func _draw_roles(id: String, x: float, y: float, end: float, ink: Color, dim: Color) -> float:
	var name := RolesQueries.matched_name(Game.ctx, id)
	if name != "" and KnowledgeQueries.fact(_k(), id, "street_name") == "":
		UiStyle.text(self, Vector2(x, y), "HEARD AS", dim, false)
		var said := "\"%s\"? " % name.to_upper()
		UiStyle.text(self, Vector2(x + 72, y), said, ink, false)
		var undo := Rect2(x + 72 + UiStyle.text_width(said) + 4, y - 1, UiStyle.text_width("NOT THEM"), 12)
		var col := UiStyle.LINK_HOT if undo.has_point(_hover) else UiStyle.LINK
		UiStyle.text(self, undo.position + Vector2(0, 1), "NOT THEM", col, false)
		draw_rect(Rect2(undo.position.x, y + UiStyle.CAP + 1, undo.size.x, 1), col)
		_hits.append({"rect": undo, "kind": "unmatch", "id": name})
		y += 12
	var line := role_line(Game.ctx, id)
	if line != "":
		UiStyle.text(self, Vector2(x, y), "ROLE CLUES", dim, false)
		UiStyle.text(self, Vector2(x + 72, y), UiStyle.fit(line, int((end - x - 72) / 6)), ink, false)
		y += 12
	return y


## What a person's role clues point to, most first: "ENFORCER 2, CAPTAIN 1. READY TO CONFIRM".
static func role_line(ctx: GameContext, id: String) -> String:
	var counts := RolesQueries.tally(ctx, id)
	var roles: Array = counts.keys()
	roles.sort_custom(func(a, b): return counts[a] > counts[b] or (counts[a] == counts[b] and a < b))
	var parts: Array = roles.map(func(role): return "%s %d" % [RolesRules.role_name(role).to_upper(), counts[role]])
	if parts.is_empty():
		return ""
	return ", ".join(parts) + (". READY TO CONFIRM" if RolesQueries.check_confirm(ctx, id) == "" else "")


## A person's role clues as history rows (see history).
static func role_history(ctx: GameContext, id: String) -> Array:
	var out: Array = []
	for c: Dictionary in RolesQueries.clues_on(ctx, id):
		var line := "role clue, %s: \"%s\" (%s)" % [RolesRules.role_name(c.role).to_lower(), c.detail, c.source]
		out.append({"week": int(c.week), "text": line, "segs": [[line, null]]})
	return out


## The relatives the unit has found, with a button to talk to each. One who is
## in a gang too has a file of their own instead.
func _draw_family(id: String, family: Array, r: Rect2) -> void:
	var y := r.position.y
	_rich(Vector2(r.position.x, y), [["< back to the file", {"tab": "suspects", "id": id}]], r.size.x, _ink())
	y += 16
	var hint := _note
	for f: Dictionary in family:
		if y + 29 > r.end.y:
			break
		var said := _draw_relative(id, f, Rect2(r.position.x, y, r.size.x, 13))
		if hint == "":
			hint = said
		y += 16
	UiStyle.text(self, Vector2(r.position.x, y), UiStyle.fit_px(hint.to_upper(), r.size.x), _ink(), false)


## A relative's name, what they are to the person, and TALK. Returns the hint
## for the button while the mouse is over it.
func _draw_relative(id: String, f: Dictionary, r: Rect2) -> String:
	var ctx := Game.ctx
	var name: String = FamilyQueries.short_label(ctx, id, f.id)
	var button := Rect2(r.end.x - 48, r.position.y, 48, 13)
	var width := button.position.x - 4 - r.position.x
	if _k().people.has(f.id):
		_rich(r.position + Vector2(0, 2), [[name, {"tab": "suspects", "id": f.id}]], r.size.x, _ink())
		return ""
	if UiStyle.text_width(name.to_upper()) > width:   # first name only
		name = "%s (%s" % [name.get_slice(" ", 0), name.get_slice("(", 1)]
	UiStyle.text(self, r.position + Vector2(0, 2), UiStyle.fit_px(name.to_upper(), width), _ink(), false)
	if f.kind == "kid":
		return ""
	var j := target_job(ctx, "talk_family", f.id, "TALK")
	return job_hint(Game.ctx, j) if _job_button(button, j, _ink()) else ""


## A job aimed at a relative or a witness, as in person_jobs.
static func target_job(ctx: GameContext, job_id: String, target: String, short: String) -> Dictionary:
	return {"id": job_id, "target": target, "name": JobRules.job(job_id).name, "short": short,
		"reason": JobRules.check(ctx, job_id, target), "planned": JobCommands.planned(ctx, job_id, target)}


## Starts or stops protecting a witness. Returns what happened, for the page.
static func press_protect(ctx: GameContext, id: String) -> String:
	var on: bool = not WitnessQueries.section(ctx)[id].protected
	var why := WitnessCommands.protect(ctx, id, on)
	if why != "":
		return why
	return "Protected, for $%d a week." % int(WitnessQueries.data().protection_cost) if on else "Nobody is watching their door now."


## Beside a scene report: its witnesses and the victim's family.
func _draw_people_to_talk_to(r: Rect2, crime: Dictionary) -> void:
	var ctx := Game.ctx
	_paper(r)
	var x := r.position.x + 6
	var w := r.size.x - 12
	var y := r.position.y + 6
	var hint := _note
	if ctx.has_module(&"witnesses"):
		UiStyle.text(self, Vector2(x, y), "WITNESSES", _ink_dim(), false)
		y += 13
		var ids := WitnessQueries.of_crime(ctx, crime.id)
		if ids.is_empty():
			UiStyle.text(self, Vector2(x, y), "NOBODY TO GO BACK TO", _ink_dim(), false)
			y += 13
		for id: String in ids:
			var witness: Dictionary = WitnessQueries.section(ctx)[id]
			UiStyle.text(self, Vector2(x, y), UiStyle.fit_px(WitnessQueries.name_of(ctx, id).to_upper(), w), _ink(), false)
			y += 11
			UiStyle.text(self, Vector2(x, y), UiStyle.fit_px(String(witness.seen_as).to_upper(), w), _ink_dim(), false)
			y += 11
			var status := WitnessQueries.status_text(ctx, id)
			UiStyle.text(self, Vector2(x, y), UiStyle.fit_px(status.to_upper(), w), _ink() if WitnessQueries.can_protect(ctx, id) else UiStyle.RED_DARK, false)
			y += 12
			if WitnessQueries.can_protect(ctx, id):
				var half := floorf((w - 3) / 2)
				if witness.status == "wary":
					var j := target_job(ctx, "win_witness", id, "WIN OVER")
					if _job_button(Rect2(x, y, half, 13), j, _ink()) and hint == "":
						hint = job_hint(Game.ctx, j)
				var b := Rect2(x + half + 3, y, half, 13)
				_hits.append({"rect": b, "kind": "protect", "id": id})
				if _button(b, "PROTECT", _ink(), witness.protected) and hint == "":
					hint = "Stop protecting them" if witness.protected else "Keep the gang away: $%d a week" % int(WitnessQueries.data().protection_cost)
				y += 16
			y += 4
	var family := FamilyQueries.known(ctx, crime.victim) if ctx.has_module(&"families") else []
	if not family.is_empty():
		UiStyle.text(self, Vector2(x, y), "THE VICTIM'S FAMILY", _ink_dim(), false)
		y += 13
		for f: Dictionary in family:
			if y + 13 > r.end.y - 36:
				break
			var said := _draw_relative(crime.victim, f, Rect2(x, y, w, 13))
			if hint == "":
				hint = said
			y += 16
	y = r.end.y - 34
	for line in UiStyle.wrap_lines(hint.to_upper(), int(w), 3):
		UiStyle.text(self, Vector2(x, y), line, _ink(), false)
		y += 11


## Short stamps for the file: custody, tap, place on the board.
func _stamps(id: String, k: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var ctx := Game.ctx
	if ctx.has_module(&"jobs") and ctx.state.section(&"jobs").get("custody", {}).has(id):
		out.append("IN CUSTODY")
	elif ctx.has_module(&"jobs") and not ChargeRules.record(ctx, id).is_empty():
		out.append("IN JAIL" if ChargeRules.record(ctx, id).outcome == "jailed" else "OUT ON BAIL")
	if ctx.has_module(&"informants"):
		var status := String(InformantQueries.informant(ctx, id).get("status", ""))
		if status != "":
			out.append("INFORMANT" if status == "active" else "INFORMANT: " + ("MISSING" if status == "missing" else "DEAD"))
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
					out.append(UiStyle.fit(String(s.get("label", BoardChart.tier_label(s.tier))), 15))
	return out


func _draw_locations(r: Rect2) -> void:
	var k := _k()
	var ids := location_ids(k)
	var places: Dictionary = k.get("places", {})
	var list := Rect2(r.position, Vector2(LIST_W, r.size.y))
	_paper(list)
	UiStyle.text(self, list.position + Vector2(4, 3), "LOCATIONS (%d)" % ids.size(), _ink_dim(), false)
	var y := list.position.y + 16
	_list_scroll = clampi(_list_scroll, 0, maxi(0, ids.size() - 1))
	var need := int(KnowledgeQueries.pc_rules().threshold)
	for i in range(_list_scroll, ids.size()):
		if y + ROW > list.end.y - 2:
			break
		var id: String = ids[i]
		var row := Rect2(list.position.x + 1, y, list.size.x - 2, ROW)
		if id == _selected_place:
			draw_rect(row, GamePalette.snap(Color("e0c070")))
		elif row.has_point(_hover):
			draw_rect(row, GamePalette.snap(Color("e8e2cc")))
		UiStyle.text(self, row.position + Vector2(4, 2), UiStyle.fit(String(places[id].get("name", "?")).to_upper(), 18), _ink(), false)
		if KnowledgeQueries.place_probable_cause(k, id) >= need:
			UiStyle.text(self, Vector2(row.end.x - 16, row.position.y + 2), "PC", UiStyle.RED_DARK, false)
		_hits.append({"rect": row, "kind": "place", "id": id})
		y += ROW
	if ids.is_empty() or _selected_place == "":
		return
	var file := Rect2(list.end.x + 4, r.position.y, r.size.x - LIST_W - 4, r.size.y)
	_paper(file)
	_draw_location_file(file, k, _selected_place)


func _draw_location_file(r: Rect2, k: Dictionary, id: String) -> void:
	var ink := _ink()
	var dim := _ink_dim()
	var place: Dictionary = k.places[id]
	var x := r.position.x + 6
	var y := r.position.y + 6
	var chars := int((r.end.x - x - 6) / 6)
	UiStyle.text(self, Vector2(x, y), String(place.get("name", "?")).to_upper(), ink, false)
	y += 14
	var rows: Array = [["TYPE", place_kind(place).to_upper()]]
	if Game.ctx.has_module(&"board"):
		var slot := BoardCommands.slot_of(Game.ctx, "place/" + id)
		for s in BoardChart.slots():
			if s.id == slot:
				rows.append(["BOARD", BoardChart.tier_label(s.tier)])
	var pc := KnowledgeQueries.place_probable_cause(k, id)
	var need := int(KnowledgeQueries.pc_rules().threshold)
	var parts: Array[String] = []
	for part in KnowledgeQueries.place_probable_cause_parts(k, id):
		parts.append("%+d %s" % [int(part.points), BoardScreen.evidence_title(part.kind).to_upper()])
	rows.append(["PC", "%d/%d%s" % [pc, need, ("  " + ", ".join(parts)) if not parts.is_empty() else ""]])
	var names: Array = []
	for p: String in people_at(k, id):
		if not names.is_empty():
			names.append([", ", null])
		names.append(person_link(k, p))
	rows.append(["PEOPLE", names if not names.is_empty() else "-"])
	var crimes: Array = []
	for c: Dictionary in crimes_at(k, id):
		if not crimes.is_empty():
			crimes.append([", ", null])
		crimes.append_array(crime_segs(k, c))
	rows.append(["CRIMES", crimes if not crimes.is_empty() else "-"])
	for row: Array in rows:
		UiStyle.text(self, Vector2(x, y), row[0], dim, false)
		var col := UiStyle.RED_DARK if row[0] == "PC" and pc >= need else ink
		if row[1] is Array:
			_rich(Vector2(x + 56, y), row[1], r.end.x - 6 - (x + 56), col)
		else:
			UiStyle.text(self, Vector2(x + 56, y), UiStyle.fit(String(row[1]), chars - 10), col, false)
		y += 12
	y += 3
	draw_rect(Rect2(x, y, r.end.x - x - 6, 1), dim)
	y += 4
	UiStyle.text(self, Vector2(x, y), "HISTORY", dim, false)
	y += 13
	var hist := place_history(k, id)
	hist.reverse()  # newest at the top
	if hist.is_empty():
		UiStyle.text(self, Vector2(x, y), "NOTHING SEEN HERE YET", dim, false)
	_page_scroll = clampi(_page_scroll, 0, maxi(0, hist.size() - 1))
	for i in range(_page_scroll, hist.size()):
		if y + 12 > r.end.y - 3:
			break
		var h: Dictionary = hist[i]
		UiStyle.text(self, Vector2(x, y), "WK %d" % h.week, dim, false)
		_rich(Vector2(x + 36, y), h.get("segs", [[h.text, null]]), r.end.x - 6 - (x + 36), ink)
		y += 12


## The list, and under it the picture and notes of the row the player clicked.
func _draw_evidence(r: Rect2) -> void:
	var list := Rect2(r.position, r.size - Vector2(0, EVIDENCE_H + 4))
	_paper(list)
	var k := _k()
	var rows: Array = []
	var people: Dictionary = k.get("people", {})
	var places: Dictionary = k.get("places", {})
	var seen := {}
	for id: String in people:
		for e: Dictionary in people[id].get("evidence", []):
			var key := KnowledgeQueries.evidence_key(e)
			if seen.has(key):   # a photo of two people is in both their files
				seen[key].append_array([[", ", null], person_link(k, id)])
				continue
			var who: Array = [person_link(k, id)]
			var at := place_link(k, String(e.get("place", "")))
			if not at.is_empty():
				who.append_array([[", ", null], at])
			seen[key] = who   # also the row's own list, so others can be added
			rows.append({"key": key, "picture": EvidencePictures.for_evidence(k, e),
				"notes": _evidence_notes(e), "cells": [int(e.get("week", 0)), BoardScreen.evidence_title(String(e.get("kind", ""))),
				who, String(e.get("detail", ""))]})
	for id: String in places:
		for e: Dictionary in places[id].get("evidence", []):
			if not seen.has(KnowledgeQueries.evidence_key(e)):
				rows.append({"key": KnowledgeQueries.evidence_key(e), "picture": EvidencePictures.for_evidence(k, e),
					"notes": _evidence_notes(e), "cells": [int(e.get("week", 0)), BoardScreen.evidence_title(String(e.get("kind", ""))),
					[place_link(k, id)], String(e.get("detail", ""))]})
	var items: Dictionary = k.get("items", {})
	for id: String in items:
		var it: Dictionary = items[id]
		var tags: Array[String] = []
		var notes: Array[String] = []
		for t: String in it.get("tags", {}):
			tags.append("%s %s" % [t.replace("_", " "), it.tags[t]])
			if t != "prints_count":   # the prints line already says how many
				notes.append("%s: %s" % [t.replace("_", " "), it.tags[t]])
		if notes.is_empty():
			notes.append("no tests run yet")
		rows.append({"key": "item/" + id, "picture": EvidencePictures.for_item(id, it), "notes": notes, "cells": [int(it.get("week", 0)), String(it.get("label", "item")), String(it.get("where", "")),
			", ".join(tags) if not tags.is_empty() else "no tests run yet"]})
	rows = by_week(rows, func(row): return row.cells[0])
	rows.reverse()  # newest at the top
	if not rows.is_empty() and not rows.any(func(row): return row.key == _focus):
		_focus = rows[0].key
	_table(list, "EVIDENCE (%d)" % rows.size(), ["WK", "WHAT", "WHO / WHERE", "DETAIL"], [24, 92, 120, 0], rows, "evidence")
	var sheet := Rect2(r.position.x, r.end.y - EVIDENCE_H, r.size.x, EVIDENCE_H)
	_paper(sheet)
	for row: Dictionary in rows:
		if row.key == _focus:
			_draw_evidence_sheet(sheet, row)


## A murder's scene report, on the officer's notepad.
func _draw_scene(r: Rect2, report: Dictionary) -> void:
	var k := _k()
	var c := KnowledgeQueries.incident(k, report.crime)
	var bar := Rect2(r.position, Vector2(r.size.x, 14))
	_paper(bar)
	_rich(bar.position + Vector2(6, 3), [["< all crimes", {"tab": "crimes", "id": KnowledgeQueries.crime_key(k, c)}]], 200, _ink())
	var by := "WRITTEN BY %s, WEEK %d" % [String(report.officer).to_upper(), int(report.week)]
	UiStyle.text(self, Vector2(bar.end.x - UiStyle.text_width(by) - 6, bar.position.y + 3), by, _ink_dim(), false)
	var pad := Rect2(r.position + Vector2(0, 18), r.size - Vector2(0, 18))
	if Game.ctx.has_module(&"witnesses") or Game.ctx.has_module(&"families"):
		var side := Rect2(pad.end.x - PEOPLE_W, pad.position.y, PEOPLE_W, pad.size.y)
		pad.size.x -= PEOPLE_W + 4
		_draw_people_to_talk_to(side, c)
	var rows := ReportNotes.scene_rows(report, ReportNotes.text_width_for(pad.size.x), k)
	var when := "WEEK %d" % int(c.week)
	if int(c.get("minute", -1)) >= 0 and int(c.get("day", 0)) > 0:
		when += " %s %s" % [WireScreen.DAYS[clampi(int(c.day) - 1, 0, 6)], WireScreen.clock(int(c.minute))]
	_page_scroll = clampi(_page_scroll, 0, maxi(0, rows.size() - 1))
	var title := "MURDER OF %s, %s, %s" % [c.victim_name, c.place_name, when]
	var fit := ReportNotes.draw_pad(self, pad, title.to_upper(), rows, _page_scroll, _hits, _hover)
	_page_scroll = clampi(_page_scroll, 0, maxi(0, rows.size() - fit))
	if rows.size() > fit:
		var more := "LINES %d-%d OF %d" % [_page_scroll + 1, mini(_page_scroll + fit, rows.size()), rows.size()]
		UiStyle.text(self, Vector2(bar.position.x + 110, bar.position.y + 3), more, _ink_dim(), false)


func _draw_crimes(r: Rect2) -> void:
	var open := SceneQueries.report(Game.ctx, _scene) if _scene != "" else {}
	if not open.is_empty():
		_draw_scene(r, open)
		return
	_paper(r)
	var rows: Array = []
	var k := _k()
	for c: Dictionary in k.get("incidents", []):
		var written := not SceneQueries.report(Game.ctx, String(c.get("id", ""))).is_empty()
		var at := place_link(k, crime_place(k, c))
		var victim := person_link(k, String(c.get("victim", "")))
		rows.append({"key": KnowledgeQueries.crime_key(k, c), "cells": [int(c.get("week", 0)), String(c.get("kind", "crime")),
			[at] if not at.is_empty() else String(c.get("place_name", "")),
			[["victim ", null], victim if not victim.is_empty() else [String(c.get("victim_name", "unknown")), null],
				[", " if written else (", scene searched" if c.get("searched", false) else ""), null],
				["scene report", {"tab": "scene", "id": String(c.get("id", ""))}] if written else []]]})
	rows = by_week(rows, func(row): return row.cells[0])
	rows.reverse()  # newest at the top
	_table(r, "CRIMES (%d)" % rows.size(), ["WK", "CRIME", "WHERE", "DETAIL"], [24, 60, 150, 0], rows)


func _list_w() -> int:
	return REPORT_LIST_W if _tab == "reports" else LIST_W


func _draw_reports(r: Rect2) -> void:
	var weeks := report_weeks()
	var list := Rect2(r.position, Vector2(REPORT_LIST_W, r.size.y))
	_paper(list)
	UiStyle.text(self, list.position + Vector2(4, 3), "WEEKS (%d)" % weeks.size(), _ink_dim(), false)
	if not Game.ctx.has_module(&"weekly_report"):
		UiStyle.text(self, list.position + Vector2(4, 18), "SWITCHED OFF", _ink_dim(), false)
	if weeks.is_empty():
		var empty := Rect2(list.end.x + 4, r.position.y, r.size.x - REPORT_LIST_W - 4, r.size.y)
		_paper(empty)
		UiStyle.text(self, empty.position + Vector2(6, 6), "NO REPORTS YET. END THE WEEK FOR THE FIRST.", _ink_dim(), false)
		return
	if not weeks.has(_selected_week):
		_selected_week = weeks[0]
	var y := list.position.y + 16
	_list_scroll = clampi(_list_scroll, 0, maxi(0, weeks.size() - 1))
	for i in range(_list_scroll, weeks.size()):
		if y + ROW > list.end.y - 2:
			break
		var w: int = weeks[i]
		var row := Rect2(list.position.x + 1, y, list.size.x - 2, ROW)
		if w == _selected_week:
			draw_rect(row, GamePalette.snap(Color("e0c070")))
		elif row.has_point(_hover):
			draw_rect(row, GamePalette.snap(Color("e8e2cc")))
		UiStyle.text(self, row.position + Vector2(4, 2), "WEEK %d" % w, _ink(), false)
		_hits.append({"rect": row, "kind": "week", "id": str(w)})
		y += ROW
	var pad := Rect2(list.end.x + 4, r.position.y, r.size.x - REPORT_LIST_W - 4, r.size.y)
	var rows := ReportNotes.rows(report_for(_selected_week), ReportNotes.text_width_for(pad.size.x), _k())
	_page_scroll = clampi(_page_scroll, 0, maxi(0, rows.size() - 1))
	# names in the notes link to their files, like everywhere else in the files
	var fit := ReportNotes.draw_pad(self, pad, "SGT'S NOTES - WEEK %d" % _selected_week, rows, _page_scroll, _hits, _hover)
	_page_scroll = clampi(_page_scroll, 0, maxi(0, rows.size() - fit))
	if rows.size() > fit:
		var more := "%d-%d OF %d" % [_page_scroll + 1, mini(_page_scroll + fit, rows.size()), rows.size()]
		UiStyle.text(self, Vector2(pad.end.x - UiStyle.text_width(more) - 6, pad.position.y + 8), more, ReportNotes.INK_DIM, false)


static func _evidence_notes(e: Dictionary) -> Array[String]:
	return [String(e.get("detail", "")), "source: %s" % e.get("source", "")]


## The chosen piece of evidence: its picture, and everything known about it.
func _draw_evidence_sheet(r: Rect2, row: Dictionary) -> void:
	var x := r.position.x + 6
	if row.picture != "":
		var photo := Rect2(r.position + Vector2(6, 6), EvidencePictures.SIZE * 2)
		draw_texture_rect(EvidencePictures.texture(row.picture), photo, false)
		UiStyle.frame(self, photo.grow(1), _ink_dim())
		x = photo.end.x + 10
	var y := r.position.y + 6
	var width := r.end.x - 6 - x
	UiStyle.text(self, Vector2(x, y), "%s  (WK %d)" % [String(row.cells[1]).to_upper(), int(row.cells[0])], _ink(), false)
	y += 13
	var where: Variant = row.cells[2]
	_rich(Vector2(x, y), where if where is Array else [[where, null]], width, _ink_dim())
	y += 14
	for note: String in row.notes:
		for line in UiStyle.wrap_lines(note.to_upper(), int(width), 3):
			if y + UiStyle.CAP > r.end.y - 2:
				return
			UiStyle.text(self, Vector2(x, y), line, _ink(), false)
			y += 11


## A simple ruled table. widths of 0 take the rest of the row. With pick, rows
## can be clicked: each becomes a hit of that kind with the row's key as id.
func _table(r: Rect2, heading: String, cols: Array, widths: Array, rows: Array, pick := "") -> void:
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
	if _focus_scroll:
		# scroll a row a link pointed at into view, once
		_focus_scroll = false
		for ri in rows.size():
			if rows[ri].key == _focus:
				var fit := int((r.end.y - 3 - y) / 13)
				if ri < _page_scroll or ri >= _page_scroll + fit:
					_page_scroll = maxi(0, ri - fit / 2)
	var shown := int((r.end.y - 3 - y) / 13)
	_page_scroll = clampi(_page_scroll, 0, maxi(0, rows.size() - shown))
	if rows.size() > shown:
		var more := "%d-%d OF %d" % [_page_scroll + 1, _page_scroll + shown, rows.size()]
		UiStyle.text(self, Vector2(r.end.x - UiStyle.text_width(more) - 6, r.position.y + 4), more, dim, false)
	for ri in range(_page_scroll, rows.size()):
		if y + 13 > r.end.y - 3:
			break
		var row: Array = rows[ri].cells
		var line := Rect2(x0 - 2, y - 2, r.size.x - 8, 13)
		if rows[ri].key == _focus:
			draw_rect(line, GamePalette.snap(Color("e0c070")))
		elif pick != "" and line.has_point(_hover):
			draw_rect(line, GamePalette.snap(Color("e8e2cc")))
		for i in row.size():
			var w := int(widths[i]) if int(widths[i]) > 0 else int(r.end.x - 6 - xs[i])
			if row[i] is Array:
				_rich(Vector2(xs[i], y), row[i], w, ink)
			else:
				UiStyle.text(self, Vector2(xs[i], y), UiStyle.fit(str(row[i]).to_upper(), maxi(1, int(w / 6))), ink, false)
		if pick != "":   # after the row's own links, so those win a click
			_hits.append({"rect": line, "kind": pick, "id": rows[ri].key})
		y += 13
		draw_rect(Rect2(x0, y - 1, r.size.x - 12, 1), GamePalette.snap(Color("e8e2cc")))


## Draws segments ([text, link or null]) in a row, upper case, cut to max_w
## pixels. Links are drawn in LINK colour, underlined, and become click hits.
func _rich(pos: Vector2, segs: Array, max_w: float, col: Color) -> void:
	var x := pos.x
	var end := pos.x + max_w
	for sg: Array in segs:
		if sg.is_empty():
			continue
		var t := String(sg[0]).to_upper()
		if t == "":
			continue
		var w := UiStyle.text_width(t)
		var cut := x + w > end
		if cut:
			while t.length() > 1 and x + UiStyle.text_width(t + ".") > end:
				t = t.left(t.length() - 1)
			t += "."
			w = UiStyle.text_width(t)
		var link: Variant = sg[1] if sg.size() > 1 else null
		if link is Dictionary:
			var hit := Rect2(x, pos.y - 1, w + 1, 12)
			var hot := hit.has_point(_hover)
			var lc := UiStyle.LINK_HOT if hot else UiStyle.LINK
			UiStyle.text(self, Vector2(x, pos.y), t, lc, false)
			draw_rect(Rect2(x, pos.y + UiStyle.CAP + 1, w, 1), lc)
			_hits.append({"rect": hit, "kind": "link", "tab": link.tab, "id": link.id})
		else:
			UiStyle.text(self, Vector2(x, pos.y), t, col, false)
		x += w + 1
		if cut or x >= end:
			break
