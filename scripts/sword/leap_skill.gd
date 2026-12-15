class_name LeapSkill
extends TargetedSkill
## Leaping Strike: the cast is the leap. The swordsman jumps in an arc toward the target and
## slams down, hitting everything within hit_radius of the landing point.
##
## Dodgeable through aim commit: the landing point tracks the target (a ring on the ground)
## and freezes commit_time before touchdown. The target escapes by being farther than
## hit_radius + body from that frozen spot when the slam lands (~4.6 m: a dash, or a sprint).
## Not interruptible: a hit mid-air would strand you. Rush still cancels it (refunded).

@export var damage := 180.0
@export var stun := 0.5
@export var arc_height := 7.0
@export var stop_short := 1.6 ## land this far before the slam's centre, not inside the target

var _start := Vector3.ZERO


func cast_start(c: SkillCaster) -> void:
	_start = c.player.global_position
	c.player.motion_override = true
	c.player.velocity = Vector3.ZERO
	var sw := c.player.attack as SwordCaster
	if sw:
		sw.pose(Vector3(0.5, 0.0, 0.0), cast_time * 0.6) # raised high over the head
	super.cast_start(c)


func cast_update(c: SkillCaster, delta: float, time_left: float) -> void:
	super.cast_update(c, delta, time_left)
	var t := clampf(1.0 - time_left / cast_time, 0.0, 1.0)
	var land := _landing(c, aim)
	var pos := _start.lerp(land, smoothstep(0.0, 1.0, t))
	pos.y += arc_height * 4.0 * t * (1.0 - t)
	c.player.global_position = pos


func cast_cancel(c: SkillCaster) -> void:
	c.player.motion_override = false
	super.cast_cancel(c)


func fire(c: SkillCaster, at: Vector3) -> void:
	var p := c.player
	p.global_position = _landing(c, at)
	p.velocity = Vector3.ZERO
	p.motion_override = false
	var center := _ground(c, _clamped(c, at))
	var parent := p.get_parent()
	var sw := p.attack as SwordCaster
	if sw:
		sw.play(Vector3(0.5, 0.0, 0.0), Vector3(-2.0, 0.0, 0.0), 0.08) # down into the ground
	Fx.ring(parent, center + Vector3.UP * 0.15, Vector3.UP, hit_radius + BODY_RADIUS, Color(color, 0.9), 0.4)
	Fx.burst(parent, center + Vector3.UP * 0.5, hit_radius * 1.6, Color(color, 0.6), 0.3)
	p.kick_fov(10.0)
	var fwd := center - _start
	SwordCaster.strike(p, center, fwd, hit_radius, TAU, damage * c.damage_multiplier(), 1.5, 3.0,
			true, stun)


## Where the slam lands: under the aim, no farther than skill_range from the start.
func _clamped(c: SkillCaster, at: Vector3) -> Vector3:
	var flat := Vector3(at.x - _start.x, 0.0, at.z - _start.z)
	if flat.length() > skill_range:
		flat = flat.normalized() * skill_range
	var p := _start + flat
	# Don't leap through walls: stop in front of the first one.
	var q := PhysicsRayQueryParameters3D.create(_start + Vector3.UP * 1.0, p + Vector3.UP * 1.0, 1)
	var hit := c.player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		p = Vector3(hit.position.x, _start.y, hit.position.z) - flat.normalized() * 0.8
	p.y = at.y - 1.3
	return p


## Where the feet touch down: stop_short before the slam's centre, on the ground.
func _landing(c: SkillCaster, at: Vector3) -> Vector3:
	var center := _clamped(c, at)
	var back := Vector3(_start.x - center.x, 0.0, _start.z - center.z)
	if back.length() > stop_short:
		center += back.normalized() * stop_short
	else:
		center = Vector3(_start.x, center.y, _start.z)
	return _ground(c, center)


## The ground under `p` (or p itself when there's none within reach).
func _ground(c: SkillCaster, p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p + Vector3.DOWN * 60.0, 1)
	var hit := c.player.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if hit else p


## The marker lies flat on the ground at the slam's centre.
func _update_marker(c: SkillCaster, time_left: float) -> void:
	if _marker == null:
		return
	_marker.global_position = _ground(c, _clamped(c, aim)) + Vector3.UP * 0.1
	_marker.global_basis = Basis()
	var s := 1.0 if committed else 1.0 + 0.3 * clampf((time_left - commit_time) / cast_time, 0.0, 1.0)
	_marker.scale = Vector3(s, 0.2, s)
	for m in _marker_mats:
		m.albedo_color.a = 0.95 if committed else 0.35
