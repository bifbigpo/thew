class_name BossScreen
extends CloseupScreen
## The lieutenant's office: the chain of command's view of the unit. The
## lieutenant's face follows command's mood (scowling when unhappy, smug when
## pleased), with a satisfaction bar under it. On the right, command's current
## goal with its progress and deadline, any showy request command has made,
## and a ledger of what moved its mood. Reads the command section only.

const LT_SEED := 7707
const LT_TRAITS := {"sex": "m", "age": "old", "outfit": "shirt_tie", "hair": "short", "hat": "none"}

var _hover := Vector2(-1, -1)


func _ready() -> void:
	super()
	title = "LIEUTENANT'S OFFICE"
	mouse_filter = Control.MOUSE_FILTER_PASS
	refresh()


func refresh() -> void:
	placeholder = ""
	subtitle = ""
	if not Game.ctx.has_module(&"command"):
		placeholder = "Command module is switched off."
	else:
		subtitle = "WEEK %d" % Game.ctx.state.week
	queue_redraw()


func _command() -> Dictionary:
	return Game.ctx.state.section(&"command")


## The portrait mood for command's mood word.
static func face_mood(mood: String) -> String:
	match mood:
		"Furious", "Unhappy":
			return "angry"
		"Pleased", "Impressed":
			return "smug"
	return "normal"


func _draw() -> void:
	super()
	if placeholder != "":
		return
	var cmd := _command()
	var sat := int(cmd.get("satisfaction", 50))
	var mood := CommandQueries.mood(sat)
	var r := content_rect()
	# left: the lieutenant behind the desk
	var left := Rect2(r.position, Vector2(150, r.size.y))
	draw_rect(left, UiStyle.BG)
	UiStyle.frame(self, left, UiStyle.EDGE)
	var traits := LT_TRAITS.duplicate()
	traits["mood"] = face_mood(mood)
	var face := PortraitGenerator.texture(LT_SEED, "staff", traits)
	var pr := Rect2(left.position + Vector2(floorf((left.size.x - 96) / 2.0), 8), Vector2(96, 96))
	draw_texture_rect(face, pr, false)
	UiStyle.frame(self, pr.grow(1), UiStyle.EDGE_HI)
	# brass name plate on the desk edge
	var desk := Rect2(left.position.x + 1, pr.end.y + 6, left.size.x - 2, 22)
	draw_rect(desk, GamePalette.snap(Color("3a2414")))
	draw_rect(Rect2(desk.position, Vector2(desk.size.x, 1)), GamePalette.snap(Color("5e3c22")))
	var plate := Rect2(desk.get_center() - Vector2(48, 7), Vector2(96, 14))
	draw_rect(plate, GamePalette.snap(Color("c48a1a")))
	draw_rect(Rect2(plate.position + Vector2(0, plate.size.y - 1), Vector2(plate.size.x, 1)), GamePalette.snap(Color("6e4424")))
	UiStyle.text_centered(self, plate, plate.position.y + 3, "LT. HARGREAVE", GamePalette.snap(Color("1a1a2a")), false)
	var y := desk.end.y + 8
	UiStyle.text_centered(self, left, y, "MOOD: " + mood.to_upper(), _mood_col(mood), false)
	y += 12
	var bar := Rect2(left.position.x + 10, y, left.size.x - 20, 7)
	draw_rect(bar, UiStyle.PANEL_HI)
	draw_rect(Rect2(bar.position, Vector2(roundf(bar.size.x * clampf(sat / 100.0, 0, 1)), bar.size.y)), _mood_col(mood))
	for m in [20, 40, 60, 80]:
		draw_rect(Rect2(bar.position.x + roundf(bar.size.x * m / 100.0), bar.position.y, 1, bar.size.y), UiStyle.BG)
	y += 12
	UiStyle.text_centered(self, left, y, "SATISFACTION %d/100" % sat, UiStyle.TEXT_DIM, false)
	y += 13
	if Game.ctx.has_module(&"staff"):
		var cands := (Game.ctx.state.section(&"staff").get("candidates", []) as Array).size()
		UiStyle.text_centered(self, left, y, "%d OFFICER%s ON OFFER" % [cands, "" if cands == 1 else "S"], UiStyle.TEXT_DIM, false)

	# right: orders and the ledger
	var right := Rect2(left.end.x + 6, r.position.y, r.end.x - left.end.x - 6, r.size.y)
	var ry := right.position.y
	ry = _order_card(Rect2(right.position.x, ry, right.size.x, 50), "CURRENT GOAL", cmd.get("goal", {}), false)
	ry = _order_card(Rect2(right.position.x, ry + 4, right.size.x, 44), "REQUEST FROM UPSTAIRS", cmd.get("request", {}), true)
	_ledger(Rect2(right.position.x, ry + 4, right.size.x, right.end.y - ry - 4), cmd)


## A memo card for a goal or request. Returns the y below it.
func _order_card(r: Rect2, heading: String, order: Dictionary, urgent: bool) -> float:
	var paper := GamePalette.snap(Color("e8e2cc"))
	var ink := GamePalette.snap(Color("1a1a2a"))
	draw_rect(Rect2(r.position + Vector2(2, 2), r.size), UiStyle.SHADOW)
	draw_rect(r, paper if not order.is_empty() else UiStyle.BG)
	if order.is_empty():
		UiStyle.frame(self, r, UiStyle.EDGE)
		UiStyle.text(self, r.position + Vector2(6, 4), heading, UiStyle.TEXT_DIM, false)
		UiStyle.text(self, r.position + Vector2(6, 18), "NONE RIGHT NOW", UiStyle.TEXT_DIM, false)
		return r.end.y
	var band := UiStyle.RED_DARK if urgent else UiStyle.PANEL_HI
	draw_rect(Rect2(r.position, Vector2(r.size.x, 13)), band)
	UiStyle.text(self, r.position + Vector2(6, 2), heading, UiStyle.LIGHT, false)
	var due := "DUE WEEK %d" % int(order.get("due_week", 0))
	var weeks_left := int(order.get("due_week", 0)) - Game.ctx.state.week
	UiStyle.text(self, Vector2(r.end.x - 6 - UiStyle.text_width(due), r.position.y + 2),
		due, UiStyle.AMBER if weeks_left <= 1 else UiStyle.LIGHT, false)
	var chars := int((r.size.x - 12) / 6)
	var lines := _wrap(String(order.get("text", "")).to_upper(), chars)
	var y := r.position.y + 17
	for line in lines.slice(0, 2):
		UiStyle.text(self, Vector2(r.position.x + 6, y), line, ink, false)
		y += 12
	if order.has("needed"):
		var prog := "PROGRESS %d/%d" % [int(order.get("progress", 0)), int(order.needed)]
		UiStyle.text(self, Vector2(r.end.x - 6 - UiStyle.text_width(prog), r.end.y - 11), prog, GamePalette.snap(Color("6a2a2a")), false)
	if urgent:
		# a rubber stamp
		var stamp := "PRIORITY"
		var sr := Rect2(r.end.x - UiStyle.text_width(stamp) - 14, r.end.y - 16, UiStyle.text_width(stamp) + 8, 13)
		UiStyle.frame(self, sr, UiStyle.RED)
		UiStyle.text(self, sr.position + Vector2(4, 2), stamp, UiStyle.RED, false)
	return r.end.y


func _ledger(r: Rect2, cmd: Dictionary) -> void:
	draw_rect(r, UiStyle.BG)
	UiStyle.frame(self, r, UiStyle.EDGE)
	UiStyle.text(self, r.position + Vector2(6, 4), "WHAT COMMAND THINKS OF YOU", UiStyle.TEXT_DIM, false)
	var y := r.position.y + 18
	var entries: Array = []
	for h: Dictionary in cmd.get("history", []):
		entries.append({"week": int(h.get("week", 0)), "text": "%+d  %s" % [int(h.get("change", 0)), _reason(String(h.get("reason", "")))], "good": int(h.get("change", 0)) >= 0})
	for g: Dictionary in cmd.get("goals_done", []):
		entries.append({"week": int(g.get("week", 0)), "text": "%s: %s" % ["MET" if g.get("met", false) else "MISSED", String(g.get("text", ""))], "good": g.get("met", false)})
	for q: Dictionary in cmd.get("requests_done", []):
		entries.append({"week": int(q.get("week", 0)), "text": "%s: %s" % ["DONE" if q.get("met", false) else "IGNORED", String(q.get("text", ""))], "good": q.get("met", false)})
	entries.sort_custom(func(a, b): return a.week > b.week)
	if entries.is_empty():
		UiStyle.text(self, Vector2(r.position.x + 6, y), "NOTHING YET. IT'S EARLY DAYS.", UiStyle.TEXT_DIM, false)
		return
	var chars := int((r.size.x - 48) / 6)
	for e: Dictionary in entries:
		if y + 12 > r.end.y - 2:
			break
		UiStyle.text(self, Vector2(r.position.x + 6, y), "WK %d" % e.week, UiStyle.TEXT_DIM, false)
		var t := String(e.text).to_upper()
		if t.length() > chars:
			t = t.left(chars - 1) + "."
		UiStyle.text(self, Vector2(r.position.x + 42, y), t, UiStyle.GREEN if e.good else UiStyle.RED, false)
		y += 12


static func _reason(r: String) -> String:
	var words := {"suspect_charged": "a suspect charged", "murder": "a murder by the target gang",
		"stash_raided": "a stash house raided"}
	return words.get(r, r.replace("_", " "))


static func _wrap(s: String, chars: int) -> Array[String]:
	var out: Array[String] = []
	var line := ""
	for w in s.split(" ", false):
		if line == "":
			line = w
		elif (line + " " + w).length() <= chars:
			line += " " + w
		else:
			out.append(line)
			line = w
	if line != "":
		out.append(line)
	return out


func _mood_col(mood: String) -> Color:
	match mood:
		"Furious":
			return UiStyle.RED
		"Unhappy":
			return UiStyle.AMBER
		"Pleased", "Impressed":
			return UiStyle.GREEN
	return UiStyle.ACCENT
