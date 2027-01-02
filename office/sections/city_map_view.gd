class_name CityMapView
extends Control
## The city map on the cork board's MAP tab (Liam, 2026-12-27): what the unit
## knows, put where it is. Corners show who holds them, as far as anyone has
## seen, and how many of their crew the unit has found (their faces, zoomed all
## the way in). Stash houses, suspects' homes and murders have markers of their
## own; the bar along the bottom hides and shows each kind. The game places
## everything: a spot follows from the place's name (CityMap).
## Clicking a marker opens its card, with who is there and a button for each job
## that can be done there. A press fills the next free shift space and another
## takes it off again, as in the case files. Street names are always known.
## Drag to look around; zoom as on the cork board.

## Something with a file was clicked, as BoardScreen.file_requested.
signal file_requested(tab: String, id: String)

const PICTURE := "res://assets/map/city_%d.png"   # one per zoom level, never scaled
const KINDS := {"corner": "CORNERS", "stash_house": "STASHES", "home": "HOMES", "murder": "MURDERS"}
const HOME_JOBS: Array[String] = ["follow", "arrest"]
const MURDER_JOBS: Array[String] = ["liaise_scene", "search_weapon"]
const SHORT_ROLES := {"Takes the money and signals": "Money", "Fetches from the street stash": "Runner"}   # to fit beside a face
const HINT := "CLICK A MARKER FOR WHO'S THERE AND WHAT TO DO. DRAG TO MOVE"
const CARD_W := 218
const CARD_CREW := 6          # crew and murders a card has room for
const CARD_MURDERS := 2
const FACE := 28
const FACE_STEP := 15         # faces on the map overlap like a hand of cards
const TURF := 34.0            # how much of each street a corner's colour covers, in map pixels
const GRAB := 8.0             # how near a click must be to a marker
const ICON := 6.0             # half a marker
const HOUSE := ["....#....", "...###...", "..#####..", ".#######.", "#########", ".#######.", ".##...##.", ".##...##.", ".##...##."]
const CROSS := ["##...##", "###.###", ".#####.", "..###..", ".#####.", "###.###", "##...##"]

var _zoom_index := 0          # starts with the whole city in view
var _pan := Vector2.ZERO      # top-left of the view, in map pixels
var _spots: Dictionary = {}
var _hidden: Dictionary = {}  # kinds switched off
var _selected := ""           # spot whose card is open
var _hover := ""
var _mouse := Vector2(-1, -1)
var _press := Vector2.ZERO
var _panning := false
var _moved := false
var _hits: Array[Dictionary] = []   # what can be clicked on the card and the bar
var _card := Rect2()
var _hint := ""
var _note := ""               # what the last press on a job button did
var _fonts: Dictionary = {}   # zoom index -> Font
var _labels: Dictionary = {}  # zoom index -> street names, placed


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP


func refresh() -> void:
	_spots = spots(Game.ctx)
	if not _spots.has(_selected):
		_selected = ""
	_note = ""
	queue_redraw()


# ---------------------------------------------------------------- what's known

## Everything the unit can put on the map, by address:
## {name, at, place (id or ""), kind, gang (who holds it, or ""), crew [person ids],
##  homes [person ids], murders [incidents]}.
static func spots(ctx: GameContext) -> Dictionary:
	var out := {}
	var k: Dictionary = ctx.state.section(&"knowledge")
	for id: String in k.get("places", {}):
		var spot := _spot(out, String(k.places[id].name))
		if spot.is_empty():
			continue
		spot.place = id
		spot.kind = String(k.places[id].kind)
		spot.crew = crew(k, ctx.state.section(&"city_sim"), id)
		spot.gang = holder(ctx, id)
	for c: Dictionary in k.get("incidents", []):
		if String(c.get("kind", "")) == "murder":
			var spot := _spot(out, String(c.get("place_name", "")))
			if not spot.is_empty():
				spot.murders.append(c)
	for id: String in k.get("people", {}):
		var home := KnowledgeQueries.fact(k, id, "home")
		var spot := _spot(out, home) if home != "" else {}
		if not spot.is_empty():
			spot.homes.append(id)
	for name: String in out:
		if out[name].place == "":
			out[name].kind = "home" if out[name].murders.is_empty() else "murder"
	return out


static func _spot(all: Dictionary, name: String) -> Dictionary:
	if not all.has(name):
		var at := CityMap.locate(name)
		if at == CityMap.NOWHERE:
			return {}
		all[name] = {"name": name, "at": at, "place": "", "kind": "", "gang": "", "crew": [], "homes": [], "murders": []}
	return all[name]


## The gang members tied to a place by evidence, not the addicts and witnesses.
static func crew(k: Dictionary, city: Dictionary, place_id: String) -> Array:
	return FilesScreen.people_at(k, place_id).filter(func(p):
		return city.people.has(p) and not city.people[p].rank in GangBuilder.CIVILIANS)


## Who the unit thinks holds a place: the gang of whoever was last seen working
## there, or the target gang if narcotics named it. "" when nobody knows. It
## can be out of date: a corner that changed hands still shows its old gang
## until someone looks again.
static func holder(ctx: GameContext, place_id: String) -> String:
	var k: Dictionary = ctx.state.section(&"knowledge")
	var city: Dictionary = ctx.state.section(&"city_sim")
	var gang := ""
	var week := -1
	if place_id in city.starting_intel.get("places", []):
		gang = city.gang.id
		week = 0
	for e: Dictionary in k.places[place_id].get("evidence", []):
		if e.kind == "tip" and int(e.week) > week:
			gang = city.gang.id
			week = int(e.week)
	for p: String in crew(k, city, place_id):
		for e: Dictionary in k.people[p].evidence:
			if e.get("place", "") == place_id and int(e.week) > week:
				gang = city.people[p].gang
				week = int(e.week)
	return gang


## The people over a corner on the player's own chart: {corner_boss, lieutenant,
## captain}, person ids, only those filled in.
static func chain(ctx: GameContext, place_id: String) -> Dictionary:
	var by_id := {}
	for s in BoardChart.slots():
		by_id[s.id] = s
	var out := {}
	var slot: Dictionary = by_id.get(BoardCommands.slot_of(ctx, "place/" + place_id), {})
	while not slot.is_empty():
		slot = by_id.get(slot.parent, {})
		if slot.get("tier", "") in ["corner_boss", "lieutenant", "captain"]:
			var who := BoardCommands.in_slot(ctx, slot.id)
			if who != "":
				out[slot.tier] = who
	return out


## The jobs that can be aimed at a spot, as FilesScreen.target_job. At a murder
## they are the newest murder's.
static func jobs(ctx: GameContext, spot: Dictionary) -> Array:
	var out: Array = []
	if not ctx.has_module(&"jobs") or not ctx.has_module(&"staff"):
		return out
	var all: Array = JobRules.data().jobs.duplicate()
	all.sort_custom(func(a, b): return [int(a.order), a.id] < [int(b.order), b.id])
	for j: Dictionary in all:
		if j.has("module") and not ctx.has_module(StringName(j.module)):
			continue
		var target := ""
		if spot.place != "" and j.target == "place" and spot.kind in j.place_kinds:
			target = spot.place
		elif j.id in MURDER_JOBS and not spot.murders.is_empty():
			target = spot.murders[-1].id
		elif j.id in HOME_JOBS and not spot.homes.is_empty():
			target = spot.homes[0]
		if target != "":
			out.append(FilesScreen.target_job(ctx, j.id, target, j.short))
	return out


# ---------------------------------------------------------------- view

func zoom() -> float:
	return float(BoardScreen.ZOOM_LEVELS[_zoom_index]) / float(BoardScreen.ZOOM_LEVELS[-1])


func zoom_level() -> int:
	return BoardScreen.ZOOM_LEVELS[_zoom_index]


func _view() -> Vector2:
	return size - Vector2(0, BoardScreen.BAR_H)


## Steps the zoom, keeping the spot under anchor (view pixels) where it is.
func zoom_by(step: int, anchor := Vector2(-1, -1)) -> void:
	var i := clampi(_zoom_index + step, 0, BoardScreen.ZOOM_LEVELS.size() - 1)
	if i == _zoom_index:
		return
	if anchor.x < 0:
		anchor = _view() / 2.0
	var at := _pan + anchor / zoom()
	_zoom_index = i
	pan_to(at - anchor / zoom())
	_update_hover()


func pan_to(p: Vector2) -> void:
	var limit := (CityMap.size() - _view() / zoom()).max(Vector2.ZERO)
	_pan = (p.clamp(Vector2.ZERO, limit) * zoom()).round() / zoom()
	queue_redraw()


## Opens a spot's card.
func select(name: String) -> void:
	_selected = name if _spots.has(name) else ""
	_note = ""
	queue_redraw()


## A map point in view pixels.
func to_view(p: Vector2) -> Vector2:
	return ((p - _pan) * zoom()).round()


# ---------------------------------------------------------------- input

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = event.position
		if _panning:
			_moved = _moved or _mouse.distance_to(_press) > BoardScreen.CLICK_SLOP
			if _moved:
				pan_to(_pan - event.relative / zoom())
		_update_hover()
	elif event is InputEventMouseButton:
		_mouse = event.position
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					_click()
				else:
					_let_go()
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed and not (_selected != "" and _card.has_point(_mouse)):
					zoom_by(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1, _mouse)
	queue_redraw()


func _click() -> void:
	_note = ""
	for h in _hits:
		if (h.rect as Rect2).has_point(_mouse):
			_act(h)
			return
	if (_selected != "" and _card.has_point(_mouse)) or _mouse.y >= _view().y:
		return
	_press = _mouse
	_moved = false
	_panning = true


func _let_go() -> void:
	if _panning and not _moved:
		var here := _spots_at(_mouse)
		# Clicking a pile of markers again goes to the next one down.
		select("" if here.is_empty() else here[(here.find(_selected) + 1) % here.size()])
	_panning = false
	_update_hover()


func _act(h: Dictionary) -> void:
	match h.kind:
		"show":
			if _hidden.has(h.id):
				_hidden.erase(h.id)
			else:
				_hidden[h.id] = true
			if _selected != "" and not _shown(_spots[_selected]):
				_selected = ""
		"job":
			_note = FilesScreen.press_job(Game.ctx, h.id, h.target)
		"file":
			file_requested.emit(h.tab, h.id)
		"close":
			_selected = ""


func _update_hover() -> void:
	var here := _spots_at(_mouse)
	_hover = "" if here.is_empty() or _panning or (_selected != "" and _card.has_point(_mouse)) else here[0]
	queue_redraw()


func _shown(spot: Dictionary) -> bool:
	return not _hidden.has(spot.kind) or _shows_murders(spot)


func _shows_murders(spot: Dictionary) -> bool:
	return not spot.murders.is_empty() and not _hidden.has("murder")


## Names of the visible spots under a point of the view, top marker first.
func _spots_at(p: Vector2) -> Array:
	if p.y >= _view().y:
		return []
	var out := _order().filter(func(n):
		var at := to_view(_spots[n].at)
		return at.distance_to(p) <= GRAB or (_shows_murders(_spots[n]) and _murder_at(_spots[n]).distance_to(p) <= GRAB))
	out.reverse()
	return out


## The visible spots in drawing order: homes at the back, corners in front.
func _order() -> Array:
	var rank := {"home": 0, "stash_house": 1, "murder": 2, "corner": 3}
	var names: Array = _spots.keys().filter(func(n): return _shown(_spots[n]))
	names.sort_custom(func(a, b):
		return [int(rank.get(_spots[a].kind, 0)), _spots[a].at.y, a] < [int(rank.get(_spots[b].kind, 0)), _spots[b].at.y, b])
	return names


## A murder's marker sits beside the marker of the place it happened at.
func _murder_at(spot: Dictionary) -> Vector2:
	var alone: bool = spot.kind == "murder" or _hidden.has(spot.kind)
	return to_view(spot.at) + (Vector2.ZERO if alone else Vector2(11, -9))


# ---------------------------------------------------------------- drawing

func _gang_colour(gang: String) -> Color:
	if gang == "":
		return UiStyle.TEXT_DIM
	return UiStyle.ACCENT if gang == Game.ctx.state.section(&"city_sim").gang.id else UiStyle.AMBER


## What the unit calls a gang.
static func gang_name(ctx: GameContext, gang: String) -> String:
	var city: Dictionary = ctx.state.section(&"city_sim")
	if gang == "":
		return "NOT KNOWN"
	if gang == city.gang.id and String(ctx.state.section(&"knowledge").get("gang_name", "")) == "":
		return "THE TARGET GANG"
	return String(city.gangs[gang].name).to_upper()


func _draw() -> void:
	_hits.clear()
	_hint = ""
	draw_texture(GamePalette.texture(PICTURE % zoom_level()), -(_pan * zoom()).round())
	for name: String in _order():
		if _spots[name].kind == "corner" and _spots[name].gang != "":
			_draw_turf(_spots[name])
	for label: Dictionary in _street_labels():
		_draw_street_name(label)
	var busy := _planned_targets()
	for name: String in _order():
		_draw_spot(_spots[name], busy)
	_draw_key()
	if _selected != "":
		_draw_card(_spots[_selected])
	_draw_bar()


## A corner's streets in the colour of the gang that holds it.
func _draw_turf(spot: Dictionary) -> void:
	var col := _gang_colour(spot.gang)
	col.a = 0.45
	var w := maxf(3.0, 8.0 * zoom())
	for street: String in String(spot.name).split(" and "):
		var line := CityMap.street(street)
		for i in line.size() - 1:
			var near := Geometry2D.get_closest_point_to_segment(spot.at, line[i], line[i + 1])
			if near.distance_to(spot.at) > 2.0:
				continue
			var along := line[i].direction_to(line[i + 1])
			var a := near - along * minf(TURF, near.distance_to(line[i]))
			var b := near + along * minf(TURF, near.distance_to(line[i + 1]))
			draw_line(to_view(a), to_view(b), col, w)


## Where each street's name goes at this zoom: along its longest straight, clear
## of the junctions if it can be. [{text, at (map point), upright}]
func _street_labels() -> Array:
	if _labels.has(_zoom_index):
		return _labels[_zoom_index]
	var out: Array = []
	var taken: Array[Rect2] = []   # names already placed, in map pixels
	for name: String in CityMap.data().streets:
		var line := CityMap.street(name)
		var a := line[0]
		var b := line[1]
		for i in line.size() - 1:
			if line[i].distance_to(line[i + 1]) > a.distance_to(b):
				a = line[i]
				b = line[i + 1]
		var text := name.to_upper()
		var half := (_text_w(text) / 2.0 + 3.0) / zoom()
		var junctions: Array = []
		for other: String in CityMap.data().streets:
			var at := CityMap.locate("%s and %s" % [name, other])
			if other != name and Geometry2D.get_closest_point_to_segment(at, a, b).distance_to(at) < 3.0:
				junctions.append(a.distance_to(at))
		var length := a.distance_to(b)
		var upright := absf(b.y - a.y) > absf(b.x - a.x)
		var span := Vector2(12, half * 2.0) if upright else Vector2(half * 2.0, 12)
		var best := length / 2.0
		var best_rank := [INF]
		for t in range(int(half), int(length - half) + 1, 4):
			var over := junctions.filter(func(j): return absf(j - t) < half + 5.0).size()
			var here := Rect2(a.lerp(b, t / length) - span / 2.0, span)
			over += 3 * taken.filter(func(q): return q.intersects(here)).size()
			var rank := [over, absf(t - length / 2.0)]
			if rank < best_rank:
				best = t
				best_rank = rank
		var at := a.lerp(b, best / length)
		taken.append(Rect2(at - span / 2.0, span))
		out.append({"text": text, "at": at, "upright": upright})
	_labels[_zoom_index] = out
	return out


func _draw_street_name(label: Dictionary) -> void:
	var at := to_view(label.at)
	var w := _text_w(label.text)
	var h := BoardScreen.LEVEL_HEIGHT[_zoom_index]
	var span := Vector2(h, w) if label.upright else Vector2(w, h)
	if not Rect2(Vector2.ZERO, _view()).grow(w).has_point(at):
		return
	var corner := (at - span / 2.0).round()
	draw_rect(Rect2(corner - Vector2.ONE, span + Vector2(2, 2)), GamePalette.snap(Color("343338")))
	if label.upright:
		draw_set_transform(corner + Vector2(h, w), -PI / 2.0)
		_text(Vector2(0, -h), label.text, GamePalette.snap(Color("d2c9c0")))
		draw_set_transform(Vector2.ZERO)
	else:
		_text(corner, label.text, GamePalette.snap(Color("d2c9c0")))


func _font() -> Font:
	if not _fonts.has(_zoom_index):   # kept: a font dropped after drawing shows as blocks
		var path := BoardScreen.LEVEL_FONTS[_zoom_index]
		_fonts[_zoom_index] = load(path) if path != "" else UiStyle.FONT
	return _fonts[_zoom_index]


## Text in the font for this zoom level, by its top-left corner.
func _text(p: Vector2, s: String, col: Color) -> void:
	draw_string(_font(), p + Vector2(0, BoardScreen.LEVEL_HEIGHT[_zoom_index]), s, HORIZONTAL_ALIGNMENT_LEFT, -1, BoardScreen.LEVEL_SIZE[_zoom_index], col)


func _text_w(s: String) -> float:
	return _font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, BoardScreen.LEVEL_SIZE[_zoom_index]).x - 1.0


## Targets with a job planned on them this week.
func _planned_targets() -> Dictionary:
	var out := {}
	var plans: Dictionary = Game.ctx.state.section(&"staff").get("assignments", {})
	for officer: String in plans:
		for a: Dictionary in plans[officer]:
			out[a.target] = true
	return out


func _draw_spot(spot: Dictionary, busy: Dictionary) -> void:
	var at := to_view(spot.at)
	if not Rect2(Vector2.ZERO, _view()).grow(50).has_point(at):
		return
	var lit: bool = spot.name in [_hover, _selected]
	if not _hidden.has(spot.kind):
		match spot.kind:
			"corner":
				if zoom() == 1.0:
					_draw_faces(spot.crew, at + Vector2(0, ICON + 3))
				_draw_sign(at, _gang_colour(spot.gang), str(spot.crew.size()) if not spot.crew.is_empty() else "?", lit)
			"stash_house":
				_draw_sign(at, _gang_colour(spot.gang), "S", lit)
			"home":
				_draw_icon(at, HOUSE, UiStyle.LIGHT, lit)
	if _shows_murders(spot):
		_draw_sign(_murder_at(spot), UiStyle.RED, "", lit)
		if spot.murders.size() > 1:
			UiStyle.text_centered(self, Rect2(_murder_at(spot) - Vector2(ICON, 0), Vector2(ICON * 2 + 1, 0)), _murder_at(spot).y - 4, str(spot.murders.size()), UiStyle.LIGHT, false)
		else:
			_pixels(_murder_at(spot) - Vector2(3, 3), CROSS, UiStyle.LIGHT)
	var targets: Array = [spot.place] + spot.homes + spot.murders.map(func(m): return m.id)
	if targets.any(func(t): return t != "" and busy.has(t)):
		draw_rect(Rect2(at + Vector2(-10, -10), Vector2(6, 6)), UiStyle.SHADOW)
		draw_rect(Rect2(at + Vector2(-9, -9), Vector2(4, 4)), UiStyle.GREEN)


## A square marker with a letter or number on it.
func _draw_sign(at: Vector2, col: Color, mark: String, lit: bool) -> void:
	var r := Rect2(at - Vector2(ICON, ICON), Vector2(ICON * 2 + 1, ICON * 2 + 1))
	draw_rect(Rect2(r.position + Vector2(1, 2), r.size), UiStyle.SHADOW)
	draw_rect(r.grow(1), UiStyle.LIGHT if lit else UiStyle.SHADOW)
	draw_rect(r, col)
	draw_rect(Rect2(r.position + Vector2(0, r.size.y - 2), Vector2(r.size.x, 2)), GamePalette.snap(col.darkened(0.45)))
	UiStyle.text_centered(self, Rect2(r.position + Vector2(1, 0), r.size), r.position.y + 1, mark, UiStyle.SHADOW, false)


func _draw_icon(at: Vector2, rows: Array, col: Color, lit: bool) -> void:
	var p := at - Vector2(4, 4)
	for off in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(1, 1)]:
		_pixels(p + off, rows, UiStyle.ACCENT if lit else UiStyle.SHADOW)
	_pixels(p, rows, col)


func _pixels(p: Vector2, rows: Array, col: Color) -> void:
	for y in rows.size():
		for x in String(rows[y]).length():
			if rows[y][x] == "#":
				draw_rect(Rect2(p + Vector2(x, y), Vector2.ONE), col)


func _draw_faces(ids: Array, top: Vector2) -> void:
	var x := roundf(top.x - (FACE + (ids.size() - 1) * FACE_STEP) / 2.0)
	for id: String in ids:
		_draw_face(id, Vector2(x, top.y))
		x += FACE_STEP


func _draw_face(id: String, p: Vector2) -> void:
	var r := Rect2(p, Vector2(FACE, FACE))
	draw_rect(r.grow(1), UiStyle.SHADOW)
	if KnowledgeQueries.is_identified(Game.ctx.state.section(&"knowledge"), id):
		draw_texture_rect_region(BoardScreen.suspect_photo(id), r, PortraitGenerator.crop(FACE))
	else:
		draw_rect(r, GamePalette.snap(Color("2a2f45")))
		UiStyle.text_centered(self, r, r.position.y + 10, "?", UiStyle.TEXT_DIM, false)
	if status(Game.ctx, id) != "":
		draw_rect(r, Color(UiStyle.BG, 0.6))


## Why someone isn't on their corner any more, in a word, or "".
static func status(ctx: GameContext, id: String) -> String:
	if ctx.state.section(&"knowledge").incidents.any(func(i): return i.kind == "murder" and i.victim == id):
		return "DEAD"
	if ctx.state.section(&"jobs").get("custody", {}).has(id):
		return "HELD"
	return "JAILED" if ChargeRules.record(ctx, id).get("outcome", "") == "jailed" else ""


## Whose colour is whose, for the gangs seen on the map, and the zoom.
func _draw_key() -> void:
	var gangs: Array = []
	for name: String in _spots:
		if _spots[name].place != "" and not _spots[name].gang in gangs:
			gangs.append(_spots[name].gang)
	gangs.sort_custom(func(a, b): return [a == "", gang_name(Game.ctx, a)] < [b == "", gang_name(Game.ctx, b)])
	var x := 3.0
	for gang: String in gangs:
		var s := gang_name(Game.ctx, gang)
		var r := Rect2(x, 3, UiStyle.text_width(s) + 17, UiStyle.CAP + 4)
		draw_rect(r, UiStyle.BG)
		UiStyle.frame(self, r, UiStyle.EDGE)
		draw_rect(Rect2(x + 3, 6, 7, 7), _gang_colour(gang))
		UiStyle.text(self, Vector2(x + 13, 5), s, UiStyle.TEXT, false)
		x = r.end.x + 3
	var z := "ZOOM %d%%  Z/X/WHEEL" % zoom_level()
	var tag := Rect2(size.x - UiStyle.text_width(z) - 9, 3, UiStyle.text_width(z) + 6, UiStyle.CAP + 4)
	draw_rect(tag, UiStyle.BG)
	UiStyle.frame(self, tag, UiStyle.EDGE)
	UiStyle.text(self, tag.position + Vector2(3, 2), z, UiStyle.TEXT_DIM, false)


# ---------------------------------------------------------------- the card

func _draw_card(spot: Dictionary) -> void:
	var ctx := Game.ctx
	var k: Dictionary = ctx.state.section(&"knowledge")
	var people: Array = spot.crew + spot.homes.filter(func(p): return not p in spot.crew)
	var over: Array = spot.murders.duplicate()
	over.reverse()
	var todo := jobs(ctx, spot)
	var lines := UiStyle.wrap_lines(String(spot.name).to_upper(), CARD_W - 26, 2)
	var under := chain(ctx, spot.place) if spot.kind == "corner" else {}
	var shown := mini(people.size(), CARD_CREW)
	var murders := mini(over.size(), CARD_MURDERS)
	var h := 8 + lines.size() * 11 + 13 + (12 if not under.is_empty() else 0) + ceili(shown / 2.0) * (FACE + 4) \
		+ (12 if people.size() > shown else 0) + murders * 12 + ceili(todo.size() / 3.0) * 16 + (26 if not todo.is_empty() else 0)
	var at := to_view(spot.at)
	var left := at.x > size.x / 2.0
	_card = Rect2(4 if left else int(size.x) - CARD_W - 4, 20, CARD_W, mini(h, int(_view().y) - 22))
	draw_rect(Rect2(_card.position + Vector2(2, 2), _card.size), UiStyle.SHADOW)
	draw_rect(_card, UiStyle.PANEL)
	UiStyle.frame(self, _card, UiStyle.ACCENT)
	var x := _card.position.x + 6
	var y := _card.position.y + 5
	var end := _card.end.x - 6
	var close := Rect2(_card.end.x - 15, _card.position.y + 3, 12, 12)
	UiStyle.text_centered(self, close, close.position.y + 1, "X", UiStyle.ACCENT if close.has_point(_mouse) else UiStyle.TEXT_DIM, false)
	_hits.append({"rect": close, "kind": "close"})
	for line in lines:
		if spot.place != "":
			_link(Vector2(x, y), line, end - 12 - x, "locations", spot.place, UiStyle.TEXT)
		else:
			UiStyle.text(self, Vector2(x, y), line, UiStyle.TEXT, false)
		y += 11
	y += 1
	var kind := "HOME"
	if spot.place != "":
		kind = "%s: %s" % [FilesScreen.place_kind(k.places[spot.place]).to_upper(), gang_name(ctx, spot.gang)]
	elif spot.kind == "murder":
		kind = "NOT ONE OF OUR PLACES YET"
	UiStyle.text(self, Vector2(x, y), UiStyle.fit_px(kind, end - x), _gang_colour(spot.gang), false)
	y += 12
	if not under.is_empty():
		var tier: String = under.keys()[-1] if not under.has("lieutenant") else "lieutenant"
		var label := "UNDER "
		UiStyle.text(self, Vector2(x, y), label, UiStyle.TEXT_DIM, false)
		_link(Vector2(x + UiStyle.text_width(label) + 3, y), KnowledgeQueries.display_name(k, under[tier]).to_upper(),
			end - x - UiStyle.text_width(label) - 3, "suspects", under[tier], UiStyle.TEXT)
		y += 12
	var w := floorf((end - x) / 2.0)
	for i in shown:
		_draw_member(people[i], Vector2(x + (i % 2) * w, y + (i / 2) * (FACE + 4)), w, spot)
	y += ceili(shown / 2.0) * (FACE + 4)
	if people.size() > shown:
		UiStyle.text(self, Vector2(x, y), "AND %d MORE, IN THE FILES" % (people.size() - shown), UiStyle.TEXT_DIM, false)
		y += 12
	for i in murders:
		var c: Dictionary = over[i]
		var key := KnowledgeQueries.crime_key(k, c)
		var report: bool = not SceneQueries.report(ctx, String(c.id)).is_empty()
		var more := " (+%d)" % (over.size() - murders) if i == murders - 1 and over.size() > murders else ""
		_link(Vector2(x, y), "WK%d MURDER: %s%s" % [int(c.week), String(c.victim_name).to_upper(), more], end - x,
			"scene" if report else "crimes", key, UiStyle.RED)
		y += 12
	if todo.is_empty():
		return
	y += 2
	var bw := floorf((end - x - 6) / 3.0)
	for i in todo.size():
		_job_button(Rect2(x + (i % 3) * (bw + 3), y + (i / 3) * 16, bw, 13), todo[i])
	y += ceili(todo.size() / 3.0) * 16
	var said := _note if _note != "" else (_hint if _hint != "" else "A press fills the next free shift space")
	for line in UiStyle.wrap_lines(said.to_upper(), int(end - x), 2):
		UiStyle.text(self, Vector2(x, y), line, UiStyle.TEXT if said in [_note, _hint] else UiStyle.TEXT_DIM, false)
		y += 11


## Someone at a spot: their face, name and what they do. Click for their file.
func _draw_member(id: String, p: Vector2, w: float, spot: Dictionary) -> void:
	var k: Dictionary = Game.ctx.state.section(&"knowledge")
	_draw_face(id, p + Vector2(1, 1))
	var x := p.x + FACE + 4
	var room := w - FACE - 6
	var name := KnowledgeQueries.display_name(k, id).to_upper()
	if UiStyle.text_width(name) > room and name.contains(" ") and not name.begins_with("UNKNOWN"):
		name = "%s. %s" % [name.left(1), name.get_slice(" ", name.count(" "))]
	var gone := status(Game.ctx, id)
	var role := KnowledgeQueries.fact(k, id, "role").get_slice(" at ", 0)   # the card says where
	role = String(SHORT_ROLES.get(role, role)).to_upper()
	if id in spot.homes and not id in spot.crew:
		role = "LIVES HERE"
	_link(Vector2(x, p.y + 4), name, room, "suspects", id, UiStyle.TEXT)
	UiStyle.text(self, Vector2(x, p.y + 16), UiStyle.fit_px(gone if gone != "" else role, room), UiStyle.RED if gone != "" else UiStyle.TEXT_DIM, false)
	_hits.append({"rect": Rect2(p, Vector2(FACE + 2, FACE + 2)), "kind": "file", "tab": "suspects", "id": id})


## Underlined text that opens a file.
func _link(p: Vector2, s: String, room: float, tab: String, id: String, col: Color) -> void:
	s = UiStyle.fit_px(s, room)
	var r := Rect2(p - Vector2(0, 1), Vector2(UiStyle.text_width(s), UiStyle.CAP + 3))
	var ink := UiStyle.ACCENT if r.has_point(_mouse) else col
	UiStyle.text(self, p, s, ink, false)
	draw_rect(Rect2(p.x, r.end.y - 1, r.size.x, 1), Color(ink, 0.5))
	_hits.append({"rect": r, "kind": "file", "tab": tab, "id": id})


func _job_button(r: Rect2, j: Dictionary) -> void:
	var on: bool = not j.planned.is_empty()
	var hot := r.has_point(_mouse)
	var col := UiStyle.GREEN if on else (UiStyle.TEXT if j.reason == "" else UiStyle.TEXT_FAINT)
	draw_rect(r, col if on else (UiStyle.PANEL_HI if hot else UiStyle.BG))
	UiStyle.frame(self, r, col)
	UiStyle.text_centered(self, r, r.position.y + 2, UiStyle.fit_px(j.short, r.size.x - 2), UiStyle.SHADOW if on else col, false)
	_hits.append({"rect": r, "kind": "job", "id": j.id, "target": j.target})
	if hot:
		_hint = FilesScreen.job_hint(Game.ctx, j)


## The bar along the bottom: what's under the mouse, and the kinds to show.
func _draw_bar() -> void:
	var bar := Rect2(0, _view().y, size.x, BoardScreen.BAR_H)
	draw_rect(bar, UiStyle.BG)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x, 1)), UiStyle.EDGE)
	var x := bar.end.x - 4
	var kinds := KINDS.keys()
	kinds.reverse()
	for kind: String in kinds:
		var on := not _hidden.has(kind)
		var r := Rect2(x - UiStyle.text_width(KINDS[kind]) - 10, bar.position.y + 1, UiStyle.text_width(KINDS[kind]) + 10, bar.size.y - 1)
		var hot := r.has_point(_mouse)
		var box := Rect2(r.position + Vector2(0, 3), Vector2(6, 6))
		UiStyle.frame(self, box, UiStyle.TEXT_DIM)
		if on:
			draw_rect(box.grow(-2), UiStyle.ACCENT)
		UiStyle.text(self, r.position + Vector2(9, 2), KINDS[kind], UiStyle.ACCENT if hot else (UiStyle.TEXT if on else UiStyle.TEXT_DIM), false)
		_hits.append({"rect": r, "kind": "show", "id": kind})
		x = r.position.x - 7
	UiStyle.text(self, bar.position + Vector2(4, 3), UiStyle.fit_px(_hover_line() if _hover != "" else HINT, x - 8), UiStyle.TEXT_DIM, false)


func _hover_line() -> String:
	var k: Dictionary = Game.ctx.state.section(&"knowledge")
	var spot: Dictionary = _spots[_hover]
	var parts: Array[String] = [String(spot.name).to_upper()]
	if spot.place != "":
		parts.append(gang_name(Game.ctx, spot.gang))
	for c: Dictionary in spot.murders:
		parts.append("%s KILLED WK%d" % [String(c.victim_name).to_upper(), int(c.week)])
	var names: Array = (spot.homes if spot.place == "" else spot.crew).map(func(p): return KnowledgeQueries.display_name(k, p).to_upper())
	if not names.is_empty():
		parts.append(", ".join(names))
	return "  ".join(parts)
