class_name BoardScreen
extends CloseupScreen
## The cork board close-up: an org chart of the target gang, laid out like a
## tournament bracket from the leader at the top to the slingers at the bottom
## (BoardChart). Suspects the unit knows about start loose on the left; drag a
## card into a slot to put them in the organisation, drag it out to take them
## off. Evidence, places and crimes start loose on the right; drag from a
## person's pin to one of those cards to tie them together with string.
## The board is bigger than the screen: drag empty cork to look around, and
## zoom out or in with the mouse wheel or the Z and X keys (ZOOM_LEVELS). Everything shown comes from the knowledge section; what the
## player did with it lives in the board module (BoardCommands).
## Names heard on the wire with no face yet are yellow cards under the loose
## suspects: drop one on a suspect (or tie their pins) to match them.
## Clicking a card without dragging it opens it in the case files
## (file_requested, which the office routes to FilesScreen.open_file).
## PLACE KNOWN ROLES, or the R key, puts everyone whose role is known into the
## chart (BoardRoles).
## Tabs in the title bar (or the Tab key) switch to a second board for murders
## (Liam, 2026-12-20): one column per murder the police know of, newest on the
## left, saying whether the scene was searched and the gun found, with the
## evidence recovered at the scene, found searching for the weapon, or tied to
## it by ballistics (scene evidence is shown only here, not on the gang board),
## and the suspects the player tied to it with string on the gang board. It
## only shows; cards there can't be moved.
## The third tab is the city map (CityMapView), which handles itself.

## A card was clicked: tab is "suspects", "locations", "evidence", "crimes" or
## "scene" (a murder's scene report);
## id is the person or place to open, or the evidence or crime row to show.
signal file_requested(tab: String, id: String)

const PHOTO := 48
const SMALL_PHOTO := 28
const PIN_GRAB := 5.0
const CLICK_SLOP := 3.0           # screen pixels a click may wander and still be a click
const STRING_GRAB := 3.0
const BAR_H := 12
const EDGE := 18.0
const EDGE_SPEED := 4.0
const MURDER_HINT := "EACH MURDER: EVIDENCE FROM THE SCENE OR BALLISTICS, AND SUSPECTS YOU TIED TO IT ON THE GANG BOARD"
const MURDER_COL := 84.0
const MURDER_HEAD := Vector2(76, 98)
const TABS: Array[String] = ["gang", "murders", "map"]
const ROLES_LABEL := "PLACE KNOWN ROLES (R)"
const HINT := "DRAG SUSPECTS AND CORNERS INTO THE CHART. DRAG A PIN TO EVIDENCE TO TIE IT. DRAG CORK TO LOOK AROUND"
## Zoom levels as shown to the player. The most zoomed-in level draws the board
## at its natural size (one board pixel per screen pixel); the others shrink it
## in proportion, so 200% shows twice as much board as 400%.
const ZOOM_LEVELS: Array[int] = [200, 300, 400]
## Board text is never scaled: each zoom level draws it fresh, in a pixel font
## sized for that level (same order as ZOOM_LEVELS; "" = Wiretap Sans, the UI font).
const LEVEL_FONTS: Array[String] = ["res://assets/ui/pixel_3x5.fnt", "res://assets/ui/pixel_5x7.fnt", ""]
const LEVEL_SIZE: Array[int] = [8, 8, UiStyle.FONT_SIZE]   # font size that draws each font 1:1
const LEVEL_ADVANCE: Array[int] = [4, 6, 6]   # typical screen pixels per character
const LEVEL_HEIGHT: Array[int] = [5, 7, UiStyle.CAP]   # capital height
const LEVEL_LINE: Array[int] = [6, 8, 11]     # line step

var _canvas: Control
var _cork: Texture2D
var _pan := Vector2.ZERO          # top-left of the view, in canvas pixels
var _zoom_index := ZOOM_LEVELS.size() - 1
var _fonts: Dictionary = {}       # zoom index -> Font
var _slots: Array[Dictionary] = []
var _cards: Dictionary = {}       # card id -> Rect2 on the canvas, rebuilt as needed
var _items: Dictionary = {}       # item card id -> item
var _hover := ""                  # card under the mouse
var _hover_link: Array = []
var _hover_slot := ""
var _drag := ""                   # card being moved
var _drag_offset := Vector2.ZERO
var _drag_pos := Vector2.ZERO
var _string_from := ""
var _panning := false
var _mouse := Vector2.ZERO        # in canvas coordinates
var _mouse_view := Vector2.ZERO   # in view (screen) coordinates
var _press_view := Vector2.ZERO   # where the left button went down, view coordinates
var _map: CityMapView
var _mode := "gang"               # which board: "gang", "murders" or "map"
var _note := ""                   # why the last name couldn't be matched
var _press_card := ""             # murders board: card pressed, opened if released in place


func _ready() -> void:
	super()
	title = "CORK BOARD"
	_slots = BoardChart.slots()
	_canvas = Control.new()
	_canvas.clip_contents = true
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_canvas.draw.connect(_draw_canvas)
	_canvas.gui_input.connect(_on_input)
	add_child(_canvas)
	_map = CityMapView.new()
	_map.file_requested.connect(func(tab: String, id: String): file_requested.emit(tab, id))
	add_child(_map)
	resized.connect(_fit_canvas)
	_fit_canvas()
	refresh()


## While dragging near the edge of the view, the board scrolls along.
func _process(_delta: float) -> void:
	if not visible or (_drag == "" and _string_from == ""):
		return
	var local := (_mouse - _pan) * zoom()
	var view := _view_size() * zoom()
	var step := Vector2.ZERO
	if local.x < EDGE: step.x = -EDGE_SPEED
	elif local.x > view.x - EDGE: step.x = EDGE_SPEED
	if local.y < EDGE: step.y = -EDGE_SPEED
	elif local.y > view.y - EDGE: step.y = EDGE_SPEED
	if step != Vector2.ZERO:
		var before := _pan
		pan_to(_pan + step / zoom())
		_mouse += _pan - before
		if _drag != "":
			_drag_pos = _mouse - _drag_offset
		_update_hover()


func _fit_canvas() -> void:
	if _canvas:
		var r := board_rect()
		_canvas.position = r.position
		_canvas.size = r.size
		_map.position = r.position
		_map.size = r.size
		_pan = _clamp_pan(_pan)


func refresh() -> void:
	placeholder = ""
	subtitle = ""
	if not _available():
		placeholder = "Board or knowledge module is switched off."
	else:
		var gang: String = _knowledge().get("gang_name", "")
		subtitle = "TARGET: " + (gang.to_upper() if gang != "" else "UNKNOWN GANG")
	if _canvas:
		_canvas.visible = _available() and _mode != "map"
		_canvas.queue_redraw()
		_map.visible = _available() and _mode == "map"
		if _map.visible:
			_map.refresh()
	queue_redraw()


## The GANG, MURDERS and MAP tabs in the title bar, after the title.
func tab_rects() -> Dictionary:
	var x := 8 + 6 + UiStyle.text_width(title) + 12
	var out := {}
	for t in TABS:
		var w := UiStyle.text_width(_tab_label(t)) + 10
		out[t] = Rect2(x, 10, w, 15)
		x += w + 3
	return out


func _tab_label(t: String) -> String:
	if t == "gang":
		return "GANG"
	if t == "map":
		return "CITY MAP"
	var n := 0
	if _available():
		for c in _knowledge().get("incidents", []):
			if c is Dictionary and String(c.get("kind", "")) == "murder":
				n += 1
	return "MURDERS (%d)" % n


func _draw() -> void:
	super()
	if not _available():
		return
	var rects := tab_rects()
	for t: String in rects:
		var r: Rect2 = rects[t]
		var on := t == _mode
		draw_rect(r, UiStyle.PANEL if on else UiStyle.BG)
		UiStyle.frame(self, r, UiStyle.ACCENT if on else UiStyle.EDGE)
		if on:
			draw_rect(Rect2(r.position.x + 1, r.end.y - 1, r.size.x - 2, 1), UiStyle.PANEL)
		UiStyle.text(self, r.position + Vector2(5, 3), _tab_label(t), UiStyle.TEXT if on else UiStyle.TEXT_DIM)
	if _mode == "gang":
		var b := roles_button_rect()
		draw_rect(b, UiStyle.PANEL_HI)
		UiStyle.frame(self, b, UiStyle.ACCENT)
		UiStyle.text(self, b.position + Vector2(5, 3), ROLES_LABEL, UiStyle.TEXT)
	var hint := "TAB"
	var last: Rect2 = rects[TABS[-1]]
	UiStyle.text(self, Vector2(last.end.x + 5, last.position.y + 3), hint, UiStyle.TEXT_DIM)


func _gui_input(event: InputEvent) -> void:
	if not _available() or not (event is InputEventMouseButton) or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if _mode == "gang" and roles_button_rect().has_point(event.position):
		place_known_roles()
		accept_event()
		return
	var rects := tab_rects()
	for t: String in rects:
		if (rects[t] as Rect2).has_point(event.position):
			set_mode(t)
			accept_event()
			return


func _available() -> bool:
	return Game.ctx.has_module(&"board") and Game.ctx.has_module(&"knowledge")


func _knowledge() -> Dictionary:
	return Game.ctx.state.section(&"knowledge")


## The visible window onto the board, inside the panel below the title bar.
func board_rect() -> Rect2:
	return Rect2(9, 26, size.x - 18, size.y - 33)


## The part of the board in view, in canvas pixels (bigger when zoomed out).
func _view_size() -> Vector2:
	return (board_rect().size - Vector2(0, BAR_H)) / zoom()


## Scale the board is drawn at: 1.0 at the most zoomed-in level.
func zoom() -> float:
	return float(ZOOM_LEVELS[_zoom_index]) / float(ZOOM_LEVELS[-1])


func zoom_level() -> int:
	return ZOOM_LEVELS[_zoom_index]


## Steps the zoom by `step` levels (negative zooms out), keeping the board
## point under `anchor` (view coordinates) where it is on screen.
func zoom_by(step: int, anchor: Vector2) -> void:
	var i := clampi(_zoom_index + step, 0, ZOOM_LEVELS.size() - 1)
	if i == _zoom_index:
		return
	var at := anchor / zoom() + _pan
	_zoom_index = i
	pan_to(at - anchor / zoom())
	_mouse = _mouse_view / zoom() + _pan
	_update_hover()
	_canvas.queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not _available() or not event.pressed or event.echo:
		return
	if event.keycode == KEY_TAB:
		set_mode(TABS[(TABS.find(_mode) + 1) % TABS.size()])
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_R and _mode == "gang" and _drag == "" and _string_from == "":
		place_known_roles()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_Z or event.keycode == KEY_X:
		var step := -1 if event.keycode == KEY_Z else 1
		if _mode == "map":
			_map.zoom_by(step)
		else:
			zoom_by(step, ((board_rect().size - Vector2(0, BAR_H)) / 2.0).round())
		get_viewport().set_input_as_handled()


## Switches between the gang board, the murders board and the city map.
func set_mode(mode: String) -> void:
	if mode == _mode or not mode in TABS:
		return
	_mode = mode
	_drag = ""
	_string_from = ""
	_press_card = ""
	_panning = false
	_pan = Vector2.ZERO
	refresh()
	if mode != "map":
		_update_hover()


func city_map() -> CityMapView:
	return _map


func mode() -> String:
	return _mode


## The whole board in canvas pixels: the org chart, or the murders board.
func canvas_size() -> Vector2:
	if _mode == "gang":
		return BoardChart.canvas_size()
	var cols := murder_columns(_knowledge(), BoardCommands.links(Game.ctx))
	var tall := 0.0
	for col: Dictionary in cols:
		tall = maxf(tall, _murder_column_bottom(col))
	return Vector2(maxf(_view_size().x, 12 + cols.size() * MURDER_COL), maxf(_view_size().y, tall + 10))


func _clamp_pan(p: Vector2) -> Vector2:
	var limit := (canvas_size() - _view_size()).max(Vector2.ZERO)
	return (p.clamp(Vector2.ZERO, limit) * zoom()).round() / zoom()


## Shows a part of the board: the top-left corner of the view, in canvas pixels.
func pan_to(p: Vector2) -> void:
	_pan = _clamp_pan(p)
	_canvas.queue_redraw()


# ---------------------------------------------------------------- items

## Evidence, places and crimes the player knows about, as board cards.
## Each: {id, kind (evidence, place or crime), title, line, detail}
## Items recovered at a murder scene or found searching for its weapon go on
## the murders board instead, unless include_scene_items.
static func items(k: Dictionary, include_scene_items := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	var places: Dictionary = k.get("places", {})
	var lists: Array = []
	for person_id: String in k.get("people", {}):
		lists.append(k.people[person_id].get("evidence", []))
	for place_id: String in places:
		lists.append(places[place_id].get("evidence", []))
	for list: Array in lists:
		for e: Dictionary in list:
			var id := KnowledgeQueries.evidence_key(e)
			if seen.has(id):
				continue
			seen[id] = true
			if e.get("kind", "") == WiretapEvidence.KIND:
				continue   # there are too many for the board: they stay in the case files
			var where := ""
			if e.get("place", "") != "" and places.has(e.place):
				where = String(places[e.place].name)
			out.append({"id": id, "kind": "evidence", "title": evidence_title(String(e.get("kind", ""))),
				"picture": EvidencePictures.for_evidence(k, e),
				"line": where if where != "" else "WEEK %d" % int(e.get("week", 0)),
				"detail": "%s (WEEK %d, %s)" % [e.get("detail", ""), int(e.get("week", 0)), e.get("source", "")]})
	var place_ids := places.keys()
	place_ids.sort()
	for place_id: String in place_ids:
		var p: Dictionary = places[place_id]
		var place_title := String(p.get("kind", "place")).replace("_", " ")
		if KnowledgeQueries.is_raided(p):
			place_title = "abandoned"
		out.append({"id": "place/" + place_id, "kind": "place", "title": place_title,
			"line": String(p.get("name", "")), "detail": "%s: %s%s" % [p.get("kind", "place"), p.get("name", ""),
				("  PROBABLE CAUSE %d" % KnowledgeQueries.place_probable_cause(k, place_id)) if String(p.get("kind", "")) == "stash_house" else ""]})
	var things: Dictionary = k.get("items", {})
	var thing_ids := things.keys()
	thing_ids.sort()
	for item_id: String in thing_ids:
		var t: Dictionary = things[item_id]
		if not include_scene_items and String(t.get("crime", "")) != "":
			continue  # found at or near a murder: it lives on the murders board
		var tags: Array[String] = []
		for tag: String in t.get("tags", {}):
			tags.append("%s %s" % [tag.replace("_", " "), t.tags[tag]])
		out.append({"id": "item/" + item_id, "kind": "evidence", "title": String(t.get("label", t.get("kind", "item"))),
			"picture": EvidencePictures.for_item(item_id, t), "line": item_origin(t),
			"detail": "%s, %s, WEEK %d%s" % [t.get("label", ""), t.get("where", ""), int(t.get("week", 0)),
				(": " + ", ".join(tags)) if not tags.is_empty() else ""]})
	var incidents: Array = k.get("incidents", [])
	for i in incidents.size():
		var c: Dictionary = incidents[i] if incidents[i] is Dictionary else {}
		var kind := String(c.get("kind", "crime"))
		var where := String(c.get("place_name", c.get("place", "")))
		if where != "" and places.has(where):
			where = String(places[where].name)
		var crime_id := String(c.get("id", ""))
		var victim := String(c.get("victim_name", ""))
		out.append({"id": KnowledgeQueries.crime_key(k, c), "kind": "crime", "title": kind.replace("_", " "),
			"line": where if where != "" else "WEEK %d" % int(c.get("week", 0)),
			"detail": String(c.get("detail", "%s%s, %s, WEEK %d" % [kind, (" of " + victim) if victim != "" else "", where, int(c.get("week", 0))]))})
	return out


## Where a physical item came from, short enough for its card.
static func item_origin(item: Dictionary) -> String:
	if EvidencePictures.from_drain(item):
		return "drain"
	if String(item.get("source", "")) == "arrest":
		return "on arrest"
	if String(item.get("crime", "")) != "":
		return "at scene"
	return "week %d" % int(item.get("week", 0))


## The size of an item's card: evidence with a picture needs a taller one.
static func item_size(item: Dictionary) -> Vector2:
	return BoardChart.PICTURE_ITEM if String(item.get("picture", "")) != "" else BoardChart.ITEM


static func evidence_title(kind: String) -> String:
	var names := {"buy": "u/c buy", "photographed_buy": "sale photo", "arrest": "arrest", "stash_traffic": "stash photo",
		"criminal_meeting": "meet photo", "cash_handover": "cash photo",
		"camera_footage": "camera", "trash_evidence": "trash pull", "drugs_seized": "drugs", "prints_on_gun": "gun prints",
		"ordered_hit": "statement", "informant_tip": "informant", "family_word": "family"}
	return names.get(kind, kind.replace("_", " "))


## The murders the police know of, newest first, each with what's tied to it:
## [{crime (incident), card (crime card id), evidence [item card ids], suspects [person ids]}].
## Evidence: items recovered at the scene, or that ballistics tied to it.
## Suspects: people the player tied to the crime card with string.
static func murder_columns(k: Dictionary, links: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var incidents: Array = k.get("incidents", [])
	for i in incidents.size():
		var c: Dictionary = incidents[i] if incidents[i] is Dictionary else {}
		if String(c.get("kind", "")) != "murder":
			continue
		var crime_id := String(c.get("id", ""))
		var card := KnowledgeQueries.crime_key(k, c)
		var evidence: Array = []
		var things: Dictionary = k.get("items", {})
		var thing_ids := things.keys()
		thing_ids.sort()
		for item_id: String in thing_ids:
			var t: Dictionary = things[item_id]
			if crime_id != "" and (String(t.get("crime", "")) == crime_id or crime_id in t.get("crimes", [])):
				evidence.append("item/" + item_id)
		var suspects: Array = []
		for link: Array in links:
			for n in 2:
				if link[n] == card and not link[1 - n] in suspects and k.get("people", {}).has(link[1 - n]):
					suspects.append(link[1 - n])
		suspects.sort()
		var weapon := evidence.any(func(ev): return String(things[String(ev).trim_prefix("item/")].get("kind", "")) == "gun")
		out.append({"crime": c, "card": card, "evidence": evidence, "suspects": suspects, "weapon_found": weapon})
	out.sort_custom(func(a, b): return [int(a.crime.get("week", 0)), int(a.crime.get("day", 0)), int(a.crime.get("minute", 0))] \
		> [int(b.crime.get("week", 0)), int(b.crime.get("day", 0)), int(b.crime.get("minute", 0))])
	return out


## A card id on the murders board carries its column ("m2|item/x"), since the
## same gun or suspect can sit under more than one murder. This strips it.
static func base_id(card_id: String) -> String:
	return card_id.get_slice("|", 1) if card_id.contains("|") else card_id


const MURDER_EV_TOP := 14.0    # gap above the evidence cards, for their label
const MURDER_SUS_TOP := 14.0


func _murder_column_bottom(col: Dictionary) -> float:
	var y := BoardChart.TOP + MURDER_HEAD.y + MURDER_EV_TOP
	y += col.evidence.size() * (BoardChart.PICTURE_ITEM.y + 6)
	y += MURDER_SUS_TOP + ceili(col.suspects.size() / 2.0) * (BoardChart.SMALL.y + 4)
	return y


## Card rects for the murders board, and its cards in _items.
func _murder_layout() -> Dictionary:
	var out := {}
	var k := _knowledge()
	var all_items := {}
	for item in items(k, true):
		all_items[item.id] = item
	_items.clear()
	var cols := murder_columns(k, BoardCommands.links(Game.ctx))
	for n in cols.size():
		var col: Dictionary = cols[n]
		var c: Dictionary = col.crime
		var x := 8.0 + n * MURDER_COL
		var head := "m%d|%s" % [n, col.card]
		var victim := String(c.get("victim_name", "unknown"))
		var where := String(c.get("place_name", ""))
		var when := "WK %d" % int(c.get("week", 0))
		if int(c.get("day", 0)) > 0:
			when += " " + WireScreen.DAYS[clampi(int(c.day) - 1, 0, 6)]
		var time := WireScreen.clock(int(c.minute)) if int(c.get("minute", -1)) >= 0 else ""
		_items[head] = {"id": head, "kind": "murder", "title": victim, "line": where, "when": when, "time": time,
			"searched": c.get("searched", false), "weapon": col.weapon_found,
			"detail": "MURDER OF %s, %s, %s %s. %s" % [victim, where, when, time,
				"SCENE SEARCHED" if c.get("searched", false) else "SCENE NOT SEARCHED YET"]
				+ (" WEAPON FOUND." if col.weapon_found else " WEAPON NOT FOUND.")}
		out[head] = Rect2(Vector2(x, BoardChart.TOP), MURDER_HEAD)
		var y := BoardChart.TOP + MURDER_HEAD.y + MURDER_EV_TOP
		for ev: String in col.evidence:
			var id := "m%d|%s" % [n, ev]
			_items[id] = all_items.get(ev, {"id": id, "kind": "evidence", "title": "evidence", "line": "", "detail": ""})
			var sz := item_size(_items[id])
			out[id] = Rect2(Vector2(x + (MURDER_HEAD.x - sz.x) / 2.0, y).round(), sz)
			y += sz.y + 6
		y += MURDER_SUS_TOP
		for i in col.suspects.size():
			var id := "m%d|%s" % [n, col.suspects[i]]
			out[id] = Rect2(Vector2(x + 4 + (i % 2) * (BoardChart.SMALL.x + 4), y + (i / 2) * (BoardChart.SMALL.y + 4)), BoardChart.SMALL)
	return out


# ---------------------------------------------------------------- layout

## Card rects on the canvas for every suspect and item.
func layout() -> Dictionary:
	if _mode == "murders":
		return _murder_layout()
	var out := {}
	var k := _knowledge()
	var slot_rects := {}
	for s in _slots:
		slot_rects[s.id] = s.rect
	var ids: Array = k.get("people", {}).keys()
	ids.sort()
	var loose := 0
	for id: String in ids:
		var slot_id := BoardCommands.slot_of(Game.ctx, id)
		if slot_id != "" and slot_rects.has(slot_id):
			out[id] = slot_rects[slot_id]
			continue
		var p: Variant = BoardCommands.position(Game.ctx, id)
		if p == null:
			p = Vector2(10 + (loose % 2) * (BoardChart.CARD.x + 12), BoardChart.TOP + 14 + (loose / 2) * (BoardChart.CARD.y + 10))
			loose += 1
		out[id] = Rect2(_clamp_card(p, BoardChart.CARD), BoardChart.CARD)
	_items.clear()
	var pool: Array[String] = []
	for item in items(k):
		_items[item.id] = item
		var in_slot := BoardCommands.slot_of(Game.ctx, item.id)
		if in_slot != "" and slot_rects.has(in_slot):
			out[item.id] = slot_rects[in_slot]
			continue
		var p: Variant = BoardCommands.position(Game.ctx, item.id)
		if p == null:
			pool.append(item.id)
			continue
		out[item.id] = Rect2(_clamp_card(p, item_size(item)), item_size(item))
	_layout_pool(out, pool)
	_layout_names(out, ceili(loose / 2.0))
	if _drag != "" and out.has(_drag):
		out[_drag] = Rect2(_drag_pos, item_size(_items[_drag]) if _items.has(_drag) else BoardChart.CARD)
	return out


## Loose items in two columns on the right. When there are too many to fit,
## the rows close up so each card overlaps the one above it.
func _layout_pool(out: Dictionary, ids: Array[String]) -> void:
	var top := BoardChart.TOP + 14
	var tops: Array[float] = []
	var y := 0.0
	var tall := 0.0
	for i in ids.size():
		if i % 2 == 0:
			y += tall
			tops.append(y)
			tall = 0.0
		tall = maxf(tall, item_size(_items[ids[i]]).y + 8)
	var room := BoardChart.canvas_size().y - top - tall   # for every row but the last
	var squeeze := minf(1.0, room / y) if y > 0.0 else 1.0
	for i in ids.size():
		var sz := item_size(_items[ids[i]])
		var p := Vector2(BoardChart.item_pool_left() + 4 + (i % 2) * (sz.x + 8), top + tops[i / 2] * squeeze)
		out[ids[i]] = Rect2(_clamp_card(p, sz), sz)


## Cards for names heard on the wire that have no face yet, under the loose
## suspects. Drop one on a suspect to say whose name it is.
func _layout_names(out: Dictionary, rows_above: int) -> void:
	if not Game.ctx.has_module(&"roles"):
		return
	var names: Dictionary = RolesQueries.section(Game.ctx).names
	var top := BoardChart.TOP + 14 + rows_above * (BoardChart.CARD.y + 10)
	var n := 0
	for name: String in RolesQueries.open_names(Game.ctx):
		var id := RolesQueries.NAME_PREFIX + name
		var clues := RolesQueries.clues_on(Game.ctx, id).size()
		_items[id] = {"id": id, "kind": "name", "title": "name heard", "line": name,
			"detail": "\"%s\", HEARD ON THE WIRE SINCE WEEK %d%s. DROP IT ON A SUSPECT TO SAY IT'S THEM" % [name, int(names[name].week),
				(", %d ROLE CLUE%s" % [clues, "" if clues == 1 else "S"]) if clues > 0 else ""]}
		var p: Variant = BoardCommands.position(Game.ctx, id)
		if p == null:
			p = Vector2(10 + (n % 2) * (BoardChart.ITEM.x + 8), top + (n / 2) * (BoardChart.ITEM.y + 8))
			n += 1
		out[id] = Rect2(_clamp_card(p, BoardChart.ITEM), BoardChart.ITEM)


## A name card was dropped on, or tied to, a suspect: match them. True if so.
func _match_name(a: String, b: String) -> bool:
	if b.begins_with(RolesQueries.NAME_PREFIX):
		return _match_name(b, a)
	if not a.begins_with(RolesQueries.NAME_PREFIX) or not BoardCommands.is_person(Game.ctx, b):
		return false
	_note = RolesCommands.match_name(Game.ctx, a.trim_prefix(RolesQueries.NAME_PREFIX), b).to_upper()
	return true


func _clamp_card(p: Vector2, sz: Vector2) -> Vector2:
	var c := BoardChart.canvas_size()
	return Vector2(clampf(p.x, 4, c.x - sz.x - 4), clampf(p.y, 4, c.y - sz.y - 4)).round()


static func pin_point(card: Rect2) -> Vector2:
	return card.position + Vector2(floorf(card.size.x / 2.0), 3)


## Points along a sagging string between two pins.
static func string_points(a: Vector2, b: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var sag := minf(a.distance_to(b) * 0.08, 14.0)
	var steps := maxi(2, int(a.distance_to(b) / 6.0))
	for i in steps + 1:
		var t := float(i) / steps
		pts.append((a.lerp(b, t) + Vector2(0, sag * 4.0 * t * (1.0 - t))).round())
	return pts


static func _near_polyline(p: Vector2, pts: PackedVector2Array, r: float) -> bool:
	for i in pts.size() - 1:
		if Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1]).distance_to(p) <= r:
			return true
	return false


# ---------------------------------------------------------------- input

func _on_input(event: InputEvent) -> void:
	if not _available():
		return
	if event is InputEventMouseMotion:
		if _panning:
			pan_to(_pan - event.relative / zoom())
		_mouse_view = event.position
		_mouse = event.position / zoom() + _pan
		if _drag != "":
			_drag_pos = _mouse - _drag_offset
		_update_hover()
	elif event is InputEventMouseButton:
		_mouse_view = event.position
		_mouse = event.position / zoom() + _pan
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					_press()
				else:
					_release()
			MOUSE_BUTTON_RIGHT:
				if event.pressed:
					_update_hover()
					if not _hover_link.is_empty():
						BoardCommands.remove_link(Game.ctx, _hover_link[0], _hover_link[1])
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					zoom_by(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1, event.position)
			MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT:
				if event.pressed:
					pan_to(_pan + Vector2(24.0 * (-1.0 if event.button_index == MOUSE_BUTTON_WHEEL_LEFT else 1.0), 0) / zoom())
	_canvas.queue_redraw()


func _card_at(p: Vector2, skip := "") -> String:
	_cards = layout()
	var best := ""
	for id: String in _cards:
		if id != skip and (_cards[id] as Rect2).has_point(p):
			best = id  # later cards are drawn on top
	return best


## The slot under p that can take the card being dragged, or "".
func _slot_at(p: Vector2, card_id: String) -> String:
	if _mode == "murders":
		return ""
	var is_place := card_id.begins_with("place/")
	if _items.has(card_id) and not is_place:
		return ""  # evidence and crimes stay loose
	for s in _slots:
		if BoardChart.takes_place(s) == is_place and (s.rect as Rect2).grow(2).has_point(p):
			return s.id
	return ""


func _press() -> void:
	_note = ""
	var id := _card_at(_mouse)
	if id == "":
		_panning = true
		return
	if _mode == "murders":
		_press_card = id
		_press_view = _mouse_view
		return
	var card: Rect2 = _cards[id]
	if _mouse.distance_to(pin_point(card)) <= PIN_GRAB / zoom():
		_string_from = id
	else:
		_press_view = _mouse_view
		_drag = id
		_drag_offset = _mouse - card.position
		if card.size.y < BoardChart.CARD.y and not _items.has(id):
			_drag_offset = BoardChart.CARD / 2.0  # a slinger token grows back to a card
		_drag_pos = _mouse - _drag_offset


func _release() -> void:
	var ctx := Game.ctx
	if _press_card != "":
		var clicked := base_id(_press_card)
		var in_place := _mouse_view.distance_to(_press_view) <= CLICK_SLOP
		_press_card = ""
		_panning = false
		if in_place:
			_open_file(clicked)
		return
	if _string_from != "":
		var to := _card_at(_mouse, _string_from)
		if to != "" and not _match_name(_string_from, to):
			BoardCommands.add_link(ctx, _string_from, to)
	elif _drag != "" and _mouse_view.distance_to(_press_view) <= CLICK_SLOP:
		var clicked := _drag
		_drag = ""
		_update_hover()
		_canvas.queue_redraw()
		if not clicked.begins_with(RolesQueries.NAME_PREFIX):   # a bare name has no file
			_open_file(clicked)
		return
	elif _drag != "" and _match_name(_drag, _card_at(_mouse, _drag)):
		pass
	elif _drag != "":
		var slot_id := _slot_at(_mouse, _drag)
		var sz := item_size(_items[_drag]) if _items.has(_drag) else BoardChart.CARD
		if slot_id != "":
			BoardCommands.place(ctx, slot_id, _drag)
		else:
			BoardCommands.unplace(ctx, _drag, _clamp_card(_drag_pos, sz))
	_string_from = ""
	_drag = ""
	_panning = false
	_update_hover()


## Opens a card's file; for a murder with a scene report, the report.
func _open_file(card_id: String) -> void:
	var file := file_for(card_id)
	if file[0] == "crimes" and not SceneQueries.report(Game.ctx, card_id.trim_prefix("crime/")).is_empty():
		file[0] = "scene"
	file_requested.emit.callv(file)


## Where a card's file is: [tab, person id or ""].
static func file_for(card_id: String) -> Array:
	if card_id.begins_with("crime/"):
		return ["crimes", card_id]
	if card_id.begins_with("place/"):
		return ["locations", card_id.trim_prefix("place/")]
	if card_id.begins_with("ev/") or card_id.begins_with("item/"):
		return ["evidence", card_id]
	return ["suspects", card_id]


func _update_hover() -> void:
	_hover = _card_at(_mouse, _drag)
	_hover_slot = _slot_at(_mouse, _drag) if _drag != "" else ""
	_hover_link = []
	if _hover != "" or _drag != "" or _string_from != "" or _mode == "murders":
		return
	for link: Array in BoardCommands.links(Game.ctx):
		if _cards.has(link[0]) and _cards.has(link[1]):
			if _near_polyline(_mouse, string_points(pin_point(_cards[link[0]]), pin_point(_cards[link[1]])), STRING_GRAB / zoom()):
				_hover_link = link
				return


# ---------------------------------------------------------------- drawing

func _draw_canvas() -> void:
	if not _available():
		return
	var c := _canvas
	var k := _knowledge()
	var view := Rect2(Vector2.ZERO, _canvas.size)
	c.draw_set_transform(-_pan * zoom(), 0.0, Vector2(zoom(), zoom()))
	c.draw_texture_rect(_cork_tile(), Rect2(Vector2.ZERO, canvas_size()), true)
	_draw_frame_edges(c)
	_cards = layout()
	if _mode == "murders":
		_draw_murders(c, k)
		c.draw_set_transform(Vector2.ZERO)
		_draw_zoom_tag(view)
		_draw_info_bar(view, k)
		return
	_draw_sections(c)
	_draw_chart(c)
	var order: Array = _cards.keys()
	if _drag != "":
		order.erase(_drag)
		order.append(_drag)
	for id: String in order:
		if _items.has(id):
			_draw_item(id, _cards[id])
		else:
			_draw_person(id, _cards[id], k)
	for link: Array in BoardCommands.links(Game.ctx):
		if _cards.has(link[0]) and _cards.has(link[1]):
			_draw_string(pin_point(_cards[link[0]]), pin_point(_cards[link[1]]), link == _hover_link)
	if _string_from != "" and _cards.has(_string_from):
		_draw_string(pin_point(_cards[_string_from]), _mouse.round(), true)
	for id: String in order:
		var r: Rect2 = _cards[id]
		if r.size.y >= BoardChart.CARD.y or _items.has(id):
			_draw_pin(pin_point(r), id == _string_from or (_hover == id and _mouse.distance_to(pin_point(r)) <= PIN_GRAB / zoom()))
	c.draw_set_transform(Vector2.ZERO)
	_draw_zoom_tag(view)
	_draw_info_bar(view, k)


## The PLACE KNOWN ROLES button in the title bar, left of the target's name.
func roles_button_rect() -> Rect2:
	var w := UiStyle.text_width(ROLES_LABEL) + 10
	return Rect2(size.x - UiStyle.text_width(subtitle) - 24 - w, 10, w, 15)


## Fills the chart from the roles on file, and says what was done.
func place_known_roles() -> void:
	_note = roles_note(BoardRoles.place_known(Game.ctx))
	_canvas.queue_redraw()


static func roles_note(done: Dictionary) -> String:
	if done.placed + done.already + done.left_over == 0:
		return "NOBODY'S ROLE IS KNOWN YET. PHOTOS AT A CORNER OR A CONFIRMED ROLE WILL DO IT"
	var said: Array[String] = ["%d PUT ON THE CHART" % done.placed]
	if done.already > 0:
		said.append("%d ALREADY THERE" % done.already)
	if done.left_over > 0:
		said.append("%d WITH NO SLOT FOR THEIR ROLE" % done.left_over)
	return ", ".join(said)


## The zoom level and its keys, in the top-right corner of the view.
func _draw_zoom_tag(view: Rect2) -> void:
	var s := "ZOOM %d%%  Z/X/WHEEL" % zoom_level()
	var w := UiStyle.text_width(s) + 6
	var r := Rect2(view.end.x - w - 3, 3, w, UiStyle.CAP + 4)
	_canvas.draw_rect(r, UiStyle.BG)
	UiStyle.frame(_canvas, r, UiStyle.EDGE)
	UiStyle.text(_canvas, r.position + Vector2(3, 2), s, UiStyle.TEXT_DIM, false)


func _draw_murders(c: Control, k: Dictionary) -> void:
	var label_bg := GamePalette.snap(Color("2a1608"))
	if _cards.is_empty():
		_tag(c, Vector2(10, 8), "NO MURDERS REPORTED YET", label_bg)
		return
	_tag(c, Vector2(10, 8), "MURDERS, NEWEST FIRST", label_bg)
	var heads: Array = _cards.keys().filter(func(id): return _items.has(id) and _items[id].kind == "murder")
	for head: String in heads:
		var col := head.get_slice("|", 0) + "|"
		var r: Rect2 = _cards[head]
		var under: Array = _cards.keys().filter(func(id): return id != head and id.begins_with(col))
		var has_ev := under.any(func(id): return _items.has(id))
		var has_sus := under.any(func(id): return not _items.has(id))
		var y := r.end.y + 3
		if has_ev:
			_tag(c, Vector2(r.position.x + 2, y), "EVIDENCE", label_bg)
		var first_sus := INF
		for id: String in under:
			if not _items.has(id):
				first_sus = minf(first_sus, (_cards[id] as Rect2).position.y)
		if has_sus:
			_tag(c, Vector2(r.position.x + 2, first_sus - MURDER_SUS_TOP + 3), "SUSPECTS", label_bg)
		# Strings run behind the cards, from the murder's pin to each one.
		for id: String in under:
			_draw_string(pin_point(r), pin_point(_cards[id]), _hover == id)
		for id: String in under:
			if _items.has(id):
				_draw_item(id, _cards[id])
			else:
				_draw_person(id, _cards[id], k)
		_draw_murder_card(head, r)
		_draw_pin(pin_point(r), _hover == head)
		for id: String in under:
			_draw_pin(pin_point(_cards[id]), false)


## A murder's header card: victim, place, when, and whether the scene was searched.
func _draw_murder_card(id: String, r: Rect2) -> void:
	var c := _canvas
	var m: Dictionary = _items[id]
	var paper := GamePalette.snap(Color("f0ecdc"))
	var ink := GamePalette.snap(Color("1a1a2a"))
	_paper(r, paper, paper.darkened(0.25))
	c.draw_rect(Rect2(r.position + Vector2(0, 7), Vector2(r.size.x - 1, 12)), UiStyle.RED_DARK)
	var room := r.size.x - 2.0 / zoom()
	_text_centered(r, r.position.y + 13.5 - _half_h(), "MURDER", UiStyle.LIGHT)
	var y := r.position.y + 22
	var step := maxf(10.0, _line())
	_text_centered(r, y, _fit_w(String(m.title).to_upper(), room), ink)
	y += step
	_text_centered(r, y, _fit_w(String(m.line).to_upper(), room), GamePalette.snap(Color("6a2a2a")))
	y += step
	_text_centered(r, y, _fit_w(String(m.when), room), ink)
	y += step
	if String(m.time) != "":
		_text_centered(r, y, _fit_w(String(m.time), room), ink)
	y += step
	var searched: bool = m.searched
	var status := "SEARCHED" if searched else ("NOT SEARCHED" if _text_w("NOT SEARCHED") <= room else "UNSEARCHED")
	if _text_w(status) > room:
		status = "NO SEARCH"
	_text_centered(r, y, _fit_w(status, room),
		GamePalette.snap(Color("2a6a3a")) if searched else UiStyle.RED_DARK)
	y += step
	var found: bool = m.weapon
	var gun := "GUN FOUND" if found else ("NO GUN YET" if _text_w("NO GUN YET") <= room else "NO GUN")
	_text_centered(r, y, _fit_w(gun, room), GamePalette.snap(Color("2a6a3a")) if found else UiStyle.RED_DARK)
	if id == _hover:
		UiStyle.frame(c, r.grow(1), UiStyle.ACCENT)


func _draw_frame_edges(c: Control) -> void:
	var sz := canvas_size()
	var wood := GamePalette.snap(Color("3a2414"))
	var wood_hi := GamePalette.snap(Color("5e3c22"))
	c.draw_rect(Rect2(0, 0, sz.x, 3), wood)
	c.draw_rect(Rect2(0, 0, sz.x, 1), wood_hi)
	c.draw_rect(Rect2(0, sz.y - 3, sz.x, 3), wood)
	c.draw_rect(Rect2(0, 0, 3, sz.y), wood)
	c.draw_rect(Rect2(sz.x - 3, 0, 3, sz.y), wood)


## Headings for the loose areas, and tier labels down the chart.
func _draw_sections(c: Control) -> void:
	var label_bg := GamePalette.snap(Color("2a1608"))
	_tag(c, Vector2(10, 8), "SUSPECTS", label_bg)
	_tag(c, Vector2(BoardChart.item_pool_left() + 4, 8), "EVIDENCE + PLACES + CRIMES", label_bg)
	for t: Dictionary in BoardChart.config().tiers:
		_tag(c, Vector2(BoardChart.chart_left() + 2, BoardChart.tier_y(t.id) - 12), t.label, label_bg)
	for s in _slots:
		if s.tier == "outside":
			_tag(c, s.rect.position + Vector2(2, -12), s.label, label_bg)
	var sep := GamePalette.snap(Color("5a3418"))
	c.draw_rect(Rect2(BoardChart.chart_left() - 5, 6, 1, BoardChart.canvas_size().y - 12), sep)
	c.draw_rect(Rect2(BoardChart.item_pool_left() - 6, 6, 1, BoardChart.canvas_size().y - 12), sep)


func _tag(c: Control, p: Vector2, s: String, bg: Color) -> void:
	var px := 1.0 / zoom()
	c.draw_rect(Rect2(p - Vector2(2, 1) * px, Vector2(_text_w(s) + 4 * px, (LEVEL_HEIGHT[_zoom_index] + 2) * px)), bg)
	_text(p, s, GamePalette.snap(Color("e8e2cc")))


func _draw_chart(c: Control) -> void:
	var rects := {}
	for s in _slots:
		rects[s.id] = s.rect
	var chalk := GamePalette.snap(Color("b07c48"))
	var red := UiStyle.RED_DARK.lerp(UiStyle.RED, 0.55)
	for s in _slots:
		if s.parent == "":
			continue
		var filled: bool = BoardCommands.in_slot(Game.ctx, s.parent) != "" and BoardCommands.in_slot(Game.ctx, s.id) != ""
		var pts := BoardChart.bracket(rects[s.parent], s.rect)
		if filled:
			var sh := PackedVector2Array()
			for p in pts:
				sh.append(p + Vector2(1, 1))
			c.draw_polyline(sh, GamePalette.snap(Color("2a0c10")), 1.0)
			c.draw_polyline(pts, red, 1.0)
		else:
			_dotted(c, pts, chalk)
	var empty_bg := GamePalette.snap(Color("5a3418"))
	var empty_fill := GamePalette.snap(Color("6e4424"))   # a darker patch of cork
	var empty_edge := GamePalette.snap(Color("e0c070"))
	for s in _slots:
		var r: Rect2 = s.rect
		var hot: bool = s.id == _hover_slot
		if BoardCommands.in_slot(Game.ctx, s.id) == "" or hot:
			c.draw_rect(r, empty_bg if hot else empty_fill)
			_dotted_rect(c, r, UiStyle.AMBER if hot else empty_edge)
			if BoardChart.takes_place(s):
				_text_centered(r, r.position.y + r.size.y / 2.0 - _half_h(), "CORNER?", empty_edge)
			elif not s.small:
				_text_centered(r, r.position.y + r.size.y / 2.0 - _half_h(), "?", empty_edge)


## A dashed line through pts (canvas pixels), drawn in screen pixels so it
## stays crisp at every zoom: 2 on, 1 off, with a dark shadow under it.
func _dotted(c: Control, pts: PackedVector2Array, col: Color) -> void:
	var shadow := GamePalette.snap(Color("2a1608"))
	c.draw_set_transform(Vector2.ZERO)
	for pass_i in 2:
		var off := Vector2.ONE if pass_i == 0 else Vector2.ZERO
		var ink := shadow if pass_i == 0 else col
		for i in pts.size() - 1:
			var a := _screen(pts[i])
			var b := _screen(pts[i + 1])
			var n := int(maxf(absf(b.x - a.x), absf(b.y - a.y)))
			for t in n + 1:
				if t % 3 != 2:
					c.draw_rect(Rect2(a.lerp(b, float(t) / maxf(1, n)).round() + off, Vector2.ONE), ink)
	c.draw_set_transform(-_pan * zoom(), 0.0, Vector2(zoom(), zoom()))


## A canvas point in view (screen) pixels.
func _screen(p: Vector2) -> Vector2:
	return ((p - _pan) * zoom()).round()


func _dotted_rect(c: Control, r: Rect2, col: Color) -> void:
	var px := 1.0 / zoom()
	var e := r.end - Vector2(px, px)
	_dotted(c, PackedVector2Array([r.position, Vector2(e.x, r.position.y), e,
		Vector2(r.position.x, e.y), r.position]), col)


func _draw_string(a: Vector2, b: Vector2, lit: bool) -> void:
	var pts := string_points(a, b)
	var shadow := PackedVector2Array()
	for p in pts:
		shadow.append(p + Vector2(1, 1))
	_canvas.draw_polyline(shadow, GamePalette.snap(Color("2a0c10")), 1.0)
	_canvas.draw_polyline(pts, UiStyle.LIGHT if lit else UiStyle.AMBER, 1.0)


func _draw_pin(p: Vector2, lit: bool) -> void:
	var c := _canvas
	c.draw_rect(Rect2(p + Vector2(-1, 0), Vector2(4, 4)), UiStyle.SHADOW)
	c.draw_rect(Rect2(p + Vector2(-2, -2), Vector2(5, 5)), UiStyle.RED_DARK)
	c.draw_rect(Rect2(p + Vector2(-2, -2), Vector2(4, 4)), UiStyle.AMBER if lit else UiStyle.RED)
	c.draw_rect(Rect2(p + Vector2(-1, -1), Vector2(1, 1)), UiStyle.LIGHT)


func _paper(r: Rect2, paper: Color, dark: Color) -> void:
	var c := _canvas
	c.draw_rect(Rect2(r.position + Vector2(2, 2), r.size), GamePalette.snap(Color("2a1608")))
	c.draw_rect(r, paper)
	c.draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1), Vector2(r.size.x, 1)), dark)
	c.draw_rect(Rect2(r.position + Vector2(r.size.x - 1, 0), Vector2(1, r.size.y)), dark)


func _draw_person(id: String, r: Rect2, k: Dictionary) -> void:
	var c := _canvas
	var paper := GamePalette.snap(Color("e8e2cc"))
	var paper_dark := GamePalette.snap(Color("b9ae8c"))
	var ink := GamePalette.snap(Color("1a1a2a"))
	_paper(r, paper, paper_dark)
	var small := r.size.y < BoardChart.CARD.y
	var size := SMALL_PHOTO if small else PHOTO
	var photo := Rect2(r.position + Vector2(floorf((r.size.x - size) / 2.0), 3 if small else 5), Vector2(size, size))
	var pid := base_id(id)
	if KnowledgeQueries.is_identified(k, pid):
		c.draw_texture_rect_region(suspect_photo(pid), photo, PortraitGenerator.crop(size))
	else:
		_draw_no_photo(photo, small)
	if not small:
		UiStyle.frame(c, photo.grow(1), paper_dark)
		var lines := card_lines(k, pid, 99)
		if Game.ctx.has_module(&"roles") and not KnowledgeQueries.knows(k, pid, "street_name"):
			var guess := RolesQueries.matched_name(Game.ctx, pid)
			if guess != "":
				lines.append("\"%s?\"" % guess.to_upper())   # the player's match, not a fact
		if _line() * (lines.size() - 1) + LEVEL_HEIGHT[_zoom_index] / zoom() > r.end.y - photo.end.y - 1.0 / zoom():
			lines = [lines[-1]] as Array[String]  # no room for two: the street name, or the real name
		var y := photo.end.y + (2.0 if zoom() == 1.0 else 1.0 / zoom())
		var room := r.size.x - 2.0 / zoom()
		for i in lines.size():
			var line := lines[i]
			if line.begins_with("\""):
				line = "\"%s\"" % _fit_w(line.trim_prefix("\"").trim_suffix("\""), room - _text_w("\"\""))
			else:
				line = _fit_w(line, room)
			_text_centered(r, y, line, ink if i == 0 else GamePalette.snap(Color("6a2a2a")))
			y += _line()
	if id == _hover and _drag == "" and _string_from == "":
		UiStyle.frame(c, r.grow(1), UiStyle.ACCENT)


func _draw_no_photo(r: Rect2, small: bool) -> void:
	var c := _canvas
	var bg := GamePalette.snap(Color("2a2f45"))
	var fg := GamePalette.snap(Color("3c4260"))
	c.draw_rect(r, bg)
	var s := r.size.x / 48.0
	var top := r.position + Vector2(r.size.x / 2.0, 0)
	c.draw_circle(top + Vector2(0, 19) * s, 8 * s, fg)
	c.draw_circle(top + Vector2(0, 36) * s, 13 * s, fg)
	c.draw_rect(Rect2(top + Vector2(-13, 36) * s, Vector2(26, 12) * s), fg)
	if not small and _text_w("NO PHOTO") <= r.size.x:
		_text_centered(r, r.position.y + 2, "NO PHOTO", UiStyle.TEXT_DIM)


func _draw_item(id: String, r: Rect2) -> void:
	var c := _canvas
	var item: Dictionary = _items[id]
	var paper := GamePalette.snap(Color("f0ecdc"))
	var band := GamePalette.snap(Color("1c2860"))
	match item.kind:
		"place":
			paper = GamePalette.snap(Color("e0c070"))
			band = GamePalette.snap(Color("6e4424"))
		"crime":
			band = UiStyle.RED_DARK
		"name":
			paper = GamePalette.snap(Color("e8d870"))
			band = GamePalette.snap(Color("2a2f45"))
	_paper(r, paper, paper.darkened(0.25))
	c.draw_rect(Rect2(r.position + Vector2(0, 7), Vector2(r.size.x - 1, 12)), band)
	var ink := GamePalette.snap(Color("1a1a2a"))
	var chars := _chars(r.size.x)
	var room := r.size.x - 3.0 / zoom()
	_text_centered(r, r.position.y + 13.5 - _half_h(), _fit_w(String(item.title).to_upper(), room), UiStyle.LIGHT)
	var picture := String(item.get("picture", ""))
	if picture != "":
		var at := Rect2(r.position + Vector2(3, 20), EvidencePictures.SIZE)
		c.draw_texture_rect(EvidencePictures.texture(picture), at, false)
		_text_centered(r, r.position.y + 59 - _half_h(), _fit_w(String(item.line).to_upper(), room), ink)
	else:
		var rule := GamePalette.snap(Color("9ec2ff")).lerp(paper, 0.5)
		for y in [30, 41]:
			c.draw_rect(Rect2(r.position + Vector2(3, y), Vector2(r.size.x - 7, 1)), rule)
		var lines := _wrap(String(item.line).to_upper(), chars, 2)
		for i in lines.size():
			_text_centered(r, r.position.y + 21 + i * maxf(11.0, _line()), _fit_w(lines[i], room), ink)
	if id == _hover and _drag == "" and _string_from == "":
		UiStyle.frame(c, r.grow(1), UiStyle.ACCENT)


static func _wrap(s: String, chars: int, max_lines: int) -> Array[String]:
	var out: Array[String] = []
	var line := ""
	for w in s.split(" ", false):
		if line == "":
			line = w
		elif (line + " " + w).length() <= chars:
			line += " " + w
		else:
			out.append(_fit(line, chars))
			line = w
	if line != "":
		out.append(_fit(line, chars))
	return out.slice(0, max_lines)


## Portrait seed for a person: stable for the same id.
static func photo_seed(person_id: String) -> int:
	return PortraitGenerator.suspect_seed(person_id)


## A person's photo. The camera shows who they really are, so the face fits
## their true name even before the unit has learned it, and never changes.
static func suspect_photo(person_id: String) -> ImageTexture:
	var person: Dictionary = Game.ctx.state.section(&"city_sim").get("people", {}).get(person_id, {})
	var name := String(person.get("name", ""))
	var traits := PortraitGenerator.traits_for_name(name)
	traits["initial"] = name.left(1).to_upper()   # for those who wear it on a chain
	return PortraitGenerator.texture(photo_seed(person_id), "suspect", traits)


## The two lines under the photo: real name (or UNKNOWN), then street name.
## `chars` is how many characters fit across the card.
static func card_lines(k: Dictionary, person_id: String, chars := 10) -> Array[String]:
	var name := KnowledgeQueries.fact(k, person_id, "name").to_upper()
	var alias := KnowledgeQueries.fact(k, person_id, "street_name").to_upper()
	var out: Array[String] = []
	out.append(_fit(name, chars) if name != "" else _fit("UNKNOWN", chars))
	if alias != "":
		out.append("\"%s\"" % _fit(alias, chars - 2))
	return out


static func _fit(s: String, chars: int = 10) -> String:
	if s.length() <= chars:
		return s
	var parts := s.split(" ", false)
	if parts.size() > 1:
		s = "%s. %s" % [parts[0].left(1), parts[-1]]
		if s.length() <= chars:
			return s
	return s.left(chars - 1) + "."


# ---------------------------------------------------------------- board text
# Positions are in canvas pixels; the text itself is drawn unscaled, at the
# nearest screen pixel, in the font for the current zoom level.

func _font() -> Font:
	if not _fonts.has(_zoom_index):
		var path := LEVEL_FONTS[_zoom_index]
		_fonts[_zoom_index] = load(path) if path != "" else UiStyle.FONT
	return _fonts[_zoom_index]


## Width of s in canvas pixels at the current zoom.
func _text_w(s: String) -> float:
	if s.is_empty():
		return 0.0
	return maxf(0.0, _font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, LEVEL_SIZE[_zoom_index]).x - 1.0) / zoom()


## s, shortened (see _fit) until it fits a width of canvas pixels.
func _fit_w(s: String, width: float) -> String:
	for n in range(s.length(), 0, -1):
		var t := _fit(s, n)
		if _text_w(t) <= width:
			return t
	return ""


## A line step in canvas pixels.
func _line() -> float:
	return LEVEL_LINE[_zoom_index] / zoom()


func _half_h() -> float:
	return LEVEL_HEIGHT[_zoom_index] / 2.0 / zoom()


## How many characters fit across a width of canvas pixels.
func _chars(width: float) -> int:
	return int((width * zoom() + 1) / LEVEL_ADVANCE[_zoom_index])


func _text(p: Vector2, s: String, col: Color) -> void:
	var at := ((p - _pan) * zoom()).round() + Vector2(0, LEVEL_HEIGHT[_zoom_index])
	_canvas.draw_set_transform(Vector2.ZERO)
	_canvas.draw_string(_font(), at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, LEVEL_SIZE[_zoom_index], col)
	_canvas.draw_set_transform(-_pan * zoom(), 0.0, Vector2(zoom(), zoom()))


func _text_centered(r: Rect2, y: float, s: String, col: Color) -> void:
	_text(Vector2(r.position.x + (r.size.x - _text_w(s)) / 2.0, y), s, col)


func _draw_info_bar(view: Rect2, k: Dictionary) -> void:
	var c := _canvas
	var bar := Rect2(0, view.end.y - BAR_H, view.size.x, BAR_H)
	c.draw_rect(bar, UiStyle.BG)
	c.draw_rect(Rect2(bar.position, Vector2(bar.size.x, 1)), UiStyle.EDGE)
	var msg := HINT if _mode == "gang" else MURDER_HINT
	if _note != "":
		msg = _note
	elif _hover != "" and _string_from == "" and _drag == "":
		if _items.has(_hover):
			msg = String(_items[_hover].detail).to_upper()
		else:
			var parts: Array[String] = []
			for info_class in ["name", "street_name", "role", "phone", "home", "car"]:
				var v := KnowledgeQueries.fact(k, base_id(_hover), info_class)
				if v != "":
					parts.append("%s %s" % [info_class.replace("_", " ").to_upper(), v.to_upper()])
			var slot := BoardCommands.slot_of(Game.ctx, base_id(_hover))
			for s in _slots:
				if s.id == slot:
					parts.append("CHART: " + String(s.get("label", BoardChart.tier_label(s.tier))))
			msg = "CLICK FOR FILE  " + "  ".join(parts)
	elif _hover_slot != "":
		msg = "DROP TO PUT THEM HERE"
	elif _drag.begins_with(RolesQueries.NAME_PREFIX):
		msg = "DROP ON A SUSPECT TO SAY THIS IS THEIR NAME"
	elif _string_from != "":
		msg = "DROP ON EVIDENCE, A PLACE OR A CRIME TO TIE IT"
	elif not _hover_link.is_empty():
		msg = "RIGHT-CLICK TO CUT THIS STRING"
	UiStyle.text(c, bar.position + Vector2(4, 3), msg.left(int((bar.size.x - 8) / 6)), UiStyle.TEXT_DIM)


func _cork_tile() -> Texture2D:
	if _cork:
		return _cork
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var tones := [Color("6e4424"), Color("8a5a32"), Color("9c6a3c"), Color("b07c48"), Color("5a3418")]
	for y in n:
		for x in n:
			var v := rng.randf()
			var col: Color = tones[1]
			if v < 0.10: col = tones[4]
			elif v < 0.30: col = tones[0]
			elif v < 0.72: col = tones[1]
			elif v < 0.93: col = tones[2]
			else: col = tones[3]
			img.set_pixel(x, y, col)
	GamePalette.snap_image(img)
	_cork = ImageTexture.create_from_image(img)
	return _cork
