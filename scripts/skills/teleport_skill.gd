class_name TeleportSkill
extends Skill
## Teleport (assisted): tap to blink to the crosshair, or hold to see where you'll land (a
## white magic circle, standing upright and facing you) and release to go. Works in mid-air
## and to mid-air spots. The path is swept with the player's capsule, so it stops at the
## ground, walls and enemies instead of ending inside them. Using it releases the lock-on
## (the camera stays facing the same way); lock on again manually afterwards.

@export var teleport_range := 45.0

const CAPSULE_RADIUS := 0.45
const CAPSULE_HEIGHT := 2.1
const LIFT := 0.1 ## start the sweep this far above the feet, so standing doesn't count as a hit

var _marker: Node3D
var _spokes: Node3D
var _dest := Vector3.ZERO
var _dir := Vector3.FORWARD


func hold_start(c: SkillCaster) -> void:
	c.player.release_lock() # aim freely with the camera
	_marker = _make_marker()
	c.player.get_parent().add_child(_marker)
	hold_update(c, 0.0)


func hold_update(c: SkillCaster, delta: float) -> void:
	_dest = destination(c)
	if _marker == null:
		return
	_marker.global_position = _dest + Vector3.UP * (CAPSULE_HEIGHT / 2 + LIFT)
	if _dir.length_squared() > 0.001:
		# Grows with distance so it stays readable on screen far away.
		var cam_dist := c.player.camera.global_position.distance_to(_marker.global_position)
		_marker.global_basis = Fx.align_y(-_dir) * Basis.from_scale(Vector3.ONE * maxf(1.0, cam_dist / 20.0))
	_spokes.rotate_object_local(Vector3.UP, delta * 2.5)


func hold_release(c: SkillCaster) -> bool:
	var p := c.player
	_dest = destination(c)
	_free_marker()
	var parent := p.get_parent()
	var from := p.global_position + Vector3.UP * 1.0
	Fx.burst(parent, from, 2.5, Color(color, 0.8), 0.25)
	Fx.ring(parent, from, _dir, 1.6, Color(color, 0.8), 0.3)
	p.global_position = _dest
	p.velocity.y = 0.0 # arrive hanging, not already falling fast
	p.kick_fov(8.0)
	var to := _dest + Vector3.UP * 1.0
	Fx.burst(parent, to, 2.5, Color(color, 0.8), 0.25)
	Fx.ring(parent, to, _dir, 2.0, Color(color, 0.9), 0.35)
	return true


func hold_cancel(_c: SkillCaster) -> void:
	_free_marker()


## Where the player's feet would land.
func destination(c: SkillCaster) -> Vector3:
	var p := c.player
	var center_up := Vector3.UP * (CAPSULE_HEIGHT / 2 + LIFT)
	var start := p.global_position + center_up
	var aim := p.get_aim_point(teleport_range + 60.0)
	_dir = (aim - start).normalized() if start.distance_to(aim) > 0.01 else -p.camera.global_basis.z
	var motion := _dir * minf(start.distance_to(aim), teleport_range)
	var shape := CapsuleShape3D.new()
	shape.radius = CAPSULE_RADIUS
	shape.height = CAPSULE_HEIGHT
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis(), start)
	q.motion = motion
	q.collision_mask = 1 | 4 # world + enemies
	q.exclude = [p.get_rid()]
	var safe := p.get_world_3d().direct_space_state.cast_motion(q)[0]
	return start + motion * safe - center_up


func _make_marker() -> Node3D:
	var root := Node3D.new()
	for spec in [[1.3, 0.06, 0.9], [1.05, 0.03, 0.6], [0.4, 0.03, 0.5]]:
		var mesh := TorusMesh.new()
		mesh.inner_radius = spec[0] - spec[1]
		mesh.outer_radius = spec[0]
		mesh.rings = 48
		mesh.ring_segments = 6
		mesh.material = Fx.additive_material(Color(color, spec[2]))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	# Six rune spokes between the rings, slowly turning.
	_spokes = Node3D.new()
	root.add_child(_spokes)
	var spoke_mesh := BoxMesh.new()
	spoke_mesh.size = Vector3(0.05, 0.02, 0.6)
	spoke_mesh.material = Fx.additive_material(Color(color, 0.7))
	for i in 6:
		var s := MeshInstance3D.new()
		s.mesh = spoke_mesh
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := i * TAU / 6.0
		s.position = Vector3(sin(a), 0, cos(a)) * 0.72
		s.rotation.y = a
		_spokes.add_child(s)
	return root


func _free_marker() -> void:
	if _marker:
		_marker.queue_free()
		_marker = null
