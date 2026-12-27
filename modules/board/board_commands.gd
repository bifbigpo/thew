class_name BoardCommands
extends RefCounted
## Player actions on the cork board: put a suspect in an org-chart slot, take
## them out, move a loose card, tie or cut a string between a person and a
## piece of evidence, a place or a crime. Placements are the player's guess
## and are never checked against the truth.


static func _s(ctx: GameContext) -> Dictionary:
	var s := ctx.state.section(&"board")
	for key in ["slots", "positions"]:
		if not s.has(key):
			s[key] = {}
	if not s.has("links"):
		s.links = []
	return s


static func _pair(a: String, b: String) -> Array:
	return [a, b] if a < b else [b, a]


static func is_person(ctx: GameContext, id: String) -> bool:
	return ctx.state.section(&"knowledge").get("people", {}).has(id)


# ---------------------------------------------------------------- slots

## The person in a slot, or "".
static func in_slot(ctx: GameContext, slot_id: String) -> String:
	return _s(ctx).slots.get(slot_id, "")


## The slot a person is in, or "".
static func slot_of(ctx: GameContext, person_id: String) -> String:
	var slots: Dictionary = _s(ctx).slots
	for slot_id: String in slots:
		if slots[slot_id] == person_id:
			return slot_id
	return ""


## Puts a card in a slot: a known person, or a place card ("place/<id>") for a
## corner slot. Whoever was there swaps into the card's old slot, or comes
## loose at the card's old spot if it had no slot. Which slot takes which kind
## of card is BoardChart.takes_place.
static func place(ctx: GameContext, slot_id: String, person_id: String) -> bool:
	if not (is_person(ctx, person_id) or person_id.begins_with("place/")):
		return false
	var s := _s(ctx)
	var old_slot := slot_of(ctx, person_id)
	if old_slot == slot_id:
		return true
	var other: String = s.slots.get(slot_id, "")
	if old_slot != "":
		s.slots.erase(old_slot)
	if other != "":
		if old_slot != "":
			s.slots[old_slot] = other
		else:
			var spot: Variant = s.positions.get(person_id)
			if spot != null:
				s.positions[other] = spot
			else:
				s.positions.erase(other)
	s.slots[slot_id] = person_id
	s.positions.erase(person_id)
	return true


## Puts someone whose role is confirmed in a slot for that role: the one they
## are in if it fits, else the first free one, else one holding a player's
## guess, who comes loose. False if every slot holds someone confirmed.
static func place_role(ctx: GameContext, person_id: String, role: String) -> bool:
	var fits := BoardChart.slots_for_role(role)
	if slot_of(ctx, person_id) in fits:
		return true
	var free := fits.filter(func(slot): return in_slot(ctx, slot) == "")
	if free.is_empty():
		free = fits.filter(func(slot): return not ctx.has_module(&"roles") or RolesQueries.confirmed(ctx, in_slot(ctx, slot)) != role)
	if free.is_empty():
		return false
	return settle(ctx, free[0], person_id)


## Puts someone in a slot that is theirs by right. Whoever was there comes
## loose; they aren't swapped into the slot this person leaves.
static func settle(ctx: GameContext, slot_id: String, person_id: String) -> bool:
	_s(ctx).slots.erase(slot_of(ctx, person_id))
	return place(ctx, slot_id, person_id)


## Takes a card out of the chart and leaves it loose at pos.
static func unplace(ctx: GameContext, person_id: String, pos: Vector2) -> void:
	var slot_id := slot_of(ctx, person_id)
	if slot_id != "":
		_s(ctx).slots.erase(slot_id)
	move(ctx, person_id, pos)


# ---------------------------------------------------------------- loose cards

static func move(ctx: GameContext, card_id: String, pos: Vector2) -> void:
	_s(ctx).positions[card_id] = [roundi(pos.x), roundi(pos.y)]


## Where a loose card sits, or null if the player never moved it.
static func position(ctx: GameContext, card_id: String) -> Variant:
	var p: Variant = _s(ctx).positions.get(card_id)
	return null if p == null else Vector2(p[0], p[1])


# ---------------------------------------------------------------- strings

static func has_link(ctx: GameContext, a: String, b: String) -> bool:
	return _s(ctx).links.has(_pair(a, b))


## Ties a string from a known person to an item card. False if it can't.
static func add_link(ctx: GameContext, a: String, b: String) -> bool:
	if a == b or is_person(ctx, a) == is_person(ctx, b):
		return false  # needs exactly one person; the chart ties people together
	if not (is_person(ctx, a) or is_person(ctx, b)) or has_link(ctx, a, b):
		return false
	_s(ctx).links.append(_pair(a, b))
	return true


static func remove_link(ctx: GameContext, a: String, b: String) -> bool:
	var links: Array = _s(ctx).links
	var i := links.find(_pair(a, b))
	if i < 0:
		return false
	links.remove_at(i)
	return true


static func links(ctx: GameContext) -> Array:
	return _s(ctx).links
