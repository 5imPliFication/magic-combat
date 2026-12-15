class_name HeavyBlowSkill
extends TargetedSkill
## Heavy Blow: the sword is raised for the cast, then slammed into the ground. A shockwave runs
## along a long rectangle in front (skill_range long, hit_radius to each side), damaging and
## stunning everything in it.
##
## Dodgeable through aim commit: the rectangle (drawn on the ground) points at where the target
## will be and freezes commit_time before the slam. Stepping more than hit_radius + body out to
## the side escapes, and so does being above it (it reaches 3 m up, like a swing).

@export var damage := 220.0
@export var stun := 1.5

var _guide: MeshInstance3D
var _guide_mat: StandardMaterial3D


func cast_start(c: SkillCaster) -> void:
	_guide_mat = Fx.additive_material(Color(color, 0.05))
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	mesh.material = _guide_mat
	_guide = MeshInstance3D.new()
	_guide.mesh = mesh
	_guide.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.player.get_parent().add_child(_guide)
	var sw := c.player.attack as SwordCaster
	if sw:
		sw.pose(Vector3(0.6, 0.0, 0.0), cast_time * 0.7) # raised high, leaning back
	super.cast_start(c)


func cast_update(c: SkillCaster, delta: float, time_left: float) -> void:
	super.cast_update(c, delta, time_left)
	if _guide == null:
		return
	var from := c.player.global_position
	var to := _end(c, from, aim)
	_guide.global_transform = Transform3D(Basis.looking_at(to - from)
			* Basis.from_scale(Vector3((hit_radius + BODY_RADIUS) * 2.0, 0.04, from.distance_to(to))),
			(from + to) * 0.5 + Vector3.UP * 0.03)
	_guide_mat.albedo_color.a = 0.14 if committed else 0.05


func cast_cancel(c: SkillCaster) -> void:
	_free_guide()
	var sw := c.player.attack as SwordCaster
	if sw:
		sw.pose(SwordCaster.REST, 0.2)
	super.cast_cancel(c)


func fire(c: SkillCaster, at: Vector3) -> void:
	_free_guide()
	var p := c.player
	var parent := p.get_parent()
	var from := p.global_position
	var to := _end(c, from, at)
	var dir := (to - from).normalized()
	var length := from.distance_to(to)
	var sw := p.attack as SwordCaster
	if sw:
		sw.play(Vector3(0.6, 0.0, 0.0), Vector3(-2.3, 0.0, 0.0), 0.07) # down into the ground
	# The shockwave: bursts rippling out along the rectangle, a ground crack, a ring at the blade.
	Fx.ring(parent, from + dir * 1.5 + Vector3.UP * 0.1, Vector3.UP, 2.5, Color(color, 0.9), 0.3)
	Fx.beam(parent, from + Vector3.UP * 0.08, to + Vector3.UP * 0.08, hit_radius * 0.5,
			Color(color, 0.7), 0.5)
	var steps := int(length / 2.0)
	for i in steps:
		var f := (i + 1.0) / steps
		var tw := p.create_tween()
		tw.tween_interval(0.12 * f)
		tw.tween_callback(Fx.burst.bind(parent, from + dir * length * f + Vector3.UP * 0.4,
				hit_radius * 2.2, Color(color, 0.6), 0.25))
	p.kick_fov(10.0)
	SwordCaster.strike_line(p, from, dir, length, hit_radius, damage * c.damage_multiplier(),
			1.0, 3.0, stun, true, color)


## The rectangle runs flat from the feet toward the aim, skill_range long; walls stop it.
func _end(c: SkillCaster, from: Vector3, at: Vector3) -> Vector3:
	var flat := Vector3(at.x - from.x, 0.0, at.z - from.z)
	if flat.length_squared() < 0.0001:
		flat = -c.player.camera.global_basis.z
		flat.y = 0.0
	var end := from + flat.normalized() * skill_range
	var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 1.0, end + Vector3.UP * 1.0, 1)
	var hit := c.player.get_world_3d().direct_space_state.intersect_ray(q)
	return Vector3(hit.position.x, from.y, hit.position.z) if hit else end


func _free_guide() -> void:
	if _guide:
		_guide.queue_free()
		_guide = null
