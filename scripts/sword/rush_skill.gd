class_name RushSkill
extends Skill
## Rush (assisted): an instant charge straight at the locked target, up or down, stopping just
## short of it. No cast; using it mid-cast drops the cast (refunded), like Teleport.
## It deals no damage itself, so there's nothing here to dodge: it sets up the swing.

@export var rush_range := 40.0
@export var speed := 70.0
@export var stop_short := 2.2 ## ends this far from the target, inside sword reach


func unmet_requirement(c: SkillCaster) -> String:
	var reason := super.unmet_requirement(c)
	if reason != "":
		return reason
	if c.player.global_position.distance_to(c.player.lock_target.global_position) > rush_range:
		return "range"
	return ""


func cast_finish(c: SkillCaster) -> void:
	var p := c.player
	var to := p.lock_target.global_position - p.global_position
	var dist := to.length() - stop_short
	var parent := p.get_parent()
	Fx.burst(parent, p.global_position + Vector3.UP * 1.0, 2.0, Color(color, 0.7), 0.2)
	if dist <= 0.0:
		return
	var dir := to.normalized()
	Fx.ring(parent, p.global_position + Vector3.UP * 1.0, dir, 1.8, Color(color, 0.8), 0.3)
	Fx.beam(parent, p.global_position + Vector3.UP * 1.0, p.global_position + dir * dist + Vector3.UP * 1.0,
			0.25, Color(color, 0.35), 0.35)
	p.lunge(dir * speed, dist / speed)
	var sw := p.attack as SwordCaster
	if sw:
		var trail := Vector3(-PI / 2 + 0.2, -1.6, 0.0) # blade trailing, ready to cut
		sw.play(trail, trail, dist / speed)
