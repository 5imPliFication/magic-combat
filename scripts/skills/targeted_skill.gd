class_name TargetedSkill
extends Skill
## An instant-hit skill that stays dodgeable: "aim commit".
##
## During the cast a marker tracks where the target will be when the cast ends, reading the
## target's velocity through a lag (like the homing bolts' tracking_lag). For the last
## commit_time seconds the marker freezes; then the skill hits that frozen spot instantly.
##   Standing still or running straight: hit.
##   A direction change or dash within the last (tracking_lag + commit_time) ~0.45 s: miss
##   when it moves the target farther than hit_radius + body radius (~4-5 m/s of change).
##   An earlier dash gets re-tracked, so the dodge has to be timed.
## Without a lock it aims at the crosshair (and commits the same way).

const BODY_RADIUS := 0.6 ## dummy capsule radius

@export var skill_range := 100.0
@export var tracking_lag := 0.25
@export var commit_time := 0.2
@export var hit_radius := 1.0 ## how close the frozen aim must be to the target's body axis

var aim := Vector3.ZERO
var committed := false
var _target: Node3D = null
var _est_velocity := Vector3.ZERO
var _marker: Node3D
var _marker_mats: Array[StandardMaterial3D] = []


func unmet_requirement(c: SkillCaster) -> String:
	var reason := super.unmet_requirement(c)
	if reason != "":
		return reason
	var t := c.player.lock_target
	if is_instance_valid(t) and c.player.global_position.distance_to(t.global_position) > skill_range:
		return "range" # locked target too far
	return ""


func cast_start(c: SkillCaster) -> void:
	_target = c.player.lock_target if is_instance_valid(c.player.lock_target) else null
	_est_velocity = _target.velocity if _target and "velocity" in _target else Vector3.ZERO
	committed = false
	_marker = _make_marker()
	c.player.get_parent().add_child(_marker)
	cast_update(c, 0.0, cast_time)


func cast_update(c: SkillCaster, delta: float, time_left: float) -> void:
	if not committed:
		if time_left <= commit_time:
			committed = true
		elif _target and is_instance_valid(_target) and _target.is_in_group("targets"):
			if "velocity" in _target and delta > 0.0:
				_est_velocity = _est_velocity.lerp(_target.velocity, 1.0 - exp(-delta / tracking_lag))
			aim = _target.global_position + Vector3.UP * 1.3 + _est_velocity * time_left
		else:
			aim = c.player.get_aim_point(skill_range + 10.0)
	_update_marker(c, time_left)


func cast_finish(c: SkillCaster) -> void:
	_free_marker()
	fire(c, aim)


func cast_cancel(_c: SkillCaster) -> void:
	_free_marker()


## The effect, at the committed aim point. Override.
func fire(_c: SkillCaster, _at: Vector3) -> void:
	pass


## Distance from a point to a target's body axis (feet+0.4 to head).
static func axis_distance(t: Node3D, p: Vector3) -> float:
	var a := t.global_position + Vector3.UP * 0.4
	var b := t.global_position + Vector3.UP * 2.1
	return Geometry3D.get_closest_point_to_segment(p, a, b).distance_to(p)


# --- Marker: a vertical rune ring facing the camera, solid once committed ------------

func _make_marker() -> Node3D:
	_marker_mats.clear()
	var root := Node3D.new()
	for r in [hit_radius + BODY_RADIUS, (hit_radius + BODY_RADIUS) * 0.45]:
		var mat := Fx.additive_material(Color(color, 0.35))
		_marker_mats.append(mat)
		var mesh := TorusMesh.new()
		mesh.inner_radius = r - 0.06
		mesh.outer_radius = r
		mesh.rings = 48
		mesh.ring_segments = 6
		mesh.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root


func _update_marker(c: SkillCaster, time_left: float) -> void:
	if _marker == null:
		return
	_marker.global_position = aim
	var to_cam := c.player.camera.global_position - aim
	if to_cam.length_squared() > 0.01:
		_marker.global_basis = Basis.looking_at(to_cam) * Basis(Vector3.RIGHT, PI / 2)
	# Closes in while tracking, snaps tight and bright on commit.
	var s := 1.0 if committed else 1.0 + 0.6 * clampf((time_left - commit_time) / cast_time, 0.0, 1.0)
	_marker.scale = Vector3.ONE * s
	for m in _marker_mats:
		m.albedo_color.a = 0.95 if committed else 0.35


func _free_marker() -> void:
	if _marker:
		_marker.queue_free()
		_marker = null
