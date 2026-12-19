class_name StaffScreen
extends CloseupScreen
## The squad close-up, where the week is planned. The roster on the left
## lists each officer with the action points they have left. Pick one to see
## their skills and traits, and this week's actions on the right. ADD ACTION
## opens the jobs they can do (AP cost and odds for them), then the targets
## for that job; each action can be taken off again. Plans go through
## JobCommands.plan, which checks the job, the target, the AP and the money.
## + HIRE shows the officers command is offering (all their traits, wage and
## when the offer runs out), with the free slots and the wage bill; DISMISS
## lets an officer go. Portrait looks come from content/portraits/officers.json
## (hired officers get a face from their id); mood and flaws follow the
## officer's personality and flaw.

const LOOKS_PATH := "res://content/portraits/officers.json"
const ROSTER_W := 150
const ROSTER_ROW := 58
const FACE_SRC := Rect2(24, 16, 48, 48)
const ROW_H := 14
const POPUP_ROW := 13

var _looks: Dictionary = {}
var _selected := ""
var _hits: Array[Dictionary] = []
var _popup: Dictionary = {}       # {rect, title, options [{label, enabled, reason}], pick Callable}
var _hover := Vector2(-1, -1)
var _status := ""                 # last message, e.g. why a plan was refused
var _mode := "plan"               # plan: the chosen officer's week; hire: command's offers
var _confirm_dismiss := false


func _ready() -> void:
	super()
	title = "THE SQUAD"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_looks = Content.load_json(LOOKS_PATH)
	refresh()


func refresh() -> void:
	subtitle = ""
	placeholder = ""
	if not Game.ctx.has_module(&"staff"):
		placeholder = "Staff module is switched off."
	else:
		var ids := _officer_ids()
		if not ids.has(_selected):
			_selected = ids[0] if not ids.is_empty() else ""
		subtitle = "WEEK %d PLAN" % Game.ctx.state.week
	queue_redraw()


func _staff() -> Dictionary:
	return Game.ctx.state.section(&"staff")


func _officer_ids() -> Array:
	return _staff().get("officers", {}).keys()


static func portrait_traits(officer_id: String, officer: Dictionary, looks: Dictionary) -> Dictionary:
	var entry: Dictionary = looks.get("officers", {}).get(officer_id, {})
	var traits: Dictionary = entry.get("traits", {}).duplicate()
	var moods: Dictionary = looks.get("mood_by_trait", {})
	for key in [officer.get("personality", ""), officer.get("flaw", "")]:
		if moods.has(key):
			traits["mood"] = moods[key]
	if officer.get("flaw", "") == "alcoholic":
		traits["flaws"] = ["alcoholic"]
	return traits


func _portrait(id: String, o: Dictionary = {}) -> Texture2D:
	if o.is_empty():
		o = _staff().officers[id]
	var entry: Dictionary = _looks.get("officers", {}).get(id, {})
	return PortraitGenerator.texture(int(entry.get("seed", hash(id))), "staff", portrait_traits(id, o, _looks))


# ---------------------------------------------------------------- choices

## Jobs this officer could be given, with why not where they can't.
## Each: {id, label, enabled, reason}
static func job_choices(ctx: GameContext, officer_id: String) -> Array:
	var officer: Dictionary = ctx.state.section(&"staff").officers[officer_id]
	var left := JobRules.ap_left(ctx, officer_id)
	var jobs: Array = JobRules.data().jobs.duplicate()
	jobs.sort_custom(func(a, b): return int(a.get("order", 0)) < int(b.get("order", 0)))
	var out: Array = []
	for j: Dictionary in jobs:
		if j.has("module") and not ctx.has_module(StringName(j.module)):
			continue
		var c := JobRules.cost(officer, j)
		var reason := ""
		if not StaffRules.can_take(officer, j.id):
			reason = "won't take this job"
		elif c > left:
			reason = "needs %d AP, has %d" % [c, left]
		else:
			var ts := targets(ctx, j.id)
			if ts.is_empty():
				reason = "no known targets"
			elif ts.filter(func(t): return t.enabled).is_empty():
				reason = String(ts[0].reason)
		var odds := "" if j.has("chance") else " %d%%" % roundi(JobRules.chance(officer, j) * 100)
		out.append({"id": j.id, "label": "%s  %dAP%s" % [j.name, c, odds], "enabled": reason == "", "reason": reason})
	return out


## Targets the unit knows for a job. Each: {id, label, enabled, reason}
static func targets(ctx: GameContext, job_id: String) -> Array:
	var j := JobRules.job(job_id)
	var k: Dictionary = ctx.state.section(&"knowledge")
	var raw: Array = []  # [id, label]
	match String(j.get("target", "none")):
		"none":
			raw.append(["", "no target"])
		"place":
			for id: String in k.get("places", {}):
				if k.places[id].kind in j.get("place_kinds", []):
					raw.append([id, "%s (%s)" % [k.places[id].name, String(k.places[id].kind).replace("_", " ")]])
		"person":
			for id: String in k.get("people", {}):
				raw.append([id, KnowledgeQueries.display_name(k, id)])
		"incident":
			for i: Dictionary in k.get("incidents", []):
				raw.append([String(i.get("id", "")), "%s, %s, week %d" % [i.get("kind", "crime"), i.get("place_name", ""), int(i.get("week", 0))]])
		"item":
			for id: String in k.get("items", {}):
				raw.append([id, "%s (%s)" % [k.items[id].get("label", id), k.items[id].get("where", "")]])
	raw.sort_custom(func(a, b): return String(a[1]) < String(b[1]))
	var out: Array = []
	for r in raw:
		var why := JobRules.check(ctx, job_id, r[0])
		out.append({"id": r[0], "label": r[1], "enabled": why == "", "reason": why})
	return out


## How an action reads in the plan list.
static func action_label(ctx: GameContext, action: Dictionary) -> String:
	var j := JobRules.job(action.job)
	var name := String(j.get("name", action.job))
	if String(action.get("target", "")) == "":
		return name
	for t in targets(ctx, action.job):
		if t.id == action.target:
			return "%s: %s" % [name, t.label]
	return "%s: ?" % name


# ---------------------------------------------------------------- input

func _gui_input(event: InputEvent) -> void:
	if not Game.ctx.has_module(&"staff"):
		return
	if event is InputEventMouseMotion:
		_hover = event.position
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_click(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_popup = {}
		queue_redraw()


func _click(p: Vector2) -> void:
	if not _popup.is_empty():
		var r: Rect2 = _popup.rect
		if r.has_point(p):
			var i := popup_index(_popup, p)
			if i >= 0 and i < _popup.options.size():
				var o: Dictionary = _popup.options[i]
				if o.enabled:
					var pick: Callable = _popup.pick
					_popup = {}
					pick.call(o)
					return
				_status = String(o.reason)
				return
		_popup = {}
		return
	for h in _hits:
		if (h.rect as Rect2).has_point(p):
			_act(h)
			return


func _act(h: Dictionary) -> void:
	var ctx := Game.ctx
	match h.kind:
		"officer":
			_selected = h.id
			_status = ""
			_mode = "plan"
			_confirm_dismiss = false
		"remove":
			StaffCommands.remove_action(ctx, _selected, int(h.index))
			_status = ""
		"add":
			var officer_id := _selected
			_open_popup(h.rect, "PICK A JOB", job_choices(ctx, officer_id), func(job: Dictionary):
				var ts := targets(ctx, job.id)
				if ts.size() == 1 and ts[0].id == "":
					_plan(officer_id, job.id, "")
				else:
					_open_popup(h.rect, "WHERE OR WHO?", ts, func(t: Dictionary): _plan(officer_id, job.id, t.id)))
		"hire":
			_mode = "plan" if _mode == "hire" else "hire"
			_status = ""
		"hire_candidate":
			_status = StaffCommands.hire(ctx, h.id)
			if _status == "":
				_selected = h.id
				_mode = "plan"
				_status = "Hired. Their wage comes out of the budget each week."
		"dismiss":
			if not _confirm_dismiss:
				_confirm_dismiss = true
			else:
				_confirm_dismiss = false
				_status = StaffCommands.dismiss(ctx, _selected)
				refresh()


func _plan(officer_id: String, job_id: String, target: String) -> void:
	var why := JobCommands.plan(Game.ctx, officer_id, job_id, target)
	_status = why
	queue_redraw()


func _open_popup(anchor: Rect2, heading: String, options: Array, pick: Callable) -> void:
	var w := UiStyle.text_width(heading) + 12
	for o in options:
		w = maxi(w, UiStyle.text_width(String(o.label).to_upper()) + 16)
	var r := content_rect()
	# Too many options for one column: split them into side-by-side columns.
	var fit := maxi(1, int((r.size.y - 18) / POPUP_ROW))
	var cols := ceili(float(options.size()) / fit)
	var rows := ceili(float(options.size()) / cols)
	w = mini(w, int(r.size.x) / cols)
	var h := 18 + rows * POPUP_ROW
	var pos := Vector2(anchor.position.x, anchor.end.y + 2)
	pos.x = clampf(pos.x, r.position.x, r.end.x - w * cols)
	if pos.y + h > r.end.y:
		pos.y = maxf(r.position.y, anchor.position.y - h - 2)
	_popup = {"rect": Rect2(pos.round(), Vector2(w * cols, h)), "title": heading, "options": options, "pick": pick,
		"rows": rows, "col_w": w}


## The option under a point of an open popup, or -1.
static func popup_index(popup: Dictionary, p: Vector2) -> int:
	var r: Rect2 = popup.rect
	var row := int(floor((p.y - r.position.y - 15) / POPUP_ROW))
	var col := int((p.x - r.position.x) / int(popup.get("col_w", r.size.x)))
	var rows := int(popup.get("rows", popup.options.size()))
	if row < 0 or row >= rows:
		return -1
	return col * rows + row


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	super()
	_hits.clear()
	if not Game.ctx.has_module(&"staff") or _selected == "":
		return
	var r := content_rect()
	_draw_roster(Rect2(r.position, Vector2(ROSTER_W, r.size.y - 14)))
	var detail := Rect2(r.position + Vector2(ROSTER_W + 6, 0), Vector2(r.size.x - ROSTER_W - 6, r.size.y - 14))
	if _mode == "hire":
		_draw_hiring(detail)
	else:
		_draw_detail(detail)
	_draw_status(Rect2(r.position.x, r.end.y - 11, r.size.x, 11))
	if not _popup.is_empty():
		_draw_popup()


func _draw_roster(r: Rect2) -> void:
	draw_rect(r, UiStyle.BG)
	UiStyle.frame(self, r, UiStyle.EDGE)
	var ids := _officer_ids()
	var row_h := mini(ROSTER_ROW, int((r.size.y - 24) / maxi(1, ids.size())))
	var face_size := 48 if row_h >= 54 else row_h - 8
	var y := r.position.y + 3
	for id: String in ids:
		var o: Dictionary = _staff().officers[id]
		var row := Rect2(r.position.x + 3, y, r.size.x - 6, row_h - 4)
		var sel: bool = id == _selected and _mode == "plan"
		draw_rect(row, UiStyle.PANEL_HI if sel else (UiStyle.PANEL if row.has_point(_hover) else UiStyle.BG))
		if sel:
			UiStyle.frame(self, row, UiStyle.ACCENT)
		var face := Rect2(row.position + Vector2(3, 3), Vector2(face_size, face_size))
		var src := FACE_SRC if face_size >= 48 else Rect2(48 - face_size / 2.0, 40 - face_size / 2.0 - 2, face_size, face_size)
		draw_texture_rect_region(_portrait(id), face, src)
		UiStyle.frame(self, face.grow(1), UiStyle.EDGE_HI if sel else UiStyle.EDGE)
		var parts := String(o.get("name", id)).to_upper().split(" ")
		var name_line := " ".join(parts.slice(1)) if parts.size() > 1 else parts[0]
		var tx := face.end.x + 6
		UiStyle.text(self, Vector2(tx, row.position.y + 3), _fit(name_line, int((row.end.x - tx) / 6)), UiStyle.TEXT, false)
		var left := JobRules.ap_left(Game.ctx, id)
		var total := StaffRules.action_points(o)
		UiStyle.text(self, Vector2(tx, row.position.y + 14), "AP %d/%d" % [left, total], UiStyle.ACCENT if left > 0 else UiStyle.TEXT_DIM, false)
		_ap_pips(Vector2(tx, row.position.y + 25), left, total, 6)
		if row_h >= 54:
			var n := (_staff().assignments.get(id, []) as Array).size()
			UiStyle.text(self, Vector2(tx, row.position.y + 35), "%d ACTION%s" % [n, "" if n == 1 else "S"], UiStyle.TEXT_DIM, false)
		_hits.append({"rect": row, "kind": "officer", "id": id})
		y += row_h
	var hire := Rect2(r.position.x + 3, r.end.y - 17, r.size.x - 6, 14)
	var on := _mode == "hire"
	draw_rect(hire, UiStyle.PANEL_HI if on or hire.has_point(_hover) else UiStyle.BG)
	UiStyle.frame(self, hire, UiStyle.ACCENT if on else UiStyle.EDGE)
	var offers := (_staff().get("candidates", []) as Array).size()
	UiStyle.text_centered(self, hire, hire.position.y + 3, "+ HIRE (%d OFFERED)" % offers, UiStyle.TEXT if offers > 0 or on else UiStyle.TEXT_DIM, false)
	_hits.append({"rect": hire, "kind": "hire"})


func _ap_pips(p: Vector2, left: int, total: int, w: int) -> void:
	for i in total:
		var pip := Rect2(p + Vector2(i * (w + 2), 0), Vector2(w, 5))
		draw_rect(pip, UiStyle.ACCENT if i < left else UiStyle.PANEL_HI)


func _draw_detail(r: Rect2) -> void:
	draw_rect(r, UiStyle.BG)
	UiStyle.frame(self, r, UiStyle.EDGE)
	var id := _selected
	var o: Dictionary = _staff().officers[id]
	var pr := Rect2(r.position + Vector2(6, 6), Vector2(96, 96))
	draw_texture(_portrait(id), pr.position)
	UiStyle.frame(self, pr.grow(1), UiStyle.EDGE_HI)
	# skills and traits under the portrait
	var sy := pr.end.y + 7
	var skills: Dictionary = o.get("skills", {})
	var short := {"focus": "FOCUS", "investigation": "INVEST", "street": "STREET"}
	for skill in ["focus", "investigation", "street"]:
		var v := int(skills.get(skill, 0))
		UiStyle.text(self, Vector2(pr.position.x, sy), short[skill], UiStyle.TEXT_DIM, false)
		for k in 5:
			draw_rect(Rect2(pr.position.x + 44 + k * 10, sy + 2, 8, 6), UiStyle.GREEN if k < v else UiStyle.PANEL_HI)
		sy += 12
	sy += 3
	UiStyle.text(self, Vector2(pr.position.x, sy), String(o.get("personality", "")).to_upper(), UiStyle.TEXT, false)
	if String(o.get("flaw", "")) != "":
		UiStyle.text(self, Vector2(pr.position.x, sy + 13), String(o.flaw).to_upper(), UiStyle.RED, false)
	UiStyle.text(self, Vector2(pr.position.x, sy + 26), "EXP %d  $%d/WK" % [int(o.get("experience", 0)), int(o.get("wage", 0))], UiStyle.TEXT_DIM, false)
	var dis := Rect2(pr.position.x, r.end.y - 19, 96, 14)
	var blocked := CommandQueries.dismiss_blocked(Game.ctx)
	if blocked != "":
		UiStyle.frame(self, dis, UiStyle.EDGE)
		UiStyle.text_centered(self, dis, dis.position.y + 3, "DISMISS", UiStyle.EDGE, false)
		if dis.has_point(_hover):
			_status = blocked
	else:
		draw_rect(dis, UiStyle.RED_DARK if dis.has_point(_hover) or _confirm_dismiss else UiStyle.BG)
		UiStyle.frame(self, dis, UiStyle.RED_DARK)
		UiStyle.text_centered(self, dis, dis.position.y + 3, "SURE? CLICK AGAIN" if _confirm_dismiss else "DISMISS", UiStyle.LIGHT if _confirm_dismiss else UiStyle.RED, false)
		_hits.append({"rect": dis, "kind": "dismiss"})
	# this week's plan
	var px := pr.end.x + 12
	var pw := r.end.x - px - 6
	var py := r.position.y + 6
	UiStyle.text(self, Vector2(px, py), String(o.get("name", id)).to_upper(), UiStyle.TEXT, false)
	var left := JobRules.ap_left(Game.ctx, id)
	var total := StaffRules.action_points(o)
	var ap := "AP LEFT %d OF %d" % [left, total]
	UiStyle.text(self, Vector2(r.end.x - 6 - UiStyle.text_width(ap), py), ap, UiStyle.ACCENT, false)
	py += 13
	_ap_pips(Vector2(px, py), left, total, 14)
	py += 10
	draw_rect(Rect2(px, py, pw, 1), UiStyle.EDGE)
	py += 4
	UiStyle.text(self, Vector2(px, py), "THIS WEEK", UiStyle.TEXT_DIM, false)
	py += 14
	var actions: Array = _staff().assignments.get(id, [])
	if actions.is_empty():
		UiStyle.text(self, Vector2(px + 4, py), "NOTHING PLANNED", UiStyle.TEXT_DIM, false)
		py += ROW_H
	for i in actions.size():
		var a: Dictionary = actions[i]
		var row := Rect2(px, py - 1, pw, ROW_H - 1)
		if row.has_point(_hover):
			draw_rect(row, UiStyle.PANEL)
		var j := JobRules.job(a.job)
		var cost := "%dAP" % JobRules.cost(o, j)
		UiStyle.text(self, Vector2(px + 4, py + 1), _fit(action_label(Game.ctx, a).to_upper(), int((pw - 60) / 6)), UiStyle.TEXT, false)
		UiStyle.text(self, Vector2(row.end.x - 30 - UiStyle.text_width(cost), py + 1), cost, UiStyle.ACCENT, false)
		var x := Rect2(row.end.x - 14, py - 1, 11, 13)
		draw_rect(x, UiStyle.RED_DARK if x.has_point(_hover) else UiStyle.PANEL_HI)
		UiStyle.text(self, x.position + Vector2(3, 2), "X", UiStyle.LIGHT, false)
		_hits.append({"rect": x, "kind": "remove", "index": i})
		py += ROW_H
	py += 4
	var add := Rect2(px, py, 96, 15)
	var can_add := left > 0
	draw_rect(add, (UiStyle.PANEL_HI if add.has_point(_hover) else UiStyle.PANEL) if can_add else UiStyle.BG)
	UiStyle.frame(self, add, UiStyle.ACCENT if can_add else UiStyle.EDGE)
	UiStyle.text_centered(self, add, add.position.y + 3, "+ ADD ACTION", UiStyle.TEXT if can_add else UiStyle.TEXT_DIM, false)
	if can_add:
		_hits.append({"rect": add, "kind": "add"})


func _draw_hiring(r: Rect2) -> void:
	draw_rect(r, UiStyle.BG)
	UiStyle.frame(self, r, UiStyle.EDGE)
	var st := _staff()
	var x := r.position.x + 6
	var y := r.position.y + 5
	var slots := "SLOTS %d/%d" % [st.officers.size(), int(st.get("max_officers", st.officers.size()))]
	var wages := "WAGES $%d/WK" % StaffRules.wage_bill(st)
	UiStyle.text(self, Vector2(x, y), "OFFERED BY COMMAND", UiStyle.TEXT, false)
	var right := "%s   %s" % [slots, wages]
	if Game.ctx.has_module(&"command"):
		right += "   BOSS " + CommandQueries.mood(int(Game.ctx.state.section(&"command").get("satisfaction", 50))).to_upper()
	UiStyle.text(self, Vector2(r.end.x - 6 - UiStyle.text_width(right), y), right, UiStyle.ACCENT, false)
	y += 12
	draw_rect(Rect2(x, y, r.size.x - 12, 1), UiStyle.EDGE)
	y += 4
	var cands: Array = st.get("candidates", [])
	if cands.is_empty():
		UiStyle.text(self, Vector2(x + 4, y + 4), "NOBODY ON OFFER. COMMAND SENDS MORE WHEN IT'S HAPPY.", UiStyle.TEXT_DIM, false)
		return
	var card_h := 52
	for c: Dictionary in cands:
		if y + card_h > r.end.y - 2:
			break
		var card := Rect2(x, y, r.size.x - 12, card_h - 4)
		draw_rect(card, UiStyle.PANEL if card.has_point(_hover) else UiStyle.BG)
		UiStyle.frame(self, card, UiStyle.EDGE)
		var face := Rect2(card.position + Vector2(3, 3), Vector2(42, 42))
		draw_texture_rect_region(_portrait(c.id, c), face, Rect2(27, 19, 42, 42))
		UiStyle.frame(self, face.grow(1), UiStyle.EDGE)
		var tx := face.end.x + 6
		UiStyle.text(self, Vector2(tx, card.position.y + 3), String(c.get("name", c.id)).to_upper(), UiStyle.TEXT, false)
		var traits := String(c.get("personality", "")).to_upper()
		UiStyle.text(self, Vector2(tx, card.position.y + 14), traits, UiStyle.TEXT_DIM, false)
		if String(c.get("flaw", "")) != "":
			UiStyle.text(self, Vector2(tx + UiStyle.text_width(traits) + 6, card.position.y + 14), String(c.flaw).to_upper(), UiStyle.RED, false)
		var skills: Dictionary = c.get("skills", {})
		var sx := tx
		for skill in ["focus", "investigation", "street"]:
			var v := int(skills.get(skill, 0))
			UiStyle.text(self, Vector2(sx, card.position.y + 26), skill.left(3).to_upper(), UiStyle.TEXT_DIM, false)
			for k in 5:
				draw_rect(Rect2(sx + 20 + k * 6, card.position.y + 27, 5, 6), UiStyle.GREEN if k < v else UiStyle.PANEL_HI)
			sx += 58
		UiStyle.text(self, Vector2(tx, card.position.y + 37), "EXP %d   AP %d   OFFER ENDS WK %d" % [int(c.get("experience", 0)),
			StaffRules.action_points(c), int(c.get("expires_week", 0))], UiStyle.TEXT_DIM, false)
		var wage := "$%d/WK" % int(c.get("wage", 0))
		UiStyle.text(self, Vector2(card.end.x - 6 - UiStyle.text_width(wage), card.position.y + 3), wage, UiStyle.GREEN, false)
		var why := StaffRules.can_hire(Game.ctx, c.id)
		var btn := Rect2(card.end.x - 54, card.end.y - 17, 50, 14)
		draw_rect(btn, (UiStyle.PANEL_HI if btn.has_point(_hover) else UiStyle.PANEL) if why == "" else UiStyle.BG)
		UiStyle.frame(self, btn, UiStyle.ACCENT if why == "" else UiStyle.EDGE)
		UiStyle.text_centered(self, btn, btn.position.y + 3, "HIRE", UiStyle.TEXT if why == "" else UiStyle.EDGE, false)
		if why == "":
			_hits.append({"rect": btn, "kind": "hire_candidate", "id": c.id})
		elif btn.has_point(_hover):
			_status = why
		y += card_h


func _draw_status(r: Rect2) -> void:
	var msg := _status.to_upper()
	if msg == "":
		var free := JobRules.money_free(Game.ctx)
		msg = "PICK AN OFFICER, THEN ADD ACTIONS UNTIL THEIR AP RUNS OUT."
		if free >= 0:
			msg += "  MONEY PLANNED $%d, FREE $%d" % [JobRules.money_planned(Game.ctx), free]
	UiStyle.text(self, r.position + Vector2(2, 2), msg.left(int(r.size.x / 6)), UiStyle.AMBER if _status != "" else UiStyle.TEXT_DIM, false)


func _draw_popup() -> void:
	var r: Rect2 = _popup.rect
	draw_rect(Rect2(r.position + Vector2(2, 2), r.size), UiStyle.SHADOW)
	draw_rect(r, UiStyle.PANEL)
	UiStyle.frame(self, r, UiStyle.ACCENT)
	UiStyle.text(self, r.position + Vector2(5, 4), _popup.title, UiStyle.ACCENT, false)
	var hint := ""
	for i in _popup.options.size():
		var o: Dictionary = _popup.options[i]
		var rows := int(_popup.get("rows", _popup.options.size()))
		var col_w := float(_popup.get("col_w", r.size.x))
		var row := Rect2(r.position.x + 1 + (i / rows) * col_w, r.position.y + 15 + (i % rows) * POPUP_ROW, col_w - 2, POPUP_ROW)
		if row.has_point(_hover):
			draw_rect(row, UiStyle.PANEL_HI if o.enabled else UiStyle.BG)
			if not o.enabled:
				hint = String(o.reason)
		var chars := int((col_w - 10) / 6)
		UiStyle.text(self, row.position + Vector2(7, 2), _fit(String(o.label).to_upper(), chars), UiStyle.TEXT if o.enabled else UiStyle.EDGE, false)
	if hint != "":
		_status = hint


static func _fit(s: String, chars: int) -> String:
	return s if s.length() <= chars else s.left(maxi(chars - 1, 1)) + "."
