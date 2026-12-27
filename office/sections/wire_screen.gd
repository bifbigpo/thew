class_name WireScreen
extends CloseupScreen
## The wire room close-up: a computer screen. Intercepted calls are listed on
## the left (day, time, an arrow for made or taken, other number, length; a
## dot for unread; TEXT instead of a length for text messages). Naming a voice names it on every call it's heard on. The chosen
## call's transcript is on the right, with each voice's description. Coded
## words are highlighted: click one to pick what it means from a list, and the
## pick is written over the word like a handwritten note. Click WHO? beside a
## voice to pick which suspect it is. Click a line anywhere else to tag it as a
## clue to someone's role (RolesCommands). Nothing says whether a pick is right.
## With no tap running or granted and no calls yet, the screen explains how
## to get a wiretap instead (HOW_TO).
## Reads the wiretap section; changes go through WiretapCommands.

const DAYS := ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]
const CH := UiStyle.MONO_W   # every character of Wiretap Mono is this wide
const LIST_W := 168
const LIST_ROW := 13
const LINE_H := 25            # transcript row: a note above, the words below

## Shown when the unit has no tap: how to get one (Liam, 2026-12-19).
const HOW_TO: Array[String] = [
	"HOW TO GET A WIRETAP",
	"",
	"1. GET THE SUSPECT'S PHONE NUMBER: MAKE A BUY, ARREST THEM AND TAKE THEIR PHONE, OR SUBPOENA ANOTHER SUSPECT'S PHONE RECORDS.",
	"2. BUILD PROBABLE CAUSE ON THEM. AT 5 POINTS THE DA BACKS A TAP. AT 4 IT'S A COIN TOSS.",
	"3. ON THE STAFF SCREEN, GIVE AN OFFICER \"WRITE A WIRETAP AFFIDAVIT\" ON THE SUSPECT. THE PAPERWORK TAKES THE WEEK.",
	"4. A JUDGE SETS HOW LONG IT RUNS: 4 WEEKS, +1 FOR EACH POINT OVER 5. AMBITIOUS JUDGES GIVE MORE, CIVIL RIGHTS JUDGES LESS.",
	"5. ONCE IT'S LIVE, PUT AN OFFICER ON \"MONITOR THE WIRE\" EVERY WEEK, OR NOBODY HEARS THE CALLS. EACH LINE COSTS $%d A WEEK.",
]

var _selected := ""
var _list_scroll := 0
var _text_scroll := 0
var _hits: Array[Dictionary] = []   # clickable areas found while drawing
var _popup: Dictionary = {}         # {rect, title, options, pick Callable}
var _hover := Vector2(-1, -1)


func _ready() -> void:
	super()
	title = "WIRE ROOM"
	mouse_filter = Control.MOUSE_FILTER_STOP
	refresh()


func refresh() -> void:
	placeholder = ""
	if not Game.ctx.has_module(&"wiretap"):
		placeholder = "Wiretap module is switched off."
	elif _selected == "" or WiretapQueries.intercept(_wire(), _selected).is_empty():
		var list := _intercepts()
		_selected = list[0].id if not list.is_empty() else ""
		_text_scroll = 0
	queue_redraw()


func _wire() -> Dictionary:
	return Game.ctx.state.section(&"wiretap")


## Newest first.
func _intercepts() -> Array:
	var list: Array = _wire().get("intercepts", []).duplicate()
	list.sort_custom(func(a, b): return [a.week, a.day, a.minute] > [b.week, b.day, b.minute])
	return list


## The computer's screen, inside the monitor.
func screen_rect() -> Rect2:
	return Rect2(30, 18, size.x - 60, size.y - 44)


# ---------------------------------------------------------------- text

## A transcript line without the [ ] marks, and where each coded phrase sits.
## Returns {text, spans [{from, to, phrase}]}.
static func parse_line(text: String, phrase_ids: Array) -> Dictionary:
	var out := ""
	var spans: Array = []
	var i := 0
	var n := 0
	while i < text.length():
		var open := text.find("[", i)
		if open < 0:
			out += text.substr(i)
			break
		var close := text.find("]", open)
		if close < 0:
			out += text.substr(i)
			break
		out += text.substr(i, open - i)
		var word := text.substr(open + 1, close - open - 1)
		spans.append({"from": out.length(), "to": out.length() + word.length(),
			"phrase": phrase_ids[n] if n < phrase_ids.size() else ""})
		out += word
		n += 1
		i = close + 1
	return {"text": out, "spans": spans}


## Word-wraps to chars per row. Returns [{start, text}] with start offsets
## into the original string, so highlights can follow the words.
static func wrap_text(text: String, chars: int) -> Array:
	var rows: Array = []
	var start := 0
	while start < text.length():
		while start < text.length() and text[start] == " ":
			start += 1
		if start >= text.length():
			break
		var end := mini(start + chars, text.length())
		if end < text.length():
			var space := text.rfind(" ", end)
			if space > start:
				end = space
		rows.append({"start": start, "text": text.substr(start, end - start)})
		start = end
	return rows


static func clock(minute: int) -> String:
	return "%02d:%02d" % [(minute / 60) % 24, minute % 60]


static func is_text(c: Dictionary) -> bool:
	return c.get("medium", "call") == "text"


static func length_text(seconds: int) -> String:
	return "%d:%02d" % [seconds / 60, seconds % 60]


func _name(person_id: String) -> String:
	if person_id == "":
		return "WHO?"
	return KnowledgeQueries.display_name(Game.ctx.state.section(&"knowledge"), person_id).to_upper()


# ---------------------------------------------------------------- input

func _gui_input(event: InputEvent) -> void:
	if not Game.ctx.has_module(&"wiretap"):
		return
	if event is InputEventMouseMotion:
		_hover = event.position
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		var p: Vector2 = event.position
		var s := screen_rect()
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var d := -1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1
				if p.x < s.position.x + LIST_W + 6:
					_list_scroll = clampi(_list_scroll + d, 0, maxi(0, _intercepts().size() - 4))
				else:
					_text_scroll = maxi(0, _text_scroll + d * LINE_H)
			MOUSE_BUTTON_LEFT:
				_click(p)
			MOUSE_BUTTON_RIGHT:
				_popup = {}
		queue_redraw()


func _click(p: Vector2) -> void:
	if not _popup.is_empty():
		var r: Rect2 = _popup.rect
		var popup := _popup
		_popup = {}   # first, so a pick can open the next list
		if r.has_point(p):
			var i := popup_index(popup, p)
			if i >= 0 and i < popup.options.size():
				popup.pick.call(i)
		return
	for h in _hits:
		if (h.rect as Rect2).has_point(p):
			_act(h)
			return


func _act(h: Dictionary) -> void:
	var ctx := Game.ctx
	match h.kind:
		"call":
			_selected = h.id
			_text_scroll = 0
			WiretapCommands.mark_read(ctx, h.id)
		"phrase":
			var phrase: Dictionary = h.phrase
			var intercept_id: String = _selected
			_open_popup(h.rect, "WHAT DOES \"%s\" MEAN?" % String(phrase.text).to_upper(), phrase.options,
				func(i: int): WiretapCommands.decode(ctx, intercept_id, phrase.id, i))
		"voice":
			var people := _known_people()
			var names: Array = ["UNKNOWN"]
			for id in people:
				names.append(_name(id))
			var intercept_id: String = _selected
			var side: String = h.side
			_open_popup(h.rect, "WHO IS VOICE %s?" % side.to_upper(), names,
				func(i: int): WiretapCommands.attribute(ctx, intercept_id, side, "" if i == 0 else people[i - 1]))
		"line":
			_open_tag(h.rect, h.line)


## Tagging a line as a role clue: who it is about, then what role it points to.
func _open_tag(anchor: Rect2, line: int) -> void:
	var ctx := Game.ctx
	var intercept_id := _selected
	var subjects := tag_subjects(ctx, WiretapQueries.intercept(_wire(), intercept_id), line)
	_open_popup(anchor, "ROLE CLUE ABOUT WHO?", subjects.map(func(s): return s.label), func(i: int):
		var s: Dictionary = subjects[i]
		if s.has("side"):   # a voice with no name: name it first
			_act({"kind": "voice", "side": s.side, "rect": anchor})
			return
		if s.has("remove"):
			RolesCommands.untag(ctx, intercept_id, line, s.remove)
			return
		var roles: Array = RolesRules.data().roles
		_open_popup(anchor, "WHAT DOES IT MAKE %s?" % s.label.to_upper(), roles.map(func(r): return r.name),
			func(n: int): RolesCommands.tag(ctx, intercept_id, line, s.id, roles[n].id)))


## Who a line can be tagged to: names said in the line, the rest said on the
## call, then the two voices, speaker first. Each {id, label}, or {side, label}
## for a voice nobody has named, or {remove, label} to take a tag off.
static func tag_subjects(ctx: GameContext, c: Dictionary, line: int) -> Array:
	var out: Array = []
	var seen := {}
	var text := String(c.lines[line].text)
	var names: Array = c.get("names", []).duplicate()
	names.sort_custom(func(a, b): return text.contains(a) and not text.contains(b))
	var ids: Array = names.map(func(n): return RolesQueries.resolve(ctx, RolesQueries.subject_for_name(ctx, n)))
	for i in ids.size():
		if not seen.has(ids[i]):
			seen[ids[i]] = true
			out.append({"id": ids[i], "label": names[i]})
	var speaker := String(c.lines[line].speaker)
	for side: String in [speaker, "b" if speaker == "a" else "a"]:
		var who := String(c.attributed.get(side, ""))
		if relative_voice(ctx, c, side) != "":
			continue
		if who == "":
			out.append({"side": side, "label": "Voice %s (name them first)" % side.to_upper()})
		elif not seen.has(who):
			seen[who] = true
			out.append({"id": who, "label": "Voice %s: %s" % [side.to_upper(), RolesQueries.subject_name(ctx, who)]})
	for clue: Dictionary in RolesQueries.clues_on_line(ctx, c.id, line):
		out.append({"remove": clue.subject, "label": "Take off: %s" % _clue_text(ctx, clue)})
	return out


## "Smoke's mother" when that side of the call is family the unit has found, or "".
static func relative_voice(ctx: GameContext, c: Dictionary, side: String) -> String:
	return FamilyQueries.voice(ctx, String(c.get("speakers", {}).get(side, ""))) if ctx.has_module(&"families") else ""


## Whether a business call counts as evidence, and what it still needs. "" for
## small talk. Never says whether the player's reading is right.
static func evidence_line(ctx: GameContext, c: Dictionary) -> String:
	if not c.get("pertinent", false):
		return ""
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	var against := WiretapEvidence.sides(c).map(func(s): return KnowledgeQueries.display_name(knowledge, c.attributed[s]).to_upper())
	if not against.is_empty():
		return "EVIDENCE AGAINST " + " AND ".join(against)
	if ["a", "b"].any(func(s): return c.attributed[s] != "" and WiretapEvidence.is_thrown_out(c, s)):
		return "THE DA THREW THIS OUT. SOMETHING DOESN'T ADD UP"
	var needs: Array[String] = []
	var words := WiretapEvidence.undecoded(c)
	if words > 0:
		needs.append("DECODE %d WORD%s" % [words, "" if words == 1 else "S"])
	if c.attributed.a == "" and c.attributed.b == "":
		needs.append("NAME A VOICE")
	return "NOT EVIDENCE YET: " + (", ".join(needs) if not needs.is_empty() else "OPEN IT FROM THE LIST")


static func _clue_text(ctx: GameContext, clue: Dictionary) -> String:
	return "%s = %s" % [RolesQueries.subject_name(ctx, RolesQueries.resolve(ctx, clue.subject)), RolesRules.role_name(clue.role)]


func _known_people() -> Array:
	var k: Dictionary = Game.ctx.state.section(&"knowledge")
	var ids: Array = k.get("people", {}).keys()
	ids.sort_custom(func(a, b): return _name(a) < _name(b))
	return ids


func _open_popup(anchor: Rect2, heading: String, options: Array, pick: Callable) -> void:
	var w := _tw(heading) + 12
	for o in options:
		w = maxi(w, _tw(String(o).to_upper()) + 16)
	_popup = popup_layout(screen_rect(), anchor, w, options.size())
	_popup.merge({"title": heading, "options": options, "pick": pick})


## Where a list of n options goes: {rect, rows, col_w}. Under the anchor, or
## above it, but always inside the screen; a list too long for one column is
## split into side-by-side columns.
static func popup_layout(s: Rect2, anchor: Rect2, w: int, n: int) -> Dictionary:
	var fit := maxi(1, int((s.size.y - 4 - 18) / POPUP_ROW))
	var cols := maxi(1, ceili(float(n) / fit))
	var rows := ceili(float(n) / cols)
	var col_w := mini(w, int(s.size.x - 4) / cols)
	var sz := Vector2(col_w * cols, 18 + rows * POPUP_ROW)
	var pos := Vector2(anchor.position.x, anchor.end.y + 2)
	if pos.y + sz.y > s.end.y - 2:
		pos.y = anchor.position.y - sz.y - 2
		if pos.y < s.position.y + 2:   # no room above either
			pos.y = s.end.y - 2 - sz.y
	pos.x = clampf(pos.x, s.position.x + 2, s.end.x - sz.x - 2)
	return {"rect": Rect2(pos.round(), sz), "rows": rows, "col_w": col_w}


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	_hits.clear()
	_draw_monitor()
	if placeholder != "":
		UiStyle.text_centered(self, screen_rect(), screen_rect().get_center().y - 4, placeholder, UiStyle.TEXT_DIM)
		return
	var s := screen_rect()
	_draw_header(s)
	var body := Rect2(s.position + Vector2(0, 15), s.size - Vector2(0, 30))
	if show_how_to(_wire()):
		_draw_how_to(body)
		return
	_draw_list(Rect2(body.position, Vector2(LIST_W, body.size.y)))
	var tx := Rect2(body.position + Vector2(LIST_W + 6, 0), Vector2(body.size.x - LIST_W - 6, body.size.y))
	_draw_transcript(tx)
	_draw_footer(s)
	if not _popup.is_empty():
		_draw_popup()


func _draw_monitor() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), GamePalette.snap(Color("07091c")))
	# desk edge
	draw_rect(Rect2(0, size.y - 10, size.x, 10), GamePalette.snap(Color("3a2414")))
	draw_rect(Rect2(0, size.y - 10, size.x, 1), GamePalette.snap(Color("5e3c22")))
	var bezel := Rect2(18, 6, size.x - 36, size.y - 18)
	var plastic := GamePalette.snap(Color("2e3448"))
	var plastic_hi := GamePalette.snap(Color("4a5470"))
	var plastic_lo := GamePalette.snap(Color("1a1e2c"))
	draw_rect(bezel, plastic)
	draw_rect(Rect2(bezel.position, Vector2(bezel.size.x, 1)), plastic_hi)
	draw_rect(Rect2(bezel.position, Vector2(1, bezel.size.y)), plastic_hi)
	draw_rect(Rect2(bezel.position + Vector2(0, bezel.size.y - 1), Vector2(bezel.size.x, 1)), plastic_lo)
	draw_rect(Rect2(bezel.position + Vector2(bezel.size.x - 1, 0), Vector2(1, bezel.size.y)), plastic_lo)
	var s := screen_rect()
	draw_rect(s.grow(2), plastic_lo)
	draw_rect(s, GamePalette.snap(Color("040c14")))
	var scan := GamePalette.snap(Color("07091c"))
	for y in range(int(s.position.y), int(s.end.y), 2):
		draw_rect(Rect2(s.position.x, y, s.size.x, 1), scan)
	# power light and maker's badge
	draw_rect(Rect2(bezel.end.x - 16, bezel.end.y - 7, 3, 2), UiStyle.GREEN)
	_t(Vector2(bezel.position.x + 8, bezel.end.y - 10), "INTERCEPT-9", plastic_hi, false)


func _draw_header(s: Rect2) -> void:
	var bar := Rect2(s.position, Vector2(s.size.x, 13))
	draw_rect(bar, UiStyle.PANEL_HI)
	var parts := tap_lines(Game.ctx)
	var line := "TAPS: " + (" | ".join(parts) if not parts.is_empty() else "NONE ACTIVE. SEE STAFF: WRITE A WIRETAP AFFIDAVIT")
	_t(bar.position + Vector2(4, 2), line.left(int((s.size.x - 90) / CH)), UiStyle.TEXT, false)
	var unread := "%d UNREAD" % WiretapQueries.unread_count(_wire())
	_t(Vector2(bar.end.x - 4 - _tw(unread), bar.position.y + 2), unread, UiStyle.AMBER, false)


## One header entry per tap not yet ended: who, which week of how many, and
## whether anyone is on it this week.
static func tap_lines(ctx: GameContext) -> Array[String]:
	var wire: Dictionary = ctx.state.section(&"wiretap")
	var week: int = ctx.state.week
	var out: Array[String] = []
	for phone: String in WiretapQueries.active_taps(wire):
		var t: Dictionary = wire.taps[phone]
		var label := String(t.get("label", "?")).to_upper()
		if int(t.started_week) > week:
			out.append("%s LIVE WK %d" % [label, int(t.started_week)])
			continue
		var text := "%s WK %d/%d" % [label, week - int(t.started_week) + 1, int(t.ends_week) - int(t.started_week) + 1]
		if not _monitor_planned(ctx, String(t.person)):
			text += " NOBODY ON IT"
		out.append(text)
	return out


static func _monitor_planned(ctx: GameContext, person_id: String) -> bool:
	if not ctx.has_module(&"staff"):
		return true
	for officer_id: String in ctx.state.section(&"staff").get("assignments", {}):
		for a: Dictionary in ctx.state.section(&"staff").assignments[officer_id]:
			if a.job == "monitor_wire" and a.get("target", "") == person_id:
				return true
	return false


## The how-to replaces the call list while the unit has no tap and no calls.
static func show_how_to(wire: Dictionary) -> bool:
	return WiretapQueries.active_taps(wire).is_empty() and wire.get("intercepts", []).is_empty()


func _draw_how_to(r: Rect2) -> void:
	draw_rect(r, UiStyle.BG)
	UiStyle.frame(self, r, UiStyle.EDGE)
	var chars := int((r.size.x - 16) / CH)
	var y := r.position.y + 6
	for i in HOW_TO.size():
		var text := HOW_TO[i]
		if text.contains("%d"):
			text = text % int(WiretapRules.data().weekly_cost)
		# A numbered step's later rows line up under its first word.
		var hang := 3 if i > 1 else 0
		var rows := wrap_text(text, chars - hang)
		for n in rows.size():
			var x := r.position.x + 8 + (hang * CH if n > 0 else 0)
			_t(Vector2(x, y), rows[n].text, UiStyle.ACCENT if i == 0 else UiStyle.TEXT, false)
			y += 11
		y += 3


func _draw_list(r: Rect2) -> void:
	draw_rect(r, UiStyle.BG)
	UiStyle.frame(self, r, UiStyle.EDGE)
	var list := _intercepts()
	if list.is_empty():
		_t(r.position + Vector2(5, 5), "NO CALLS YET", UiStyle.TEXT_DIM, false)
		return
	var y := r.position.y + 3
	var last_week := -1
	for i in range(_list_scroll, list.size()):
		var c: Dictionary = list[i]
		if int(c.week) != last_week:
			last_week = int(c.week)
			if y + LIST_ROW > r.end.y - 2:
				break
			_t(Vector2(r.position.x + 4, y + 1), "WEEK %d" % last_week, UiStyle.ACCENT, false)
			y += LIST_ROW
		if y + LIST_ROW > r.end.y - 2:
			break
		var row := Rect2(r.position.x + 1, y, r.size.x - 2, LIST_ROW)
		var sel: bool = c.id == _selected
		if sel:
			draw_rect(row, UiStyle.PANEL_HI)
		elif row.has_point(_hover):
			draw_rect(row, UiStyle.PANEL)
		if not c.get("read", false):
			draw_rect(Rect2(row.position + Vector2(3, 4), Vector2(3, 3)), UiStyle.AMBER)
		var col := UiStyle.TEXT if sel else UiStyle.TEXT_DIM
		var when := "%s %s " % [DAYS[clampi(int(c.day) - 1, 0, 6)], clock(int(c.minute))]
		_t(row.position + Vector2(9, 2), when, col, false)
		var ax := row.position.x + 9 + when.length() * CH
		_draw_arrow(Vector2(ax, row.position.y + 4), WiretapQueries.direction(c) == "out")
		_t(Vector2(ax + 2 * CH, row.position.y + 2), "%s %s" % [String(c.other_phone),
			"TEXT" if is_text(c) else length_text(int(c.get("duration_seconds", 0)))], col, false)
		_hits.append({"rect": row, "kind": "call", "id": c.id})
		y += LIST_ROW


func _draw_transcript(r: Rect2) -> void:
	draw_rect(r, UiStyle.BG)
	UiStyle.frame(self, r, UiStyle.EDGE)
	var c: Dictionary = WiretapQueries.intercept(_wire(), _selected) if _selected != "" else {}
	if c.is_empty():
		_t(r.position + Vector2(5, 5), "SELECT A CALL", UiStyle.TEXT_DIM, false)
		return
	var x := r.position.x + 5
	var y := r.position.y + 4
	var outgoing := WiretapQueries.direction(c) == "out"
	var texted := is_text(c)
	var head := "%s %s  %s %s  %s" % ["TEXT" if texted else "CALL", String(c.id).to_upper(), DAYS[clampi(int(c.day) - 1, 0, 6)],
		clock(int(c.minute)), "" if texted else length_text(int(c.get("duration_seconds", 0)))]
	_t(Vector2(x, y), head, UiStyle.ACCENT, false)
	var dir_text := "OUTGOING" if outgoing else "INCOMING"
	var dx := r.end.x - 6 - _tw(dir_text)
	_t(Vector2(dx, y), dir_text, UiStyle.AMBER, false)
	_draw_arrow(Vector2(dx - 2 * CH, y + 2), outgoing)
	y += 14
	var tap_label := ""
	var tap: Dictionary = _wire().get("taps", {}).get(c.tap_phone, {})
	if not tap.is_empty():
		tap_label = " (TAP ON %s)" % String(tap.get("label", "")).to_upper()
	var verb := "TEXTED" if texted else "CALLED"
	var who_called := ("A %s%s " + verb + " B %s") if outgoing else ("A %s%s WAS " + verb + " BY B %s")
	_t(Vector2(x, y), who_called % [c.tap_phone, tap_label, c.other_phone], UiStyle.TEXT_DIM, false)
	y += 15
	# voices
	for side in ["a", "b"]:
		var desc := String(c.get("voices", {}).get(side, "")).to_upper()
		var speaker := "PHONE %s: TEXT, NO VOICE" % side.to_upper() if texted else "VOICE %s: %s" % [side.to_upper(), desc]
		_t(Vector2(x, y), speaker, _voice_col(side), false)
		var family := relative_voice(Game.ctx, c, side)
		var who := family.to_upper() if family != "" else _name(String(c.get("attributed", {}).get(side, "")))
		var label := who
		var bx := r.end.x - 6 - _tw(label)
		var br := Rect2(bx - 2, y - 2, _tw(label) + 4, 13)
		draw_rect(br, UiStyle.PANEL_HI if br.has_point(_hover) else UiStyle.PANEL)
		_t(Vector2(bx, y), label, UiStyle.AMBER if who == "WHO?" else UiStyle.TEXT, false)
		if family == "":   # family names itself: nothing to pick
			_hits.append({"rect": br, "kind": "voice", "side": side})
		y += 14
	var standing := evidence_line(Game.ctx, c)
	if standing != "":
		_t(Vector2(x, y), standing.left(int((r.size.x - 10) / CH)), UiStyle.TEXT if WiretapEvidence.sides(c).is_empty() else UiStyle.AMBER, false)
		y += 14
	draw_rect(Rect2(r.position.x + 2, y + 1, r.size.x - 4, 1), UiStyle.EDGE)
	y += 4
	# lines, scrolled, clipped to the pane
	var phrases := {}
	for ph: Dictionary in c.get("phrases", []):
		phrases[ph.id] = ph
	var chars := int((r.size.x - 10) / CH) - 3
	var top := y
	var ty := top - _text_scroll
	var tagging := Game.ctx.has_module(&"roles")
	var line_hits: Array[Dictionary] = []   # after the coded words, which win a click
	for n in c.get("lines", []).size():
		var line: Dictionary = c.lines[n]
		var parsed := parse_line(String(line.text).to_upper(), line.get("phrase_ids", []))
		var rows := wrap_text(parsed.text, chars)
		var area := Rect2(r.position.x + 2, ty + 9, r.size.x - 4, rows.size() * LINE_H - 10).intersection(
			Rect2(r.position.x, top, r.size.x, r.end.y - 2 - top))
		if tagging and area.has_area():
			line_hits.append({"rect": area, "kind": "line", "line": n})
			if area.has_point(_hover) and _popup.is_empty():
				draw_rect(area, UiStyle.PANEL)
		for ri in rows.size():
			var row: Dictionary = rows[ri]
			var ry := ty + 12  # words sit under the note space
			if ry >= top and ry + UiStyle.CAP <= r.end.y - 2:
				if ri == 0:
					_t(Vector2(x, ry), String(line.speaker).to_upper() + ":", _voice_col(String(line.speaker)), false)
				_t(Vector2(x + 3 * CH, ry), row.text, UiStyle.TEXT, false)
				for span: Dictionary in parsed.spans:
					_draw_span(c, phrases, span, row, Vector2(x + 3 * CH, ry), ry - 12 >= top - 1)
			ty += LINE_H
		if tagging:
			for clue: Dictionary in RolesQueries.clues_on_line(Game.ctx, c.id, n):
				if ty - 1 >= top and ty + 9 <= r.end.y - 2:
					_t(Vector2(x + 3 * CH, ty), "ROLE CLUE: " + _clue_text(Game.ctx, clue).to_upper(), UiStyle.GREEN, false)
				ty += 12
		ty += 3
	_hits.append_array(line_hits)
	var content_h := ty + _text_scroll - top
	var view_h := r.end.y - 2 - top
	_text_scroll = clampi(_text_scroll, 0, maxi(0, int(content_h - view_h)))


## Highlights the part of a coded phrase on this row; the note goes above it.
func _draw_span(c: Dictionary, phrases: Dictionary, span: Dictionary, row: Dictionary, origin: Vector2, note_room: bool) -> void:
	var a := maxi(int(span.from), int(row.start))
	var b := mini(int(span.to), int(row.start) + String(row.text).length())
	if a >= b:
		return
	var px := origin.x + (a - int(row.start)) * CH
	var word := String(row.text).substr(a - int(row.start), b - a)
	var rect := Rect2(px - 1, origin.y - 2, (b - a) * CH + 1, 13)
	var hot := rect.has_point(_hover)
	draw_rect(rect, UiStyle.PANEL_HI if hot else UiStyle.PANEL)
	_t(Vector2(px, origin.y), word, UiStyle.AMBER, false)
	draw_rect(Rect2(px, origin.y + UiStyle.CAP + 1, (b - a) * CH - 1, 1), UiStyle.AMBER)
	if not phrases.has(span.phrase):
		return
	var phrase: Dictionary = phrases[span.phrase]
	_hits.append({"rect": rect, "kind": "phrase", "phrase": phrase})
	var chosen: Variant = c.get("decoded", {}).get(span.phrase)
	if chosen != null and note_room and a == int(span.from):
		_draw_note(Vector2(px, origin.y - 13), String(phrase.options[int(chosen)]).to_upper())


## A meaning written over the word, like a scrawled note on a yellow tab.
func _draw_note(p: Vector2, s: String) -> void:
	var w := UiStyle.text_width(s, UiStyle.HAND) + 6
	var paper := GamePalette.snap(Color("e8d870"))
	var ink := GamePalette.snap(Color("1a1a2a"))
	draw_rect(Rect2(p + Vector2(-2, -1), Vector2(w, 11)), paper)
	draw_rect(Rect2(p + Vector2(-2, 10), Vector2(w, 1)), paper.darkened(0.3))
	UiStyle.text(self, p + Vector2(0, 0), s, ink, false, UiStyle.HAND)


## A 5x5 pixel arrow: pointing right, amber, for a call the tapped phone made;
## pointing left, green, for one it took.
func _draw_arrow(p: Vector2, outgoing: bool) -> void:
	var col := UiStyle.AMBER if outgoing else UiStyle.GREEN
	for i in 3:
		var tip_x := 4 - i if outgoing else i
		draw_rect(Rect2(p + Vector2(tip_x, 2 - i), Vector2(1, 1 + 2 * i)), col)
	draw_rect(Rect2(p + Vector2(0 if outgoing else 2, 2), Vector2(3, 1)), col)


func _voice_col(side: String) -> Color:
	return UiStyle.ACCENT if side == "a" else UiStyle.GREEN


func _draw_footer(s: Rect2) -> void:
	var y := s.end.y - 12
	draw_rect(Rect2(s.position.x, y - 2, s.size.x, 14), UiStyle.PANEL)
	var msg := "CLICK A HIGHLIGHTED WORD TO DECODE IT, WHO? TO NAME A VOICE, A LINE TO TAG A ROLE CLUE"
	_t(Vector2(s.position.x + 4, y + 1), msg.left(int((s.size.x - 8) / CH)), UiStyle.TEXT_DIM, false)


func _draw_popup() -> void:
	var r: Rect2 = _popup.rect
	draw_rect(Rect2(r.position + Vector2(2, 2), r.size), UiStyle.SHADOW)
	draw_rect(r, UiStyle.PANEL)
	UiStyle.frame(self, r, UiStyle.ACCENT)
	_t(r.position + Vector2(5, 4), _popup.title, UiStyle.ACCENT, false)
	for i in _popup.options.size():
		var rows := int(_popup.rows)
		var col_w := int(_popup.col_w)
		var row := Rect2(r.position.x + 1 + (i / rows) * col_w, r.position.y + 15 + (i % rows) * POPUP_ROW, col_w - 2, POPUP_ROW)
		if row.has_point(_hover):
			draw_rect(row, UiStyle.PANEL_HI)
		_t(row.position + Vector2(7, 2), String(_popup.options[i]).to_upper().left(int((col_w - 10) / CH)), UiStyle.TEXT, false)


## Everything on the wire room's computer screen is in the terminal font.
func _t(pos: Vector2, s: String, c: Color, shadow := true) -> void:
	UiStyle.text(self, pos, s, c, shadow, UiStyle.MONO)


func _tw(s: String) -> int:
	return UiStyle.text_width(s, UiStyle.MONO)
