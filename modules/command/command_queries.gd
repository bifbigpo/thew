class_name CommandQueries
extends RefCounted
## Read-only questions about the command state section.

const RULES_PATH := "res://content/command/command.json"

static var _rules: Dictionary = {}


## A word for command's mood at this satisfaction, for screens.
static func mood(satisfaction: int) -> String:
	if _rules.is_empty():
		_rules = Content.load_json(RULES_PATH)
	var out := ""
	for m: Array in _rules.moods:
		if satisfaction >= int(m[0]):
			out = m[1]
	return out


## Why the unit can't let an officer go now, or "" (Liam: command must be at 60+).
static func dismiss_blocked(ctx: GameContext) -> String:
	if not ctx.has_module(&"command"):
		return ""
	if _rules.is_empty():
		_rules = Content.load_json(RULES_PATH)
	var need := int(_rules.get("min_satisfaction_to_dismiss", 0))
	var have := int(ctx.state.section(&"command").satisfaction)
	if have < need:
		return "Command won't sign off on letting an officer go below %d satisfaction (now %d)." % [need, have]
	return ""
