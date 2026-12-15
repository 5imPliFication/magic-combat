class_name PiercingRaySkill
extends TargetedSkill
## Fires a big light ray at the committed aim point. It pierces: every enemy along it is hit.
## A faint guide line shows the ray's path while casting.

@export var damage := 280.0
## Fraction of the target's blocking and defense this ignores. Not applied yet: there is no
## defense stat. Hook it up when the stats system exists.
@export var armor_penetration := 0.5

var _guide_mat: StandardMaterial3D
var _guide: MeshInstance3D


func cast_start(c: SkillCaster) -> void:
	_guide_mat = Fx.additive_material(Color(color, 0.1))
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 1
	mesh.material = _guide_mat
	_guide = MeshInstance3D.new()
	_guide.mesh = mesh
	_guide.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.player.get_parent().add_child(_guide)
	super.cast_start(c)


func cast_update(c: SkillCaster, delta: float, time_left: float) -> void:
	super.cast_update(c, delta, time_left)
	if _guide == null:
		return
	var from := c.orb_position()
	var to := _ray_end(c, from, aim)
	if from.distance_to(to) > 0.01:
		_guide.global_transform = Transform3D(
				Fx.align_y(to - from) * Basis.from_scale(Vector3(0.06, from.distance_to(to), 0.06)), (from + to) * 0.5)
	_guide_mat.albedo_color.a = 0.35 if committed else 0.1


func cast_cancel(c: SkillCaster) -> void:
	_free_guide()
	super.cast_cancel(c)


func fire(c: SkillCaster, at: Vector3) -> void:
	_free_guide()
	var from := c.orb_position()
	var to := _ray_end(c, from, at)
	var parent := c.player.get_parent()
	Fx.beam(parent, from, to, hit_radius * 0.7, Color(color, 0.9), 0.4)
	Fx.beam(parent, from, to, hit_radius * 0.25, Color(1, 1, 1, 1), 0.25)
	Fx.ring(parent, from, to - from, 1.6, Color(color, 0.9), 0.3)
	Fx.burst(parent, to, 3.0, Color(color, 0.8), 0.3)
	c.player.kick_fov(8.0)
	for t: Node3D in c.player.get_tree().get_nodes_in_group("targets"):
		var a := t.global_position + Vector3.UP * 0.4
		var b := t.global_position + Vector3.UP * 2.1
		var pts := Geometry3D.get_closest_points_between_segments(from, to, a, b)
		if pts[0].distance_to(pts[1]) <= hit_radius + BODY_RADIUS and t.has_method("take_damage"):
			t.take_damage(damage, pts[1])
			Fx.damage_number(parent, pts[1], damage, true)
			Fx.burst(parent, pts[1], 2.0, Color(color, 0.9), 0.25)
			c.player.on_damage_dealt(damage)


## The ray runs from the staff through the aim point out to its range, stopped by walls.
func _ray_end(c: SkillCaster, from: Vector3, at: Vector3) -> Vector3:
	var dir := (at - from).normalized()
	var end := from + dir * skill_range
	var q := PhysicsRayQueryParameters3D.create(from, end, 1) # world only: enemies don't stop it
	var hit := c.player.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if hit else end


func _free_guide() -> void:
	if _guide:
		_guide.queue_free()
		_guide = null
