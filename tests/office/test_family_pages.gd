extends TestCase
## The files' and wire's pages for families and witnesses, without drawing.

const LT := "lt_1_1"


func _game() -> GameContext:
	var ctx := GameContext.create(ModuleLoader.read_enabled())
	ctx.new_game(11)
	return ctx


func _find_relative(ctx: GameContext) -> String:
	for f: Dictionary in FamilyQueries.family(ctx, LT):
		if FamilyQueries.section(ctx).relatives.has(f.id) and f.kind != "kid":
			ctx.bus.publish(&"call_heard", {"call": {"topic": "family", "from": f.id, "to": LT}, "owner": LT})
			return f.id
	return ""


func test_a_relative_can_be_visited_from_the_file_and_the_staff_screen() -> void:
	var ctx := _game()
	check_eq(StaffScreen.targets(ctx, "talk_family").size(), 0, "nobody known at first")
	var relative := _find_relative(ctx)
	check_eq(StaffScreen.targets(ctx, "talk_family").map(func(t): return t.id), [relative], "offered once known")
	check(FilesScreen.press_job(ctx, "talk_family", relative).begins_with("Added."), "a press plans it")
	check(not FilesScreen.target_job(ctx, "talk_family", relative, "TALK").planned.is_empty(), "and it shows as planned")
	check(StaffScreen.target_name(ctx, {"job": "talk_family", "target": relative}).contains("'s "), "named by who they are to the suspect")
	FilesScreen.press_job(ctx, "talk_family", relative)
	check(JobCommands.planned(ctx, "talk_family", relative).is_empty(), "another press takes it off")


func test_family_on_the_wire_names_itself_and_takes_no_role_tag() -> void:
	var ctx := _game()
	var relative := _find_relative(ctx)
	var call := {"id": "i1", "lines": [{"speaker": "b", "text": "It's your mum."}], "names": [],
		"speakers": {"a": LT, "b": relative}, "attributed": {"a": LT, "b": ""}}
	check(WireScreen.relative_voice(ctx, call, "b") != "", "the voice is named")
	check_eq(WireScreen.relative_voice(ctx, call, "a"), "", "the suspect's is not")
	check_eq(WireScreen.tag_subjects(ctx, call, 0).map(func(s): return s.get("id", "")), [LT], "a clue is about the suspect")
