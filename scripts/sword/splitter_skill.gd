class_name SplitterSkill
extends TargetedSkill
## Heavensplitter (ultimate): the sword gathers light overhead for the cast, then comes down in
## one enormous vertical slash: a wall of light running skill_range metres along the ground
## toward the committed aim, hitting everything in its plane, at any height. Walls stop it.
##
## Dodgeable through aim commit: the direction freezes commit_time before the slash. Being more
## than hit_radius + body to the side of the line escapes; jumping doesn't (it's vertical).
## Not interruptible. It doesn't feed the ultimate gauge.

@export var damage := 1800.0
@export var height := 40.0

var _guide: MeshInstance3D
var _guide_mat: StandardMaterial3D
var _blade: MeshInstance3D
var _blade_mat: StandardMaterial3D


func cast_start(c: SkillCaster) -> void:
	_guide_mat = Fx.additive_material(Color(color, 0.05))
	var gmesh := BoxMesh.new()
	gmesh.size = Vector3.ONE
	gmesh.material = _guide_mat
	_guide = MeshInstance3D.new()
	_guide.mesh = gmesh
	_guide.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.player.get_parent().add_child(_guide)
	# A blade of light growing out of the raised sword.
	_blade_mat = Fx.additive_material(Color(color, 0.0))
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(0.35, 1.0, 0.08)
	bmesh.material = _blade_mat
	_blade = MeshInstance3D.new()
	_blade.mesh = bmesh
	_blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# On the sword itself when there is one, so it rises out of the blade.
	var holder: Node3D = c.player.get_node_or_null("Model/SwordPivot")
	(holder if holder else c.player).add_child(_blade)
	var sw := c.player.attack as SwordCaster
	if sw:
		sw.pose(Vector3(0.35, 0.0, 0.0), cast_time * 0.5) # straight up, leaning back
	super.cast_start(c)


func cast_update(c: SkillCaster, delta: float, time_left: float) -> void:
	super.cast_update(c, delta, time_left)
	var t := clampf(1.0 - time_left / cast_time, 0.0, 1.0)
	if _blade:
		var h := lerpf(1.0, 14.0, t * t)
		_blade.position = Vector3(0.0, 1.6 + h / 2.0, 0.0)
		_blade.scale = Vector3(1.0 + t * 2.0, h, 1.0)
		_blade_mat.albedo_color.a = 0.15 + 0.6 * t
	if _guide:
		var from := _feet(c)
		var to := _end(c, from, aim)
		var mid := (from + to) * 0.5
		_guide.global_transform = Transform3D(
				Basis.looking_at(to - from) * Basis.from_scale(Vector3(hit_radius * 2.0, 0.04, from.distance_to(to))), mid)
		_guide_mat.albedo_color.a = 0.18 if committed else 0.05


func cast_cancel(c: SkillCaster) -> void:
	_free_fx()
	super.cast_cancel(c)


func fire(c: SkillCaster, at: Vector3) -> void:
	_free_fx()
	var p := c.player
	var parent := p.get_parent()
	var from := _feet(c)
	var to := _end(c, from, at)
	var length := from.distance_to(to)
	var dir := (to - from).normalized()
	var sw := p.attack as SwordCaster
	if sw:
		sw.play(Vector3(0.35, 0.0, 0.0), Vector3(-2.2, 0.0, 0.0), 0.08)
	# The wall of light, thinning out, and a glowing cut along the ground.
	var basis := Basis.looking_at(dir)
	for spec in [[1.2, Color(color, 0.8), 0.6], [0.35, Color(1, 1, 1, 1), 0.35]]:
		var mat := Fx.additive_material(spec[1])
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		mesh.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		mi.global_transform = Transform3D(basis, from + dir * length * 0.5 + Vector3.UP * height * 0.5)
		mi.scale = Vector3(spec[0], height, length)
		var tw := mi.create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(mi, "scale:x", 0.02, spec[2])
		tw.tween_property(mat, "albedo_color:a", 0.0, spec[2])
		tw.chain().tween_callback(mi.queue_free)
	Fx.beam(parent, from + Vector3.UP * 0.1, to + Vector3.UP * 0.1, 0.5, Color(color, 0.9), 1.2)
	Fx.burst(parent, to + Vector3.UP * 1.0, 6.0, Color(color, 0.8), 0.4)
	Fx.ring(parent, from + Vector3.UP * 0.2, Vector3.UP, 5.0, Color(color, 0.9), 0.4)
	p.kick_fov(22.0)

	# The ultimate doesn't feed its own gauge.
	SwordCaster.strike_line(p, from, dir, length, hit_radius, damage * c.damage_multiplier(),
			5.0, height, 0.0, false, color)


func _feet(c: SkillCaster) -> Vector3:
	return c.player.global_position


## The slash runs flat from the feet toward the aim, out to skill_range; walls stop it.
func _end(c: SkillCaster, from: Vector3, at: Vector3) -> Vector3:
	var flat := Vector3(at.x - from.x, 0.0, at.z - from.z)
	if flat.length_squared() < 0.0001:
		flat = -c.player.camera.global_basis.z
		flat.y = 0.0
	var end := from + flat.normalized() * skill_range
	var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 1.0, end + Vector3.UP * 1.0, 1)
	var hit := c.player.get_world_3d().direct_space_state.intersect_ray(q)
	return Vector3(hit.position.x, from.y, hit.position.z) if hit else end


func _free_fx() -> void:
	if _guide:
		_guide.queue_free()
		_guide = null
	if _blade:
		_blade.queue_free()
		_blade = null
