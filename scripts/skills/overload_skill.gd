class_name OverloadSkill
extends Skill
## Magic Overload (ultimate): gathers white magic, then a massive explosion around the caster
## that deals heavy damage and stuns everything caught in it.

@export var radius := 25.0
@export var damage := 1500.0
@export var stun := 2.5

var _gather: MeshInstance3D
var _gather_mat: StandardMaterial3D


func cast_start(c: SkillCaster) -> void:
	_gather_mat = Fx.additive_material(Color(color, 0.0))
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.material = _gather_mat
	_gather = MeshInstance3D.new()
	_gather.mesh = mesh
	_gather.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.player.add_child(_gather)
	_gather.position.y = 1.2


func cast_update(_c: SkillCaster, _delta: float, time_left: float) -> void:
	if _gather == null:
		return
	var t := 1.0 - time_left / cast_time
	_gather.scale = Vector3.ONE * lerpf(0.5, 3.0, t * t) * (1.0 + sin(t * 60.0) * 0.05)
	_gather_mat.albedo_color.a = 0.15 + 0.45 * t


func cast_cancel(_c: SkillCaster) -> void:
	_free_gather()


func cast_finish(c: SkillCaster) -> void:
	_free_gather()
	var p := c.player
	var parent := p.get_parent()
	var center := p.global_position + Vector3.UP * 1.0
	Fx.burst(parent, center, radius * 2.0, Color(color, 0.7), 0.7)
	Fx.burst(parent, center, radius * 0.8, Color(1, 1, 1, 1), 0.35)
	Fx.ring(parent, center, Vector3.UP, radius, Color(color, 0.9), 0.6)
	Fx.ring(parent, center, Vector3.RIGHT, radius * 0.7, Color(color, 0.6), 0.5)
	Fx.ring(parent, center, Vector3.FORWARD, radius * 0.7, Color(color, 0.6), 0.5)
	_flash(parent, center)
	p.kick_fov(22.0)
	for t: Node3D in p.get_tree().get_nodes_in_group("targets"):
		var d := TargetedSkill.axis_distance(t, center)
		if d > radius + TargetedSkill.BODY_RADIUS:
			continue
		var at := t.global_position + Vector3.UP * 1.3
		if t.has_method("take_damage"):
			t.take_damage(damage, at)
			Fx.damage_number(parent, at, damage, true)
		if t.has_method("apply_stun"):
			t.apply_stun(stun)


func _flash(parent: Node, at: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 12.0
	light.omni_range = radius * 2.0
	parent.add_child(light)
	light.global_position = at
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.6)
	tw.tween_callback(light.queue_free)


func _free_gather() -> void:
	if _gather:
		_gather.queue_free()
		_gather = null
