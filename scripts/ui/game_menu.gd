class_name GameMenu
extends Control
## In-game menu on Esc: a column on the right, with Settings opening beside it.
## Like every combat menu it keeps clear of the screen centre and the game keeps running
## (combat-rules, section 5); Esc again, or Resume, closes it.

const TITLE_SCENE := "res://scenes/title.tscn"
const SWORDSMAN := preload("res://characters/swordsman.tres")
const MARGIN := 20.0
const TOP := 140.0 ## below the controls help lines

var is_open := false

var _player: Player
var _menu: PanelContainer
var _settings: SettingsPanel


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group("right_panel")
	_player = get_tree().get_first_node_in_group("player") as Player
	_build()
	_menu.visible = false
	_settings.visible = false


## After the other menus: if one of them is open, Esc closes it and never gets here.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		set_open(not is_open)
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not is_open:
		return
	_menu.position = Vector2(size.x - _menu.size.x - MARGIN, TOP)
	_settings.position = Vector2(_menu.position.x - _settings.size.x - 8, TOP)


func set_open(open: bool) -> void:
	is_open = open
	if open:
		_player.set_menu_open(&"game_menu", true) # register first, so the mouse doesn't jump
		get_tree().call_group("right_panel", "close_panel", self)
	_menu.visible = open
	_settings.visible = false
	if not open:
		_player.set_menu_open(&"game_menu", false)


## Another right-side panel opened.
func close_panel(opener: Node) -> void:
	if opener != self and is_open:
		set_open(false)


func _build() -> void:
	_menu = PanelContainer.new()
	_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	_menu.add_theme_stylebox_override("panel", UiStyle.panel())
	add_child(_menu)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.custom_minimum_size.x = 220
	_menu.add_child(col)
	col.add_child(UiStyle.label("Menu", 14, Color(UiStyle.GOLD, 0.9)))
	col.add_child(UiStyle.label("the fight goes on while this is open", 11, Color(1, 1, 1, 0.4)))
	col.add_child(_button("Resume", set_open.bind(false)))
	col.add_child(_button("Settings", func() -> void: _settings.visible = not _settings.visible))
	col.add_child(_button("Restart", _reload))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	col.add_child(row)
	for entry in [["Mage", null], ["Swordsman", SWORDSMAN]]:
		var b := _button(entry[0], _play_as.bind(entry[1]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = Cheats.character == entry[1]
		row.add_child(b)

	col.add_child(_button("Main menu", _to_title))
	col.add_child(_button("Quit to desktop", func() -> void: get_tree().quit()))

	_settings = SettingsPanel.new()
	_settings.closed.connect(func() -> void: _settings.visible = false)
	add_child(_settings)


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	UiStyle.style_button(b, 13)
	b.pressed.connect(on_press)
	return b


func _reload() -> void:
	set_open(false)
	get_tree().reload_current_scene.call_deferred()


func _play_as(def: CharacterDef) -> void:
	Cheats.character = def
	_reload()


func _to_title() -> void:
	set_open(false)
	get_tree().change_scene_to_file.call_deferred(TITLE_SCENE)
