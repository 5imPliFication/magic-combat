class_name AmpSkill
extends Skill
## Magical Amp: the basic bolt fires faster for a while.

@export var fire_rate_mult := 1.5
@export var duration := 6.0


func buff_fraction(c: SkillCaster) -> float:
	return c.buff_left(&"fire_rate") / duration


func cast_finish(c: SkillCaster) -> void:
	c.apply_buff(&"fire_rate", duration, fire_rate_mult)
	var p := c.player
	Fx.ring(p.get_parent(), p.global_position + Vector3.UP * 1.0, Vector3.UP, 2.5, Color(color, 0.9), 0.4)
	Fx.burst(p.get_parent(), c.orb_position(), 1.5, Color(color, 0.8), 0.3)
	# A slowly turning golden ring at the feet while it lasts.
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.95
	mesh.outer_radius = 1.0
	mesh.rings = 48
	mesh.ring_segments = 4
	mesh.material = Fx.additive_material(Color(color, 0.55))
	var aura := MeshInstance3D.new()
	aura.mesh = mesh
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aura.position.y = 0.08
	aura.scale = Vector3(1.1, 0.2, 1.1)
	p.add_child(aura)
	var tw := aura.create_tween()
	tw.tween_property(aura, "rotation:y", TAU * duration * 0.3, duration)
	tw.tween_callback(aura.queue_free)
