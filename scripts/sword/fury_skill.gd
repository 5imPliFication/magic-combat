class_name FurySkill
extends Skill
## Battle Fury: everything the swordsman deals hits harder for a while (swings, cleaves, skills
## and the ultimate).

@export var damage_mult := 1.4
@export var duration := 8.0


func buff_fraction(c: SkillCaster) -> float:
	return c.buff_left(&"damage") / duration


func cast_start(c: SkillCaster) -> void:
	var sw := c.player.attack as SwordCaster
	if sw:
		sw.pose(Vector3(0.15, 0.0, 0.0), 0.5) # blade raised straight up


func cast_cancel(c: SkillCaster) -> void:
	var sw := c.player.attack as SwordCaster
	if sw:
		sw.pose(SwordCaster.REST, 0.2)


func cast_finish(c: SkillCaster) -> void:
	c.apply_buff(&"damage", duration, damage_mult)
	var p := c.player
	var sw := p.attack as SwordCaster
	if sw:
		sw.pose(SwordCaster.REST, 0.3)
	Fx.ring(p.get_parent(), p.global_position + Vector3.UP * 1.0, Vector3.UP, 3.0, Color(color, 0.9), 0.4)
	Fx.burst(p.get_parent(), p.global_position + Vector3.UP * 2.6, 2.0, Color(color, 0.8), 0.3)
	p.kick_fov(5.0)
	# Two counter-turning ember rings at the feet while it lasts.
	for i in 2:
		var mesh := TorusMesh.new()
		mesh.inner_radius = 0.93
		mesh.outer_radius = 1.0
		mesh.rings = 48
		mesh.ring_segments = 4
		mesh.material = Fx.additive_material(Color(color, 0.5))
		var aura := MeshInstance3D.new()
		aura.mesh = mesh
		aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		aura.position.y = 0.08 + i * 0.05
		aura.scale = Vector3(1.0 + i * 0.25, 0.2, 1.0 + i * 0.25)
		p.add_child(aura)
		var tw := aura.create_tween()
		tw.tween_property(aura, "rotation:y", TAU * duration * (0.35 if i == 0 else -0.25), duration)
		tw.tween_callback(aura.queue_free)
