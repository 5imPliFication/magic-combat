class_name TestLabUI
extends Control
## Test Lab (F2): a small panel on the right for spawning enemies and flipping test cheats.
## Like the satchel it frees the mouse while open and the game keeps running.

const DUMMY_SCENE := preload("res://scenes/dummy.tscn")
const SWORDSMAN := preload("res://characters/swordsman.tres")
const ARENA_SCENE := "res://scenes/test_arena.tscn"
const MEADOW_SCENE := "res://scenes/main.tscn"
const DISTANCES := [15.0, 30.0, 60.0, 100.0]
const MARGIN := 20.0

## name -> how to build it. See _spawn().
const ENEMIES := {
	"Static": {behavior = TrainingDummy.Behavior.STATIC},
	"Moving": {behavior = TrainingDummy.Behavior.STRAFE, range = 12.0, speed = 12.0,
			color = Color(0.45, 0.6, 0.85)},
	"Flying": {behavior = TrainingDummy.Behavior.HOVER, range = 15.0, speed = 10.0,
			height = 12.0, color = Color(0.6, 0.85, 0.95)},
	"Immortal": {behavior = TrainingDummy.Behavior.STATIC, immortal = true,
			color = Color(0.95, 0.78, 0.35)},
	"Ranged": {behavior = TrainingDummy.Behavior.STRAFE, range = 6.0, speed = 5.0,
			ranged = true, color = Color(0.85, 0.45, 0.25)},
	"Melee": {behavior = TrainingDummy.Behavior.CHASE, speed = 9.0, melee = true,
			color = Color(0.75, 0.15, 0.15)},
}

var is_open := false

var _player: Player
var _panel: PanelContainer
var _distance_index := 1
var _distance_button: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group("right_panel")
	_player = get_tree().get_first_node_in_group("player") as Player
	_build()
	_panel.visible = false


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("test_lab") or (is_open and event.is_action_pressed("ui_cancel")):
		set_open(not is_open)
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	_panel.position = Vector2(size.x - _panel.size.x - MARGIN, MARGIN)


func set_open(open: bool) -> void:
	is_open = open
	_panel.visible = open
	_player.set_menu_open(&"test_lab", open)
	if open:
		get_tree().call_group("right_panel", "close_panel", self) # the Esc menu shares the spot


func close_panel(opener: Node) -> void:
	if opener != self and is_open:
		set_open(false)


# --- Building ----------------------------------------------------------------------

func _build() -> void:
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", UiStyle.panel())
	add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.custom_minimum_size.x = 220
	_panel.add_child(col)

	col.add_child(UiStyle.label("Test Lab", 14, Color(UiStyle.GOLD, 0.9)))

	# Spawning
	col.add_child(_heading("Spawn in front of you"))
	_distance_button = _button("", _cycle_distance)
	_update_distance_text()
	col.add_child(_distance_button)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	col.add_child(grid)
	for enemy_name: String in ENEMIES:
		var b := _button(enemy_name, _spawn.bind(enemy_name))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
	col.add_child(_button("Clear spawned enemies", _clear))

	# Cheats
	col.add_child(_heading("Cheats"))
	for entry in [
			["Infinite health", "infinite_health"],
			["Infinite energy", "infinite_energy"],
			["No cooldowns", "no_cooldowns"],
			["Infinite items", "infinite_items"],
			["Enemies passive", "enemies_passive"],
			["Freeze enemies", "enemies_frozen"],
			["Slow motion (0.3x)", "slow_motion"]]:
		var b := _button(entry[0], Callable())
		b.toggle_mode = true
		b.button_pressed = Cheats.get(entry[1])
		b.toggled.connect(func(on: bool) -> void: Cheats.set(entry[1], on))
		col.add_child(b)

	# Player & scene
	col.add_child(_heading("Player"))
	col.add_child(_button("Reset (refill, restock, respawn)", _reset_player))
	col.add_child(_button("Fill ultimate gauge", _fill_gauge))
	col.add_child(_button("Hurt yourself (150)", _player.take_damage.bind(150.0, Vector3.ZERO)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	col.add_child(row)
	for entry in [["Play mage", null], ["Play swordsman", SWORDSMAN]]:
		var b := _button(entry[0], _play_as.bind(entry[1]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = Cheats.character == entry[1]
		row.add_child(b)
	var scene := get_tree().current_scene
	var in_arena := scene != null and scene.scene_file_path == ARENA_SCENE
	col.add_child(_button("Go to meadow" if in_arena else "Go to test arena",
			_change_scene.bind(MEADOW_SCENE if in_arena else ARENA_SCENE)))


func _heading(text: String) -> Label:
	var l := UiStyle.label(text.to_upper(), 11, Color(UiStyle.GOLD, 0.6))
	l.add_theme_constant_override("line_spacing", 0)
	return l


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	UiStyle.style_button(b)
	if on_press.is_valid():
		b.pressed.connect(on_press)
	return b


# --- Actions -----------------------------------------------------------------------

func _cycle_distance() -> void:
	_distance_index = (_distance_index + 1) % DISTANCES.size()
	_update_distance_text()


func _update_distance_text() -> void:
	_distance_button.text = "Distance: %d m  (click to change)" % DISTANCES[_distance_index]


func _spawn(enemy_name: String) -> void:
	var spec: Dictionary = ENEMIES[enemy_name]
	var d: TrainingDummy = DUMMY_SCENE.instantiate()
	d.behavior = spec.behavior
	d.move_range = spec.get("range", 0.0)
	d.move_speed = spec.get("speed", 12.0)
	d.immortal = spec.get("immortal", false)
	d.respawns = false
	d.position = _spawn_point(spec.get("height", 0.0))
	if spec.get("ranged", false):
		d.add_child(RangedAttack.new())
	if spec.get("melee", false):
		d.add_child(MeleeAttack.new())
	d.add_to_group("lab_spawned")
	_enemy_parent().add_child(d)
	if spec.has("color"):
		d.set_body_color(spec.color)
	Fx.ring(d.get_parent(), d.global_position + Vector3.UP * 0.1, Vector3.UP, 2.5,
			Color(UiStyle.GOLD, 0.8), 0.4)


## In front of the camera at the chosen distance, a little to either side so spawns don't
## stack, pulled short of any wall in the way, and on top of whatever floor is there.
func _spawn_point(height: float) -> Vector3:
	var fwd := -_player.camera.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var side := fwd.cross(Vector3.UP)
	var from := _player.global_position + Vector3.UP * 1.5
	var dist: float = DISTANCES[_distance_index]
	var to := from + fwd * dist + side * randf_range(-6.0, 6.0)
	var space := _player.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	if hit:
		to = hit.position - (to - from).normalized() * 2.0
	var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			to + Vector3.UP * 3.0, to + Vector3.DOWN * 100.0, 1))
	var ground: Vector3 = down.position if down else Vector3(to.x, 0.0, to.z)
	return ground + Vector3.UP * height


func _enemy_parent() -> Node:
	var level := _player.get_parent()
	return level.get_node("Dummies") if level.has_node("Dummies") else level


func _clear() -> void:
	for n in get_tree().get_nodes_in_group("lab_spawned"):
		n.queue_free()


func _reset_player() -> void:
	_player.respawn()
	_player.get_node("Inventory").restock()


func _fill_gauge() -> void:
	var skills := _player.skills
	skills.gauge = skills.gauge_max


## Switches character: the scene reloads with the new one (spawned enemies are cleared).
func _play_as(def: CharacterDef) -> void:
	Cheats.character = def
	set_open(false)
	get_tree().reload_current_scene.call_deferred()


func _change_scene(path: String) -> void:
	set_open(false)
	get_tree().change_scene_to_file.call_deferred(path)
