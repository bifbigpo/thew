class_name StaffScreen
extends CloseupScreen
## The squad close-up, where the week is planned. The roster on the left
## lists each officer with their shift hours filled and overtime. Pick one to
## see their week as a diary: Monday to Sunday, midnight to midnight, with
## their shift shaded. + ADD JOB opens the jobs they can do (hours and odds
## for them), then the targets; the job then follows the mouse until it is
## dropped on the diary. Clicking an empty hour on the diary opens the same
## lists for a job starting then. Drag a job to move it, right-click it to take it off.
## Hours off shift are overtime (amber), and a job done short of sleep is
## marked tired (red). The shift button swaps day and night shift. Plans go
## through JobCommands.plan and JobCommands.move, which check the job, the
## target, the time and the money.
## + HIRE shows the officers command is offering (all their traits, wage and
## when the offer runs out), with the free slots and the wage bill; DISMISS
## lets an officer go. Portrait looks come from content/portraits/officers.json
## (hired officers get a face from their id that fits their name); mood and flaws follow the
## officer's personality and flaw.

const LOOKS_PATH := "res://content/portraits/officers.json"
const ROSTER_W := 150
const ROSTER_ROW := 58
const POPUP_ROW := 13
const HOUR_H := 8           # diary pixels per hour
const GUTTER := 16          # hour labels left of the diary

var _looks: Dictionary = {}
var _selected := ""
var _hits: Array[Dictionary] = []
var _popup: Dictionary = {}       # {rect, title, options [{label, enabled, reason}], pick Callable}
var _hover := Vector2(-1, -1)
var _status := ""                 # last message, e.g. why a plan was refused
var _hint := ""                   # what the mouse is over, this frame
var _mode := "plan"               # plan: the chosen officer's week; hire: command's offers
var _confirm_dismiss := false
var _carry: Dictionary = {}       # a new job following the mouse: {job, target, hours}
var _drag: Dictionary = {}        # a planned job being moved: {index, grab (hours into the job)}
var _cal := Rect2()               # where the diary was last drawn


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
	var traits := PortraitGenerator.traits_for_name(String(officer.get("name", "")))
	traits.merge(entry.get("traits", {}), true)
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
## With at (day, hour), also rules out jobs that don't fit starting then.
## Each: {id, label, enabled, reason}
static func job_choices(ctx: GameContext, officer_id: String, at := Vector2i(-1, -1)) -> Array:
	var actions: Array = ctx.state.section(&"staff").assignments.get(officer_id, [])
	var officer: Dictionary = ctx.state.section(&"staff").officers[officer_id]
	var jobs: Array = JobRules.data().jobs.duplicate()
	jobs.sort_custom(func(a, b): return int(a.get("order", 0)) < int(b.get("order", 0)))
	var out: Array = []
	for j: Dictionary in jobs:
		if j.has("module") and not ctx.has_module(StringName(j.module)):
			continue
		var reason := ""
		if not StaffRules.can_take(officer, j.id):
			reason = "won't take this job"
		else:
			var ts := targets(ctx, j.id)
			if ts.is_empty():
				reason = "no known targets"
			elif ts.filter(func(t): return t.enabled).is_empty():
				reason = String(ts[0].reason)
			elif at.x >= 0:
				reason = StaffSchedule.fits(actions, at.x, at.y, JobRules.hours(j))
		var odds := "" if j.has("chance") else " %d%%" % roundi(JobRules.chance(officer, j) * 100)
		out.append({"id": j.id, "label": "%s  %dH%s" % [j.name, JobRules.hours(j), odds], "enabled": reason == "", "reason": reason})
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
				var label := KnowledgeQueries.display_name(k, id)
				if job_id == "confirm_role" and ctx.has_module(&"roles"):   # say which role
					label = RolesQueries.subject_name(ctx, id)
					var lead := RolesQueries.leading(ctx, id)
					if not lead.is_empty():
						label += ": %s?" % RolesRules.role_name(lead.role).to_lower()
				raw.append([id, label])
		"informant":
			for id: String in InformantQueries.all_active(ctx):
				var about: Array = [InformantQueries.ALL] if job_id == "debrief_informant" else InformantQueries.topics(ctx, id).map(func(t): return t.id)
				for topic: String in about:
					raw.append([InformantQueries.target(id, topic), InformantQueries.target_label(ctx, InformantQueries.target(id, topic))])
		"family":
			for id: String in FamilyQueries.talkable(ctx):
				raw.append([id, FamilyQueries.label(ctx, id)])
		"witness":
			for id: String in WitnessQueries.section(ctx):
				raw.append([id, WitnessQueries.label(ctx, id)])
		"incident":
			for i: Dictionary in k.get("incidents", []):
				raw.append([String(i.get("id", "")), "%s, %s, week %d" % [i.get("kind", "crime"), i.get("place_name", ""), int(i.get("week", 0))]])
		"item":
			for id: String in k.get("items", {}):
				raw.append([id, "%s (%s)" % [k.items[id].get("label", id), k.items[id].get("where", "")]])
		"gang_or_person":
			for id: String in k.get("people", {}):
				raw.append([id, KnowledgeQueries.display_name(k, id)])
	raw.sort_custom(func(a, b): return String(a[1]) < String(b[1]))
	if j.get("target", "") == "gang_or_person":
		raw.push_front([JobRules.GANG_TARGET, _gang_name(k)])
	var out: Array = []
	for r in raw:
		var why := JobRules.check(ctx, job_id, r[0])
		out.append({"id": r[0], "label": r[1], "enabled": why == "", "reason": why})
	return out


static func _gang_name(k: Dictionary) -> String:
	var n := String(k.get("gang_name", ""))
	return n if n != "" else "The gang"


## The short name of an action's target: the place, the person's best-known
## name, the crime or the item. "" when the job has no target.
static func target_name(ctx: GameContext, action: Dictionary) -> String:
	var t := String(action.get("target", ""))
	if t == "":
		return ""
	var k: Dictionary = ctx.state.section(&"knowledge")
	match String(JobRules.job(action.job).get("target", "none")):
		"place":
			return String(k.get("places", {}).get(t, {}).get("name", t))
		"person":
			return KnowledgeQueries.display_name(k, t) if k.get("people", {}).has(t) else t
		"gang_or_person":
			return _gang_name(k) if t == JobRules.GANG_TARGET else KnowledgeQueries.display_name(k, t)
		"informant":
			return InformantQueries.target_label(ctx, t)
		"family":
			return FamilyQueries.label(ctx, t)
		"witness":
			return WitnessQueries.label(ctx, t)
		"incident":
			var i := KnowledgeQueries.incident(k, t)
			return "%s, %s" % [i.get("kind", "crime"), i.get("place_name", "")] if not i.is_empty() else t
		"item":
			return String(k.get("items", {}).get(t, {}).get("label", t))
	return t


## Splits text into at most max_lines lines no wider than width pixels; the
## last line is cut short with a full stop if the text runs on.
static func wrap_lines(text: String, width: int, max_lines: int) -> Array[String]:
	var out: Array[String] = []
	if text == "" or max_lines <= 0:
		return out
	var line := ""
	var words := text.split(" ", false)
	var i := 0
	while i < words.size():
		var next: String = words[i] if line == "" else line + " " + words[i]
		if UiStyle.text_width(next) <= width:
			line = next
			i += 1
			continue
		if line == "":   # one word too wide: cut it
			line = words[i]
			while line.length() > 1 and UiStyle.text_width(line) > width:
				line = line.left(line.length() - 1)
			i += 1
		out.append(line)
		line = ""
		if out.size() == max_lines:
			break
	if line != "" and out.size() < max_lines:
		out.append(line)
	if i < words.size() and not out.is_empty():
		# out of lines: fill the last one with as much of the rest as fits
		var last := out[out.size() - 1] + " " + " ".join(words.slice(i))
		while last.length() > 1 and UiStyle.text_width(last + ".") > width:
			last = last.left(last.length() - 1)
		out[out.size() - 1] = last.strip_edges() + "."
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
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_click(event.position)
		elif event.button_index == MOUSE_BUTTON_LEFT and not _drag.is_empty():
			_drop(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			if not _carry.is_empty() or not _drag.is_empty():
				_carry = {}
				_drag = {}
				_status = ""
			elif not _popup.is_empty():
				_popup = {}
			else:
				var i := block_at(event.position)
				if i >= 0:
					StaffCommands.remove_action(Game.ctx, _selected, i)
					_status = ""
		queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and (not _carry.is_empty() or not _drag.is_empty()):
		_carry = {}
		_drag = {}
		get_viewport().set_input_as_handled()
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
					_status = ""
					pick.call(o)
					return
				_status = String(o.reason)
				return
		_popup = {}
		return
	if not _carry.is_empty():
		var at := cell_at(_cal, p)
		if at.x < 0:
			_carry = {}
			_status = ""
			return
		_status = JobCommands.plan(Game.ctx, _selected, _carry.job, _carry.target, at.x, at.y)
		if _status == "":
			_carry = {}
		return
	var b := block_at(p)
	if b >= 0:
		var a: Dictionary = _actions()[b]
		var at := cell_at(_cal, p)
		var grab := 0
		if at.x >= 0:
			grab = clampi(at.x * 24 + at.y - StaffSchedule.start_of(a), 0, int(a.get("hours", 1)) - 1)
		_drag = {"index": b, "grab": grab}
		_status = ""
		return
	for h in _hits:
		if (h.rect as Rect2).has_point(p):
			_act(h)
			return
	# an empty hour on the diary: pick a job to start then
	var cell := cell_at(_cal, p) if _mode == "plan" else Vector2i(-1, -1)
	if cell.x >= 0:
		_status = ""
		_open_jobs(cell_rect(_cal, cell), cell)


## Where the drop lands: the hour under the mouse, less how far into the job it was grabbed.
func _drop(p: Vector2) -> void:
	var at := cell_at(_cal, p)
	var d := _drag
	_drag = {}
	if at.x < 0:
		return
	var h := at.x * 24 + at.y - int(d.grab)
	if h < 0:
		h = 0
	var a: Dictionary = _actions()[int(d.index)]
	if h == StaffSchedule.start_of(a):
		return
	_status = JobCommands.move(Game.ctx, _selected, int(d.index), h / 24, h % 24)


func _act(h: Dictionary) -> void:
	var ctx := Game.ctx
	match h.kind:
		"officer":
			_selected = h.id
			_status = ""
			_mode = "plan"
			_confirm_dismiss = false
			_carry = {}
		"add":
			_open_jobs(h.rect)
		"shift":
			var o: Dictionary = _staff().officers[_selected]
			StaffCommands.set_shift(ctx, _selected, "night" if StaffSchedule.shift_id(o) == "day" else "day")
			_status = ""
		"coffee":
			_status = StaffCommands.buy_coffee_machine(ctx)
			if _status == "":
				_status = "The office has a coffee machine. Tired officers lose less."
		"hire":
			_mode = "plan" if _mode == "hire" else "hire"
			_status = ""
			_carry = {}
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


## Opens the job list, then the target list. The chosen job is planned at the
## given day and hour, or picked up by the mouse when there is none.
func _open_jobs(anchor: Rect2, at := Vector2i(-1, -1)) -> void:
	var ctx := Game.ctx
	var officer_id := _selected
	var done := func(job_id: String, target: String):
		if at.x >= 0:
			_status = JobCommands.plan(ctx, officer_id, job_id, target, at.x, at.y)
		else:
			_pick_up(job_id, target)
	var when := "%s %02d:00: " % [StaffSchedule.DAY_NAMES[at.x], at.y] if at.x >= 0 else ""
	_open_popup(anchor, when + "PICK A JOB", job_choices(ctx, officer_id, at), func(job: Dictionary):
		var ts := targets(ctx, job.id)
		if ts.size() == 1 and ts[0].id == "":
			done.call(job.id, "")
			return
		var ask := "ASK ABOUT WHAT?" if JobRules.job(job.id).get("target", "") == "gang_or_person" else "WHERE OR WHO?"
		_open_popup(anchor, when + ask, ts, func(t: Dictionary): done.call(job.id, t.id), at), at)


## A picked job follows the mouse until it is dropped on the diary.
func _pick_up(job_id: String, target: String) -> void:
	_carry = {"job": job_id, "target": target, "hours": JobRules.hours(JobRules.job(job_id))}
	_status = "CLICK THE DIARY TO PUT IT IN. RIGHT-CLICK TO DROP IT."


func _actions() -> Array:
	return _staff().assignments.get(_selected, [])


func _open_popup(anchor: Rect2, heading: String, options: Array, pick: Callable, cell := Vector2i(-1, -1)) -> void:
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
	if cell.x >= 0:   # beside the clicked hour, so it stays in view if there is room
		pos = Vector2(anchor.end.x + 2, anchor.position.y)
		if pos.x + w * cols > r.end.x:
			pos.x = anchor.position.x - w * cols - 2
		pos.y = minf(pos.y, r.end.y - h)
	pos.x = clampf(pos.x, r.position.x, r.end.x - w * cols)
	if pos.y + h > r.end.y:
		pos.y = maxf(r.position.y, anchor.position.y - h - 2)
	_popup = {"rect": Rect2(pos.round(), Vector2(w * cols, h)), "title": heading, "options": options, "pick": pick,
		"rows": rows, "col_w": w, "cell": cell}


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
	_hint = ""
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
	var row_h := mini(ROSTER_ROW, int((r.size.y - 40) / maxi(1, ids.size())))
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
		draw_texture_rect_region(_portrait(id), face, PortraitGenerator.crop(face_size))
		UiStyle.frame(self, face.grow(1), UiStyle.EDGE_HI if sel else UiStyle.EDGE)
		var parts := String(o.get("name", id)).to_upper().split(" ")
		var name_line := " ".join(parts.slice(1)) if parts.size() > 1 else parts[0]
		var tx := face.end.x + 6
		UiStyle.text(self, Vector2(tx, row.position.y + 3), _fit(name_line, int((row.end.x - tx) / 6)), UiStyle.TEXT, false)
		var actions: Array = _staff().assignments.get(id, [])
		var on := StaffSchedule.shift_hours(o)
		var busy := StaffSchedule.busy_hours(actions)
		var filled := 0
		for hh in StaffSchedule.WEEK_HOURS:
			if on[hh] and busy[hh]:
				filled += 1
		var total := StaffSchedule.shift_length(o)
		var ot := StaffSchedule.overtime_hours(o, actions)
		UiStyle.text(self, Vector2(tx, row.position.y + 14), "%s %dH/%d" % [StaffSchedule.shift_id(o).to_upper(), filled, total],
			UiStyle.ACCENT if filled < total else UiStyle.TEXT_DIM, false)
		_fill_bar(Rect2(tx, row.position.y + 25, row.end.x - tx - 4, 4), filled, total)
		if row_h >= 54:
			var line := "%d JOB%s" % [actions.size(), "" if actions.size() == 1 else "S"]
			UiStyle.text(self, Vector2(tx, row.position.y + 33), line, UiStyle.TEXT_DIM, false)
			if ot > 0:
				UiStyle.text(self, Vector2(tx + UiStyle.text_width(line) + 6, row.position.y + 33), "OT %dH" % ot, UiStyle.AMBER, false)
		_hits.append({"rect": row, "kind": "officer", "id": id})
		y += row_h
	var coffee := Rect2(r.position.x + 3, r.end.y - 33, r.size.x - 6, 14)
	if _staff().get("coffee_machine", false):
		UiStyle.text_centered(self, coffee, coffee.position.y + 3, "COFFEE MACHINE: YES", UiStyle.TEXT_DIM, false)
	else:
		draw_rect(coffee, UiStyle.PANEL_HI if coffee.has_point(_hover) else UiStyle.BG)
		UiStyle.frame(self, coffee, UiStyle.EDGE)
		UiStyle.text_centered(self, coffee, coffee.position.y + 3, "BUY COFFEE MACHINE $%d" % int(StaffSchedule.data().coffee_machine_cost), UiStyle.TEXT_DIM, false)
		_hits.append({"rect": coffee, "kind": "coffee"})
		if coffee.has_point(_hover):
			_hint = "TIRED OFFICERS WORK AT %d%% INSTEAD OF %d%%." % [roundi(float(StaffSchedule.data().tired_effect_coffee) * 100), roundi(float(StaffSchedule.data().tired_effect) * 100)]
	var hire := Rect2(r.position.x + 3, r.end.y - 17, r.size.x - 6, 14)
	var on := _mode == "hire"
	draw_rect(hire, UiStyle.PANEL_HI if on or hire.has_point(_hover) else UiStyle.BG)
	UiStyle.frame(self, hire, UiStyle.ACCENT if on else UiStyle.EDGE)
	var offers := (_staff().get("candidates", []) as Array).size()
	UiStyle.text_centered(self, hire, hire.position.y + 3, "+ HIRE (%d OFFERED)" % offers, UiStyle.TEXT if offers > 0 or on else UiStyle.TEXT_DIM, false)
	_hits.append({"rect": hire, "kind": "hire"})


func _fill_bar(r: Rect2, filled: int, total: int) -> void:
	draw_rect(r, UiStyle.PANEL_HI)
	draw_rect(Rect2(r.position, Vector2(floorf(r.size.x * clampf(float(filled) / maxf(1.0, total), 0.0, 1.0)), r.size.y)), UiStyle.ACCENT)


func _draw_detail(r: Rect2) -> void:
	draw_rect(r, UiStyle.BG)
	UiStyle.frame(self, r, UiStyle.EDGE)
	var ctx := Game.ctx
	var id := _selected
	var o: Dictionary = _staff().officers[id]
	var actions := _actions()
	var x := r.position.x + 6
	var y := r.position.y + 3
	UiStyle.text(self, Vector2(x, y), String(o.get("name", id)).to_upper(), UiStyle.TEXT, false)
	# buttons, right to left: dismiss, shift, add job
	var bx := r.end.x - 6
	var blocked := CommandQueries.dismiss_blocked(ctx)
	var dis_label := "SURE?" if _confirm_dismiss else "DISMISS"
	var dis := Rect2(bx - UiStyle.text_width(dis_label) - 10, y - 2, UiStyle.text_width(dis_label) + 10, 13)
	if blocked != "":
		UiStyle.frame(self, dis, UiStyle.EDGE)
		UiStyle.text_centered(self, dis, dis.position.y + 2, dis_label, UiStyle.EDGE, false)
		if dis.has_point(_hover):
			_hint = blocked
	else:
		draw_rect(dis, UiStyle.RED_DARK if dis.has_point(_hover) or _confirm_dismiss else UiStyle.BG)
		UiStyle.frame(self, dis, UiStyle.RED_DARK)
		UiStyle.text_centered(self, dis, dis.position.y + 2, dis_label, UiStyle.LIGHT if _confirm_dismiss else UiStyle.RED, false)
		_hits.append({"rect": dis, "kind": "dismiss"})
	var sh := StaffSchedule.shift(o)
	var premium := float(sh.get("premium", 0.0))
	var sh_label := "%s %02d-%02d%s" % [String(sh.name).to_upper(), int(sh.start), int(sh.end), " +%d%%" % roundi(premium * 100) if premium > 0 else ""]
	var shb := Rect2(dis.position.x - UiStyle.text_width(sh_label) - 14, y - 2, UiStyle.text_width(sh_label) + 10, 13)
	draw_rect(shb, UiStyle.PANEL_HI if shb.has_point(_hover) else UiStyle.PANEL)
	UiStyle.frame(self, shb, UiStyle.EDGE_HI)
	UiStyle.text_centered(self, shb, shb.position.y + 2, sh_label, UiStyle.TEXT, false)
	_hits.append({"rect": shb, "kind": "shift"})
	if shb.has_point(_hover):
		_hint = "CLICK TO SWAP TO THE %s SHIFT." % ("NIGHT" if StaffSchedule.shift_id(o) == "day" else "DAY")
	var add := Rect2(shb.position.x - 70, y - 2, 66, 13)
	var carrying := not _carry.is_empty()
	draw_rect(add, UiStyle.PANEL_HI if add.has_point(_hover) or carrying else UiStyle.PANEL)
	UiStyle.frame(self, add, UiStyle.ACCENT)
	UiStyle.text_centered(self, add, add.position.y + 2, "+ ADD JOB", UiStyle.TEXT, false)
	_hits.append({"rect": add, "kind": "add"})
	# skills, traits, pay
	y += 12
	var skills: Dictionary = o.get("skills", {})
	var sx := x
	for skill in ["focus", "investigation", "street"]:
		UiStyle.text(self, Vector2(sx, y), skill.left(3).to_upper(), UiStyle.TEXT_DIM, false)
		for k in 5:
			draw_rect(Rect2(sx + 20 + k * 5, y + 2, 4, 6), UiStyle.GREEN if k < int(skills.get(skill, 0)) else UiStyle.PANEL_HI)
		sx += 50
	var traits := String(o.get("personality", "")).to_upper()
	UiStyle.text(self, Vector2(sx, y), traits, UiStyle.TEXT, false)
	sx += UiStyle.text_width(traits) + 6
	if String(o.get("flaw", "")) != "":
		UiStyle.text(self, Vector2(sx, y), String(o.flaw).to_upper(), UiStyle.RED, false)
		sx += UiStyle.text_width(String(o.flaw).to_upper()) + 6
	UiStyle.text(self, Vector2(sx, y), "EXP %d" % int(o.get("experience", 0)), UiStyle.TEXT_DIM, false)
	var ot := StaffSchedule.overtime_hours(o, actions)
	var pay := "$%d/WK" % (int(o.get("wage", 0)) + StaffSchedule.shift_premium(o))
	if ot > 0:
		pay = "OT %dH $%d   %s" % [ot, StaffSchedule.overtime_pay(o, actions), pay]
	UiStyle.text(self, Vector2(r.end.x - 6 - UiStyle.text_width(pay), y), pay, UiStyle.AMBER if ot > 0 else UiStyle.GREEN, false)
	# the diary
	var top := y + 12
	var cal := Rect2(x + GUTTER, top + 10, r.end.x - 6 - x - GUTTER, 24 * HOUR_H)
	cal.size.x = floorf(cal.size.x / 7) * 7
	_cal = cal
	_draw_diary(cal, o, actions)


## The weekly diary: days across, hours down, the shift shaded.
func _draw_diary(cal: Rect2, o: Dictionary, actions: Array) -> void:
	var col := cal.size.x / 7
	var on := StaffSchedule.shift_hours(o)
	var hover: Vector2i = cell_at(cal, _hover) if _popup.is_empty() else _popup.get("cell", Vector2i(-1, -1))
	for d in 7:
		var cx := cal.position.x + d * col
		var head := Rect2(cx, cal.position.y - 10, col, 9)
		var weekend: bool = not (d in StaffSchedule.data().work_days)
		UiStyle.text_centered(self, head, head.position.y, StaffSchedule.DAY_NAMES[d], UiStyle.TEXT_DIM if not weekend else UiStyle.EDGE_HI, false)
		draw_rect(Rect2(cx, cal.position.y, col - 1, cal.size.y), UiStyle.BG)
		for h in 24:
			if on[d * 24 + h]:
				draw_rect(Rect2(cx, cal.position.y + h * HOUR_H, col - 1, HOUR_H), UiStyle.PANEL)
		if hover.x == d and _drag.is_empty() and _carry.is_empty():
			draw_rect(Rect2(cx, cal.position.y + hover.y * HOUR_H, col - 1, HOUR_H), UiStyle.PANEL_HI)
	for h in range(0, 25, 6):
		var ly := cal.position.y + h * HOUR_H
		draw_rect(Rect2(cal.position.x, ly, cal.size.x - 1, 1), UiStyle.TEXT_FAINT)
		if h < 24:
			UiStyle.text(self, Vector2(cal.position.x - GUTTER, ly + (1 if h > 0 else 0)), "%02d" % h, UiStyle.TEXT_DIM, false)
	for d in range(1, 7):
		draw_rect(Rect2(cal.position.x + d * col - 1, cal.position.y, 1, cal.size.y), UiStyle.EDGE)
	UiStyle.frame(self, cal.grow(1), UiStyle.EDGE)
	var coffee := bool(_staff().get("coffee_machine", false))
	var hover_block := block_at(_hover) if _drag.is_empty() and _carry.is_empty() else -1
	for i in actions.size():
		var a: Dictionary = actions[i]
		var moving: bool = not _drag.is_empty() and int(_drag.index) == i
		var tired := StaffSchedule.is_tired(o, actions, a)
		_draw_block(cal, o, a, tired, i == hover_block, moving)
		if i == hover_block:
			_hint = _block_info(o, actions, a, coffee)
	if hover.x >= 0 and hover_block < 0 and _popup.is_empty() and _drag.is_empty() and _carry.is_empty():
		_hint = "%s %02d:00. CLICK TO ADD A JOB HERE." % [StaffSchedule.DAY_NAMES[hover.x], hover.y]
	# a job being placed or moved, where it would land
	var ghost := {}
	if not _carry.is_empty():
		var at := cell_at(cal, _hover)
		if at.x >= 0:
			ghost = {"job": _carry.job, "target": _carry.target, "hours": _carry.hours, "day": at.x, "start": at.y}
			var why := StaffSchedule.fits(actions, at.x, at.y, int(_carry.hours))
			_draw_ghost(cal, ghost, why == "")
	elif not _drag.is_empty():
		var at := cell_at(cal, _hover)
		var a: Dictionary = actions[int(_drag.index)]
		if at.x >= 0:
			var h := maxi(at.x * 24 + at.y - int(_drag.grab), 0)
			ghost = {"job": a.job, "hours": a.hours, "day": h / 24, "start": h % 24}
			var why := StaffSchedule.fits(actions, h / 24, h % 24, int(a.get("hours", 1)), int(_drag.index))
			_draw_ghost(cal, ghost, why == "")


func _draw_block(cal: Rect2, o: Dictionary, a: Dictionary, tired: bool, hot: bool, moving: bool) -> void:
	var on := StaffSchedule.shift_hours(o)
	var j := JobRules.job(a.job)
	var rects := block_rects(cal, a)
	for k in rects.size():
		var br: Rect2 = rects[k]
		draw_rect(br, UiStyle.PANEL if moving else (UiStyle.EDGE if hot else UiStyle.PANEL_HI))
		# overtime hours get an amber strip down the left
		var first := StaffSchedule.start_of(a) if k == 0 else (StaffSchedule.start_of(a) / 24 + 1) * 24
		for h in range(int((br.size.y + 1) / HOUR_H)):
			var at := first + h
			if at < StaffSchedule.WEEK_HOURS and not on[at]:
				draw_rect(Rect2(br.position.x, br.position.y + h * HOUR_H, 3, HOUR_H), UiStyle.AMBER)
		UiStyle.frame(self, br, UiStyle.RED if tired else (UiStyle.EDGE_HI if hot else UiStyle.ACCENT))
		if k == 0 and br.size.y >= 11:
			var label := String(j.get("short", a.job))
			UiStyle.text(self, br.position + Vector2(4, 1), _fit(label, int((br.size.x - 6) / 6)), UiStyle.TEXT if not moving else UiStyle.TEXT_DIM, false)
			if br.size.y >= 22:
				var second := "%dH%s" % [int(a.get("hours", 1)), " ZZ" if tired else ""]
				if br.size.y < 31:   # too short for a target line: put it after the hours
					second = _fit(second + " " + target_name(Game.ctx, a).to_upper(), int((br.size.x - 6) / 6))
				UiStyle.text(self, br.position + Vector2(4, 11), second, UiStyle.RED if tired else UiStyle.TEXT_DIM, false)
			# the target underneath, wrapped over whatever lines the block has room for
			var lines: Array[String] = wrap_lines(target_name(Game.ctx, a).to_upper(), int(br.size.x) - 6, int((br.size.y - 21) / 10))
			for n in lines.size():
				UiStyle.text(self, br.position + Vector2(4, 21 + n * 10), lines[n], UiStyle.EDGE_HI if not moving else UiStyle.TEXT_DIM, false)


func _draw_ghost(cal: Rect2, a: Dictionary, ok: bool) -> void:
	for br: Rect2 in block_rects(cal, a):
		draw_rect(br, UiStyle.PANEL_HI)
		UiStyle.frame(self, br, UiStyle.GREEN if ok else UiStyle.RED)
	var rects := block_rects(cal, a)
	if not rects.is_empty() and (rects[0] as Rect2).size.y >= 11:
		UiStyle.text(self, (rects[0] as Rect2).position + Vector2(4, 1), String(JobRules.job(a.job).get("short", a.job)), UiStyle.TEXT, false)


func _block_info(o: Dictionary, actions: Array, a: Dictionary, coffee: bool) -> String:
	var parts := [action_label(Game.ctx, a), StaffSchedule.when_label(a), "%dH" % int(a.get("hours", 1))]
	var ot := StaffSchedule.action_overtime(o, a)
	if ot > 0:
		parts.append("%dH OVERTIME" % ot)
	var eff := StaffSchedule.effectiveness(o, actions, a, coffee)
	if eff < 1.0:
		parts.append("TIRED -%d%%" % roundi((1.0 - eff) * 100))
	return "  ".join(parts)


## Where an action sits on the diary: one rect, or two when it runs past midnight.
static func block_rects(cal: Rect2, a: Dictionary) -> Array:
	var col := cal.size.x / 7
	var out := []
	var at := StaffSchedule.start_of(a)
	var end := mini(StaffSchedule.end_of(a), StaffSchedule.WEEK_HOURS)
	while at < end:
		var d := at / 24
		var stop := mini(end, (d + 1) * 24)
		out.append(Rect2(cal.position.x + d * col + 1, cal.position.y + (at % 24) * HOUR_H,
			col - 3, (stop - at) * HOUR_H - 1))
		at = stop
	return out


## The day and hour under a point on the diary, or (-1, -1).
static func cell_at(cal: Rect2, p: Vector2) -> Vector2i:
	if not cal.has_point(p):
		return Vector2i(-1, -1)
	var col := cal.size.x / 7
	return Vector2i(clampi(int((p.x - cal.position.x) / col), 0, 6), clampi(int((p.y - cal.position.y) / HOUR_H), 0, 23))


## The box for one hour on the diary.
static func cell_rect(cal: Rect2, cell: Vector2i) -> Rect2:
	var col := cal.size.x / 7
	return Rect2(cal.position.x + cell.x * col, cal.position.y + cell.y * HOUR_H, col - 1, HOUR_H)


## Which of the selected officer's actions is under a point, or -1.
func block_at(p: Vector2) -> int:
	if _mode != "plan" or _cal.size.x <= 0:
		return -1
	var actions := _actions()
	for i in actions.size():
		for br: Rect2 in block_rects(_cal, actions[i]):
			if br.grow(1).has_point(p):
				return i
	return -1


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
		draw_texture_rect_region(_portrait(c.id, c), face, PortraitGenerator.crop(42))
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
		UiStyle.text(self, Vector2(tx, card.position.y + 37), "EXP %d   OFFER ENDS WK %d" % [int(c.get("experience", 0)),
			int(c.get("expires_week", 0))], UiStyle.TEXT_DIM, false)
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
	if _hint != "":
		msg = _hint.to_upper()
	if msg == "":
		var free := JobRules.money_free(Game.ctx)
		msg = "CLICK AN HOUR TO ADD A JOB. DRAG TO MOVE, RIGHT-CLICK TO REMOVE."
		if free >= 0:
			msg += "  MONEY PLANNED $%d, FREE $%d" % [JobRules.money_planned(Game.ctx), free]
	UiStyle.text(self, r.position + Vector2(2, 2), msg.left(int(r.size.x / 6)), UiStyle.AMBER if _status != "" and _hint == "" else UiStyle.TEXT_DIM, false)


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
		var label := String(o.label).to_upper()
		UiStyle.text(self, row.position + Vector2(7, 2), label if UiStyle.text_width(label) <= col_w - 10 else _fit(label, chars), UiStyle.TEXT if o.enabled else UiStyle.EDGE, false)
	if hint != "":
		_status = hint


static func _fit(s: String, chars: int) -> String:
	return s if s.length() <= chars else s.left(maxi(chars - 1, 1)) + "."
