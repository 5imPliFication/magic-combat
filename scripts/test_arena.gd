extends Node3D
## Combat test arena: a 300 x 300 m walled field with cover at several ranges.
##
## From the centre outwards:
##   faint rune rings every 30 m (for judging range at a glance),
##   8 columns at 45 m, 8 low walls at 80 m (break line of sight, duck behind),
##   4 tall walls at 115 m on the axes, and 4 raised platforms (4, 8, 12, 16 m) in the
##   corners, each with a ramp, for height tests.
## The player starts 70 m south of the centre, facing it. Spawn enemies from the Test Lab (F2).

const GROUND_SHADER := preload("res://shaders/ground.gdshader")

@export var half_size := 150.0
@export var wall_height := 8.0
@export var barrier_height := 80.0 ## invisible, so jumps and fliers stay inside

var _stone: StandardMaterial3D
var _stone_dark: StandardMaterial3D
var _rune_mat: StandardMaterial3D

@onready var arena: Node3D = $Arena


func _ready() -> void:
	_build_materials()
	_build_floor()
	_build_walls()
	_build_cover()
	_build_platforms()
	_build_range_rings()
	_build_mountains()


func _build_materials() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	noise.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.seamless = true
	_stone = _textured(Color(0.56, 0.53, 0.48), tex, 0.08)
	_stone_dark = _textured(Color(0.42, 0.41, 0.39), tex, 0.06)
	_rune_mat = Fx.additive_material(Color(1.0, 0.82, 0.45, 0.18))


func _textured(tint: Color, tex: Texture2D, scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = tex
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.roughness = 0.95
	return m


func _build_floor() -> void:
	var extent := 4000.0
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(extent, extent)
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_SHADER
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	arena.add_child(mi)
	var shape := BoxShape3D.new()
	shape.size = Vector3(half_size * 2 + 40, 2.0, half_size * 2 + 40)
	_add_body(null, shape, Transform3D(Basis(), Vector3(0, -1, 0)))


func _build_walls() -> void:
	var h := half_size
	var t := 3.0
	for side in [Vector3(0, 0, -1), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(1, 0, 0)]:
		var along_x: bool = side.z != 0.0
		var length := h * 2 + t * 2
		var size := Vector3(length, wall_height, t) if along_x else Vector3(t, wall_height, length)
		var center: Vector3 = side * (h + t / 2)
		_add_box(center + Vector3(0, wall_height / 2, 0), size, Basis(), _stone_dark)
		# Battlements: a crenellated top so the wall reads as stone, not a fence.
		var count := int(length / 6.0)
		for i in count:
			var off := -length / 2 + 3.0 + i * 6.0
			var p := center + (Vector3(off, 0, 0) if along_x else Vector3(0, 0, off))
			var merlon := Vector3(3, 1.5, t) if along_x else Vector3(t, 1.5, 3)
			_add_box(p + Vector3(0, wall_height + 0.75, 0), merlon, Basis(), _stone_dark)
		var barrier := BoxShape3D.new()
		barrier.size = Vector3(size.x, barrier_height, size.z)
		_add_body(null, barrier, Transform3D(Basis(), center + Vector3(0, barrier_height / 2, 0)))


func _build_cover() -> void:
	# Columns at 45 m, offset so the spawn's line of sight to the centre stays clear.
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		var p := Vector3(sin(a), 0, cos(a)) * 45.0
		_add_box(p + Vector3(0, 0.5, 0), Vector3(5, 1, 5), Basis(), _stone)
		_add_cylinder(p + Vector3(0, 8, 0), 1.8, 14.0, _stone)
		_add_box(p + Vector3(0, 15.5, 0), Vector3(5, 1, 5), Basis(), _stone)
	# Low walls at 80 m, facing the centre: about chest height, good to duck behind.
	for i in 8:
		var a := TAU * i / 8.0
		var p := Vector3(sin(a), 0, cos(a)) * 80.0
		_add_box(p + Vector3(0, 1.5, 0), Vector3(14, 3, 1.5), Basis(Vector3.UP, a), _stone)
	# Tall walls at 115 m on the axes: full cover, wide enough to break a lock.
	for i in 4:
		var a := TAU * i / 4.0
		var p := Vector3(sin(a), 0, cos(a)) * 115.0
		_add_box(p + Vector3(0, 6, 0), Vector3(24, 12, 3), Basis(Vector3.UP, a), _stone_dark)


func _build_platforms() -> void:
	var corners := [Vector3(-105, 0, -105), Vector3(105, 0, -105), Vector3(105, 0, 105), Vector3(-105, 0, 105)]
	var heights := [4.0, 8.0, 12.0, 16.0]
	var size := 24.0
	for i in 4:
		var c: Vector3 = corners[i]
		var h: float = heights[i]
		_add_box(c + Vector3(0, h / 2, 0), Vector3(size, h, size), Basis(), _stone)
		# A ramp off the side facing the centre (along x), about 22 degrees.
		var dir := -signf(c.x) # toward the centre
		var run := h / tan(deg_to_rad(22.0))
		var angle := atan2(h, run)
		var length := sqrt(run * run + h * h)
		var center := Vector3(c.x + dir * (size / 2 + run / 2), h / 2 - 0.4, c.z)
		_add_box(center, Vector3(length, 1.0, 6.0), Basis(Vector3.BACK, angle * -dir), _stone)


func _build_range_rings() -> void:
	for r in [30.0, 60.0, 90.0, 120.0]:
		var mesh := TorusMesh.new()
		mesh.inner_radius = r - 0.15
		mesh.outer_radius = r + 0.15
		mesh.rings = 128
		mesh.ring_segments = 4
		mesh.material = _rune_mat
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.scale = Vector3(1, 0.05, 1)
		mi.position.y = 0.03
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arena.add_child(mi)
	var dot := CylinderMesh.new()
	dot.top_radius = 1.2
	dot.bottom_radius = 1.2
	dot.height = 0.02
	dot.material = _rune_mat
	var center := MeshInstance3D.new()
	center.mesh = dot
	center.position.y = 0.03
	arena.add_child(center)


func _build_mountains() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var mat := _textured(Color(0.36, 0.4, 0.38), _stone.albedo_texture, 0.005)
	for i in 32:
		var a := TAU * i / 32.0 + rng.randf_range(-0.05, 0.05)
		var dist := rng.randf_range(600.0, 1000.0)
		var r := rng.randf_range(120, 260)
		var h := rng.randf_range(120, 380)
		var mesh := CylinderMesh.new()
		mesh.top_radius = r * rng.randf_range(0.05, 0.2)
		mesh.bottom_radius = r
		mesh.height = h
		mesh.radial_segments = 7
		mesh.rings = 1
		mesh.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = Vector3(cos(a) * dist, h / 2 - 5, sin(a) * dist)
		mi.rotation.y = rng.randf() * TAU
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arena.add_child(mi)


# --- Helpers -------------------------------------------------------------------

func _add_box(pos: Vector3, size: Vector3, b: Basis, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var shape := BoxShape3D.new()
	shape.size = size
	_add_body(mesh, shape, Transform3D(b, pos))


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
	_add_body(mesh, shape, Transform3D(Basis(), pos))


## A static body on the world layer; mesh may be null for invisible barriers.
func _add_body(mesh: Mesh, shape: Shape3D, xf: Transform3D) -> void:
	var body := StaticBody3D.new()
	body.transform = xf
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	if mesh:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		body.add_child(mi)
	arena.add_child(body)
