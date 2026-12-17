class_name StaffScreen
extends CloseupScreen
## The squad close-up: a portrait card per officer with skills and traits.
## Portrait looks come from content/portraits/officers.json; mood and flaws
## follow the officer's personality and flaw.

const LOOKS_PATH := "res://content/portraits/officers.json"
const CARD_W := 196

var _looks: Dictionary = {}


func _ready() -> void:
	super()
	title = "THE SQUAD"
	_looks = Content.load_json(LOOKS_PATH)
	refresh()


func refresh() -> void:
	subtitle = ""
	placeholder = ""
	if not Game.ctx.has_module(&"staff"):
		placeholder = "Staff module is switched off."
	queue_redraw()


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


func _draw() -> void:
	super()
	if not Game.ctx.has_module(&"staff"):
		return
	var officers: Dictionary = Game.ctx.state.section(&"staff").get("officers", {})
	var ids := officers.keys()
	var r := content_rect()
	var gap := floorf((r.size.x - ids.size() * CARD_W) / maxf(1, ids.size() + 1))
	for n in ids.size():
		var id: String = ids[n]
		var o: Dictionary = officers[id]
		var card := Rect2(r.position.x + gap + n * (CARD_W + gap), r.position.y, CARD_W, r.size.y)
		draw_rect(card, UiStyle.BG)
		UiStyle.frame(self, card, UiStyle.EDGE)
		var entry: Dictionary = _looks.get("officers", {}).get(id, {})
		var tex := PortraitGenerator.texture(int(entry.get("seed", hash(id))), "staff", portrait_traits(id, o, _looks))
		var pr := Rect2(card.position + Vector2(6, 6), Vector2(96, 96))
		draw_texture(tex, pr.position)
		UiStyle.frame(self, pr.grow(1), UiStyle.EDGE_HI)
		var tx := pr.end.x + 8
		var ty := pr.position.y + 2
		for part in String(o.get("name", id)).to_upper().split(" "):
			UiStyle.text(self, Vector2(tx, ty), part, UiStyle.TEXT)
			ty += 11
		ty += 4
		UiStyle.text(self, Vector2(tx, ty), "AP %d" % StaffRules.action_points(o), UiStyle.ACCENT)
		ty += 11
		UiStyle.text(self, Vector2(tx, ty), "EXP %d" % int(o.get("experience", 0)), UiStyle.TEXT_DIM)
		var sy := pr.end.y + 10
		var skills: Dictionary = o.get("skills", {})
		for skill in ["focus", "investigation", "street"]:
			var v := int(skills.get(skill, 0))
			UiStyle.text(self, Vector2(card.position.x + 8, sy), skill.to_upper(), UiStyle.TEXT_DIM)
			for k in 5:
				var pip := Rect2(card.position.x + 104 + k * 9, sy, 7, 7)
				draw_rect(pip, UiStyle.GREEN if k < v else UiStyle.PANEL_HI)
			sy += 12
		sy += 4
		var personality := String(o.get("personality", ""))
		var flaw := String(o.get("flaw", ""))
		UiStyle.text(self, Vector2(card.position.x + 8, sy), personality.to_upper(), UiStyle.TEXT)
		if flaw != "":
			UiStyle.text(self, Vector2(card.position.x + 8, sy + 12), flaw.to_upper(), UiStyle.RED)
