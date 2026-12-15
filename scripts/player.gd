class_name Player
extends CharacterBody3D
## Third-person controller: run, auto-sprint, dash, double jump, wall bounce, ledge vault and
## lock-on.
##
## Moving for sprint_delay seconds switches from running to sprinting automatically.
## Shift dashes in the move direction (once in the air until you land).
## Jump forgives timing both ways: coyote time after running off an edge, and a press just
## before landing is buffered. In the air next to a wall, jump kicks off it (wall bounce) instead
## of using the double jump. Running or jumping into a ledge you can almost reach vaults up onto it.
## Unlocked: the body turns toward where it runs; the mouse drives the camera.
## Locked:   the camera tracks the target and the body faces it, so moving strafes around it.

signal lock_target_changed(target: Node3D)
signal hurt(amount: float) ## any hit, even one Cheats.infinite_health ignores

@export_group("Movement")
@export var run_speed := 12.0
@export var sprint_speed := 25.0
@export var ground_accel := 80.0
@export var ground_friction := 60.0
@export var air_accel := 30.0
@export var air_drag := 2.4
@export var turn_speed := 20.0
@export var sprint_delay := 0.3 ## seconds of continuous movement before sprinting

@export_group("Dash")
@export var dash_speed := 34.0
@export var dash_duration := 0.18
@export var dash_cooldown := 0.4
@export var max_air_dashes := 1

@export_group("Jumping")
@export var gravity := 32.0
@export var max_fall_speed := 55.0
@export var jump_velocity := 12.0
@export var double_jump_velocity := 11.0
@export var max_air_jumps := 1
@export var coyote_time := 0.12 ## after running off an edge, a ground jump still works this long
@export var jump_buffer := 0.12 ## a jump pressed this long before landing goes off on landing
@export var jump_cut := 0.5 ## upward speed kept when jump is released early

@export_group("Wall bounce")
@export var wall_bounce_out := 13.0 ## m/s away from the wall
@export var wall_bounce_up := 11.5
@export var wall_bounce_steer := 0.6 ## share of run speed kept along the wall, from the input
@export var wall_reach := 0.5 ## how far from the body's edge a wall still counts
@export var max_wall_bounces := 3 ## per stay in the air

@export_group("Ledge vault")
@export var vault_ground_max := 1.4 ## highest ledge (above the feet) vaulted from a run
@export var vault_air_max := 1.9 ## highest ledge vaulted from mid-air
@export var vault_time := 0.22

@export_group("Camera")
@export var mouse_sensitivity := 0.0025
@export var min_pitch_deg := -75.0
@export var max_pitch_deg := 60.0
@export var base_fov := 72.0
@export var sprint_fov := 78.0

@export_group("Lock-on")
@export var lock_range := 120.0 ## max distance to acquire a target
@export var lock_break_range := 150.0 ## an existing lock breaks past this distance
@export var lock_view_angle_deg := 45.0 ## "peripheral vision": max angle off the camera's view to acquire
@export var auto_relock_on_kill := true
@export var lock_sight_grace := 1.5 ## seconds a target may stay hidden before the lock breaks
@export var lock_camera_speed := 10.0
@export var lock_pitch_offset_deg := -10.0 ## look slightly down so the player stays in frame

var lock_target: Node3D = null
var attack: Node = null ## the basic attack on left mouse: SpellCaster (mage) or SwordCaster
var motion_override := false ## a skill (Leaping Strike) moves the body itself: skip movement
var sprinting := false
var spawn_point := Vector3.ZERO
var menu_open: bool: ## a menu holds the mouse: clicks don't recapture it
	get: return not _open_menus.is_empty()

var _yaw := 0.0
var _pitch := -0.15
var _facing := 0.0
var _air_jumps := 0
var _coyote := 0.0
var _hidden_time := 0.0
var _move_time := 0.0
var _dash_timer := 0.0
var _dash_cooldown := 0.0
var _dash_dir := Vector3.FORWARD
var _air_dashes := 0
var _cast_face_timer := 0.0
var _fov_kick := 0.0
var _open_menus := {}
var _relock_pending := false ## the locked target was freed: pick a new one next tick
var _lunge_vel := Vector3.ZERO ## set by lunge(): the current dash is a skill's rush
var _lunge_exit_speed := 0.0 ## horizontal speed kept when it ends
var _lunge_launch := false ## end by flinging the body on with _lunge_exit_vel (momentum)
var _lunge_exit_vel := Vector3.ZERO
var _jump_buffered := 0.0
var _wall_bounces := 0
var _vault_t := -1.0 ## 0..1 while vaulting, else < 0
var _vault_from := Vector3.ZERO
var _vault_to := Vector3.ZERO
var _vault_exit := Vector3.ZERO ## velocity when the vault ends

@onready var model: Node3D = $Model
@onready var _cast_point: Node3D = $Model/Staff/Orb
@onready var cam_rig: Node3D = $CameraRig
@onready var cam_pitch: Node3D = $CameraRig/Pitch
@onready var spring_arm: SpringArm3D = $CameraRig/Pitch/SpringArm3D
@onready var camera: Camera3D = $CameraRig/Pitch/SpringArm3D/Camera3D
@onready var stats: Stats = $Stats
@onready var skills: SkillCaster = $SkillCaster


func _ready() -> void:
	add_to_group("player")
	spawn_point = global_position
	_yaw = rotation.y
	_facing = _yaw
	rotation = Vector3.ZERO # the body never rotates; only Model and CameraRig do
	spring_arm.add_excluded_object(get_rid())
	stats.died.connect(respawn)
	attack = get_node_or_null("SpellCaster")
	if Cheats.character:
		_become(Cheats.character)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	# Handled here, before _unhandled_input, so the click that recaptures the mouse never casts.
	if event is InputEventMouseButton and event.pressed and not menu_open \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if lock_target == null:
			var sens := mouse_sensitivity * Settings.sensitivity
			_yaw -= event.relative.x * sens
			_pitch = clampf(_pitch - event.relative.y * sens * (-1.0 if Settings.invert_y else 1.0),
					deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	elif event.is_action_pressed("lock_on"):
		if lock_target:
			_set_lock(null)
		else:
			_set_lock(_find_lock_target())
	elif event.is_action_pressed("lock_next"):
		_switch_lock(-1.0)
	elif event.is_action_pressed("lock_prev"):
		_switch_lock(1.0)
	elif event.is_action_pressed("ui_cancel"): # a scene without the Esc menu (GameMenu)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event.is_action_pressed("reset_player"):
		respawn()
	elif event.is_action_pressed("debug_hurt"):
		take_damage(150.0)


func _physics_process(delta: float) -> void:
	if Cheats.infinite_energy and stats.energy < stats.max_energy:
		stats.restore_energy(stats.max_energy)
	_update_lock(delta)
	cam_rig.rotation.y = _yaw
	cam_pitch.rotation.x = _pitch

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish := Basis(Vector3.UP, _yaw) * Vector3(input.x, 0.0, input.y)
	var grounded := is_on_floor()

	_dash_timer = maxf(_dash_timer - delta, 0.0)
	_dash_cooldown = maxf(_dash_cooldown - delta, 0.0)
	_cast_face_timer = maxf(_cast_face_timer - delta, 0.0)

	# --- Sprint: kicks in after moving continuously for sprint_delay ---
	if wish != Vector3.ZERO:
		_move_time += delta
	else:
		_move_time = 0.0
	var cast_mult := skills.move_multiplier() # casting a skill: slowed, no sprint or dash
	var guard_mult := 1.0 # blocking: slowed and no sprint, but dashing still works
	if attack and attack.has_method("move_multiplier"):
		guard_mult = attack.move_multiplier()
	sprinting = _move_time >= sprint_delay and cast_mult >= 1.0 and guard_mult >= 1.0
	if motion_override:
		_vault_t = -1.0
		_update_visuals(delta, Vector3(velocity.x, 0.0, velocity.z), Vector3.ZERO)
		return
	if _vault_t >= 0.0:
		_update_vault(delta)
		_update_visuals(delta, Vector3(velocity.x, 0.0, velocity.z), wish)
		return
	if _dash_timer <= 0.0 and _lunge_vel != Vector3.ZERO:
		# A rush ends in control: hanging, at most at exit speed, not flung on past the target.
		# A launch (lunge_launch) instead flings the body on and lets gravity and drag take over.
		_lunge_vel = Vector3.ZERO
		if _lunge_launch:
			velocity = _lunge_exit_vel
		else:
			velocity = Vector3(velocity.x, 0.0, velocity.z).limit_length(_lunge_exit_speed)
		_lunge_launch = false

	# --- Dash ---
	if Input.is_action_just_pressed("dash") and _dash_cooldown <= 0.0 and cast_mult >= 1.0 \
			and _lunge_vel == Vector3.ZERO and (grounded or _air_dashes < max_air_dashes):
		if not grounded:
			_air_dashes += 1
		_dash_dir = wish.normalized() if wish != Vector3.ZERO \
				else Basis(Vector3.UP, model.rotation.y) * Vector3.FORWARD
		_dash_timer = dash_duration
		_dash_cooldown = 0.0 if Cheats.no_cooldowns else dash_cooldown
		_move_time = sprint_delay # come out of a dash already sprinting
		kick_fov(6.0)
		Fx.ring(get_parent(), global_position + Vector3.UP * 1.0, _dash_dir, 1.4,
				Color(0.7, 0.85, 1.0, 0.6), 0.3)

	# --- Horizontal ---
	var hvel := Vector3(velocity.x, 0.0, velocity.z)
	if _lunge_vel != Vector3.ZERO:
		hvel = Vector3(_lunge_vel.x, 0.0, _lunge_vel.z)
	elif _dash_timer > 0.0:
		hvel = _dash_dir * dash_speed
	else:
		var target := wish * (sprint_speed if sprinting else run_speed) * cast_mult * guard_mult
		var accel: float
		if wish != Vector3.ZERO:
			accel = ground_accel if grounded else air_accel
		else:
			accel = ground_friction if grounded else air_drag
		hvel = hvel.move_toward(target, accel * delta)

	# --- Ledge vault: moving into a ledge within reach climbs onto it ---
	if wish != Vector3.ZERO and cast_mult >= 1.0 and _lunge_vel == Vector3.ZERO \
			and _try_vault(wish, hvel, grounded):
		_update_visuals(delta, hvel, wish)
		return

	# --- Vertical ---
	if grounded:
		_air_jumps = 0
		_air_dashes = 0
		_wall_bounces = 0
		_coyote = coyote_time
	else:
		_coyote -= delta

	_jump_buffered = maxf(_jump_buffered - delta, 0.0)
	var pressed := Input.is_action_just_pressed("jump")
	if pressed or _jump_buffered > 0.0:
		var wall := {} if grounded or _coyote > 0.0 or not pressed else _find_wall()
		if grounded or _coyote > 0.0:
			velocity.y = jump_velocity
			_coyote = 0.0
			_jump_buffered = 0.0
		elif not wall.is_empty() and _wall_bounces < max_wall_bounces:
			# Kick off the wall: away from it and up, steering along it with the input.
			_wall_bounces += 1
			var n: Vector3 = wall.normal
			var along := wish - n * wish.dot(n)
			hvel = n * wall_bounce_out + along * run_speed * wall_bounce_steer
			velocity.y = wall_bounce_up
			_move_time = sprint_delay
			kick_fov(4.0)
			Fx.ring(get_parent(), wall.position, n, 0.9, Color(1.0, 0.8, 0.45, 0.8), 0.3)
		elif pressed and _air_jumps < max_air_jumps:
			_air_jumps += 1
			velocity.y = double_jump_velocity
			# A double jump lets you redirect mid-air.
			if wish != Vector3.ZERO:
				hvel = wish.normalized() * maxf(hvel.length(), run_speed)
			_spawn_jump_ring()
		elif pressed:
			_jump_buffered = jump_buffer # nothing to jump off yet: try again on landing
	if Input.is_action_just_released("jump") and velocity.y > 0.0:
		velocity.y *= jump_cut
	if _lunge_vel != Vector3.ZERO:
		velocity.y = _lunge_vel.y # a rush flies straight at its target, up or down
	elif _dash_timer > 0.0 and not grounded:
		velocity.y = 0.0 # dashes hold altitude
	elif not grounded:
		velocity.y = maxf(velocity.y - gravity * delta, -max_fall_speed)

	velocity.x = hvel.x
	velocity.z = hvel.z
	move_and_slide()

	_update_visuals(delta, hvel, wish)

	if global_position.y < -50.0:
		respawn()


func respawn() -> void:
	global_position = spawn_point
	velocity = Vector3.ZERO
	_vault_t = -1.0
	motion_override = false
	_lunge_vel = Vector3.ZERO
	_dash_timer = 0.0
	_set_lock(null)
	stats.refill()


## Returns the damage actually taken, after blocking (for the hit numbers).
## hit_position is where it came from; Vector3.ZERO means "no direction" and can't be blocked.
func take_damage(amount: float, hit_position := Vector3.ZERO) -> float:
	if stats.is_dead():
		return 0.0
	if attack and attack.has_method("absorb_hit"):
		amount = attack.absorb_hit(amount, hit_position)
	skills.add_gauge_from_taken(amount)
	hurt.emit(amount)
	kick_fov(3.0)
	if not Cheats.infinite_health:
		stats.take_damage(amount)
	return amount


## Called by anything the player hits (bolts, skills) to fill the ultimate gauge.
func on_damage_dealt(amount: float) -> void:
	skills.add_gauge_from_dealt(amount)


## Menus that need the mouse register here; it's captured again once all are closed.
func set_menu_open(id: StringName, open: bool) -> void:
	if open:
		_open_menus[id] = true
	else:
		_open_menus.erase(id)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if menu_open else Input.MOUSE_MODE_CAPTURED


## Where attacks should go: the locked target, else whatever the crosshair is on.
func get_aim_point(max_distance := 1500.0) -> Vector3:
	if lock_target:
		return _target_point(lock_target)
	var vp_center := get_viewport().get_visible_rect().size * 0.5
	var origin := camera.project_ray_origin(vp_center)
	var end := origin + camera.project_ray_normal(vp_center) * max_distance
	var query := PhysicsRayQueryParameters3D.create(origin, end, 1 | 4, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if hit else end


## Turn the body toward the camera's aim for a moment (used when casting).
func face_aim(duration := 0.5) -> void:
	_cast_face_timer = duration


## Where skill effects start: the staff's orb, or the character model's CastPoint.
func cast_point() -> Vector3:
	return _cast_point.global_position


## A skill's rush: fly at `vel` for `duration` (like a dash, but any direction and speed).
## Walls stop it. It ends hanging, keeping at most exit_speed (default: run speed).
func lunge(vel: Vector3, duration: float, exit_speed := -1.0) -> void:
	_lunge_vel = vel
	_lunge_exit_speed = run_speed if exit_speed < 0.0 else exit_speed
	_lunge_launch = false
	_dash_timer = duration
	_move_time = sprint_delay
	kick_fov(8.0)


## Like lunge(), but it ends by flinging the body on at `exit_vel`: the momentum carries on
## (air drag and gravity slow it, input steers it), e.g. a grappling hook's pull.
func lunge_launch(vel: Vector3, duration: float, exit_vel: Vector3) -> void:
	lunge(vel, duration)
	_lunge_launch = true
	_lunge_exit_vel = exit_vel


func kick_fov(amount: float) -> void:
	_fov_kick = maxf(_fov_kick, amount)


# --- Wall bounce and ledge vault ----------------------------------------------------

## The nearest wall within wall_reach of the body at chest height, as {position, normal}
## (normal flattened), or {} when there's none.
func _find_wall() -> Dictionary:
	var space := get_world_3d().direct_space_state
	var chest := global_position + Vector3.UP * 1.0
	var best := {}
	var best_d := INF
	for i in 8:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0)
		var q := PhysicsRayQueryParameters3D.create(chest, chest + dir * (0.45 + wall_reach), 1, [get_rid()])
		var hit := space.intersect_ray(q)
		if hit and absf(hit.normal.y) < 0.3:
			var d := chest.distance_to(hit.position)
			if d < best_d:
				best_d = d
				best = {position = hit.position, normal = Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()}
	return best


## Starts a vault if there's a ledge just ahead in the `wish` direction, low enough to reach and
## with room to stand on top. Returns true when it did.
func _try_vault(wish: Vector3, hvel: Vector3, grounded: bool) -> bool:
	if not grounded and velocity.y > jump_velocity * 0.6:
		return false # still rising fast: let the jump carry you up first
	var dir := wish.normalized()
	var space := get_world_3d().direct_space_state
	var feet := global_position
	# Something in front at knee height...
	var q := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.3,
			feet + Vector3.UP * 0.3 + dir * 0.95, 1, [get_rid()])
	var front := space.intersect_ray(q)
	if not front or absf(front.normal.y) > 0.3 or dir.dot(-front.normal) < 0.5:
		return false
	# ...with a top surface within reach just past its face. A ray that starts inside a wall
	# finds nothing, so walls taller than the reach are skipped on their own.
	var max_h := vault_ground_max if grounded else vault_air_max
	var probe: Vector3 = front.position - Vector3(front.normal.x, 0.0, front.normal.z).normalized() * 0.4
	q = PhysicsRayQueryParameters3D.create(Vector3(probe.x, feet.y + max_h + 0.05, probe.z),
			Vector3(probe.x, feet.y + 0.2, probe.z), 1, [get_rid()])
	var top := space.intersect_ray(q)
	if not top or top.normal.y < 0.7:
		return false
	# Room to stand up there.
	var land: Vector3 = top.position + dir * 0.35 + Vector3.UP * 0.02
	var shape := CapsuleShape3D.new()
	shape.radius = 0.45
	shape.height = 2.1
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = shape
	sq.transform = Transform3D(Basis(), land + Vector3.UP * 1.1)
	sq.collision_mask = 1 | 4
	sq.exclude = [get_rid()]
	if not space.intersect_shape(sq, 1).is_empty():
		return false
	_vault_from = feet
	_vault_to = land
	_vault_t = 0.0
	_vault_exit = dir * maxf(Vector2(hvel.x, hvel.z).length(), run_speed)
	velocity = Vector3.ZERO
	_dash_timer = 0.0
	Fx.ring(get_parent(), Vector3(land.x, top.position.y + 0.05, land.z), Vector3.UP, 0.9,
			Color(1.0, 0.8, 0.45, 0.6), 0.25)
	return true


## Up first, then over: the body rises quickly and swings onto the ledge.
func _update_vault(delta: float) -> void:
	_vault_t = minf(_vault_t + delta / vault_time, 1.0)
	var up := 1.0 - pow(1.0 - _vault_t, 2.0) # fast rise
	var over := _vault_t * _vault_t # slow start forward
	global_position = Vector3(lerpf(_vault_from.x, _vault_to.x, over),
			lerpf(_vault_from.y, _vault_to.y, up), lerpf(_vault_from.z, _vault_to.z, over))
	if _vault_t >= 1.0:
		_vault_t = -1.0
		velocity = _vault_exit # keep the run going on top
		_air_jumps = 0
		_air_dashes = 0
		_wall_bounces = 0


## Swaps the built-in mage for another character: model, basic attack and skills.
## Runs in _ready, after the children are ready and before the HUD and menus look us up.
func _become(def: CharacterDef) -> void:
	var old_attack := get_node_or_null("SpellCaster")
	if old_attack:
		remove_child(old_attack)
		old_attack.queue_free()
	if def.model:
		var new_model: Node3D = def.model.instantiate()
		var at := model.get_index()
		remove_child(model)
		model.queue_free()
		new_model.name = "Model"
		add_child(new_model)
		move_child(new_model, at)
		model = new_model
		_cast_point = model.get_node("CastPoint")
	if def.basic_attack:
		attack = Node.new()
		attack.set_script(def.basic_attack)
		attack.name = def.basic_attack.get_global_name()
		add_child(attack)
	skills.set_skills(def.known, def.loadout)


# --- Lock-on ---------------------------------------------------------------------

func _update_lock(delta: float) -> void:
	if _relock_pending:
		_relock_pending = false
		_set_lock(_nearest_lockable() if auto_relock_on_kill else null)
		return
	if lock_target == null:
		return
	if not lock_target.is_in_group("targets"):
		# Target died: move on to the nearest enemy we can see.
		_set_lock(_nearest_lockable() if auto_relock_on_kill else null)
		return
	if global_position.distance_to(lock_target.global_position) > lock_break_range:
		_set_lock(null)
		return
	if _has_line_of_sight(lock_target):
		_hidden_time = 0.0
	else:
		_hidden_time += delta
		if _hidden_time > lock_sight_grace:
			_set_lock(null)
			return

	var to := _target_point(lock_target) - cam_rig.global_position
	var flat := Vector2(to.x, to.z).length()
	var want_yaw := atan2(-to.x, -to.z)
	var want_pitch := clampf(atan2(to.y, flat) + deg_to_rad(lock_pitch_offset_deg),
			deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	var t := 1.0 - exp(-lock_camera_speed * delta)
	_yaw = lerp_angle(_yaw, want_yaw, t)
	_pitch = lerpf(_pitch, want_pitch, t)


func _set_lock(target: Node3D) -> void:
	if target == lock_target:
		return
	if lock_target and lock_target.tree_exiting.is_connected(_on_lock_target_exiting):
		lock_target.tree_exiting.disconnect(_on_lock_target_exiting)
	lock_target = target
	if target:
		# Freed targets (killed spawns) must drop the lock at once: a freed reference
		# compares equal to null, so a later check would miss it and hand it on.
		target.tree_exiting.connect(_on_lock_target_exiting)
	_hidden_time = 0.0
	lock_target_changed.emit(target)


func _on_lock_target_exiting() -> void:
	_set_lock(null)
	_relock_pending = true


## Drops the lock; the player can lock on again manually.
func release_lock() -> void:
	_relock_pending = false
	_set_lock(null)


## Picks the lockable target closest to the centre of view (nearer ones win ties).
func _find_lock_target() -> Node3D:
	var forward := -camera.global_basis.z
	var best: Node3D = null
	var best_score := INF
	for t in _lockable_targets():
		var to := _target_point(t) - camera.global_position
		var score := rad_to_deg(forward.angle_to(to)) + to.length() * 0.05
		if score < best_score:
			best_score = score
			best = t
	return best


## The closest lockable target to the player.
func _nearest_lockable() -> Node3D:
	var best: Node3D = null
	var best_dist := INF
	for t in _lockable_targets():
		var d := global_position.distance_to(t.global_position)
		if d < best_dist:
			best_dist = d
			best = t
	return best


## direction -1 = next target to the right, +1 = to the left.
func _switch_lock(direction: float) -> void:
	if lock_target == null:
		return
	var best: Node3D = null
	var best_delta := INF
	for t in _lockable_targets():
		var to := t.global_position - global_position
		var delta := wrapf(atan2(-to.x, -to.z) - _yaw, -PI, PI) * direction
		if delta > 0.0 and delta < best_delta:
			best_delta = delta
			best = t
	if best:
		_set_lock(best)


## Targets that are in range, inside the camera's peripheral vision, and not behind cover.
func _lockable_targets() -> Array[Node3D]:
	var result: Array[Node3D] = []
	var forward := -camera.global_basis.z
	var max_angle := deg_to_rad(lock_view_angle_deg)
	for t: Node3D in get_tree().get_nodes_in_group("targets"):
		if t == lock_target:
			continue
		if global_position.distance_to(t.global_position) > lock_range:
			continue
		if forward.angle_to(_target_point(t) - camera.global_position) > max_angle:
			continue
		if _has_line_of_sight(t):
			result.append(t)
	return result


func _has_line_of_sight(t: Node3D) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
			cam_rig.global_position, _target_point(t), 1) # world layer only
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _target_point(t: Node3D) -> Vector3:
	return t.global_position + Vector3.UP * 1.3


# --- Visuals ---------------------------------------------------------------------

func _update_visuals(delta: float, hvel: Vector3, wish: Vector3) -> void:
	# Locked or casting: face the aim. Otherwise: face the way we run.
	if lock_target or _cast_face_timer > 0.0:
		_facing = _yaw
	elif wish != Vector3.ZERO:
		_facing = atan2(-wish.x, -wish.z)
	var t := 1.0 - exp(-turn_speed * delta)
	model.rotation.y = lerp_angle(model.rotation.y, _facing, t)

	# Lean into movement, relative to the way the body faces.
	var local := hvel.rotated(Vector3.UP, -model.rotation.y)
	model.rotation.x = lerpf(model.rotation.x, clampf(local.z * 0.012, -0.3, 0.3), t)
	model.rotation.z = lerpf(model.rotation.z, clampf(-local.x * 0.012, -0.3, 0.3), t)

	_fov_kick = move_toward(_fov_kick, 0.0, 30.0 * delta)
	var fov_base := Settings.fov # the player's choice replaces base_fov; sprint widens it the same
	var target_fov := (fov_base + sprint_fov - base_fov if sprinting else fov_base) + _fov_kick
	camera.fov = lerpf(camera.fov, target_fov, 1.0 - exp(-10.0 * delta))


func _spawn_jump_ring() -> void:
	# A brief rune circle under the feet marks the double jump.
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.8, 0.45, 0.9)
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.55
	mesh.outer_radius = 0.65
	mesh.material = mat
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(ring)
	ring.global_position = global_position + Vector3.UP * 0.1
	var tw := ring.create_tween().set_parallel()
	tw.tween_property(ring, "scale", Vector3(2.2, 0.3, 2.2), 0.35)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tw.chain().tween_callback(ring.queue_free)
