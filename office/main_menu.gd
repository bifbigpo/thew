class_name MainMenu
extends Control
## The title screen the game opens on: the office at night behind the menu.
## New game, load, settings and exit, using the same panel as the Esc menu.

var _menu: OptionsMenu
var _bg: Texture2D


func _ready() -> void:
	_bg = GamePalette.texture("res://assets/office/office_bg.png")
	_menu = OptionsMenu.new()
	_menu.in_game = false
	_menu.position = Vector2(0, 40)
	_menu.size = Vector2(640, 320)
	add_child(_menu)
	if not _menu.visible:
		_menu.open()


func _draw() -> void:
	if _bg:
		draw_texture(_bg, Vector2.ZERO)
	draw_rect(Rect2(0, 0, 640, 360), Color(UiStyle.SHADOW, 0.75))
	var title := "WIRETAP"
	draw_set_transform(Vector2(floorf((640 - UiStyle.text_width(title) * 4) / 2.0), 30), 0.0, Vector2(4, 4))
	UiStyle.text(self, Vector2.ZERO, title, UiStyle.ACCENT)
	draw_set_transform(Vector2.ZERO)
