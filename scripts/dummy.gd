class_name TrainingDummy
extends CharacterBody3D
## An enchanted training dummy. Call take_damage() from any spell or art.
## Moving dummies float, held up by a faint rune circle; CHASE dummies walk after the player.
## Attack behaviour comes from child nodes (RangedAttack, MeleeAttack), which set `busy`
## while winding up so the dummy holds still.
## Immortal dummies never drop below 1 health (it refills after a pause) and show DPS.
## Status effects: apply_slow() (chains bind it to the ground), apply_stun() and pull_to()
## (dragged by a hook; its patrol moves along with it).

signal damaged(amount: float, hit_position: Vector3)
signal destroyed

enum Behavior { STATIC, STRAFE, CIRCLE, HOVER, CHASE }

@export var behavior: Behavior = Behavior.STATIC
@export var max_health := 1000.0
@export var move_speed := 12.0
@export var move_range := 15.0
@export var respawn_delay := 3.0
@export var respawns := true ## false: removed for good when destroyed
@export var immortal := false
@export var chase_stop_distance := 2.2
@export var gravity := 32.0

const DPS_WINDOW := 3.0 ## seconds of hits averaged by the immortal dummy's meter
const IMMORTAL_REFILL_DELAY := 2.0

var health := 0.0
var busy := false ## an attack is winding up: hold position

var _origin := Vector3.ZERO ## centre of its patrol; a pull moves it
var _home := Vector3.ZERO ## where it respawns
var _pull_from := Vector3.ZERO
var _pull_to := Vector3.ZERO
var _pull_time := 0.0
var _pull_total := 0.0
var _axis := Vector3.RIGHT
var _t := 0.0
var _flash := 0.0
var _dead := false
var _flash_mat := StandardMaterial3D.new()
var _hits: Array[Vector2] = [] ## (time, amount) for the DPS meter
var _total := 0.0
var _since_hit := 0.0
var _meter: Label3D
var _slow_mult := 1.0
var _slow_time := 0.0
var _stun_time := 0.0
var _chains: Array[MeshInstance3D] = []
var _stun_ring: MeshInstance3D

@onready var model: Node3D = $Model
@onready var shape: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	add_to_group("targets")
	_origin = global_position
	_home = global_position
	_axis = Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
	_t = randf() * 10.0
	health = max_health

	# Hit flash: an additive overlay faded in and out on every part.
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.albedo_color = Color(1.0, 0.9, 0.7, 0.0)
	for child in model.get_children():
		if child is MeshInstance3D:
			child.material_overlay = _flash_mat

	if behavior != Behavior.STATIC and behavior != Behavior.CHASE:
		model.get_node("Base").visible = false
		model.add_child(_make_rune_circle())
	if immortal:
		_meter = Label3D.new()
		_meter.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_meter.fixed_size = true
		_meter.pixel_size = 0.001
		_meter.font_size = 22
		_meter.outline_size = 6
		_meter.modulate = Color(1.0, 0.85, 0.5)
		_meter.position.y = 3.0
		add_child(_meter)
		_update_meter(0.0)


## Tints the straw body, to tell enemy kinds apart.
func set_body_color(color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	(model.get_node("Body") as MeshInstance3D).material_override = mat


func _physics_process(delta: float) -> void:
	_flash = move_toward(_flash, 0.0, delta * 5.0)
	_flash_mat.albedo_color.a = _flash * 0.8

	if immortal:
		_update_meter(delta)
	_slow_time = maxf(_slow_time - delta, 0.0)
	_stun_time = maxf(_stun_time - delta, 0.0)
	_update_status_fx(delta)
	if _dead:
		return
	if _pull_time > 0.0:
		_pull_time = maxf(_pull_time - delta, 0.0)
		global_position = _pull_from.lerp(_pull_to, ease(1.0 - _pull_time / _pull_total, 0.4))
		velocity = Vector3.ZERO
		return
	if Cheats.enemies_frozen or is_stunned():
		velocity = Vector3.ZERO
		return

	_face_player(delta)
	if behavior == Behavior.CHASE:
		_chase(delta)
		return

	_t += delta * speed_mult()
	var w := move_speed / maxf(move_range, 0.01)
	var target := _origin
	match behavior:
		Behavior.STATIC:
			return
		Behavior.STRAFE:
			target += _axis * sin(_t * w) * move_range
		Behavior.CIRCLE:
			target += Vector3(cos(_t * w), 0.0, sin(_t * w)) * move_range
		Behavior.HOVER:
			target += _axis * sin(_t * w) * move_range + Vector3.UP * sin(_t * 1.3) * 3.0
	target.y += 0.6 + sin(_t * 2.0) * 0.15 # gentle float
	velocity = (target - global_position) / delta
	move_and_slide()


func take_damage(amount: float, hit_position := Vector3.ZERO) -> void:
	if _dead:
		return
	_flash = 1.0
	damaged.emit(amount, hit_position)
	if immortal:
		health = maxf(health - amount, 1.0)
		_hits.append(Vector2(Time.get_ticks_msec() / 1000.0, amount))
		_total += amount
		_since_hit = 0.0
		return
	health = maxf(health - amount, 0.0)
	if health <= 0.0:
		_die()


func _die() -> void:
	_dead = true
	destroyed.emit()
	model.visible = false
	shape.set_deferred("disabled", true)
	remove_from_group("targets")
	if not respawns:
		Fx.burst(get_parent(), global_position + Vector3.UP * 1.3, 3.0, Color(1.0, 0.8, 0.5, 0.7), 0.35)
		queue_free()
		return
	await get_tree().create_timer(respawn_delay).timeout
	health = max_health
	global_position = _home
	_origin = _home
	_pull_time = 0.0
	model.visible = true
	shape.set_deferred("disabled", false)
	add_to_group("targets")
	_dead = false


# --- Status effects ------------------------------------------------------------

## Multiplies movement speed by `mult` (0.25 = 75% slower) for `duration` seconds.
func apply_slow(mult: float, duration: float) -> void:
	_slow_mult = mult
	_slow_time = maxf(_slow_time, duration)


## Drags it to `to` over `duration` seconds (a hook). Its patrol shifts with it.
func pull_to(to: Vector3, duration: float) -> void:
	_pull_from = global_position
	_pull_to = to
	_pull_total = maxf(duration, 0.01)
	_pull_time = _pull_total
	_origin += to - global_position


func apply_stun(duration: float) -> void:
	_stun_time = maxf(_stun_time, duration)


func is_stunned() -> bool:
	return _stun_time > 0.0


func speed_mult() -> float:
	return _slow_mult if _slow_time > 0.0 else 1.0


func _update_status_fx(delta: float) -> void:
	var slowed := _slow_time > 0.0 and not _dead
	if slowed and _chains.is_empty():
		var mat := Fx.additive_material(Color(0.7, 0.5, 1.0, 0.8))
		var mesh := CylinderMesh.new()
		mesh.top_radius = 1.0
		mesh.bottom_radius = 1.0
		mesh.height = 1.0
		mesh.radial_segments = 6
		mesh.rings = 1
		mesh.material = mat
		for i in 4:
			var c := MeshInstance3D.new()
			c.mesh = mesh
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			c.top_level = true
			add_child(c)
			_chains.append(c)
	for i in _chains.size():
		_chains[i].visible = slowed
	if slowed:
		# Each chain runs from the body down to a point on the ground around it.
		var body := global_position + Vector3.UP * 1.2
		var down := get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(body, body + Vector3.DOWN * 200.0, 1))
		var ground_y: float = down.position.y if down else 0.0
		for i in _chains.size():
			var a := i * TAU / _chains.size() + 0.4
			var foot := Vector3(body.x + cos(a) * 2.2, ground_y, body.z + sin(a) * 2.2)
			var length := body.distance_to(foot)
			_chains[i].global_transform = Transform3D(
					Fx.align_y(body - foot) * Basis.from_scale(Vector3(0.05, length, 0.05)), (body + foot) * 0.5)

	if is_stunned() and not _dead:
		if _stun_ring == null:
			var ring := TorusMesh.new()
			ring.inner_radius = 0.42
			ring.outer_radius = 0.5
			ring.material = Fx.additive_material(Color(1.0, 0.95, 0.7, 0.9))
			_stun_ring = MeshInstance3D.new()
			_stun_ring.mesh = ring
			_stun_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_stun_ring.position.y = 2.75
			add_child(_stun_ring)
		_stun_ring.visible = true
		_stun_ring.rotate_y(delta * 6.0)
	elif _stun_ring:
		_stun_ring.visible = false


func _chase(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var hvel := Vector3.ZERO
	if player and not busy:
		var to := player.global_position - global_position
		to.y = 0.0
		if to.length() > chase_stop_distance:
			hvel = to.normalized() * move_speed * speed_mult()
	velocity.x = hvel.x
	velocity.z = hvel.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - gravity * delta
	move_and_slide()


func _update_meter(delta: float) -> void:
	_since_hit += delta
	if _since_hit > IMMORTAL_REFILL_DELAY:
		health = max_health
	var now := Time.get_ticks_msec() / 1000.0
	while not _hits.is_empty() and now - _hits[0].x > DPS_WINDOW:
		_hits.pop_front()
	var sum := 0.0
	for h in _hits:
		sum += h.y
	if _since_hit > 4.0:
		_total = 0.0 # a pause starts a new count
	# Average over the window, or over the time since the first hit if that's shorter.
	var span := clampf(now - _hits[0].x, 1.0, DPS_WINDOW) if not _hits.is_empty() else DPS_WINDOW
	_meter.text = "IMMORTAL\nDPS %d   total %d" % [roundi(sum / span), roundi(_total)]


func _face_player(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var to := player.global_position - global_position
	if Vector2(to.x, to.z).length_squared() < 0.01:
		return
	var yaw := atan2(-to.x, -to.z)
	model.rotation.y = lerp_angle(model.rotation.y, yaw, 1.0 - exp(-6.0 * delta))


func _make_rune_circle() -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.7, 0.55, 1.0, 0.5)
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.5
	mesh.outer_radius = 0.56
	mesh.rings = 32
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position.y = -0.1
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
