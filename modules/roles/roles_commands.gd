class_name RolesCommands
extends RefCounted
## Player commands on role clues. Each returns "" on success, or why not.


## Tags a line of a call as a clue that someone has a role. subject is a known
## person's id or "name/<name>". The same person on the same line is retagged.
static func tag(ctx: GameContext, intercept_id: String, line: int, subject: String, role: String) -> String:
	var i := WiretapQueries.intercept(ctx.state.section(&"wiretap"), intercept_id)
	if i.is_empty() or line < 0 or line >= i.lines.size():
		return "No such line."
	if not RolesRules.has_role(role):
		return "No such role."
	var s := RolesQueries.section(ctx)
	if subject.begins_with(RolesQueries.NAME_PREFIX):
		if not s.names.has(subject.trim_prefix(RolesQueries.NAME_PREFIX)):
			return "Nobody has said that name."
	elif not ctx.state.section(&"knowledge").people.has(subject):
		return "The unit doesn't know that person."
	untag(ctx, intercept_id, line, subject)
	ctx.bus.publish(&"role_clue_found", {"subject": subject, "role": role, "call": intercept_id, "line": line,
		"detail": String(i.lines[line].text).replace("[", "").replace("]", ""), "source": "wire, week %d" % int(i.week)})
	return ""


## Takes a tag off a line.
static func untag(ctx: GameContext, intercept_id: String, line: int, subject: String) -> void:
	var s := RolesQueries.section(ctx)
	var who := RolesQueries.resolve(ctx, subject)
	s.clues = s.clues.filter(func(c): return not (c.call == intercept_id and c.line == line
		and RolesQueries.resolve(ctx, c.subject) == who))


## Says a name heard on the wire belongs to a known person. The player's
## guess: nothing says whether it's right. A person has one matched name.
static func match_name(ctx: GameContext, name: String, person_id: String) -> String:
	var s := RolesQueries.section(ctx)
	var knowledge: Dictionary = ctx.state.section(&"knowledge")
	if not s.names.has(name):
		return "Nobody has said that name."
	if not knowledge.people.has(person_id):
		return "The unit doesn't know that person."
	var known_as := KnowledgeQueries.fact(knowledge, person_id, "street_name")
	if known_as != "" and known_as != name:
		return "They go by %s." % known_as
	unmatch_name(ctx, RolesQueries.matched_name(ctx, person_id))
	s.names[name].matched = person_id
	return ""


static func unmatch_name(ctx: GameContext, name: String) -> void:
	var s := RolesQueries.section(ctx)
	if s.names.has(name):
		s.names[name].matched = ""
