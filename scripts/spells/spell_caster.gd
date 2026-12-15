class_name SpellCaster
extends Node
## Basic ranged attack: a homing bolt fired from the staff, all on one button.
##
## Press:              fire a basic bolt immediately.
## Hold:               keep firing basic bolts rapidly.
## Tap, then press again quickly and hold: charge a bigger, faster, stronger bolt instead.
##   Releasing right after it reaches full charge (the sweet spot, marked by a gold flash)
##   fires a "perfect" bolt with extra damage, speed and size. Holding past it fires a
##   normal full charge; releasing early fires a partial charge.
## Bolts home on the locked target; without a lock they fly straight to the crosshair.
##
## Every bolt costs energy (see Stats). Basic bolts are cheap, so holding fire drains
## energy slowly; a charged bolt costs a bigger chunk, scaled by how far it charged.
## Starting a charge needs enough energy for a full one, and regen pauses while charging.

var help_text := "Left mouse  homing bolt (hold: rapid fire, tap then hold: charge, release on the gold flash: perfect)"

signal fired(bolt: HomingBolt, charge: float, perfect: bool)

@export var cast_action := "attack"

@export_group("Basic bolt")
@export var basic_damage := 35.0
@export var basic_speed := 80.0 ## ~3x the player's sprint (25); slower and straight sprints escape
@export var basic_radius := 0.22
@export var basic_turn_accel := 70.0 ## m/s^2; keep below the target's 80 (see docs/homing.md)
@export var basic_cooldown := 0.15 ## also the rapid-fire interval while holding
@export var basic_spread_deg := 7.0 ## launch scatter when locked, so bolts arc in
@export var basic_color := Color(0.55, 0.8, 1.0)

@export_group("Tracking (both bolts)")
@export var tracking_lag := 0.25
@export var max_lead_time := 0.6
@export var basic_commit_time := 0.15
@export var charged_commit_time := 0.12
@export var basic_give_up_deg := 60.0
@export var charged_give_up_deg := 45.0

@export_group("Energy")
@export var basic_energy_cost := 2.5 ## per bolt: ~17 energy/s while holding fire
@export var charged_min_energy_cost := 6.0 ## a barely-charged bolt
@export var charged_energy_cost := 15.0 ## a full or perfect charge; also needed to start one

@export_group("Charged bolt")
@export var double_tap_window := 0.25 ## max gap between the tap and the charging press
@export var max_tap_time := 0.22 ## a press longer than this is a hold, not a tap
@export var charge_time := 1.2 ## from empty to full
@export var min_charge := 0.15 ## releasing below this fires a basic bolt instead
@export var charged_damage := 220.0
@export var charged_speed := 130.0
@export var charged_radius := 0.9
@export var charged_turn_accel := 40.0 ## m/s^2; lower than basic: it hits 6x harder
@export var charged_color := Color(0.85, 0.7, 1.0)

@export_group("Sweet spot")
@export var sweet_spot_window := 0.2 ## seconds after reaching full charge
@export var perfect_damage_mult := 1.5
@export var perfect_speed := 160.0
@export var perfect_radius := 1.1
@export var perfect_color := Color(1.0, 0.8, 0.4)

enum Mode { IDLE, RAPID, CHARGE }

var charge := 0.0 ## 0..1
var charging := false
var in_sweet_spot := false

var _mode := Mode.IDLE
var _events: Array[bool] = [] ## queued presses (true) and releases (false), in order
var _clock := 0.0
var _press_start := 0.0
var _last_release := -INF
var _last_was_tap := false
var _charge_elapsed := 0.0
var _cooldown := 0.0
var _full_flashed := false
var _charge_mi: MeshInstance3D
var _charge_mat: StandardMaterial3D

@onready var player: Player = get_parent()
@onready var stats: Stats = player.get_node("Stats")
@onready var orb: Node3D = player.get_node("Model/Staff/Orb")
@onready var orb_light: OmniLight3D = player.get_node("Model/Staff/Orb/OrbLight")
@onready var _orb_light_energy := orb_light.light_energy


func _ready() -> void:
	_charge_mat = Fx.additive_material(Color(charged_color, 0.6))
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.material = _charge_mat
	_charge_mi = MeshInstance3D.new()
	_charge_mi.mesh = mesh
	_charge_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_charge_mi.visible = false
	orb.add_child(_charge_mi)


func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event.is_action_pressed(cast_action):
		_events.append(true)
	elif event.is_action_released(cast_action):
		_events.append(false)


func _physics_process(delta: float) -> void:
	_clock += delta
	_cooldown = maxf(_cooldown - delta, 0.0)

	for pressed in _events:
		if pressed:
			_on_press()
		else:
			_on_release()
	_events.clear()
	if _mode != Mode.IDLE and (Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or player.skills.casting):
		_cancel() # the mouse was freed, or a skill is being cast

	match _mode:
		Mode.RAPID:
			if _cooldown <= 0.0:
				_fire(0.0)
		Mode.CHARGE:
			_charge_elapsed += delta
			charge = minf(_charge_elapsed / charge_time, 1.0)
			in_sweet_spot = _charge_elapsed >= charge_time \
					and _charge_elapsed < charge_time + sweet_spot_window

	_update_charge_visual(delta)


func _on_press() -> void:
	if player.skills.casting:
		return
	var wants_charge := _last_was_tap and _clock - _last_release <= double_tap_window
	if wants_charge and stats.can_afford(charged_energy_cost):
		# Second press of a tap-then-hold: charge instead of firing.
		_mode = Mode.CHARGE
		charging = true
		charge = 0.0
		_charge_elapsed = 0.0
		_full_flashed = false
		_last_was_tap = false
		stats.regen_paused = true
	else:
		if wants_charge:
			stats.energy_denied.emit(charged_energy_cost) # too drained to charge: rapid fire instead
		_mode = Mode.RAPID # fires now (if off cooldown) and keeps firing while held
		_press_start = _clock


func _on_release() -> void:
	if _mode == Mode.CHARGE:
		if charge >= min_charge:
			_fire(charge, in_sweet_spot)
		elif _cooldown <= 0.0:
			_fire(0.0)
		charging = false
		in_sweet_spot = false
		charge = 0.0
		stats.regen_paused = false
		_last_was_tap = false # a charge can't chain into another charge
	elif _mode == Mode.RAPID:
		_last_was_tap = _clock - _press_start <= max_tap_time
		_last_release = _clock
	_mode = Mode.IDLE


## Drops a held fire or charge without casting (e.g. a menu took the mouse).
func _cancel() -> void:
	_mode = Mode.IDLE
	charging = false
	in_sweet_spot = false
	charge = 0.0
	_last_was_tap = false
	stats.regen_paused = false


func _fire(level: float, perfect := false) -> void:
	var cost := basic_energy_cost
	if level > 0.0:
		cost = lerpf(charged_min_energy_cost, charged_energy_cost, level)
	if not stats.spend_energy(cost):
		_cooldown = basic_cooldown # don't retry every tick while holding
		return

	var origin := orb.global_position
	var target := player.lock_target
	var speed := basic_speed
	if perfect:
		speed = perfect_speed
	elif level > 0.0:
		speed = lerpf(basic_speed * 1.2, charged_speed, ease(level, 0.6))
	var aim := player.get_aim_point()
	if target and "velocity" in target:
		# Launch toward where the target will be, not where it is.
		aim = _intercept(origin, speed, aim, target.velocity)
	var dir := (aim - origin).normalized()

	var bolt := HomingBolt.new()
	bolt.big = level > 0.0
	if bolt.big:
		var t := ease(level, 0.6) # front-loads the growth a little
		bolt.damage = lerpf(basic_damage * 2.0, charged_damage, t)
		bolt.radius = lerpf(basic_radius * 1.6, charged_radius, t)
		bolt.max_turn_accel = charged_turn_accel
		bolt.commit_time = charged_commit_time
		bolt.give_up_angle_deg = charged_give_up_deg
		bolt.color = basic_color.lerp(charged_color, t)
		bolt.velocity = dir * speed
		player.kick_fov(4.0 + 6.0 * t)
		if perfect:
			bolt.damage *= perfect_damage_mult
			bolt.radius = perfect_radius
			bolt.color = perfect_color
			player.kick_fov(14.0)
			Fx.ring(player.get_parent(), origin, dir, 2.5, Color(perfect_color, 0.9), 0.35)
	else:
		if target:
			dir = _scatter(dir, basic_spread_deg)
		bolt.damage = basic_damage
		bolt.radius = basic_radius
		bolt.max_turn_accel = basic_turn_accel
		bolt.commit_time = basic_commit_time
		bolt.give_up_angle_deg = basic_give_up_deg
		bolt.color = basic_color
		bolt.velocity = dir * speed
		_cooldown = basic_cooldown / player.skills.fire_rate_multiplier() # Magical Amp
	bolt.target = target
	bolt.tracking_lag = tracking_lag
	bolt.max_lead_time = max_lead_time
	bolt.exclude = [player.get_rid()]
	bolt.source = player
	player.get_parent().add_child(bolt)
	bolt.global_position = origin
	player.face_aim()
	Fx.burst(player.get_parent(), origin, minf(bolt.radius * 4.0, 1.2), Color(bolt.color, 0.6), 0.12)
	fired.emit(bolt, level, perfect)


## Where a shot at `speed` from `from` meets a target at `pos` moving at constant `vel`.
## Falls back to `pos` when it can't catch it.
static func _intercept(from: Vector3, speed: float, pos: Vector3, vel: Vector3) -> Vector3:
	var r := pos - from
	var a := vel.dot(vel) - speed * speed
	var b := 2.0 * r.dot(vel)
	var c := r.dot(r)
	var t := -1.0
	if absf(a) < 0.0001:
		if absf(b) > 0.0001:
			t = -c / b
	else:
		var disc := b * b - 4.0 * a * c
		if disc >= 0.0:
			var sq := sqrt(disc)
			var t1 := (-b - sq) / (2.0 * a)
			var t2 := (-b + sq) / (2.0 * a)
			t = minf(t1, t2) if minf(t1, t2) > 0.0 else maxf(t1, t2)
	return pos + vel * t if t > 0.0 else pos


func _scatter(dir: Vector3, max_deg: float) -> Vector3:
	var axis := dir.cross(Vector3.UP)
	if axis.length_squared() < 0.001:
		axis = Vector3.RIGHT
	axis = axis.normalized().rotated(dir, randf() * TAU)
	return dir.rotated(axis, deg_to_rad(randf_range(0.3, 1.0) * max_deg))


func _update_charge_visual(delta: float) -> void:
	_charge_mi.visible = charging
	if not charging:
		orb_light.light_energy = lerpf(orb_light.light_energy, _orb_light_energy, 1.0 - exp(-10.0 * delta))
		return
	var size := lerpf(0.2, 0.9, charge)
	var col := basic_color.lerp(charged_color, charge)
	if charge >= 1.0:
		if not _full_flashed:
			# Full charge reached: the sweet spot opens now.
			_full_flashed = true
			Fx.ring(player.get_parent(), orb.global_position, Vector3.UP, 1.6, Color(perfect_color, 1.0), 0.25)
		if in_sweet_spot:
			col = perfect_color
			size *= 1.25 + sin(Time.get_ticks_msec() * 0.06) * 0.1 # fast golden pulse
		else:
			size *= 1.0 + sin(Time.get_ticks_msec() * 0.03) * 0.08 # shimmer when full
	_charge_mi.scale = Vector3.ONE * size
	_charge_mat.albedo_color = Color(col, 0.35 + 0.3 * charge + (0.3 if in_sweet_spot else 0.0))
	orb_light.light_energy = _orb_light_energy + charge * 3.0 + (3.0 if in_sweet_spot else 0.0)
