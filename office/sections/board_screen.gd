class_name BoardScreen
extends CloseupScreen
## The cork board close-up. Every person the player knows about is pinned as
## a card: a photo once the unit has one (a blank card until then), their real
## name and street name when known. The player ties red string from pin to
## pin, cuts it with a right-click, and drags cards around. Strings and card
## positions live in the board module (BoardCommands); everything shown comes
## from the knowledge section, never the sim's truth.

const CARD := Vector2(74, 78)
const PHOTO := 48
const PHOTO_SRC := Rect2(24, 16, 48, 48)  # face crop of a 96x96 portrait
const PIN_GRAB := 5.0
const STRING_GRAB := 3.0
const HINT := "DRAG A PIN TO ANOTHER PIN TO TIE STRING. RIGHT-CLICK STRING TO CUT"

var _cork: Texture2D
var _cards: Dictionary = {}  # person id -> Rect2 on screen, rebuilt each draw
var _hover_card := ""
var _hover_link: Array = []
var _drag_card := ""
var _drag_offset := Vector2.ZERO
var _string_from := ""
var _mouse := Vector2.ZERO


func _ready() -> void:
	super()
	title = "CORK BOARD"
	mouse_filter = Control.MOUSE_FILTER_STOP
	refresh()


func refresh() -> void:
	placeholder = ""
	subtitle = ""
	if not _available():
		placeholder = "Board or knowledge module is switched off."
	else:
		var gang: String = _knowledge().get("gang_name", "")
		subtitle = "TARGET: " + (gang.to_upper() if gang != "" else "UNKNOWN GANG")
	queue_redraw()


func _available() -> bool:
	return Game.ctx.has_module(&"board") and Game.ctx.has_module(&"knowledge")


func _knowledge() -> Dictionary:
	return Game.ctx.state.section(&"knowledge")


## The cork area: the panel inside the frame, below the title bar.
func board_rect() -> Rect2:
	return Rect2(9, 26, size.x - 18, size.y - 33)


## Card rects for everyone on the board, from saved positions or a default grid.
func layout() -> Dictionary:
	var out := {}
	var area := board_rect()
	var ids: Array = _knowledge().get("people", {}).keys()
	ids.sort()
	var step := CARD.x + 14
	var cols := maxi(1, int((area.size.x - 8) / step))
	var slot := 0
	for id: String in ids:
		var p: Variant = BoardCommands.position(Game.ctx, id)
		var pos: Vector2
		if p == null:
			# staggered grid, so strings between neighbours don't overlap
			var row := slot / cols
			var col := slot % cols
			pos = area.position + Vector2(8 + col * step + (row % 2) * floorf(step / 2.0), 10 + row * 104 + (col % 2) * 26)
			slot += 1
		else:
			pos = area.position + p
		out[id] = Rect2(_clamp_card(pos), CARD)
	return out


func _clamp_card(pos: Vector2) -> Vector2:
	var area := board_rect()
	return Vector2(clampf(pos.x, area.position.x + 2, area.end.x - CARD.x - 3),
		clampf(pos.y, area.position.y + 4, area.end.y - CARD.y - 15)).round()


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

func _gui_input(event: InputEvent) -> void:
	if not _available():
		return
	if event is InputEventMouseMotion:
		_mouse = event.position
		if _drag_card != "":
			BoardCommands.move(Game.ctx, _drag_card, _clamp_card(_mouse - _drag_offset) - board_rect().position)
		_update_hover()
		queue_redraw()
	elif event is InputEventMouseButton:
		_mouse = event.position
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_press(event.position)
		elif event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_release(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_update_hover()
			if not _hover_link.is_empty():
				BoardCommands.remove_link(Game.ctx, _hover_link[0], _hover_link[1])
				_hover_link = []
		queue_redraw()


func _card_at(p: Vector2) -> String:
	var cards := layout()
	var ids := cards.keys()
	for i in range(ids.size() - 1, -1, -1):  # topmost first
		if (cards[ids[i]] as Rect2).has_point(p):
			return ids[i]
	return ""


func _press(p: Vector2) -> void:
	var id := _card_at(p)
	if id == "":
		return
	var card: Rect2 = layout()[id]
	if p.distance_to(pin_point(card)) <= PIN_GRAB:
		_string_from = id
	else:
		_drag_card = id
		_drag_offset = p - card.position


func _release(p: Vector2) -> void:
	if _string_from != "":
		var to := _card_at(p)
		if to != "":
			BoardCommands.add_link(Game.ctx, _string_from, to)
	_string_from = ""
	_drag_card = ""
	_update_hover()


func _update_hover() -> void:
	_hover_card = _card_at(_mouse)
	_hover_link = []
	if _hover_card != "" or _drag_card != "" or _string_from != "":
		return
	var cards := layout()
	for link: Array in BoardCommands.links(Game.ctx):
		if cards.has(link[0]) and cards.has(link[1]):
			if _near_polyline(_mouse, string_points(pin_point(cards[link[0]]), pin_point(cards[link[1]])), STRING_GRAB):
				_hover_link = link
				return


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	super()
	if not _available():
		return
	var area := board_rect()
	draw_texture(_cork_texture(area.size), area.position)
	_cards = layout()
	var k := _knowledge()
	# cards, the one being dragged last so it sits on top
	var order: Array = _cards.keys()
	if _drag_card != "":
		order.erase(_drag_card)
		order.append(_drag_card)
	for id: String in order:
		_draw_card(id, _cards[id], k)
	# strings over the cards, pin to pin
	for link: Array in BoardCommands.links(Game.ctx):
		if _cards.has(link[0]) and _cards.has(link[1]):
			_draw_string(pin_point(_cards[link[0]]), pin_point(_cards[link[1]]), link == _hover_link)
	if _string_from != "" and _cards.has(_string_from):
		_draw_string(pin_point(_cards[_string_from]), _mouse.round(), true)
	for id: String in order:
		_draw_pin(pin_point(_cards[id]), id == _string_from or (_hover_card == id and _mouse.distance_to(pin_point(_cards[id])) <= PIN_GRAB))
	_draw_info_bar(area, k)


func _draw_string(a: Vector2, b: Vector2, lit: bool) -> void:
	var pts := string_points(a, b)
	var shadow := PackedVector2Array()
	for p in pts:
		shadow.append(p + Vector2(1, 1))
	draw_polyline(shadow, GamePalette.snap(Color("2a0c10")), 1.0)
	draw_polyline(pts, UiStyle.RED if lit else UiStyle.RED_DARK.lerp(UiStyle.RED, 0.55), 1.0)


func _draw_pin(p: Vector2, lit: bool) -> void:
	draw_rect(Rect2(p + Vector2(-1, 0), Vector2(4, 4)), UiStyle.SHADOW)
	draw_rect(Rect2(p + Vector2(-2, -2), Vector2(5, 5)), UiStyle.RED_DARK)
	draw_rect(Rect2(p + Vector2(-2, -2), Vector2(4, 4)), UiStyle.AMBER if lit else UiStyle.RED)
	draw_rect(Rect2(p + Vector2(-1, -1), Vector2(1, 1)), UiStyle.LIGHT)


func _draw_card(id: String, r: Rect2, k: Dictionary) -> void:
	var paper := GamePalette.snap(Color("e8e2cc"))
	var paper_dark := GamePalette.snap(Color("b9ae8c"))
	var ink := GamePalette.snap(Color("1a1a2a"))
	draw_rect(Rect2(r.position + Vector2(2, 2), r.size), GamePalette.snap(Color("2a1608")))
	draw_rect(r, paper)
	draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1), Vector2(r.size.x, 1)), paper_dark)
	draw_rect(Rect2(r.position + Vector2(r.size.x - 1, 0), Vector2(1, r.size.y)), paper_dark)
	var photo := Rect2(r.position + Vector2(floorf((r.size.x - PHOTO) / 2.0), 8), Vector2(PHOTO, PHOTO))
	if KnowledgeQueries.is_identified(k, id):
		draw_texture_rect_region(PortraitGenerator.texture(photo_seed(id), "suspect"), photo, PHOTO_SRC)
	else:
		_draw_no_photo(photo)
	UiStyle.frame(self, photo.grow(1), paper_dark)
	var lines := card_lines(k, id)
	var y := photo.end.y + 3
	for i in lines.size():
		UiStyle.text_centered(self, r, y, lines[i], ink if i == 0 else GamePalette.snap(Color("6a2a2a")), false)
		y += 9
	if id == _hover_card and _drag_card == "" and _string_from == "":
		UiStyle.frame(self, r.grow(1), UiStyle.ACCENT)


func _draw_no_photo(r: Rect2) -> void:
	var bg := GamePalette.snap(Color("2a2f45"))
	var fg := GamePalette.snap(Color("3c4260"))
	draw_rect(r, bg)
	var c := r.position + Vector2(r.size.x / 2.0, 0)
	draw_circle(c + Vector2(0, 19), 8, fg)
	draw_rect(Rect2(c + Vector2(-14, 30), Vector2(28, 18)), fg)
	draw_circle(c + Vector2(0, 34), 13, fg)
	UiStyle.text_centered(self, r, r.position.y + 2, "NO PHOTO", UiStyle.TEXT_DIM, false)


## Portrait seed for a person: stable for the same id.
static func photo_seed(person_id: String) -> int:
	return abs(hash(person_id)) % 1000000


## The two lines under the photo: real name (or UNKNOWN), then street name.
static func card_lines(k: Dictionary, person_id: String) -> Array[String]:
	var name := KnowledgeQueries.fact(k, person_id, "name").to_upper()
	var alias := KnowledgeQueries.fact(k, person_id, "street_name").to_upper()
	var out: Array[String] = []
	out.append(_fit(name) if name != "" else "UNKNOWN")
	if alias != "":
		out.append("\"%s\"" % _fit(alias, 10))
	return out


static func _fit(s: String, chars: int = 12) -> String:
	if s.length() <= chars:
		return s
	var parts := s.split(" ", false)
	if parts.size() > 1:
		s = "%s. %s" % [parts[0].left(1), parts[-1]]
		if s.length() <= chars:
			return s
	return s.left(chars - 1) + "."


func _draw_info_bar(area: Rect2, k: Dictionary) -> void:
	var bar := Rect2(area.position.x, area.end.y - 12, area.size.x, 12)
	draw_rect(bar, UiStyle.BG)
	var msg := HINT
	if _hover_card != "" and _string_from == "":
		var parts: Array[String] = []
		for info_class in ["name", "street_name", "role", "phone", "home", "car"]:
			var v := KnowledgeQueries.fact(k, _hover_card, info_class)
			if v != "":
				parts.append("%s %s" % [info_class.replace("_", " ").to_upper(), v.to_upper()])
		var ev: int = k.people[_hover_card].get("evidence", []).size()
		parts.append("EVIDENCE %d" % ev)
		msg = "  ".join(parts)
	elif not _hover_link.is_empty():
		msg = "RIGHT-CLICK TO CUT THIS STRING"
	elif _knowledge().get("people", {}).is_empty():
		msg = "NOBODY ON THE BOARD YET"
	UiStyle.text(self, bar.position + Vector2(4, 2), msg.left(int((bar.size.x - 8) / 6)), UiStyle.TEXT_DIM)


func _cork_texture(sz: Vector2) -> Texture2D:
	if _cork and Vector2(_cork.get_size()) == sz:
		return _cork
	var w := int(sz.x)
	var h := int(sz.y)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var tones := [Color("6e4424"), Color("8a5a32"), Color("9c6a3c"), Color("b07c48"), Color("5a3418")]
	for y in h:
		for x in w:
			var n := rng.randf()
			var c: Color = tones[1]
			if n < 0.10: c = tones[4]
			elif n < 0.30: c = tones[0]
			elif n < 0.72: c = tones[1]
			elif n < 0.93: c = tones[2]
			else: c = tones[3]
			# darker toward the edges, as if lit from the room
			var edge := minf(minf(x, w - 1 - x), minf(y, h - 1 - y))
			if edge < 3:
				c = c.darkened(0.35)
			img.set_pixel(x, y, c)
	# wooden frame
	var wood := Color("3a2414")
	var wood_hi := Color("5e3c22")
	for x in w:
		for t in 3:
			img.set_pixel(x, t, wood if t > 0 else wood_hi)
			img.set_pixel(x, h - 1 - t, wood)
	for y in h:
		for t in 3:
			img.set_pixel(t, y, wood if t > 0 else wood_hi)
			img.set_pixel(w - 1 - t, y, wood)
	GamePalette.snap_image(img)
	_cork = ImageTexture.create_from_image(img)
	return _cork
