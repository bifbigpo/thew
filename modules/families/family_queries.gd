class_name FamilyQueries
extends RefCounted
## Read-only questions about gang members' families. The screens show only
## relatives the unit has found (known).

const PATH := "res://content/families/families.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = Content.load_json(PATH)
	return _data


## The section, with its keys filled in (saves from before this module lack them).
static func section(ctx: GameContext) -> Dictionary:
	var s := ctx.state.section(&"families")
	for key in ["relatives", "kin", "known"]:
		s.get_or_add(key, {})
	return s


## Everyone related to a member: relatives outside the gang and kin in it.
## Each {id, kind}: what they are to the member.
static func family(ctx: GameContext, person_id: String) -> Array:
	var s := section(ctx)
	var out := []
	for id: String in s.relatives:
		if s.relatives[id].of.has(person_id):
			out.append({"id": id, "kind": s.relatives[id].kind})
	for id: String in s.kin.get(person_id, {}):
		out.append({"id": id, "kind": s.kin[person_id][id]})
	return out


## The family the unit knows of: as family().
static func known(ctx: GameContext, person_id: String) -> Array:
	return family(ctx, person_id).filter(func(f): return is_known(ctx, person_id, f.id))


static func is_known(ctx: GameContext, person_id: String, relative_id: String) -> bool:
	return section(ctx).known.has("%s|%s" % [person_id, relative_id])


## "mother", or for a relative by sex "brother", "daughter", "girlfriend".
static func kind_name(ctx: GameContext, relative_id: String, kind: String) -> String:
	var woman := sex(ctx.state.section(&"city_sim").people[relative_id].name) == "f"
	match kind:
		"partner":
			return "girlfriend" if woman else "boyfriend"
		"sibling":
			return "sister" if woman else "brother"
		"kid":
			return "daughter" if woman else "son"
	return kind


static func sex(full_name: String) -> String:
	var first := full_name.get_slice(" ", 0)
	if first in data().women:
		return "f"
	if first in data().men:
		return "m"
	return PortraitGenerator.traits_for_name(full_name).get("sex", "m")


## Who a relative belongs to, for a job aimed at them: the first member the
## unit knows them through, or "".
static func through(ctx: GameContext, relative_id: String) -> String:
	for key: String in section(ctx).known:
		if key.get_slice("|", 1) == relative_id:
			return key.get_slice("|", 0)
	return ""


## Known relatives an officer could talk to, in id order.
static func talkable(ctx: GameContext) -> Array:
	var out: Array = section(ctx).relatives.keys().filter(func(id): return check_talk(ctx, id) == "")
	out.sort()
	return out


## "Marie Kerr (Smoke's mother)"
static func label(ctx: GameContext, relative_id: String) -> String:
	var name: String = ctx.state.section(&"city_sim").people[relative_id].name
	var member := through(ctx, relative_id)
	if member == "":
		return name
	return "%s (%s's %s)" % [name, member_name(ctx, member), kind_name(ctx, relative_id, section(ctx).relatives[relative_id].kind)]


## "Marie Kerr (mother)": a relative as listed beside the member.
static func short_label(ctx: GameContext, person_id: String, relative_id: String) -> String:
	for f: Dictionary in family(ctx, person_id):
		if f.id == relative_id:
			return "%s (%s)" % [ctx.state.section(&"city_sim").people[relative_id].name, kind_name(ctx, relative_id, f.kind)]
	return ""


## Who a voice on the wire is, when it is family the unit has found:
## "Smoke's mother", or "".
static func voice(ctx: GameContext, person_id: String) -> String:
	var record: Dictionary = section(ctx).relatives.get(person_id, {})
	var member := through(ctx, person_id) if not record.is_empty() else ""
	return "" if member == "" else "%s's %s" % [member_name(ctx, member), kind_name(ctx, person_id, record.kind)]


## What the unit calls the member: their file's name, or a murder victim's.
static func member_name(ctx: GameContext, person_id: String) -> String:
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	if knowledge.people.has(person_id):
		return KnowledgeQueries.display_name(knowledge, person_id)
	return ctx.state.section(&"city_sim").people[person_id].name


static func check_talk(ctx: GameContext, relative_id: String) -> String:
	var r: Dictionary = section(ctx).relatives.get(relative_id, {})
	if r.is_empty() or through(ctx, relative_id) == "":
		return "The unit doesn't know them."
	if r.kind == "kid":
		return "Leave the kids out of it."
	return ""


## The murder of someone, as the police know it, or {}.
static func murder_of(ctx: GameContext, person_id: String) -> Dictionary:
	for i: Dictionary in ctx.state.section(&"knowledge").incidents:
		if i.kind == "murder" and i.victim == person_id:
			return i
	return {}
