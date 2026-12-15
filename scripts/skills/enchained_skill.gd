class_name EnchainedSkill
extends TargetedSkill
## Chains down the enemy at the committed aim point, slowing its movement.

@export var slow := 0.75 ## fraction of movement speed taken away
@export var duration := 4.0
@export var damage := 40.0


func fire(c: SkillCaster, at: Vector3) -> void:
	var parent := c.player.get_parent()
	var hit: Node3D = null
	var best := hit_radius + BODY_RADIUS
	for t: Node3D in c.player.get_tree().get_nodes_in_group("targets"):
		var d := axis_distance(t, at)
		if d <= best:
			best = d
			hit = t
	if hit == null:
		# Missed: the chains lash the empty spot and fall away.
		Fx.ring(parent, at, c.player.camera.global_position - at, hit_radius + BODY_RADIUS,
				Color(color, 0.6), 0.35)
		return
	# Chains whip up from the ground around the target.
	var center := hit.global_position + Vector3.UP * 1.2
	for i in 4:
		var foot := hit.global_position + Vector3(cos(i * TAU / 4.0), 0, sin(i * TAU / 4.0)) * 2.5
		Fx.beam(parent, foot, center, 0.12, Color(color, 0.9), 0.4)
	Fx.ring(parent, center, Vector3.UP, 2.0, Color(color, 0.9), 0.4)
	if hit.has_method("apply_slow"):
		hit.apply_slow(1.0 - slow, duration)
	if damage > 0.0 and hit.has_method("take_damage"):
		hit.take_damage(damage, center)
		Fx.damage_number(parent, center, damage)
		c.player.on_damage_dealt(damage)
