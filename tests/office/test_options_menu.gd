extends TestCase

const SAVE_DIR := "user://test_saves"


func _ids(menu: OptionsMenu) -> Array:
	return menu.rows().map(func(r: Dictionary) -> StringName: return r.id)


func test_in_game_menu_lists_liams_order() -> void:
	var menu := OptionsMenu.new()
	menu.open()
	check_eq(_ids(menu), [&"options", &"graphics", &"sound", &"save", &"load", &"exit_main", &"exit_windows"], "root rows in order")
	menu.free()


func test_escape_goes_back_then_closes() -> void:
	var menu := OptionsMenu.new()
	check(not menu.visible, "starts closed")
	menu.escape()
	check(menu.visible, "Esc opens it")
	menu.choose(&"graphics")
	check_eq(menu.page, &"graphics", "graphics page")
	menu.escape()
	check(menu.visible and menu.page == &"root", "Esc steps back to the first page")
	menu.escape()
	check(not menu.visible, "Esc on the first page closes it")
	menu.free()


func test_main_menu_never_closes() -> void:
	var menu := OptionsMenu.new()
	menu.in_game = false
	menu.open()
	check(&"new_game" in _ids(menu) and not (&"save" in _ids(menu)), "main menu has new game, no save")
	menu.escape()
	check(menu.visible, "Esc does not close the main menu")
	menu.free()


func test_leaving_asks_first() -> void:
	var menu := OptionsMenu.new()
	menu.open()
	menu.choose(&"exit_windows")
	check_eq(menu.page, &"confirm", "confirm page")
	menu.choose(&"back")
	check_eq(menu.page, &"root", "NO returns to the menu")
	menu.free()


func test_rows_fit_inside_the_panel() -> void:
	var menu := OptionsMenu.new()
	menu.size = Vector2(640, 360)
	for page in [&"root", &"options", &"graphics", &"sound", &"save", &"confirm"]:
		menu._go(page)
		var panel := menu._panel_rect()
		for i in menu.rows().size():
			check(panel.encloses(menu._row_rect(i)), "%s row %d inside panel" % [page, i])
	menu._go(&"root")
	check_eq(menu._hit(menu._row_rect(2).get_center()), 2, "clicking a row hits it")
	menu.free()


func test_save_slots_round_trip() -> void:
	SaveSlots.dir = SAVE_DIR
	var ctx := GameContext.create(PackedStringArray())
	ctx.new_game(5)
	ctx.state.week = 4
	check(not SaveSlots.exists(2) or DirAccess.remove_absolute(SaveSlots.path(2)) == OK, "slot starts empty")
	check_eq(SaveSlots.describe(2), "EMPTY", "empty slot")
	check_eq(SaveSlots.save(ctx, 2), OK, "saved")
	check(SaveSlots.describe(2).begins_with("WEEK 4 "), "slot shows the week: " + SaveSlots.describe(2))
	var other := GameContext.create(PackedStringArray())
	check_eq(SaveSlots.load_into(other, 2), OK, "loaded")
	check_eq(other.state.week, 4, "week restored")
	DirAccess.remove_absolute(SaveSlots.path(2))
	SaveSlots.dir = SaveSlots.DIR


func test_settings_persist_and_step() -> void:
	var before: int = Settings.volume()
	Settings.set_value("sound", "master", 50)
	Settings.reload()
	check_eq(Settings.volume(), 50, "value read back from disk")
	var menu := OptionsMenu.new()
	menu.choose(&"volume", true)
	check_eq(Settings.volume(), 60, "right half turns it up")
	menu.choose(&"volume", false)
	menu.choose(&"volume", false)
	check_eq(Settings.volume(), 40, "left half turns it down")
	Settings.set_value("sound", "master", before)
	menu.free()


func test_palette_switch_recolours_and_persists() -> void:
	var before: String = GamePalette.variant
	var standard_bg := UiStyle.BG
	var menu := OptionsMenu.new()
	menu._go(&"options")
	check_eq(menu.rows()[0].id, &"palette", "options page has the palette switch")
	GamePalette.set_variant("")
	menu.choose(&"palette", true)
	check_eq(GamePalette.variant, "grime", "next palette is grime")
	check_eq(Settings.get_value("graphics", "palette", ""), "grime", "choice saved")
	check(UiStyle.BG != standard_bg, "UI colours follow the palette")
	check_eq(menu.rows()[0].value, "< GRIME >", "row shows the palette")
	menu.choose(&"palette", false)
	check_eq(GamePalette.variant, "", "back to standard")
	check_eq(UiStyle.BG, standard_bg, "standard colours again")
	OptionsMenu.reopen_page = &""
	Settings.set_value("graphics", "palette", before)
	GamePalette.set_variant(before)
	menu.free()


func test_links_follow_the_palette() -> void:
	var before: String = GamePalette.variant
	GamePalette.set_variant("")
	var standard := UiStyle.LINK
	GamePalette.set_variant("neon")
	check_eq(UiStyle.LINK, GamePalette.snap(Color("7a1424")), "links are drawn in the shown palette")
	GamePalette.set_variant("")
	check_eq(UiStyle.LINK, standard, "and back")
	GamePalette.set_variant(before)
