class_name HomingBolt
extends Node3D
## A glowing magic bolt that steers toward where its target is heading, but imperfectly.
## Set the fields, then add it to the scene at its launch position.
##
## Homing limits (see docs/homing.md for the maths and the measured hit rates):
## - max_turn_accel:  sideways acceleration cap. Turn rate = max_turn_accel / speed, so
##                    faster bolts turn wider. Keep it BELOW the target's own acceleration
##                    (80 m/s^2 for the player) or nothing can out-manoeuvre it.
## - tracking_lag:    the bolt reads the target's velocity through a smoothing lag, so it
##                    notices direction changes late.
## - max_lead_time:   it predicts at most this far ahead, so a dash's burst of speed can't
##                    throw its aim far off.
## - commit_time:     with this little flight time left it stops steering and flies straight.
## - give_up_angle:   once the target is this far off its nose it stops homing for good.

const HIT_MASK := 1 | 4 # world + targets (player bolts)
const ENEMY_HIT_MASK := 1 | 2 # world + player (enemy bolts)

var velocity := Vector3.FORWARD
var damage := 35.0
var radius := 0.22
var max_turn_accel := 70.0 ## m/s^2 sideways
var tracking_lag := 0.25 ## seconds
var max_lead_time := 0.6 ## seconds
var commit_time := 0.15 ## seconds of flight left when steering stops
var give_up_angle_deg := 60.0
var homing_delay := 0.05 ## flies straight this long before steering
var lifetime := 3.0
var target: Node3D = null
var color := Color(0.55, 0.8, 1.0)
var exclude: Array[RID] = []
var hit_mask := HIT_MASK
var target_group := &"targets" ## homing stops if the target leaves this group (e.g. dies)
var number_color := Color(0, 0, 0, 0) ## damage number tint; transparent = default
var source: Node = null ## who fired it; told about hits via on_damage_dealt(amount)
var big := false

var _age := 0.0
var _homing := true
var _est_velocity := Vector3.ZERO ## the bolt's lagged read of the target's velocity
var _shape := SphereShape3D.new()
var _trail: GPUParticles3D


func _ready() -> void:
	add_to_group("projectiles")
	_shape.radius = radius
	if target and "velocity" in target:
		_est_velocity = target.velocity
	_build_visuals()


func _physics_process(delta: float) -> void:
	_age += delta
	if _age > lifetime:
		_finish(global_position, false)
		return

	_steer(delta)

	var motion := velocity * delta
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _shape
	q.transform = Transform3D(Basis(), global_position)
	q.motion = motion
	q.collision_mask = hit_mask
	q.exclude = exclude
	var frac := space.cast_motion(q)
	if frac[1] < 1.0:
		q.transform.origin = global_position + motion * frac[1]
		q.motion = Vector3.ZERO
		var info := space.get_rest_info(q)
		global_position += motion * frac[0]
		_hit(info)
		return
	global_position += motion


func _steer(delta: float) -> void:
	if target == null or not _homing:
		return
	if not is_instance_valid(target) or not target.is_in_group(target_group):
		_homing = false
		return

	# Read the target's velocity with a lag: sudden changes register late.
	if "velocity" in target:
		_est_velocity = _est_velocity.lerp(target.velocity, 1.0 - exp(-delta / tracking_lag))

	if _age < homing_delay:
		return
	var speed := velocity.length()
	var target_pos := target.global_position + Vector3.UP * 1.3
	var time_to_go := global_position.distance_to(target_pos) / speed
	if time_to_go < commit_time:
		_homing = false # committed: flies straight from here
		return

	var aim := target_pos + _est_velocity * minf(time_to_go, max_lead_time)
	var to := aim - global_position
	var dir := velocity / speed
	var angle := dir.angle_to(to)
	if angle > deg_to_rad(give_up_angle_deg):
		_homing = false
		return
	if angle < 0.0001:
		return
	var max_step := (max_turn_accel / speed) * delta # turn rate = accel / speed
	velocity = dir.slerp(to.normalized(), minf(1.0, max_step / angle)) * speed


func _hit(info: Dictionary) -> void:
	var point: Vector3 = info.get("point", global_position)
	if info.has("collider_id"):
		var collider := instance_from_id(info.collider_id)
		if collider and collider.has_method("take_damage"):
			var taken = collider.take_damage(damage, point) # the player reports what got past a block
			var shown: float = taken if taken is float else damage
			Fx.damage_number(get_parent(), point, shown, big, number_color)
			if is_instance_valid(source) and source.has_method("on_damage_dealt"):
				source.on_damage_dealt(damage)
	_finish(point, true)


func _finish(point: Vector3, impact: bool) -> void:
	var parent := get_parent()
	if impact:
		Fx.burst(parent, point, radius * 7.0, Color(color, 0.9), 0.22 + radius * 0.15)
		if big:
			Fx.ring(parent, point, -velocity, radius * 6.0, Color(color, 0.8), 0.4)
	else:
		Fx.burst(parent, global_position, radius * 3.0, Color(color, 0.5), 0.15)
	# Let the trail fade out on its own instead of vanishing with the bolt.
	_trail.emitting = false
	_trail.reparent(parent)
	parent.get_tree().create_timer(_trail.lifetime + 0.1).timeout.connect(_trail.queue_free)
	queue_free()


func _build_visuals() -> void:
	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = color.lightened(0.7)
	var core := SphereMesh.new()
	core.radius = radius * 0.6
	core.height = radius * 1.2
	core.radial_segments = 12
	core.rings = 6
	core.material = core_mat
	var core_mi := MeshInstance3D.new()
	core_mi.mesh = core
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core_mi)

	var glow := SphereMesh.new()
	glow.radius = radius * 1.3
	glow.height = radius * 2.6
	glow.radial_segments = 12
	glow.rings = 6
	glow.material = Fx.additive_material(Color(color, 0.45))
	var glow_mi := MeshInstance3D.new()
	glow_mi.mesh = glow
	glow_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glow_mi)

	if big:
		var light := OmniLight3D.new()
		light.light_color = color
		light.light_energy = 1.5
		light.omni_range = radius * 12.0
		add_child(light)

	# Sparkling trail.
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius * 0.6
	pm.direction = Vector3.UP
	pm.spread = 180.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 1.0
	pm.gravity = Vector3.ZERO
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	var curve_tex := CurveTexture.new()
	curve_tex.curve = curve
	pm.scale_curve = curve_tex
	var draw_mat := Fx.additive_material(Color(color, 0.7))
	draw_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	draw_mat.albedo_texture = Fx.soft_dot()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * radius * 2.2
	quad.material = draw_mat
	_trail = GPUParticles3D.new()
	_trail.amount = 48 if big else 24
	_trail.lifetime = 0.35
	_trail.local_coords = false
	_trail.process_material = pm
	_trail.draw_pass_1 = quad
	_trail.visibility_aabb = AABB(Vector3(-50, -50, -50), Vector3(100, 100, 100))
	add_child(_trail)
