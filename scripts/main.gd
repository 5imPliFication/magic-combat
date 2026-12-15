extends Node3D
## Builds the arena: a 2 km meadow with ruined columns, standing stones, rocky hills,
## arches, boulders, floating rock islands, forests and scattered rocks and grass,
## ringed by distant mountains, plus training dummies.
## Change arena_seed for a different layout.

const DUMMY_SCENE := preload("res://scenes/dummy.tscn")
const GROUND_SHADER := preload("res://shaders/ground.gdshader")

@export var arena_seed := 1337
@export var arena_half_size := 1000.0
@export var structure_count := 150
@export var forest_count := 45
@export var spawn_clear_radius := 45.0

## [position, behavior, move_range]. The player spawns at the origin facing -Z.
var dummy_layout := [
	[Vector3(-12, 0, -35), TrainingDummy.Behavior.STATIC, 0.0],
	[Vector3(0, 0, -40), TrainingDummy.Behavior.STATIC, 0.0],
	[Vector3(12, 0, -35), TrainingDummy.Behavior.STATIC, 0.0],
	[Vector3(-45, 0, -95), TrainingDummy.Behavior.STRAFE, 15.0],
	[Vector3(45, 0, -95), TrainingDummy.Behavior.STRAFE, 15.0],
	[Vector3(0, 6, -150), TrainingDummy.Behavior.CIRCLE, 20.0],
	[Vector3(-100, 12, -210), TrainingDummy.Behavior.HOVER, 25.0],
	[Vector3(100, 12, -210), TrainingDummy.Behavior.HOVER, 25.0],
	[Vector3(0, 0, -280), TrainingDummy.Behavior.STRAFE, 30.0],
	[Vector3(170, 10, -60), TrainingDummy.Behavior.CIRCLE, 35.0],
	[Vector3(-170, 0, 40), TrainingDummy.Behavior.STATIC, 0.0],
	[Vector3(-160, 8, 160), TrainingDummy.Behavior.HOVER, 20.0],
]

var _rng := RandomNumberGenerator.new()
var _stone_mats: Array[StandardMaterial3D] = []
var _mats := {}
var _keep_clear: Array[Vector3] = [] # x, z = center; y = radius

@onready var arena: Node3D = $Arena
@onready var dummies: Node3D = $Dummies


func _ready() -> void:
	_rng.seed = arena_seed
	_keep_clear.append(Vector3(0, spawn_clear_radius, 0))
	_build_materials()
	_build_ground()
	_build_boundary()
	_spawn_dummies()
	_build_structures()
	_build_forests()
	_scatter_rocks_and_grass()
	_build_mountains()


# --- Materials ---------------------------------------------------------------

func _build_materials() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	noise.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.seamless = true
	tex.width = 512
	tex.height = 512

	for tint in [Color(0.58, 0.55, 0.5), Color(0.5, 0.52, 0.47), Color(0.6, 0.54, 0.46)]:
		_stone_mats.append(_textured(tint, tex, 0.08))

	_mats.mountain = _textured(Color(0.36, 0.4, 0.38), tex, 0.005)
	_mats.rock = _textured(Color(0.45, 0.44, 0.41), tex, 0.3)
	_mats.island_top = _flat(Color(0.3, 0.42, 0.18))
	_mats.bark = _flat(Color(0.3, 0.21, 0.14))
	_mats.pine = _flat(Color(0.12, 0.24, 0.14))
	_mats.leaf = _flat(Color(0.22, 0.36, 0.13))
	_mats.grass = _flat(Color(0.3, 0.42, 0.15))

	var crystal := StandardMaterial3D.new()
	crystal.albedo_color = Color(0.7, 0.55, 1.0)
	crystal.emission_enabled = true
	crystal.emission = Color(0.6, 0.45, 1.0)
	crystal.emission_energy_multiplier = 1.5
	_mats.crystal = crystal


func _textured(tint: Color, tex: Texture2D, scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = tex
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.roughness = 0.95
	return m


func _flat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.95
	return m


# --- Ground & bounds -----------------------------------------------------------

func _build_ground() -> void:
	var extent := arena_half_size * 4.0 # visual floor runs out to the mountains
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(extent, extent)
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_SHADER
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.name = "Ground"
	arena.add_child(mi)

	var body := StaticBody3D.new()
	body.name = "GroundCollision"
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(extent, 2.0, extent)
	col.shape = shape
	col.position.y = -1.0
	body.add_child(col)
	arena.add_child(body)


func _build_boundary() -> void:
	# Invisible walls; the mountains beyond make the edge feel natural.
	var h := arena_half_size
	var height := 800.0
	var thick := 20.0
	var walls := [
		[Vector3(0, height / 2, -h - thick / 2), Vector3(h * 2 + thick * 2, height, thick)],
		[Vector3(0, height / 2, h + thick / 2), Vector3(h * 2 + thick * 2, height, thick)],
		[Vector3(-h - thick / 2, height / 2, 0), Vector3(thick, height, h * 2)],
		[Vector3(h + thick / 2, height / 2, 0), Vector3(thick, height, h * 2)],
	]
	var body := StaticBody3D.new()
	body.name = "Boundary"
	for w in walls:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = w[1]
		col.shape = shape
		col.position = w[0]
		body.add_child(col)
	arena.add_child(body)


# --- Dummies -------------------------------------------------------------------

func _spawn_dummies() -> void:
	for entry in dummy_layout:
		var d: TrainingDummy = DUMMY_SCENE.instantiate()
		d.behavior = entry[1]
		d.move_range = entry[2]
		d.position = entry[0]
		dummies.add_child(d)
		_keep_clear.append(Vector3(entry[0].x, entry[2] + 15.0, entry[0].z))


# --- Structures ----------------------------------------------------------------

func _build_structures() -> void:
	var placed := 0
	var attempts := 0
	var limit := arena_half_size - 40.0
	while placed < structure_count and attempts < structure_count * 20:
		attempts += 1
		var pos := Vector3(_rng.randf_range(-limit, limit), 0, _rng.randf_range(-limit, limit))
		var s := _roll_structure()
		if not _is_clear(pos, s.radius):
			continue
		_keep_clear.append(Vector3(pos.x, s.radius, pos.z))
		_build_structure(pos, s)
		placed += 1


## Picks a structure type and its dimensions. radius = footprint to keep clear.
func _roll_structure() -> Dictionary:
	var roll := _rng.randf()
	var yaw := _rng.randf() * TAU
	if roll < 0.28:
		var r := _rng.randf_range(1.0, 2.5)
		# Some columns stand tall, others are broken stumps.
		var h := _rng.randf_range(10.0, 28.0) if _rng.randf() < 0.6 else _rng.randf_range(2.0, 7.0)
		return {kind = "column", r = r, h = h, radius = r + 6.0}
	if roll < 0.46:
		var size := Vector3(_rng.randf_range(3, 6), _rng.randf_range(6, 16), _rng.randf_range(1.5, 3))
		return {kind = "standing_stone", size = size, yaw = yaw,
				tilt = _rng.randf_range(-0.12, 0.12), radius = size.x + 5.0}
	if roll < 0.58:
		var r := _rng.randf_range(18.0, 45.0)
		return {kind = "hill", r = r, h = _rng.randf_range(6.0, 18.0), yaw = yaw, radius = r + 8.0}
	if roll < 0.68:
		var r := _rng.randf_range(10.0, 24.0)
		return {kind = "island", r = r, y = _rng.randf_range(25.0, 80.0), yaw = yaw, radius = r + 6.0}
	if roll < 0.78:
		var size := Vector3(_rng.randf_range(10, 22), _rng.randf_range(10, 20), 3.0)
		return {kind = "arch", size = size, yaw = yaw, radius = size.x / 2 + 8.0}
	var r := _rng.randf_range(2.5, 7.0)
	return {kind = "boulder", r = r, h = r * _rng.randf_range(1.0, 1.6), yaw = yaw, radius = r + 4.0}


func _build_structure(pos: Vector3, s: Dictionary) -> void:
	var mat := _stone()
	match s.kind:
		"column":
			_add_box(pos + Vector3(0, 0.5, 0), Vector3(s.r * 2.6, 1.0, s.r * 2.6), Basis(), mat)
			_add_cylinder(pos + Vector3(0, 1.0 + s.h / 2, 0), s.r, s.h, mat)
			if s.h > 9.0:
				_add_box(pos + Vector3(0, 1.0 + s.h + 0.5, 0), Vector3(s.r * 2.8, 1.0, s.r * 2.8), Basis(), mat)
		"standing_stone":
			var b := Basis(Vector3.UP, s.yaw) * Basis(Vector3.RIGHT, s.tilt)
			_add_box(pos + Vector3(0, s.size.y / 2 - 0.5, 0), s.size, b, mat)
		"hill":
			var mesh := CylinderMesh.new()
			mesh.bottom_radius = s.r
			mesh.top_radius = s.r * _rng.randf_range(0.35, 0.6)
			mesh.height = s.h
			mesh.radial_segments = 7
			mesh.rings = 1
			mesh.material = _mats.rock
			_add_static(mesh, mesh.create_convex_shape(), pos + Vector3(0, s.h / 2, 0), Basis(Vector3.UP, s.yaw))
		"island":
			_build_island(pos + Vector3(0, s.y, 0), s.r, s.yaw)
		"arch":
			var span: float = s.size.x
			var h: float = s.size.y
			var b := Basis(Vector3.UP, s.yaw)
			var side := b * Vector3(span / 2, 0, 0)
			_add_box(pos + side + Vector3(0, h / 2, 0), Vector3(3, h, 3), b, mat)
			_add_box(pos - side + Vector3(0, h / 2, 0), Vector3(3, h, 3), b, mat)
			_add_box(pos + Vector3(0, h + 1.5, 0), Vector3(span + 3, 3, 3), b, mat)
		"boulder":
			var mesh := SphereMesh.new()
			mesh.radius = s.r
			mesh.height = s.h
			mesh.radial_segments = 8
			mesh.rings = 4
			mesh.material = _mats.rock
			_add_static(mesh, mesh.create_convex_shape(), pos + Vector3(0, s.h * 0.3, 0), Basis(Vector3.UP, s.yaw))


func _build_island(pos: Vector3, r: float, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var top := CylinderMesh.new()
	top.top_radius = r
	top.bottom_radius = r * 0.95
	top.height = 2.0
	top.radial_segments = 9
	top.rings = 1
	top.material = _mats.island_top
	var shape := CylinderShape3D.new()
	shape.radius = r
	shape.height = 2.0
	_add_static(top, shape, pos, b)

	var under := CylinderMesh.new()
	under.top_radius = r * 0.95
	under.bottom_radius = 0.5
	under.height = r * 1.1
	under.radial_segments = 9
	under.rings = 2
	under.material = _mats.rock
	_add_static(under, null, pos - Vector3(0, 1.0 + r * 0.55, 0), b)

	var crystal := CylinderMesh.new()
	crystal.top_radius = 0.0
	crystal.bottom_radius = 0.9
	crystal.height = 4.0
	crystal.radial_segments = 5
	crystal.material = _mats.crystal
	_add_static(crystal, null, pos - Vector3(0, 1.0 + r * 1.1 + 1.0, 0), Basis(Vector3.RIGHT, PI))


func _is_clear(pos: Vector3, radius: float) -> bool:
	for c in _keep_clear:
		if Vector2(pos.x - c.x, pos.z - c.z).length() < radius + c.y:
			return false
	return true


# --- Vegetation & scatter -------------------------------------------------------

func _build_forests() -> void:
	var trunk_xf: Array[Transform3D] = []
	var pine_xf: Array[Transform3D] = []
	var leaf_xf: Array[Transform3D] = []
	var trunk_body := StaticBody3D.new()
	trunk_body.name = "TreeTrunks"
	arena.add_child(trunk_body)

	var limit := arena_half_size - 60.0
	for f in forest_count:
		var center := Vector3(_rng.randf_range(-limit, limit), 0, _rng.randf_range(-limit, limit))
		var spread := _rng.randf_range(25.0, 60.0)
		var pines := _rng.randf() < 0.5
		for i in _rng.randi_range(10, 30):
			var off := Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * spread
			var pos := center + Vector3(off.x, 0, off.y)
			if not _is_clear(pos, 3.0):
				continue
			_keep_clear.append(Vector3(pos.x, 2.0, pos.z))
			var s := _rng.randf_range(0.8, 1.5)
			var rot := Basis(Vector3.UP, _rng.randf() * TAU)
			var trunk_h := (4.0 if pines else 5.0) * s
			trunk_xf.append(Transform3D(rot.scaled(Vector3(s, trunk_h, s)), pos + Vector3(0, trunk_h / 2, 0)))
			var col := CollisionShape3D.new()
			var shape := CylinderShape3D.new()
			shape.radius = 0.35 * s
			shape.height = trunk_h
			col.shape = shape
			col.position = pos + Vector3(0, trunk_h / 2, 0)
			trunk_body.add_child(col)
			if pines:
				for level in 3:
					var cr := (2.6 - level * 0.65) * s
					var y := (3.0 + level * 2.2) * s
					pine_xf.append(Transform3D(rot.scaled(Vector3(cr, 3.5 * s, cr)), pos + Vector3(0, y, 0)))
			else:
				var cr := 2.8 * s
				leaf_xf.append(Transform3D(rot.scaled(Vector3(cr, cr * 0.8, cr)), pos + Vector3(0, 6.0 * s, 0)))
				for k in 2:
					var o := rot * Vector3(1.6 * (1 if k == 0 else -1), 0, 0.6) * s
					leaf_xf.append(Transform3D(rot.scaled(Vector3.ONE * cr * 0.6), pos + Vector3(0, 5.2 * s, 0) + o))

	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.25
	trunk.bottom_radius = 0.38
	trunk.height = 1.0
	trunk.radial_segments = 7
	trunk.material = _mats.bark
	_add_multimesh(trunk, trunk_xf)

	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.0
	cone.height = 1.0
	cone.radial_segments = 8
	cone.material = _mats.pine
	_add_multimesh(cone, pine_xf)

	var blob := SphereMesh.new()
	blob.radius = 1.0
	blob.height = 2.0
	blob.radial_segments = 8
	blob.rings = 5
	blob.material = _mats.leaf
	_add_multimesh(blob, leaf_xf)


func _scatter_rocks_and_grass() -> void:
	var limit := arena_half_size
	var rock_xf: Array[Transform3D] = []
	for i in 2500:
		var pos := Vector3(_rng.randf_range(-limit, limit), 0, _rng.randf_range(-limit, limit))
		var s := _rng.randf_range(0.15, 0.9)
		var sc := Vector3(s * _rng.randf_range(0.8, 1.4), s * _rng.randf_range(0.4, 0.8), s)
		rock_xf.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(sc), pos))
	var rock := SphereMesh.new()
	rock.radius = 1.0
	rock.height = 2.0
	rock.radial_segments = 6
	rock.rings = 3
	rock.material = _mats.rock
	_add_multimesh(rock, rock_xf, false)

	# Grass tufts in clumps, denser near the spawn where the player spends most time.
	var grass_xf: Array[Transform3D] = []
	for c in 1600:
		var r := pow(_rng.randf(), 0.7) * limit
		var center := Vector2.from_angle(_rng.randf() * TAU) * r
		for k in 10:
			var p := center + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf() * 1.2
			var s := _rng.randf_range(0.6, 1.3)
			var b := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, _rng.randf_range(-0.45, 0.45))
			grass_xf.append(Transform3D(b.scaled(Vector3(s, s * _rng.randf_range(0.8, 1.6), s)),
					Vector3(p.x, 0.15 * s, p.y)))
	var tuft := CylinderMesh.new()
	tuft.top_radius = 0.0
	tuft.bottom_radius = 0.035
	tuft.height = 0.35
	tuft.radial_segments = 3
	tuft.rings = 1
	tuft.material = _mats.grass
	_add_multimesh(tuft, grass_xf, false)


func _build_mountains() -> void:
	var root := Node3D.new()
	root.name = "Mountains"
	arena.add_child(root)
	for i in 48:
		var angle := TAU * i / 48.0 + _rng.randf_range(-0.05, 0.05)
		var dist := _rng.randf_range(arena_half_size * 1.35, arena_half_size * 1.9)
		var r := _rng.randf_range(150, 350)
		var h := _rng.randf_range(150, 500)
		var mesh := CylinderMesh.new()
		mesh.top_radius = r * _rng.randf_range(0.05, 0.2)
		mesh.bottom_radius = r
		mesh.height = h
		mesh.radial_segments = 7
		mesh.rings = 1
		mesh.material = _mats.mountain
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = Vector3(cos(angle) * dist, h / 2 - 5, sin(angle) * dist)
		mi.rotation.y = _rng.randf() * TAU
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)


# --- Helpers -------------------------------------------------------------------

func _stone() -> StandardMaterial3D:
	return _stone_mats[_rng.randi() % _stone_mats.size()]


func _add_box(pos: Vector3, size: Vector3, b: Basis, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var shape := BoxShape3D.new()
	shape.size = size
	_add_static(mesh, shape, pos, b)


func _add_cylinder(pos: Vector3, radius: float, height: float, mat: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.9
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.material = mat
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	_add_static(mesh, shape, pos, Basis())


## shape == null makes a visual-only mesh.
func _add_static(mesh: Mesh, shape: Shape3D, pos: Vector3, b: Basis) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if shape == null:
		mi.transform = Transform3D(b, pos)
		arena.add_child(mi)
		return
	var body := StaticBody3D.new()
	body.transform = Transform3D(b, pos)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	body.add_child(mi)
	arena.add_child(body)


func _add_multimesh(mesh: Mesh, xforms: Array[Transform3D], shadows := true) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(mmi)
