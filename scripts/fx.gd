class_name Fx
## Small one-shot visual effects built from primitives. All are self-freeing.

static var _soft_dot: GradientTexture2D


## A round, soft-edged white dot for particles.
static func soft_dot() -> GradientTexture2D:
	if _soft_dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_soft_dot = GradientTexture2D.new()
		_soft_dot.gradient = g
		_soft_dot.fill = GradientTexture2D.FILL_RADIAL
		_soft_dot.fill_from = Vector2(0.5, 0.5)
		_soft_dot.fill_to = Vector2(0.5, 0.0)
		_soft_dot.width = 64
		_soft_dot.height = 64
	return _soft_dot


static func additive_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = color
	return mat


## An expanding, fading sphere.
static func burst(parent: Node, pos: Vector3, size: float, color: Color, duration := 0.25) -> void:
	var mat := additive_material(color)
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 16
	mesh.rings = 8
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * size * 0.3
	var tw := mi.create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mi, "scale", Vector3.ONE * size, duration)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(mi.queue_free)


## A thin ring that expands and fades. normal = the axis the ring faces.
static func ring(parent: Node, pos: Vector3, normal: Vector3, radius: float, color: Color,
		duration := 0.35) -> void:
	var mat := additive_material(color)
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.9
	mesh.outer_radius = 1.0
	mesh.rings = 32
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	var n := normal.normalized()
	if absf(n.dot(Vector3.UP)) < 0.99:
		# The torus lies flat (axis = Y); turn its Y axis onto the normal.
		mi.global_basis = Basis.looking_at(n) * Basis(Vector3.RIGHT, -PI / 2)
	mi.scale = Vector3.ONE * radius * 0.4
	var tw := mi.create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mi, "scale", Vector3(radius, radius * 0.3, radius), duration)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(mi.queue_free)


## A floating number that rises and fades.
## tint overrides the colour when its alpha is above zero.
static func damage_number(parent: Node, pos: Vector3, amount: float, big := false,
		tint := Color(0, 0, 0, 0)) -> void:
	var label := Label3D.new()
	label.text = str(roundi(amount))
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0012
	label.font_size = 40 if big else 26
	label.outline_size = 8
	label.modulate = Color(1.0, 0.85, 0.45) if big else Color(1, 1, 1)
	if tint.a > 0.0:
		label.modulate = tint
	label.outline_modulate = Color(0, 0, 0, 0.8)
	parent.add_child(label)
	label.global_position = pos + Vector3(randf_range(-0.4, 0.4), 0.6, randf_range(-0.4, 0.4))
	var tw := label.create_tween().set_parallel()
	tw.tween_property(label, "global_position:y", label.global_position.y + 1.6, 0.8) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(label, "modulate:a", 0.0, 0.35).set_delay(0.45)
	tw.tween_property(label, "outline_modulate:a", 0.0, 0.35).set_delay(0.45)
	tw.chain().tween_callback(label.queue_free)


## A glowing cylinder from `from` to `to` that thins and fades.
static func beam(parent: Node, from: Vector3, to: Vector3, radius: float, color: Color,
		duration := 0.35) -> void:
	var length := from.distance_to(to)
	if length < 0.01:
		return
	var mat := additive_material(color)
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 1.0
	mesh.radial_segments = 12
	mesh.rings = 1
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_transform = Transform3D(align_y(to - from) * Basis.from_scale(Vector3(radius, length, radius)),
			(from + to) * 0.5)
	var tw := mi.create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mi, "scale:x", 0.05 * radius, duration)
	tw.tween_property(mi, "scale:z", 0.05 * radius, duration)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(mi.queue_free)


## A basis whose Y axis points along `dir` (for cylinders and tori).
static func align_y(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var ref := Vector3.RIGHT if absf(y.dot(Vector3.UP)) > 0.99 else Vector3.UP
	var x := ref.cross(y).normalized()
	return Basis(x, y, x.cross(y))


## A flat ring sector in the local XZ plane, centred on -Z (forward), spanning `arc` radians,
## from radius*(1-width) out to radius. Alpha runs from `tail` at the end a swing starts from
## to 1 at the end it reaches (sweep +1: right to left, so the -X end is bright; -1: the reverse).
static func arc_mesh(radius: float, arc: float, width: float, color: Color, tail := 1.0,
		sweep := 1.0) -> ArrayMesh:
	var steps := maxi(8, int(arc / 0.08))
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var r_in := radius * (1.0 - width)
	for i in steps + 1:
		var f := float(i) / steps
		var a := -arc / 2.0 + arc * f
		var d := Vector3(sin(a), 0.0, -cos(a))
		var k := lerpf(tail, 1.0, f if sweep < 0.0 else 1.0 - f)
		verts.append(d * r_in)
		verts.append(d * radius)
		cols.append(Color(color, color.a * k * 0.3))
		cols.append(Color(color, color.a * k))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	var mat := additive_material(Color.WHITE)
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	return mesh


## A sword trail: a glowing arc around `pos` in the plane of `basis` (its -Z is the middle of
## the arc, its Y the plane's normal), fading out while it widens a little.
## sweep: +1 swings from +X to -X (right to left), -1 the other way; the trailing end is faint.
static func slash(parent: Node, pos: Vector3, basis: Basis, radius: float, arc: float,
		color: Color, duration := 0.22, sweep := 1.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = arc_mesh(radius, arc, 0.45, color, 0.0, sweep)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_transform = Transform3D(basis.orthonormalized(), pos)
	var mat: StandardMaterial3D = mi.mesh.surface_get_material(0)
	var tw := mi.create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mi, "scale", Vector3.ONE * 1.12, duration)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(mi.queue_free)
