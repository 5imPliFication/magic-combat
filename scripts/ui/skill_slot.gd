class_name SkillSlot
extends Control
## One cell of the skill bar (Q E R F X) or of the skill book's list of known skills.
## Draws the skill procedurally and handles drag-and-drop; SkillsUI decides what drops mean.

signal hovered(slot: SkillSlot)
signal unhovered(slot: SkillSlot)
signal dropped(slot: SkillSlot, data: Dictionary)
signal right_clicked(slot: SkillSlot)
signal drag_discarded(slot: SkillSlot)

enum Kind { BOOK, BAR }

const GOLD := Color(1.0, 0.82, 0.45)
const KIND_HINT := ["basic", "assist", "ult"]

var kind: Kind = Kind.BAR
var index := 0
var caster: SkillCaster
var flash := 0.0
var deny := 0.0
var burst := 0.0 ## expanding outline, e.g. when the ultimate becomes ready

var _hover := false
var _drag_source := false
var _font: Font = ThemeDB.fallback_font


func _ready() -> void:
	custom_minimum_size = Vector2(48, 48)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func _on_mouse_entered() -> void:
	_hover = true
	hovered.emit(self)


func _on_mouse_exited() -> void:
	_hover = false
	unhovered.emit(self)


func _process(delta: float) -> void:
	flash = move_toward(flash, 0.0, delta * 3.0)
	deny = move_toward(deny, 0.0, delta * 3.0)
	burst = move_toward(burst, 0.0, delta * 1.5)
	if is_visible_in_tree():
		queue_redraw()


func get_skill() -> Skill:
	if caster == null:
		return null
	if kind == Kind.BAR:
		return caster.equipped[index]
	return caster.known[index] if index < caster.known.size() else null


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		right_clicked.emit(self)
		accept_event()


func _get_drag_data(_at: Vector2) -> Variant:
	var s := get_skill()
	if s == null:
		return null
	var preview := Control.new()
	var icon := Control.new()
	icon.size = Vector2(40, 40)
	icon.position = -icon.size / 2
	icon.modulate.a = 0.85
	icon.draw.connect(func() -> void: draw_skill_icon(icon, s, Rect2(Vector2.ZERO, icon.size)))
	preview.add_child(icon)
	set_drag_preview(preview)
	_drag_source = true
	return {skill_drag = true, from = kind, index = index, skill = s}


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	if not (data is Dictionary and data.has("skill_drag")):
		return false
	if kind == Kind.BAR:
		return caster.accepts(index, data.skill) # only a matching slot type
	return data.from == Kind.BAR # dropping a bar skill back into the book puts it away


func _drop_data(_at: Vector2, data: Variant) -> void:
	dropped.emit(self, data)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		if _drag_source and not get_viewport().gui_is_drag_successful():
			drag_discarded.emit(self)
		_drag_source = false


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var s := get_skill()
	draw_rect(rect, Color(0, 0, 0, 0.42 if not _hover else 0.3))

	var border := Color(GOLD, 0.85) if _hover else Color(GOLD, 0.25)
	if s and caster.casting == s:
		border = Color(s.color, 1.0)
	border = border.lerp(Color(1, 1, 1, 1), flash).lerp(Color(1.0, 0.35, 0.3), deny)

	var slot_kind: int = SkillCaster.SLOT_KINDS[index] if kind == Kind.BAR else -1
	# Ultimate slot: the gauge fills it from the bottom; when full it glows and says READY.
	var ult_ready := false
	if slot_kind == Skill.Kind.ULTIMATE:
		var g := caster.gauge / caster.gauge_max
		ult_ready = g >= 1.0
		if ult_ready:
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006)
			draw_rect(rect, Color(1, 1, 1, 0.12 + 0.1 * pulse))
			for i in 3: # soft halo outside the slot
				draw_rect(rect.grow(2.0 + i * 2.5 + pulse * 2.0),
						Color(1, 1, 1, (0.35 - i * 0.1) * (0.6 + 0.4 * pulse)), false, 1.5)
			border = Color(1, 1, 1, 1)
			draw_string(_font, Vector2(0, -8), "READY", HORIZONTAL_ALIGNMENT_CENTER, size.x, 12,
					Color(1, 1, 1, 0.75 + 0.25 * pulse))
		else:
			draw_rect(Rect2(0, size.y * (1.0 - g), size.x, size.y * g), Color(1, 1, 1, 0.22))
			draw_line(Vector2(0, size.y * (1.0 - g)), Vector2(size.x, size.y * (1.0 - g)),
					Color(1, 1, 1, 0.5), 1.0)
	if burst > 0.0:
		draw_rect(rect.grow((1.0 - burst) * 26.0), Color(1, 1, 1, burst), false, 2.0)

	if kind == Kind.BAR:
		draw_string(_font, Vector2(4, 12), _key(index), HORIZONTAL_ALIGNMENT_LEFT,
				-1, 11, Color(GOLD, 0.8))
	if s == null:
		if kind == Kind.BAR:
			draw_string(_font, Vector2(0, size.y / 2 + 8), KIND_HINT[slot_kind],
					HORIZONTAL_ALIGNMENT_CENTER, size.x, 10, Color(1, 1, 1, 0.25))
		draw_rect(rect.grow(-0.5), border, false, 1.0)
		return

	var alpha := 1.0
	if kind == Kind.BAR:
		alpha = 1.0 if caster.is_ready(s) else 0.35
		if slot_kind == Skill.Kind.ULTIMATE and not ult_ready:
			draw_string(_font, Vector2(0, size.y - 4), "%d%%" % floorf(100.0 * caster.gauge / caster.gauge_max),
					HORIZONTAL_ALIGNMENT_RIGHT, size.x - 4, 10, Color(1, 1, 1, 0.6))
	elif caster.equipped.has(s):
		alpha = 0.4 # already on the bar
	draw_skill_icon(self, s, rect.grow(-9.0), alpha)

	if kind == Kind.BAR:
		var cd := caster.cooldown_fraction(s)
		if cd > 0.0:
			draw_rect(Rect2(0, size.y * (1.0 - cd), size.x, size.y * cd), Color(0, 0, 0, 0.6))
			draw_string(_font, Vector2(0, size.y / 2 + 6), "%d" % ceilf(caster.cooldown_left(s)),
					HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, Color(1, 1, 1, 0.95))
		elif caster.casting != s:
			# Greyed out above; say why when it's a requirement rather than cost or cooldown.
			var reason := s.unmet_requirement(caster)
			if reason != "":
				draw_rect(Rect2(0, size.y - 15, size.x, 15), Color(0, 0, 0, 0.55))
				draw_string(_font, Vector2(0, size.y - 4), reason, HORIZONTAL_ALIGNMENT_CENTER,
						size.x, 10, Color(1.0, 0.6, 0.5, 0.95))
		if caster.casting == s:
			draw_rect(Rect2(0, size.y - 3, size.x * caster.cast_progress(), 3), Color(s.color, 0.9))
		var left := s.buff_fraction(caster)
		if left > 0.0:
			draw_rect(Rect2(0, size.y - 3, size.x * left, 3), Color(GOLD, 0.9))
	else:
		var at := caster.equipped.find(s)
		if at != -1:
			draw_string(_font, Vector2(0, size.y - 4), _key(at),
					HORIZONTAL_ALIGNMENT_RIGHT, size.x - 4, 12, Color(GOLD, 0.9))
	draw_rect(rect.grow(-0.5), border, false, 1.0)


## Primitive placeholder icons.
static func draw_skill_icon(ci: CanvasItem, s: Skill, r: Rect2, alpha := 1.0) -> void:
	var c := Color(s.color, alpha)
	var dim := Color(s.color, 0.35 * alpha)
	var m := r.get_center()
	var k := r.size.x / 2
	match s.icon:
		Skill.Icon.TELEPORT:
			ci.draw_arc(m, k * 0.9, 0, TAU, 32, c, 1.5, true)
			ci.draw_arc(m, k * 0.6, 0, TAU, 32, dim, 1.0, true)
			for i in 6:
				var a := i * TAU / 6.0
				ci.draw_line(m + Vector2.from_angle(a) * k * 0.6, m + Vector2.from_angle(a) * k * 0.9, c, 1.0, true)
			ci.draw_circle(m, k * 0.15, c)
		Skill.Icon.AMP:
			for i in 3:
				var y := m.y + k * 0.55 - i * k * 0.45
				ci.draw_polyline(PackedVector2Array([Vector2(m.x - k * 0.6, y + k * 0.3),
						Vector2(m.x, y - k * 0.1), Vector2(m.x + k * 0.6, y + k * 0.3)]),
						Color(s.color, alpha * (0.5 + 0.25 * i)), 2.5, true)
		Skill.Icon.RAY:
			var a := m + Vector2(-k * 0.85, k * 0.85)
			var b := m + Vector2(k * 0.85, -k * 0.85)
			ci.draw_line(a, b, dim, k * 0.45, true)
			ci.draw_line(a, b, c, k * 0.15, true)
			ci.draw_circle(b, k * 0.22, c)
		Skill.Icon.CHAINS:
			for i in 3:
				var p := m + Vector2(-k * 0.55 + i * k * 0.55, k * 0.4 - i * k * 0.4)
				ci.draw_set_transform(p, -PI / 4, Vector2(1.0, 0.55))
				ci.draw_arc(Vector2.ZERO, k * 0.42, 0, TAU, 20, c, 2.5 / 0.55 * 0.5, true)
				ci.draw_set_transform(Vector2.ZERO)
		Skill.Icon.OVERLOAD:
			for i in 8:
				var a := i * TAU / 8.0
				var len := k * (0.95 if i % 2 == 0 else 0.6)
				ci.draw_line(m, m + Vector2.from_angle(a) * len, c, 1.8, true)
			ci.draw_circle(m, k * 0.32, c)
			ci.draw_circle(m, k * 0.5, dim)
		Skill.Icon.HOOK:
			# A chain running up to a barbed hook.
			for i in 3:
				var p := m + Vector2(-k * 0.6 + i * k * 0.3, k * 0.6 - i * k * 0.3)
				ci.draw_circle(p, k * 0.1, dim)
			ci.draw_arc(m + Vector2(k * 0.25, -k * 0.2), k * 0.4, PI * 0.1, PI * 1.25, 16, c, 2.5, true)
			ci.draw_line(m + Vector2(k * 0.65, -k * 0.1), m + Vector2(k * 0.65, -k * 0.75), c, 2.5, true)
			ci.draw_line(m + Vector2(k * 0.65, -k * 0.75), m + Vector2(k * 0.4, -k * 0.5), c, 2.0, true)
		Skill.Icon.FURY:
			# A flame-like crest over a blade.
			ci.draw_line(m + Vector2(0, k * 0.9), m + Vector2(0, -k * 0.2), c, 2.5, true)
			ci.draw_line(m + Vector2(-k * 0.35, k * 0.45), m + Vector2(k * 0.35, k * 0.45), c, 2.0, true)
			ci.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -k * 0.95),
					m + Vector2(k * 0.45, -k * 0.25), m + Vector2(0, -k * 0.05),
					m + Vector2(-k * 0.45, -k * 0.25)]), dim)
			ci.draw_polyline(PackedVector2Array([m + Vector2(0, -k * 0.95), m + Vector2(k * 0.45, -k * 0.25),
					m + Vector2(0, -k * 0.05), m + Vector2(-k * 0.45, -k * 0.25), m + Vector2(0, -k * 0.95)]),
					c, 1.5, true)
		Skill.Icon.LEAP:
			# An arc ending in a downward strike and an impact line.
			ci.draw_arc(m + Vector2(0, k * 0.35), k * 0.75, PI, TAU, 20, dim, 2.0, true)
			ci.draw_line(m + Vector2(k * 0.75, -k * 0.2), m + Vector2(k * 0.75, k * 0.6), c, 2.5, true)
			ci.draw_line(m + Vector2(k * 0.35, k * 0.75), m + Vector2(k * 0.95, k * 0.75), c, 2.0, true)
			ci.draw_circle(m + Vector2(-k * 0.75, k * 0.35), k * 0.12, c)
		Skill.Icon.RUSH:
			# Speed lines into a chevron.
			for i in 3:
				var y := m.y - k * 0.45 + i * k * 0.45
				ci.draw_line(Vector2(m.x - k * 0.9, y), Vector2(m.x - k * 0.1, y), Color(s.color, alpha * (0.4 + 0.2 * i)), 1.5, true)
			ci.draw_polyline(PackedVector2Array([m + Vector2(k * 0.05, -k * 0.7), m + Vector2(k * 0.8, 0),
					m + Vector2(k * 0.05, k * 0.7)]), c, 3.0, true)
		Skill.Icon.SPLITTER:
			# A tall vertical cut splitting a ring.
			ci.draw_arc(m, k * 0.7, 0, TAU, 32, dim, 1.5, true)
			ci.draw_line(m + Vector2(0, -k * 0.98), m + Vector2(0, k * 0.98), dim, k * 0.35, true)
			ci.draw_line(m + Vector2(0, -k * 0.98), m + Vector2(0, k * 0.98), c, k * 0.12, true)
		Skill.Icon.HEAVY_BLOW:
			# A blade driven point-down into a long strip of ground.
			ci.draw_rect(Rect2(m.x - k * 0.9, m.y + k * 0.45, k * 1.8, k * 0.35), dim)
			ci.draw_line(m + Vector2(0, -k * 0.95), m + Vector2(0, k * 0.5), c, k * 0.2, true)
			ci.draw_line(m + Vector2(-k * 0.35, -k * 0.5), m + Vector2(k * 0.35, -k * 0.5), c, 2.0, true)
			for sx in [-1.0, 1.0]:
				ci.draw_line(m + Vector2(sx * k * 0.25, k * 0.6), m + Vector2(sx * k * 0.85, k * 0.6), c, 1.5, true)


## The slot's key as bound now (Settings > Controls), e.g. "Q".
static func _key(slot: int) -> String:
	return Settings.key_label("skill_" + SkillCaster.SLOT_KEYS[slot].to_lower())
