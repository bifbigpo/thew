class_name BoardChart
extends RefCounted
## The org chart on the cork board: a bracket of slots from the leader at the
## top down to the slingers on each corner, sized by content/board/org_chart.json.
## Pure layout, in board-canvas pixels; no game state.
##
## A slot: {id, tier, parent, small, rect}
##   tier    leader, outside, command, captain, lieutenant, corner_boss, corner or crew
##   parent  the slot above it in the bracket ("" for the leader)
##   label   outside slots only: the role the slot is for
##   small   crew slots are small photo tokens
## Corner slots take a place card (the corner itself); every other slot takes
## a person. Each corner hangs under its boss, and its slingers under it.

const PATH := "res://content/board/org_chart.json"

const CARD := Vector2(64, 76)     # a person card, also a full-size slot
const SMALL := Vector2(32, 38)    # a slinger token
const COL_W := 72.0               # one corner column
const POOL_W := 168.0             # loose suspects on the left
const ITEM_POOL_W := 168.0        # evidence, places and crimes on the right
const TOP := 22.0
const TIER_STEP := 92.0
const ITEM := Vector2(68, 44)
const PICTURE_ITEM := Vector2(68, 66)   # an evidence card with a picture
const CORNER_STEP := 60.0       # the corner row is shorter than a person row

static var _config: Dictionary = {}


static func config() -> Dictionary:
	if _config.is_empty():
		_config = Content.load_json(PATH)
	return _config


static func tier_label(tier: String) -> String:
	for t: Dictionary in config().tiers:
		if t.id == tier:
			return t.label
	return tier.to_upper()


static func tier_y(tier: String) -> float:
	var y := TOP
	for t: Dictionary in config().tiers:
		if t.id == tier:
			return y
		y += CORNER_STEP if t.id == "corner" else TIER_STEP
	return TOP


## True for slots that take a place card rather than a person.
static func takes_place(slot: Dictionary) -> bool:
	return slot.tier == "corner"


## Wide enough for every corner, and for the leader in the middle with the
## people outside the chain to one side.
static func chart_width() -> float:
	return maxf(_corners_width(), (1 + 2 * config().get("outside", []).size()) * COL_W)


static func _corners_width() -> float:
	var c := config()
	return maxi(1, int(c.captains)) * int(c.lieutenants) * int(c.corners_per_lieutenant) * COL_W


static func canvas_size() -> Vector2:
	var crew_rows := ceili(int(config().crew_per_corner) / 2.0)
	var bottom := tier_y("crew") + crew_rows * (SMALL.y + 4) + 16
	return Vector2(POOL_W + chart_width() + ITEM_POOL_W + 24, bottom)


static func chart_left() -> float:
	return POOL_W + 8


static func item_pool_left() -> float:
	return chart_left() + chart_width() + 16


## Every slot, top tier first.
static func slots() -> Array[Dictionary]:
	var c := config()
	var out: Array[Dictionary] = []
	var x0 := chart_left()
	var mid := x0 + chart_width() / 2.0
	out.append(_slot("leader", "leader", "", mid, false))
	# People outside the chain, on the leader's row to the right, tied to nobody.
	var outside: Array = c.get("outside", [])
	for i in outside.size():
		var slot := _slot(outside[i].id, "outside", "", x0 + chart_width() - (outside.size() - i - 0.5) * COL_W, false)
		slot.label = outside[i].label
		out.append(slot)
	var command := range(1, int(c.enforcers) + 1).map(func(e): return "enforcer_%d" % e)
	# With no captains the lieutenants hang off the right hand, so they stand in the middle.
	command.insert(0 if int(c.captains) > 0 else command.size() / 2, "right_hand")
	for i in command.size():
		var cx := mid + (i - (command.size() - 1) / 2.0) * COL_W
		out.append(_slot(command[i], "command", "leader", cx, false))
	var corners := int(c.corners_per_lieutenant)
	var lts := int(c.lieutenants)
	var lt_w := corners * COL_W
	for ci in maxi(1, int(c.captains)):
		var head := "right_hand"   # who the lieutenants answer to
		var crew_left := mid - _corners_width() / 2.0 + ci * lts * lt_w
		if int(c.captains) > 0:
			head = "captain_%d" % (ci + 1)
			out.append(_slot(head, "captain", "leader", crew_left + lts * lt_w / 2.0, false))
		for li in lts:
			var lt_id := "lt_%d_%d" % [ci + 1, li + 1]
			var lt_left := crew_left + li * lt_w
			out.append(_slot(lt_id, "lieutenant", head, lt_left + lt_w / 2.0, false))
			for k in corners:
				var cb_id := "cb_%d_%d_%d" % [ci + 1, li + 1, k + 1]
				var cx := lt_left + k * COL_W + COL_W / 2.0
				out.append(_slot(cb_id, "corner_boss", lt_id, cx, false))
				var corner_id := "corner_%d_%d_%d" % [ci + 1, li + 1, k + 1]
				var corner := _slot(corner_id, "corner", cb_id, cx, false)
				corner.rect = Rect2(Vector2(roundf(cx - ITEM.x / 2.0), tier_y("corner")), ITEM)
				out.append(corner)
				for m in int(c.crew_per_corner):
					var s := _slot("crew_%d_%d_%d_%d" % [ci + 1, li + 1, k + 1, m + 1], "crew", corner_id, cx, true)
					var col := m % 2
					var row := m / 2
					s.rect = Rect2(Vector2(cx - SMALL.x - 2 + col * (SMALL.x + 4), tier_y("crew") + row * (SMALL.y + 4)), SMALL)
					out.append(s)
	return out


## Ids of the slots meant for a role, in chart order; [] for a role without any.
static func slots_for_role(role: String) -> Array:
	return slots().filter(func(s):
		return s.id == role or s.tier == role or (role == "enforcer" and s.id.begins_with("enforcer_"))).map(func(s): return s.id)


static func _slot(id: String, tier: String, parent: String, cx: float, small: bool) -> Dictionary:
	var sz := SMALL if small else CARD
	return {"id": id, "tier": tier, "parent": parent, "small": small,
		"rect": Rect2(Vector2(roundf(cx - sz.x / 2.0), tier_y(tier)), sz)}


## Bracket line from a parent slot down to a child: down, across, down.
static func bracket(parent: Rect2, child: Rect2) -> PackedVector2Array:
	var a := Vector2(roundf(parent.get_center().x), parent.end.y)
	var b := Vector2(roundf(child.get_center().x), child.position.y)
	var mid_y := roundf((a.y + b.y) / 2.0)
	if child.size.y < CARD.y:  # corners and crew hang straight down
		mid_y = a.y + 3
	return PackedVector2Array([a, Vector2(a.x, mid_y), Vector2(b.x, mid_y), b])
