class_name SkillCaster
extends Node
## The player's skills: the loadout on Q E R (basic), F (assisted) and X (ultimate), costs,
## cooldowns, casting, interrupts, buffs and the ultimate gauge.
##
## While casting, the player moves at cast_move_mult speed and can't dash or shoot; a hit
## cancels an interruptible cast (cost refunded, interrupt_cooldown applied). Pressing an
## assisted skill (Teleport) during a cast cancels the cast the same way.
## The ultimate gauge fills from damage dealt and damage taken.

signal changed ## the loadout changed
signal refused(skill: Skill) ## pressed but can't be used now
signal used(skill: Skill)
signal interrupted(skill: Skill)
signal ultimate_ready ## the gauge just became full

const SLOT_KEYS := ["Q", "E", "R", "F", "X"]
const SLOT_KINDS := [Skill.Kind.BASIC, Skill.Kind.BASIC, Skill.Kind.BASIC,
		Skill.Kind.ASSISTED, Skill.Kind.ULTIMATE]

@export var known: Array[Skill] = [
	preload("res://skills/piercing_ray.tres"),
	preload("res://skills/enchained.tres"),
	preload("res://skills/magical_amp.tres"),
	preload("res://skills/teleport.tres"),
	preload("res://skills/magic_overload.tres"),
]
@export var default_loadout: Array[Skill] = [
	preload("res://skills/piercing_ray.tres"),
	preload("res://skills/enchained.tres"),
	preload("res://skills/magical_amp.tres"),
	preload("res://skills/teleport.tres"),
	preload("res://skills/magic_overload.tres"),
]
@export var cast_move_mult := 0.4
@export var interrupt_cooldown := 1.0

@export_group("Ultimate gauge")
@export var gauge_max := 100.0
@export var damage_dealt_to_fill := 3000.0 ## about 85 basic bolts, or 11 piercing rays
@export var damage_taken_to_fill := 600.0

var equipped: Array[Skill] = []
var gauge := 0.0:
	set(value):
		var was_full := gauge >= gauge_max
		gauge = clampf(value, 0.0, gauge_max)
		if gauge >= gauge_max and not was_full:
			ultimate_ready.emit()
var casting: Skill = null
var cast_elapsed := 0.0

var _cooldowns := {} ## Skill -> seconds left
var _cooldown_totals := {} ## Skill -> length of its current cooldown
var _buffs := {} ## id -> [seconds left, value]
var _held: Skill = null
var _cast_fx: MeshInstance3D
var _cast_fx_mat: StandardMaterial3D

@onready var player: Player = get_parent()
@onready var stats: Stats = player.get_node("Stats")


func _ready() -> void:
	equipped.resize(SLOT_KEYS.size())
	for i in mini(default_loadout.size(), SLOT_KEYS.size()):
		if default_loadout[i] and default_loadout[i].kind == SLOT_KINDS[i]:
			equipped[i] = default_loadout[i]
	player.hurt.connect(_on_hurt)


func _unhandled_input(event: InputEvent) -> void:
	for i in SLOT_KEYS.size():
		var action: String = "skill_" + SLOT_KEYS[i].to_lower()
		if event.is_action_pressed(action):
			press(i)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_released(action):
			release(i)
			return


func _physics_process(delta: float) -> void:
	if Cheats.no_cooldowns:
		_cooldowns.clear() # also clears ones already running when the cheat is switched on
	for s in _cooldowns.keys():
		_cooldowns[s] -= delta
		if _cooldowns[s] <= 0.0:
			_cooldowns.erase(s)
	for id in _buffs.keys():
		_buffs[id][0] -= delta
		if _buffs[id][0] <= 0.0:
			_buffs.erase(id)

	if stats.is_dead():
		_cancel_all()
		return
	if _held:
		_held.hold_update(self, delta)
	if casting:
		cast_elapsed += delta
		var left := maxf(casting.cast_time - cast_elapsed, 0.0)
		casting.cast_update(self, delta, left)
		_update_cast_fx()
		if cast_elapsed >= casting.cast_time:
			_finish_cast()


# --- Using -------------------------------------------------------------------------

func press(slot: int) -> void:
	var s := equipped[slot]
	if s == null:
		return
	if not can_use(s) or (casting and s.kind != Skill.Kind.ASSISTED):
		refused.emit(s)
		return
	if casting:
		_interrupt() # assisted skills are an escape: they drop the cast (refunded)
	if s.holdable:
		_held = s
		s.hold_start(self)
		return
	_pay(s)
	casting = s
	cast_elapsed = 0.0
	s.cast_start(self)
	_start_cast_fx(s)
	if s.cast_time <= 0.0:
		_finish_cast()


func release(slot: int) -> void:
	var s := equipped[slot]
	if s == null or s != _held:
		return
	_held = null
	if not can_use(s): # e.g. energy spent elsewhere while aiming
		s.hold_cancel(self)
		refused.emit(s)
		return
	if s.hold_release(self):
		_pay(s)
		_start_cooldown(s)
		used.emit(s)


func can_use(s: Skill) -> bool:
	if stats.is_dead() or cooldown_left(s) > 0.0 or not s.check(self):
		return false
	if s.kind == Skill.Kind.ULTIMATE:
		return gauge >= gauge_max
	if not stats.can_afford(s.energy_cost):
		stats.energy_denied.emit(s.energy_cost)
		return false
	return true


## Whether it could be used now, without side effects (for the UI).
func is_ready(s: Skill) -> bool:
	if s == null or cooldown_left(s) > 0.0 or not s.check(self):
		return false
	if s.kind == Skill.Kind.ULTIMATE:
		return gauge >= gauge_max
	return stats.can_afford(s.energy_cost)


func cooldown_left(s: Skill) -> float:
	return _cooldowns.get(s, 0.0)


func cooldown_fraction(s: Skill) -> float:
	var total: float = _cooldown_totals.get(s, 0.0)
	return clampf(cooldown_left(s) / total, 0.0, 1.0) if total > 0.0 else 0.0


func move_multiplier() -> float:
	return cast_move_mult if casting and casting.slows_caster else 1.0


func cast_progress() -> float:
	return clampf(cast_elapsed / casting.cast_time, 0.0, 1.0) if casting and casting.cast_time > 0.0 else 0.0


func orb_position() -> Vector3:
	return player.cast_point()


func _pay(s: Skill) -> void:
	if s.kind == Skill.Kind.ULTIMATE:
		gauge = 0.0
	else:
		stats.spend_energy(s.energy_cost)


func _refund(s: Skill) -> void:
	if s.kind == Skill.Kind.ULTIMATE:
		gauge = gauge_max
	else:
		stats.restore_energy(s.energy_cost)


func _start_cooldown(s: Skill, seconds := -1.0) -> void:
	var t := s.cooldown if seconds < 0.0 else seconds
	if t > 0.0 and not Cheats.no_cooldowns:
		_cooldowns[s] = t
		_cooldown_totals[s] = t


func _finish_cast() -> void:
	var s := casting
	casting = null
	_end_cast_fx()
	s.cast_finish(self)
	_start_cooldown(s)
	used.emit(s)


func _interrupt() -> void:
	var s := casting
	casting = null
	_end_cast_fx()
	s.cast_cancel(self)
	_refund(s)
	_start_cooldown(s, interrupt_cooldown)
	Fx.burst(player.get_parent(), orb_position(), 1.5, Color(1.0, 0.35, 0.3, 0.7), 0.2)
	interrupted.emit(s)


func _on_hurt(_amount: float) -> void:
	if casting and casting.interruptible:
		_interrupt()


func _cancel_all() -> void:
	if casting:
		_interrupt()
	if _held:
		_held.hold_cancel(self)
		_held = null


# --- Loadout -----------------------------------------------------------------------

func accepts(slot: int, s: Skill) -> bool:
	return s != null and s.kind == SLOT_KINDS[slot]


## Puts `s` on `slot`. If it was on another slot, the two swap.
func equip(slot: int, s: Skill) -> bool:
	if not accepts(slot, s):
		return false
	var prev := equipped.find(s)
	if prev != -1 and prev != slot:
		equipped[prev] = equipped[slot]
	equipped[slot] = s
	changed.emit()
	return true


func unequip(slot: int) -> void:
	var s := equipped[slot]
	if s and (s == casting or s == _held):
		_cancel_all()
	equipped[slot] = null
	changed.emit()


## Replaces what the player knows and has equipped (another character's kit).
func set_skills(new_known: Array[Skill], loadout: Array[Skill]) -> void:
	_cancel_all()
	known = new_known
	default_loadout = loadout
	equipped.clear()
	equipped.resize(SLOT_KEYS.size())
	for i in mini(loadout.size(), SLOT_KEYS.size()):
		if loadout[i] and loadout[i].kind == SLOT_KINDS[i]:
			equipped[i] = loadout[i]
	changed.emit()


## An empty slot that takes `s`, else -1.
func free_slot_for(s: Skill) -> int:
	for i in SLOT_KEYS.size():
		if equipped[i] == null and accepts(i, s):
			return i
	return -1


# --- Buffs and the ultimate gauge --------------------------------------------------

func apply_buff(id: StringName, duration: float, value: float) -> void:
	_buffs[id] = [duration, value]


func buff_left(id: StringName) -> float:
	return _buffs[id][0] if _buffs.has(id) else 0.0


## Battle Fury: multiplies every damage the swordsman deals.
func damage_multiplier() -> float:
	return _buffs[&"damage"][1] if _buffs.has(&"damage") else 1.0


func fire_rate_multiplier() -> float:
	return _buffs[&"fire_rate"][1] if _buffs.has(&"fire_rate") else 1.0


func add_gauge_from_dealt(damage: float) -> void:
	gauge += gauge_max * damage / damage_dealt_to_fill


func add_gauge_from_taken(damage: float) -> void:
	gauge += gauge_max * damage / damage_taken_to_fill


func ultimate_ready_now() -> bool:
	return gauge >= gauge_max


# --- Cast effect: a ring at the feet that closes in as the cast completes -----------

func _start_cast_fx(s: Skill) -> void:
	if s.cast_time <= 0.0:
		return
	_cast_fx_mat = Fx.additive_material(Color(s.color, 0.6))
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.94
	mesh.outer_radius = 1.0
	mesh.rings = 48
	mesh.ring_segments = 4
	mesh.material = _cast_fx_mat
	_cast_fx = MeshInstance3D.new()
	_cast_fx.mesh = mesh
	_cast_fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cast_fx.position.y = 0.08
	player.add_child(_cast_fx)
	_update_cast_fx()


func _update_cast_fx() -> void:
	if _cast_fx:
		var r := lerpf(2.4, 0.8, cast_progress())
		_cast_fx.scale = Vector3(r, 0.2, r)


func _end_cast_fx() -> void:
	if _cast_fx:
		_cast_fx.queue_free()
		_cast_fx = null
