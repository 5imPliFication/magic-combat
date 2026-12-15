class_name Skill
extends Resource
## A castable skill. SkillCaster runs the flow; subclasses fill in the hooks.
##
## Cast skills:  press -> cost paid -> cast for cast_time (caster slowed; a hit interrupts and
##               refunds unless interruptible is off) -> cast_finish() -> cooldown.
## Hold skills:  (holdable, e.g. Teleport) press -> hold_start/hold_update while held ->
##               release -> hold_release() -> cost paid -> cooldown. No cast time.
## Ultimates are paid with a full ultimate gauge instead of energy, and have no cooldown.
##
## The resource keeps per-cast state (markers, aim). Fine while only the player casts skills.

enum Kind { BASIC, ASSISTED, ULTIMATE }
enum Icon { TELEPORT, AMP, RAY, CHAINS, OVERLOAD, HOOK, FURY, LEAP, RUSH, SPLITTER, HEAVY_BLOW }

@export var name := "Skill"
@export var kind: Kind = Kind.BASIC
@export_multiline var description := ""
@export_multiline var note := "" ## design notes that aren't in effect yet (shown dimmed)
@export var icon: Icon = Icon.RAY
@export var color := Color.WHITE
@export var energy_cost := 0.0
@export var cooldown := 10.0
@export var cast_time := 1.0
@export var interruptible := true ## a hit during the cast cancels it (cost refunded)
@export var slows_caster := true ## the caster moves slowly and can't dash while casting
@export var holdable := false ## aims while held, acts on release (assisted skills)
@export var requires_target := false ## can only be used with a locked-on target


static func kind_name(k: Kind) -> String:
	return ["Basic", "Assisted", "Ultimate"][k]


## What stops the skill from being used right now besides cost and cooldown, as a short
## label for the skill bar ("no target", "range"), or "" when nothing does. Override to add
## conditions; call super first.
func unmet_requirement(c: SkillCaster) -> String:
	if requires_target and not is_instance_valid(c.player.lock_target):
		return "no target"
	return ""


## For buffs: how much of the buff is left, 0..1 (drawn under the slot). 0 when none.
func buff_fraction(_c: SkillCaster) -> float:
	return 0.0


func check(c: SkillCaster) -> bool:
	return unmet_requirement(c) == ""


func cast_start(_c: SkillCaster) -> void:
	pass


func cast_update(_c: SkillCaster, _delta: float, _time_left: float) -> void:
	pass


func cast_finish(_c: SkillCaster) -> void:
	pass


func cast_cancel(_c: SkillCaster) -> void:
	pass


func hold_start(_c: SkillCaster) -> void:
	pass


func hold_update(_c: SkillCaster, _delta: float) -> void:
	pass


## Returns true if the skill went off (then its cost is paid and its cooldown starts).
func hold_release(_c: SkillCaster) -> bool:
	return true


func hold_cancel(_c: SkillCaster) -> void:
	pass
