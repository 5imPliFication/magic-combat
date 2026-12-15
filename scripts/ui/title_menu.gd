extends Node3D
## Title screen: the menu on the left, the chosen fighter turning slowly on a stone dais on
## the right. Everything is built here, so title.tscn is just this script on a Node3D.

const PLAYER_SCENE := preload("res://scenes/player.tscn") # the mage's model lives inside it
const SWORDSMAN := preload("res://characters/swordsman.tres")
const ARENA_SCENE := "res://scenes/test_arena.tscn"
const MEADOW_SCENE := "res://scenes/main.tscn"

const FIGHTERS := [
	["Mage", null, "Homing bolts from range. Hold to rapid-fire, charge for a heavy bolt."],
	["Swordsman", SWORDSMAN, "Wide sword sweeps, block and shield bash, hooks and leaps to close in."],
]

var _models: Array[Node3D] = []
var _fighter_buttons: Array[Button] = []
var _blurb: Label
var _settings: SettingsPanel
var _menu: VBoxContainer
var _pivot: Node3D
var _cam: Camera3D
var _t := 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Engine.time_scale = 1.0
	_build_world()
	_build_ui()
	_select(1 if Cheats.character == SWORDSMAN else 0)


func _process(delta: float) -> void:
	_t += delta
	_pivot.rotation.y += delta * 0.35
	_cam.position = Vector3(-2.2 + sin(_t * 0.2) * 0.2, 2.0 + sin(_t * 0.13) * 0.08, 6.2)
	_cam.look_at(Vector3(-1.0, 1.25, 0))


# --- World -----------------------------------------------------------------------------

func _build_world() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.12, 0.14, 0.24)
	sky_mat.sky_horizon_color = Color(0.62, 0.48, 0.38)
	sky_mat.ground_bottom_color = Color(0.06, 0.06, 0.06)
	sky_mat.ground_horizon_color = Color(0.62, 0.48, 0.38)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.fog_enabled = true
	env.fog_light_color = Color(0.45, 0.38, 0.34)
	env.fog_density = 0.02
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.78, 0.55)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-24, -50, 0)
	add_child(sun)
	var rim := OmniLight3D.new()
	rim.light_color = Color(UiStyle.GOLD)
	rim.light_energy = 2.0
	rim.omni_range = 8.0
	rim.position = Vector3(2.5, 3.0, -2.5)
	add_child(rim)

	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.36, 0.34, 0.31)
	stone.roughness = 0.9
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	ground.mesh = plane
	ground.material_override = stone
	add_child(ground)

	# The dais the fighter stands on, and a few broken columns behind.
	var dais := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.6
	cyl.bottom_radius = 1.75
	cyl.height = 0.3
	dais.mesh = cyl
	dais.material_override = stone
	dais.position = Vector3(1.0, 0.15, 0)
	add_child(dais)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.45
	torus.outer_radius = 1.52
	ring.mesh = torus
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(UiStyle.GOLD)
	glow.emission_enabled = true
	glow.emission = Color(UiStyle.GOLD)
	glow.emission_energy_multiplier = 2.0
	ring.material_override = glow
	ring.position = Vector3(1.0, 0.31, 0)
	add_child(ring)
	for spec in [[Vector3(-3.5, 0, -6), 5.0], [Vector3(4.5, 0, -7), 3.2], [Vector3(7.5, 0, -4), 6.0],
			[Vector3(-8, 0, -10), 4.0]]:
		var col := MeshInstance3D.new()
		var m := CylinderMesh.new()
		m.top_radius = 0.55
		m.bottom_radius = 0.65
		m.height = spec[1]
		col.mesh = m
		col.material_override = stone
		col.position = spec[0] + Vector3.UP * spec[1] * 0.5
		add_child(col)

	_pivot = Node3D.new()
	_pivot.position = Vector3(1.0, 0.3, 0)
	add_child(_pivot)
	_models.append(_mage_model())
	_models.append(SWORDSMAN.model.instantiate())
	for m in _models:
		_pivot.add_child(m)

	_cam = Camera3D.new()
	_cam.fov = 50.0
	add_child(_cam)
	_cam.current = true


## The mage's model is part of player.tscn: take it out of an instance that never enters
## the tree, so none of the player's code runs.
func _mage_model() -> Node3D:
	var p := PLAYER_SCENE.instantiate()
	var m: Node3D = p.get_node("Model")
	p.remove_child(m)
	p.free()
	return m


# --- UI --------------------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 8)
	_menu.position = Vector2(90, 150)
	_menu.custom_minimum_size.x = 340
	root.add_child(_menu)

	_menu.add_child(UiStyle.label("MAGIC COMBAT", 52, UiStyle.GOLD))
	_menu.add_child(UiStyle.label("a fast, mobile spell-and-steel fight", 15, Color(1, 1, 1, 0.55)))
	_menu.add_child(_spacer(26))

	_menu.add_child(UiStyle.label("CHOOSE YOUR FIGHTER", 12, Color(UiStyle.GOLD, 0.6)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_menu.add_child(row)
	for i in FIGHTERS.size():
		var b := _button(FIGHTERS[i][0], _select.bind(i), 16)
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(b)
		_fighter_buttons.append(b)
	_blurb = UiStyle.label("", 13, Color(1, 1, 1, 0.6))
	_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_blurb.custom_minimum_size = Vector2(340, 40)
	_menu.add_child(_blurb)
	_menu.add_child(_spacer(14))

	_menu.add_child(_button("Enter the arena", _start.bind(ARENA_SCENE), 18))
	_menu.add_child(_button("Wander the meadow", _start.bind(MEADOW_SCENE), 18))
	_menu.add_child(_button("Settings", _toggle_settings, 18))
	_menu.add_child(_button("Quit", func() -> void: get_tree().quit(), 18))

	_settings = SettingsPanel.new()
	_settings.position = Vector2(580, 150)
	_settings.visible = false
	_settings.closed.connect(func() -> void: _settings.visible = false)
	root.add_child(_settings)

	var foot := UiStyle.label("prototype build  ·  placeholder art", 11, Color(1, 1, 1, 0.3))
	foot.anchor_top = 1.0
	foot.anchor_bottom = 1.0
	foot.offset_left = 90
	foot.offset_top = -40
	root.add_child(foot)


func _select(i: int) -> void:
	Cheats.character = FIGHTERS[i][1]
	for j in _fighter_buttons.size():
		_fighter_buttons[j].set_pressed_no_signal(j == i)
		_models[j].visible = j == i
	_blurb.text = FIGHTERS[i][2]


func _toggle_settings() -> void:
	_settings.visible = not _settings.visible


func _start(scene: String) -> void:
	get_tree().change_scene_to_file.call_deferred(scene)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _settings.visible:
		_settings.visible = false


func _button(text: String, on_press: Callable, font_size := 14) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = font_size + 18
	UiStyle.style_button(b, font_size)
	b.pressed.connect(on_press)
	return b


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c
