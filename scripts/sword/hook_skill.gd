class_name HookSkill
extends TargetedSkill
## Reaver's Hook: hurls a chained hook at the committed aim point. The first enemy caught there
## is dragged to just in front of the swordsman and briefly stunned. Walls stop the chain.
## If the hook catches a wall or the ground instead (no enemy at the aim), it bites in and yanks
## the swordsman latch_pull of the way toward that spot, then lets go: the momentum carries on
## (with a little lift, so it arcs), so the hook doubles as a movement skill.

@export var damage := 60.0
@export var pull_distance := 2.6 ## where the target ends up, in front of you
@export var pull_time := 0.25
@export var stun := 0.8 ## after the pull
@export var latch_pull := 0.25 ## share of the distance to a wall or ground hit you're pulled
@export var latch_speed := 45.0
@export var latch_carry := 0.75 ## share of the pull's speed kept as momentum when it lets go
@export var latch_lift := 5.0 ## m/s added upward on release, so the fling arcs


func fire(c: SkillCaster, at: Vector3) -> void:
	var p := c.player
	var parent := p.get_parent()
	var from := c.orb_position()
	var end := at
	# A little past the aim, so a crosshair resting on a wall or the ground catches it.
	var reach := at + (at - from).normalized() * 0.6
	var q := PhysicsRayQueryParameters3D.create(from, reach, 1) # world only
	var wall := p.get_world_3d().direct_space_state.intersect_ray(q)
	var blocked := false # a wall stands between us and the aim
	if wall:
		end = wall.position
		blocked = from.distance_to(wall.position) < from.distance_to(at) - 0.3
	var hit: Node3D = null
	var best := hit_radius + BODY_RADIUS
	if not blocked:
		for t: Node3D in p.get_tree().get_nodes_in_group("targets"):
			var d := axis_distance(t, at)
			if d <= best:
				best = d
				hit = t
	var sw := p.attack as SwordCaster
	if sw:
		sw.play(Vector3(-0.2, -1.2, 0.0), Vector3(-PI / 2, 0.3, 0.0), 0.12) # a throwing lunge
	if hit == null and wall:
		_latch(c, from, end)
		return
	if hit == null:
		end = at
		Fx.beam(parent, from, end, 0.05, Color(color, 0.8), 0.3)
		Fx.burst(parent, end, 1.0, Color(color, 0.7), 0.2)
		return
	var center := hit.global_position + Vector3.UP * 1.2
	Fx.beam(parent, from, center, 0.07, Color(color, 0.95), pull_time + 0.15)
	Fx.ring(parent, center, from - center, 1.2, Color(color, 0.9), 0.3)
	p.kick_fov(5.0)
	var fwd := hit.global_position - p.global_position
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
	if hit.has_method("pull_to"):
		hit.pull_to(p.global_position + fwd * pull_distance, pull_time)
	if hit.has_method("apply_stun"):
		hit.apply_stun(pull_time + stun)
	var dealt := damage * c.damage_multiplier()
	if dealt > 0.0 and hit.has_method("take_damage"):
		hit.take_damage(dealt, center)
		Fx.damage_number(parent, center, dealt)
		p.on_damage_dealt(dealt)


## The hook bit into a wall or the ground at `point`: yank the swordsman part of the way there.
func _latch(c: SkillCaster, from: Vector3, point: Vector3) -> void:
	var p := c.player
	var parent := p.get_parent()
	var move := (point - from) * latch_pull
	Fx.beam(parent, from, point, 0.06, Color(color, 0.95), move.length() / latch_speed + 0.15)
	Fx.burst(parent, point, 1.4, Color(color, 0.9), 0.2)
	Fx.ring(parent, point, from - point, 1.0, Color(color, 0.9), 0.25)
	if move.length() < 0.3:
		return
	var vel := move.normalized() * latch_speed
	var fling := vel * latch_carry
	fling.y = maxf(fling.y, 0.0) + latch_lift # a pull toward the ground still ends in a hop
	p.lunge_launch(vel, move.length() / latch_speed, fling)
