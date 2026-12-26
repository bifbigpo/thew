extends GameModule
## Scene reports (Liam, 2026-12-22). When an officer visits a murder scene
## (the evidence module's liaise_scene job) they write up what they saw: the
## street, the victim, how it was done, what witnesses gave them and what was
## recovered. SceneWriter works out the story; its clues are true. Kept in the
## case files, opened from the CRIMES tab or the murder's card on the board.
##
## Events published: scene_report_filed {crime}.
##
## State section "scene_reports":
##   reports  crime id -> {crime, week (written), officer, scene, victim, how,
##            witnesses [text], clues [{kind (look, car, voice, gang), value, witness}],
##            items [knowledge item ids recovered there]}


func register(ctx: GameContext) -> void:
	# After the evidence module, which hands over what was found first.
	ctx.bus.subscribe(&"run_job", func(p: Dictionary):
		if p.job == "liaise_scene":
			_write(ctx, p))


func new_game(ctx: GameContext) -> void:
	state(ctx).reports = {}


func _write(ctx: GameContext, p: Dictionary) -> void:
	var crime: Dictionary = ctx.state.section(&"evidence").crimes.get(p.target, {})
	if crime.is_empty():
		return
	var items: Dictionary = ctx.state.section(&"knowledge").items
	var found: Array = items.keys().filter(func(i): return items[i].crime == p.target)
	found.sort()
	var report := SceneWriter.write(crime, ctx.state.section(&"city_sim"), rng(ctx))
	report.merge({"crime": p.target, "week": ctx.state.week, "officer": p.officer_name, "items": found})
	state(ctx).get_or_add("reports", {})[p.target] = report
	ctx.bus.publish(&"scene_report_filed", {"crime": p.target})
