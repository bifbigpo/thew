class_name SceneQueries
extends RefCounted
## Read-only questions about scene reports.

## The report on a crime, or {}.
static func report(ctx: GameContext, crime_id: String) -> Dictionary:
	return ctx.state.section(&"scene_reports").get("reports", {}).get(crime_id, {})
