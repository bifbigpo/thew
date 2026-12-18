class_name BoardCommands
extends RefCounted
## Player actions on the cork board: tie or cut a string, move a card.
## Strings can only join people the player knows about.


static func _s(ctx: GameContext) -> Dictionary:
	return ctx.state.section(&"board")


static func _pair(a: String, b: String) -> Array:
	return [a, b] if a < b else [b, a]


static func _known(ctx: GameContext, person_id: String) -> bool:
	return ctx.state.section(&"knowledge").get("people", {}).has(person_id)


static func has_link(ctx: GameContext, a: String, b: String) -> bool:
	return _s(ctx).get("links", []).has(_pair(a, b))


## Ties a string between two known people. False if it can't (same person,
## unknown person, or already tied).
static func add_link(ctx: GameContext, a: String, b: String) -> bool:
	if a == b or not _known(ctx, a) or not _known(ctx, b) or has_link(ctx, a, b):
		return false
	_s(ctx).links.append(_pair(a, b))
	return true


static func remove_link(ctx: GameContext, a: String, b: String) -> bool:
	var links: Array = _s(ctx).get("links", [])
	var i := links.find(_pair(a, b))
	if i < 0:
		return false
	links.remove_at(i)
	return true


static func links(ctx: GameContext) -> Array:
	return _s(ctx).get("links", [])


static func move(ctx: GameContext, person_id: String, pos: Vector2) -> void:
	_s(ctx).positions[person_id] = [roundi(pos.x), roundi(pos.y)]


## Where the card is pinned, or null if the player never moved it.
static func position(ctx: GameContext, person_id: String) -> Variant:
	var p: Variant = _s(ctx).get("positions", {}).get(person_id)
	return null if p == null else Vector2(p[0], p[1])
