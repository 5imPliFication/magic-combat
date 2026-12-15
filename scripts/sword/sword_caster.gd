class_name SwordCaster
extends Node
## The swordsman's basic attack, on left and right mouse. Unlike the mage's bolt, it doesn't
## repeat while held: this is the grammar for the weapon classes (swordsman, and later archer,
## bandit...).
##
## Left click:   one swing. Mash for a 3-hit combo: two wide cuts (alternating sides), then a
##               full spin with more reach and damage. A click during a swing is buffered.
## Left hold:    wind up a heavy cleave (from hold_threshold on). Releasing right after full
##               charge (the gold flash) is a "perfect" cleave: more damage and reach, and it
##               staggers.
## Right hold:   block with the shield. Hits from the front lose block_reduction of their damage;
##               hits from behind get through. Slower movement, no sprint (dashing still works).
## Right + left: shield bash: a short shove forward that damages and stuns for 1 s. 10 s cooldown.
##
## Dodgeable (ground rule 1): a swing or bash commits its direction when it starts and lands
## after a windup, around wherever the swordsman is then. A faint arc on the ground shows the
## area during the windup. Leaving it in that window (a dash, or a sprint already under way) or
## being above its reach (3 m over the swordsman's feet) escapes.
##
## Every swing costs a little energy (mashing comes faster than energy's 0.6 s regen delay);
## the cleave costs more, scaled by charge; blocking and the bash are free. Damage is multiplied
## by Battle Fury and reported to the ultimate gauge.

var help_text := "Left click  sword (mash: 3-hit combo, hold: heavy cleave, release on the gold flash: perfect)     Right hold  block     Right + left  shield bash"

@export var cast_action := "attack"
@export var block_action := "block"

@export_group("Swings")
@export var swing_damage := 70.0
@export var swing_radius := 6.0
@export var swing_arc_deg := 220.0
@export var finisher_damage := 110.0 ## the third hit of a combo: a full spin
@export var finisher_radius := 7.0
@export var swing_interval := 0.35 ## fastest mashing rhythm
@export var buffer_time := 0.3 ## a click this early in a swing still counts, fired when it ends
@export var combo_reset := 0.7 ## seconds without a swing before the combo starts over
@export var windup := 0.15 ## click to hit: the window to get out of the arc
@export var swing_step := 9.0 ## m/s nudge toward a locked target just out of reach
@export var reach_down := 1.0 ## the swing's band, relative to the swordsman's feet
@export var reach_up := 3.0
@export var color := Color(0.85, 0.92, 1.0)

@export_group("Energy")
@export var swing_energy_cost := 3.0 ## mashing flat out (~2.9/s): about 11 s from full
@export var charged_min_energy_cost := 6.0
@export var charged_energy_cost := 15.0 ## a full or perfect cleave; also needed to start one

@export_group("Heavy cleave")
@export var hold_threshold := 0.2 ## held longer than this, a press charges instead of swinging
@export var charge_time := 1.0 ## from hold_threshold to full
@export var min_charge := 0.15 ## releasing below this swings normally instead
@export var charged_damage := 320.0
@export var charged_radius := 9.0
@export var charged_arc_deg := 300.0
@export var charged_windup := 0.12
@export var charged_color := Color(1.0, 0.6, 0.4)

@export_group("Sweet spot")
@export var sweet_spot_window := 0.2
@export var perfect_damage_mult := 1.5
@export var perfect_radius := 10.5
@export var perfect_stagger := 0.6 ## seconds of stun
@export var perfect_color := Color(1.0, 0.8, 0.4)

@export_group("Block")
@export var block_reduction := 0.8 ## share of a frontal hit's damage the shield stops
@export var block_arc_deg := 180.0 ## the front the shield covers
@export var block_move_mult := 0.5
@export var block_color := Color(0.75, 0.85, 1.0)

@export_group("Shield bash")
@export var bash_damage := 80.0
@export var bash_stun := 1.0
@export var bash_cooldown := 10.0
@export var bash_radius := 4.0
@export var bash_arc_deg := 120.0
@export var bash_windup := 0.12
@export var bash_lunge := 14.0 ## m/s shove forward for 0.12 s
@export var bash_color := Color(0.75, 0.85, 1.0)

enum Mode { IDLE, PRESSED, CHARGE }

const REST := Vector3(-0.9, 0.2, 0.0) ## sword pivot rotation at rest: held forward and up
const SHIELD_REST := [Vector3(-0.45, 1.2, -0.05), Vector3(0.0, PI / 2, 0.0)] ## on the left arm
const SHIELD_UP := [Vector3(-0.05, 1.35, -0.5), Vector3.ZERO] ## held in front
const SHIELD_BASH := [Vector3(0.0, 1.3, -0.95), Vector3.ZERO]

var charge := 0.0 ## 0..1
var charging := false
var in_sweet_spot := false
var blocking := false
var bash_left := 0.0 ## cooldown seconds left
var bash_denied := 0.0 ## 1 -> 0: flash when a bash is refused (on cooldown)

var _mode := Mode.IDLE
var _events: Array[bool] = []
var _clock := 0.0
var _press_start := 0.0
var _queued := -INF ## clock time of a buffered click
var _charge_elapsed := 0.0
var _cooldown := 0.0
var _full_flashed := false
var _combo := 0
var _since_swing := INF
var _sweep := 1.0 ## alternates so the cuts go right-left-right
var _bashing := 0.0 ## > 0 while a bash winds up and lands: the shield isn't guarding
var _pending: Array[Dictionary] = [] ## swings winding up, landing when their "t" runs out
var _anim: Tween
var _shield_anim: Tween
var _telegraph: MeshInstance3D

@onready var player: Player = get_parent()
@onready var stats: Stats = player.get_node("Stats")
@onready var pivot: Node3D = player.get_node("Model/SwordPivot")
@onready var shield: Node3D = player.get_node("Model/ShieldPivot")


func _ready() -> void:
	pivot.rotation = REST
	_shield_to(SHIELD_REST, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event.is_action_pressed(cast_action):
		_events.append(true)
	elif event.is_action_released(cast_action):
		_events.append(false)


func _physics_process(delta: float) -> void:
	_clock += delta
	_since_swing += delta
	_cooldown = maxf(_cooldown - delta, 0.0)
	_bashing = maxf(_bashing - delta, 0.0)
	bash_denied = move_toward(bash_denied, 0.0, delta * 3.0)
	bash_left = 0.0 if Cheats.no_cooldowns else maxf(bash_left - delta, 0.0)

	var can_act := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not player.skills.casting \
			and not player.motion_override
	_set_blocking(can_act and Input.is_action_pressed(block_action))

	for pressed in _events:
		if pressed:
			_on_press()
		else:
			_on_release()
	_events.clear()
	if _mode != Mode.IDLE and not can_act:
		_cancel()

	match _mode:
		Mode.PRESSED:
			if _clock - _press_start >= hold_threshold:
				_start_charge()
		Mode.CHARGE:
			_charge_elapsed += delta
			charge = minf(_charge_elapsed / charge_time, 1.0)
			in_sweet_spot = _charge_elapsed >= charge_time \
					and _charge_elapsed < charge_time + sweet_spot_window
	if _clock - _queued <= buffer_time and _cooldown <= 0.0 and _mode == Mode.IDLE and not blocking:
		_queued = -INF
		_swing(0.0)

	for i in range(_pending.size() - 1, -1, -1):
		_pending[i].t -= delta
		if _pending[i].t <= 0.0:
			if _pending[i].get("bash", false):
				_land_bash(_pending[i])
			else:
				_land(_pending[i])
			_pending.remove_at(i)
	if blocking:
		player.face_aim(0.1) # guard toward the aim
	_update_charge_visual()


func move_multiplier() -> float:
	return block_move_mult if blocking else 1.0


func _on_press() -> void:
	if player.skills.casting or player.motion_override:
		return
	if blocking:
		_bash()
		return
	_mode = Mode.PRESSED
	_press_start = _clock


func _on_release() -> void:
	if _mode == Mode.CHARGE:
		if charge >= min_charge:
			_swing(charge, in_sweet_spot)
		else:
			pose(REST, 0.2)
			_queued = _clock
		charging = false
		in_sweet_spot = false
		charge = 0.0
		stats.regen_paused = false
	elif _mode == Mode.PRESSED:
		_queued = _clock # a click: swing now, or as soon as the current swing ends
	_mode = Mode.IDLE


func _start_charge() -> void:
	if not stats.can_afford(charged_energy_cost):
		stats.energy_denied.emit(charged_energy_cost)
		_mode = Mode.IDLE # too drained: no cleave, and no swing either
		return
	_mode = Mode.CHARGE
	charging = true
	charge = 0.0
	_charge_elapsed = 0.0
	_full_flashed = false
	stats.regen_paused = true
	pose(Vector3(-PI / 2 + 0.3, -2.3, 0.0), 0.25) # sword drawn back, low to the right


func _cancel() -> void:
	if charging:
		pose(REST, 0.2)
	_mode = Mode.IDLE
	charging = false
	in_sweet_spot = false
	charge = 0.0
	stats.regen_paused = false


# --- Block and bash ------------------------------------------------------------------

func _set_blocking(on: bool) -> void:
	if on == blocking:
		return
	blocking = on
	if on:
		_cancel() # raising the shield drops a charge or a pending click
		_queued = -INF
	if _bashing <= 0.0:
		_shield_to(SHIELD_UP if on else SHIELD_REST, 0.12)


## Called by Player.take_damage: what's left of a hit after the shield.
func absorb_hit(amount: float, from: Vector3) -> float:
	if not blocking or _bashing > 0.0 or from == Vector3.ZERO:
		return amount
	var to := from - player.global_position
	to.y = 0.0
	var facing := Basis(Vector3.UP, player.model.rotation.y) * Vector3.FORWARD
	if to.length_squared() > 0.0001 and facing.angle_to(to) > deg_to_rad(block_arc_deg) / 2.0:
		return amount # from behind: the shield doesn't cover it
	var parent := player.get_parent()
	var at := shield.global_position
	Fx.burst(parent, at, 1.4, Color(block_color, 0.9), 0.15)
	Fx.ring(parent, at, facing, 1.0, Color(block_color, 0.9), 0.2)
	return amount * (1.0 - block_reduction)


func _bash() -> void:
	if bash_left > 0.0:
		bash_denied = 1.0
		return
	bash_left = 0.0 if Cheats.no_cooldowns else bash_cooldown
	_queued = -INF
	var fwd := _forward()
	_bashing = bash_windup + 0.15
	_pending.append({t = bash_windup, fwd = fwd, bash = true,
			damage = bash_damage * player.skills.damage_multiplier()})
	player.face_aim(0.4)
	player.lunge(fwd * bash_lunge, bash_windup)
	Fx.slash(player.get_parent(), player.global_position + Vector3.UP * 0.06,
			Basis.looking_at(fwd), bash_radius, deg_to_rad(bash_arc_deg), Color(bash_color, 0.22),
			bash_windup + 0.08)
	_shield_to(SHIELD_BASH, bash_windup)


func _land_bash(h: Dictionary) -> void:
	var parent := player.get_parent()
	var center := player.global_position
	var front: Vector3 = center + h.fwd * 1.2 + Vector3.UP * 1.2
	Fx.burst(parent, front, 2.2, Color(bash_color, 0.8), 0.2)
	Fx.ring(parent, front, h.fwd, 1.6, Color(bash_color, 0.9), 0.25)
	player.kick_fov(6.0)
	strike(player, center, h.fwd, bash_radius, deg_to_rad(bash_arc_deg), h.damage, reach_down,
			reach_up, true, bash_stun)
	_shield_to(SHIELD_UP if blocking else SHIELD_REST, 0.15)


func _shield_to(p: Array, time: float) -> void:
	if _shield_anim:
		_shield_anim.kill()
	if time <= 0.0:
		shield.position = p[0]
		shield.rotation = p[1]
		return
	_shield_anim = shield.create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	_shield_anim.tween_property(shield, "position", p[0], time)
	_shield_anim.tween_property(shield, "rotation", p[1], time)


# --- Swings --------------------------------------------------------------------------

func _swing(level: float, perfect := false) -> void:
	var cost := swing_energy_cost
	if level > 0.0:
		cost = lerpf(charged_min_energy_cost, charged_energy_cost, level)
	if not stats.spend_energy(cost):
		return

	var fwd := _forward()
	var h := {t = windup, fwd = fwd, sweep = _sweep, big = false, stagger = 0.0}
	if level > 0.0:
		var t := ease(level, 0.6)
		h.damage = lerpf(swing_damage * 1.5, charged_damage, t)
		h.radius = lerpf(swing_radius + 0.5, charged_radius, t)
		h.arc = deg_to_rad(charged_arc_deg)
		h.t = charged_windup
		h.color = color.lerp(charged_color, t)
		h.big = true
		if perfect:
			h.damage *= perfect_damage_mult
			h.radius = perfect_radius
			h.color = perfect_color
			h.stagger = perfect_stagger
		h.sweep = 1.0
		_combo = 0
		_cooldown = swing_interval
	else:
		_combo = _combo + 1 if _since_swing < combo_reset and _combo < 3 else 1
		var finisher := _combo == 3
		h.damage = finisher_damage if finisher else swing_damage
		h.radius = finisher_radius if finisher else swing_radius
		h.arc = TAU if finisher else deg_to_rad(swing_arc_deg)
		h.color = color
		h.big = finisher
		_sweep = -_sweep
		_cooldown = swing_interval
	h.damage *= player.skills.damage_multiplier()
	h.perfect = perfect
	_since_swing = 0.0
	_pending.append(h)

	player.face_aim(h.t + 0.35)
	# The area, faintly on the ground, for the windup.
	Fx.slash(player.get_parent(), player.global_position + Vector3.UP * 0.06,
			Basis.looking_at(fwd), h.radius, h.arc, Color(h.color, 0.22), h.t + 0.08, h.sweep)
	_animate_swing(h)
	# A small step in toward a locked target that's just out of reach.
	var target := player.lock_target
	if is_instance_valid(target) and player.is_on_floor():
		var d := Vector2(target.global_position.x - player.global_position.x,
				target.global_position.z - player.global_position.z).length()
		if d > 2.5 and d < h.radius + 3.0:
			player.velocity += fwd * swing_step


func _land(h: Dictionary) -> void:
	var parent := player.get_parent()
	var center := player.global_position
	var basis := Basis.looking_at(h.fwd)
	Fx.slash(parent, center + Vector3.UP * 1.1, basis, h.radius, h.arc, Color(h.color, 0.85),
			0.22, h.sweep)
	if h.big:
		Fx.slash(parent, center + Vector3.UP * 0.6, basis, h.radius * 0.8, h.arc, Color(h.color, 0.5),
				0.3, h.sweep)
		player.kick_fov(4.0 if not h.perfect else 12.0)
	if h.perfect:
		Fx.ring(parent, center + Vector3.UP * 0.3, Vector3.UP, h.radius, Color(perfect_color, 0.9), 0.35)
	strike(player, center, h.fwd, h.radius, h.arc, h.damage, reach_down, reach_up, h.big,
			h.stagger)


## Hits every target in a sector around `center` (a full circle when arc >= TAU): within
## `radius` (plus body) horizontally and overlapping [center.y - down, center.y + up].
## Shows numbers and reports the damage to the ultimate gauge unless feeds_gauge is off.
## Returns how many were hit.
static func strike(p: Player, center: Vector3, fwd: Vector3, radius: float, arc: float,
		damage: float, down: float, up: float, big := false, stun := 0.0,
		feeds_gauge := true) -> int:
	var parent := p.get_parent()
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var hits := 0
	for t: Node3D in p.get_tree().get_nodes_in_group("targets"):
		var to := t.global_position - center
		var flat := Vector3(to.x, 0.0, to.z)
		if flat.length() > radius + TargetedSkill.BODY_RADIUS:
			continue
		if t.global_position.y + 0.4 > center.y + up or t.global_position.y + 2.1 < center.y - down:
			continue
		if arc < TAU - 0.01 and flat.length() > 1.2 and flat_fwd.angle_to(flat) > arc / 2.0:
			continue
		if not t.has_method("take_damage"):
			continue
		var at := t.global_position + Vector3.UP * 1.3
		t.take_damage(damage, at)
		Fx.damage_number(parent, at, damage, big)
		Fx.burst(parent, at, 1.2, Color(1.0, 0.95, 0.85, 0.8), 0.15)
		if feeds_gauge:
			p.on_damage_dealt(damage)
		if stun > 0.0 and t.has_method("apply_stun"):
			t.apply_stun(stun)
		hits += 1
	return hits


## Hits every target in a flat rectangle on the ground: from `from` along `dir` for `length`,
## half_width to each side (plus body), overlapping [from.y - down, from.y + up].
## Returns how many were hit.
static func strike_line(p: Player, from: Vector3, dir: Vector3, length: float, half_width: float,
		damage: float, down: float, up: float, stun := 0.0, feeds_gauge := true,
		color := Color(1.0, 0.95, 0.85)) -> int:
	var parent := p.get_parent()
	var flat_dir := Vector3(dir.x, 0.0, dir.z).normalized()
	var side := flat_dir.cross(Vector3.UP).normalized()
	var body := TargetedSkill.BODY_RADIUS
	var hits := 0
	for t: Node3D in p.get_tree().get_nodes_in_group("targets"):
		var rel := t.global_position - from
		var along := rel.dot(flat_dir)
		if along < -body or along > length + body or absf(rel.dot(side)) > half_width + body:
			continue
		if t.global_position.y + 0.4 > from.y + up or t.global_position.y + 2.1 < from.y - down:
			continue
		if not t.has_method("take_damage"):
			continue
		var at := t.global_position + Vector3.UP * 1.3
		t.take_damage(damage, at)
		Fx.damage_number(parent, at, damage, true)
		Fx.burst(parent, at, 2.5, Color(color, 0.9), 0.25)
		if feeds_gauge:
			p.on_damage_dealt(damage)
		if stun > 0.0 and t.has_method("apply_stun"):
			t.apply_stun(stun)
		hits += 1
	return hits


## Flat direction to swing in: at the locked target, else where the camera looks.
func _forward() -> Vector3:
	var dir := -player.camera.global_basis.z
	if is_instance_valid(player.lock_target):
		dir = player.lock_target.global_position - player.global_position
	dir.y = 0.0
	return dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD


# --- Sword animation (the pivot: Rx tips the blade forward, Ry sweeps it around) ------

## Wind back, cut through at the hit, return to rest.
func _animate_swing(h: Dictionary) -> void:
	var half: float = minf(h.arc, TAU) / 2.0
	var from := Vector3(-PI / 2, -half * h.sweep, 0.0)
	var to := Vector3(-PI / 2, half * h.sweep, 0.0)
	if _anim:
		_anim.kill()
	_anim = pivot.create_tween()
	_anim.tween_property(pivot, "rotation", from, h.t).set_trans(Tween.TRANS_SINE)
	_anim.tween_property(pivot, "rotation", to, 0.1)
	_anim.tween_property(pivot, "rotation", REST, 0.25).set_delay(0.08).set_trans(Tween.TRANS_SINE)


## Moves the sword to a pose (skills use this too).
func pose(rot: Vector3, time: float) -> void:
	if _anim:
		_anim.kill()
	_anim = pivot.create_tween()
	_anim.tween_property(pivot, "rotation", rot, time).set_trans(Tween.TRANS_SINE)


## A skill's sword move: from one pose to another in `time`, then back to rest.
func play(from: Vector3, to: Vector3, time: float) -> void:
	if _anim:
		_anim.kill()
	pivot.rotation = from
	_anim = pivot.create_tween()
	_anim.tween_property(pivot, "rotation", to, time)
	_anim.tween_property(pivot, "rotation", REST, 0.3).set_delay(0.15).set_trans(Tween.TRANS_SINE)


func _update_charge_visual() -> void:
	if not charging:
		if _telegraph:
			_telegraph.queue_free()
			_telegraph = null
		return
	var t := ease(charge, 0.6)
	var radius := perfect_radius if in_sweet_spot else lerpf(swing_radius + 0.5, charged_radius, t)
	var col := perfect_color if in_sweet_spot else color.lerp(charged_color, charge)
	if _telegraph == null:
		_telegraph = MeshInstance3D.new()
		_telegraph.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		player.get_parent().add_child(_telegraph)
	# Rebuilt each tick: cheap (a few dozen vertices) and it tracks the reach as it grows.
	_telegraph.mesh = Fx.arc_mesh(radius, deg_to_rad(charged_arc_deg), 0.06,
			Color(col, 0.35 + 0.4 * charge + (0.25 if in_sweet_spot else 0.0)))
	_telegraph.global_transform = Transform3D(Basis.looking_at(_forward()),
			player.global_position + Vector3.UP * 0.06)
	if charge >= 1.0 and not _full_flashed:
		_full_flashed = true
		Fx.ring(player.get_parent(), player.cast_point(), Vector3.UP, 1.6, Color(perfect_color, 1.0), 0.25)
	# A tremble in the drawn-back sword as it charges.
	var shake := 0.02 + 0.05 * charge + (0.06 if in_sweet_spot else 0.0)
	pivot.rotation.z = sin(Time.get_ticks_msec() * 0.05) * shake
