class_name Settings
extends RefCounted
## Player settings, kept apart from save games in user://settings.cfg so they
## carry over between launches and new games. Settings live under a section
## and key, e.g. Settings.get_value("display", "fullscreen", false).

const PATH := "user://settings.cfg"
## Windowed sizes on offer: whole multiples of the 640x360 picture.
const WINDOW_SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]
const DEFAULT_WINDOW := Vector2i(1920, 1080)
const VOLUME_STEP := 10

static var _cfg: ConfigFile


static func _file() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(PATH)  # a missing file just means defaults
	return _cfg


static func get_value(section: String, key: String, default: Variant = null) -> Variant:
	return _file().get_value(section, key, default)


static func set_value(section: String, key: String, value: Variant) -> void:
	_file().set_value(section, key, value)
	_file().save(PATH)


## Forget the cached file, so the next read loads it again (tests use this).
static func reload() -> void:
	_cfg = null


static func fullscreen() -> bool:
	return get_value("display", "fullscreen", false)


static func window_size() -> Vector2i:
	return get_value("display", "window_size", DEFAULT_WINDOW)


## Master volume, 0-100.
static func volume() -> int:
	return get_value("sound", "master", 80)


## Puts the saved settings into effect. Called once at startup and after each change.
static func apply() -> void:
	var bus := AudioServer.get_bus_index("Master")
	var v := volume()
	AudioServer.set_bus_mute(bus, v == 0)
	AudioServer.set_bus_volume_db(bus, linear_to_db(v / 100.0) if v > 0 else -80.0)
	if DisplayServer.get_name() == "headless":
		return
	if fullscreen():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var want := window_size()
		var screen := DisplayServer.screen_get_usable_rect()
		if DisplayServer.window_get_size() != want:
			DisplayServer.window_set_size(want)
			DisplayServer.window_set_position(screen.position + (screen.size - want) / 2)
