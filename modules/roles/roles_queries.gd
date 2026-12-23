class_name RolesQueries
extends RefCounted
## Read-only questions about role clues and the names heard on the wire.
##
## A clue's subject is a known person's id, or a heard name as "name/<name>".
## Once a name is matched to a person its clues count for that person, and
## unmatching takes them back.

const NAME_PREFIX := "name/"


## The section, with its keys filled in (saves from before this module lack them).
static func section(ctx: GameContext) -> Dictionary:
	var s := ctx.state.section(&"roles")
	s.get_or_add("names", {})
	s.get_or_add("clues", [])
	s.get_or_add("next_clue", 1)
	return s


## Heard names not yet matched to anyone, in order.
static func open_names(ctx: GameContext) -> Array:
	var names: Dictionary = section(ctx).names
	var out: Array = names.keys().filter(func(n): return names[n].matched == "")
	out.sort()
	return out


## The heard name matched to a person, or "".
static func matched_name(ctx: GameContext, person_id: String) -> String:
	var names: Dictionary = section(ctx).names
	for n: String in names:
		if names[n].matched == person_id:
			return n
	return ""


## Who a name on a call means, as far as the unit knows: the person known by
## that street name, else the heard name itself.
static func subject_for_name(ctx: GameContext, name: String) -> String:
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	for person_id: String in knowledge.people:
		if KnowledgeQueries.fact(knowledge, person_id, "street_name") == name:
			return person_id
	return NAME_PREFIX + name


## A subject after matching: the matched person, or the subject unchanged.
static func resolve(ctx: GameContext, subject: String) -> String:
	if not subject.begins_with(NAME_PREFIX):
		return subject
	var entry: Dictionary = section(ctx).names.get(subject.trim_prefix(NAME_PREFIX), {})
	return entry.matched if entry.get("matched", "") != "" else subject


## What to call a subject. Someone with no known name goes by the one the
## player matched to them, with a question mark: it's a guess.
static func subject_name(ctx: GameContext, subject: String) -> String:
	if subject.begins_with(NAME_PREFIX):
		return subject.trim_prefix(NAME_PREFIX)
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	var name := KnowledgeQueries.display_name(knowledge, subject)
	var guess := matched_name(ctx, subject)
	if guess == "" or KnowledgeQueries.knows(knowledge, subject, "name") or KnowledgeQueries.knows(knowledge, subject, "street_name"):
		return name
	return "%s (%s?)" % [name, guess]


## Clues that count for a person or a still unmatched name.
static func clues_on(ctx: GameContext, subject: String) -> Array:
	return section(ctx).clues.filter(func(c): return resolve(ctx, c.subject) == subject)


static func clues_on_line(ctx: GameContext, intercept_id: String, line: int) -> Array:
	return section(ctx).clues.filter(func(c): return c.call == intercept_id and c.line == line)


## How many pieces of evidence point to each role: role -> count. Lines
## tagged in the same call are one piece.
static func tally(ctx: GameContext, subject: String) -> Dictionary:
	var pieces := {}
	for c: Dictionary in clues_on(ctx, subject):
		pieces.get_or_add(c.role, {})[c.call if c.call != "" else c.id] = true
	var out := {}
	for role: String in pieces:
		out[role] = pieces[role].size()
	return out


## The role most clues point to: {role, count}, or {} with no clues. On a tie
## the newest clue decides.
static func leading(ctx: GameContext, subject: String) -> Dictionary:
	var counts := tally(ctx, subject)
	var best := {}
	var clues := clues_on(ctx, subject)
	clues.reverse()
	for c: Dictionary in clues:
		if best.is_empty() or counts[c.role] > best.count:
			best = {"role": c.role, "count": counts[c.role]}
	return best


## The role an officer has confirmed for a person, or "".
static func confirmed(ctx: GameContext, person_id: String) -> String:
	return section(ctx).get_or_add("confirmed", {}).get(person_id, "")


## Why the confirm role job can't be given on this person, or "".
static func check_confirm(ctx: GameContext, person_id: String) -> String:
	var need := int(RolesRules.data().clues_needed)
	var lead := leading(ctx, person_id)
	if lead.is_empty() or lead.count < need:
		return "Needs %d role clues pointing the same way: %d so far. Tag lines on the wire." % [need, lead.get("count", 0)]
	if confirmed(ctx, person_id) == lead.role:
		return "Already confirmed: %s." % RolesRules.role_name(lead.role).to_lower()
	return ""
