extends Control
## Minimal HUD: an aim dot, a rune-like reticle with a health bar on the locked target,
## and the player's health and energy bars in the bottom-left corner.

const GOLD := Color(1.0, 0.82, 0.45)
const SOFT := Color(1, 1, 1, 0.6)
const HEALTH_COLOR := Color(0.78, 0.22, 0.24)
const ENERGY_COLOR := Color(0.55, 0.8, 1.0)
const DENIED_COLOR := Color(1.0, 0.35, 0.3)
const CHIP_HOLD := 0.45 ## seconds a lost chunk lingers before draining away
const CHIP_SPEED := 0.6 ## fraction of the bar per second the chunk drains

var _font: Font = ThemeDB.fallback_font
var _spin := 0.0
var _lock_pop := 0.0
var _last_target: Node3D = null
var _stats: Stats = null
var _health_chip := 1.0 ## fraction of the bar: where the health was a moment ago
var _energy_chip := 1.0
var _health_hold := 0.0
var _energy_hold := 0.0
var _denied := 0.0 ## flash on the energy bar when a cast is refused
var _hurt := 0.0 ## red flash at the screen edges when the player is hit
var _hurt_player: Player = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F1:
		Settings.show_help = not Settings.show_help
		Settings.save()


func _process(delta: float) -> void:
	_spin += delta * 1.2
	_lock_pop = move_toward(_lock_pop, 0.0, delta * 4.0)
	_denied = move_toward(_denied, 0.0, delta * 3.0)
	_hurt = move_toward(_hurt, 0.0, delta * 2.5)
	_update_chips(delta)
	queue_redraw()


func _update_chips(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return
	if _hurt_player != player:
		_hurt_player = player
		player.hurt.connect(func(amount: float) -> void: _hurt = clampf(0.4 + amount / 300.0, 0.4, 1.0))
	if _stats != player.stats:
		_stats = player.stats
		_stats.energy_denied.connect(func(_cost: float) -> void: _denied = 1.0)
	var hp := _stats.health / _stats.max_health
	var en := _stats.energy / _stats.max_energy
	var h := _chase(_health_chip, _health_hold, hp, delta)
	_health_chip = h.x
	_health_hold = h.y
	var e := _chase(_energy_chip, _energy_hold, en, delta)
	_energy_chip = e.x
	_energy_hold = e.y


## Moves a chip toward `value`: instantly when it rises, after a short hold when it falls.
## Returns (chip, hold).
func _chase(chip: float, hold: float, value: float, delta: float) -> Vector2:
	if value >= chip:
		return Vector2(value, CHIP_HOLD)
	if hold > 0.0:
		return Vector2(chip, hold - delta)
	return Vector2(move_toward(chip, value, CHIP_SPEED * delta), 0.0)


func _draw() -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return
	var view := get_viewport_rect().size

	_draw_hurt(view)
	var target := player.lock_target if is_instance_valid(player.lock_target) else null
	if target != _last_target:
		_last_target = target
		_lock_pop = 1.0 if _last_target else 0.0

	if target:
		_draw_lock(player.camera, target)
	else:
		draw_circle(view * 0.5, 2.5, Color(1, 1, 1, 0.8))
	_draw_charge(player, view * 0.5)
	_draw_resources(player, view)

	if Settings.show_help:
		var k := Settings.key_label
		var lines := [
			"%s%s%s%s  move (sprints after a moment)     %s  dash     %s  jump / double jump / wall bounce (in the air by a wall)     run or jump into a ledge: vault" % [
				k.call("move_forward"), k.call("move_left"), k.call("move_back"), k.call("move_right"),
				k.call("dash"), k.call("jump")],
			player.attack.get("help_text") if player.attack else "",
			"%s  lock on     Wheel  switch target" % k.call("lock_on"),
			"%s %s %s  skills     %s  assisted (tap, or hold to aim)     %s  ultimate     %s  skill book     %s  satchel     quickslots  %s %s %s %s" % [
				k.call("skill_q"), k.call("skill_e"), k.call("skill_r"), k.call("skill_f"),
				k.call("skill_x"), k.call("skills_menu"), k.call("inventory"), k.call("quickslot_1"),
				k.call("quickslot_2"), k.call("quickslot_3"), k.call("quickslot_4")],
			"Esc  menu & settings     F2  test lab     F5  reset     F6  hurt yourself     F1  hide help",
		]
		for i in lines.size():
			draw_string(_font, Vector2(20, 30 + i * 20), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, SOFT)


func _draw_lock(cam: Camera3D, target: Node3D) -> void:
	var p := target.global_position + Vector3.UP * 1.3
	if cam.is_position_behind(p):
		return
	var s := cam.unproject_position(p)
	var dist := cam.global_position.distance_to(p)
	var r := clampf(900.0 / maxf(dist, 1.0), 18.0, 46.0) * (1.0 + _lock_pop * 0.8)
	var col := Color(GOLD, 0.9 - _lock_pop * 0.4)

	# Thin circle with four rotating diamond shards.
	draw_arc(s, r, 0.0, TAU, 48, Color(col, col.a * 0.5), 1.2, true)
	for i in 4:
		var a := _spin + i * TAU / 4.0
		var dir := Vector2.from_angle(a)
		var side := dir.orthogonal()
		var tip := s + dir * (r - 5.0)
		var back := s + dir * (r + 9.0)
		var mid := s + dir * (r + 2.0)
		draw_colored_polygon(PackedVector2Array([tip, mid + side * 3.5, back, mid - side * 3.5]), col)

	# Health bar under the reticle.
	if "health" in target and "max_health" in target:
		var w := 70.0
		var bar := Rect2(s.x - w / 2, s.y + r + 14.0, w, 4.0)
		draw_rect(bar, Color(0, 0, 0, 0.5))
		draw_rect(Rect2(bar.position, Vector2(w * target.health / target.max_health, 4.0)), col)
	draw_string(_font, Vector2(s.x - 40, s.y + r + 34.0), "%dm" % dist,
			HORIZONTAL_ALIGNMENT_CENTER, 80, 12, Color(SOFT, 0.5))


func _draw_charge(player: Player, center: Vector2) -> void:
	# Skill cast: a thin ring around the crosshair in the skill's colour.
	var skills := player.skills
	if skills.casting:
		var col := Color(skills.casting.color, 0.9)
		draw_arc(center, 34.0, 0.0, TAU, 48, Color(1, 1, 1, 0.12), 2.0, true)
		draw_arc(center, 34.0, -PI / 2, -PI / 2 + TAU * skills.cast_progress(), 48, col, 2.5, true)
	var caster = player.attack # SpellCaster or SwordCaster: both charge the same way
	if caster == null or not caster.charging:
		return
	var r := 26.0
	var col := Color(0.85, 0.7, 1.0, 0.9)
	var width := 3.0
	if caster.in_sweet_spot:
		col = Color(caster.perfect_color, 1.0)
		width = 5.0
		r += 3.0 + sin(_spin * 25.0) * 1.5
	elif caster.charge >= 1.0:
		col = col.lightened(0.4 + sin(_spin * 12.0) * 0.2)
	draw_arc(center, r, 0.0, TAU, 48, Color(1, 1, 1, 0.15), 3.0, true)
	draw_arc(center, r, -PI / 2, -PI / 2 + TAU * caster.charge, 48, col, width, true)


func _draw_resources(player: Player, view: Vector2) -> void:
	var stats := player.stats
	var origin := Vector2(48.0, view.y - 64.0)
	_draw_bar(origin, 320.0, 8.0, stats.health / stats.max_health, _health_chip, HEALTH_COLOR, 0.0)
	draw_string(_font, origin + Vector2(332.0, 9.0), "%d" % ceilf(stats.health),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, SOFT)

	var e_origin := origin + Vector2(0.0, 20.0)
	var e_frac := stats.energy / stats.max_energy
	var e_col := ENERGY_COLOR.lerp(DENIED_COLOR, _denied)
	_draw_bar(e_origin, 260.0, 6.0, e_frac, _energy_chip, e_col, _denied)

	var caster = player.attack
	if caster and "bash_left" in caster:
		_draw_bash(caster, e_origin + Vector2(272.0, 3.0))
	# While charging, mark the slice the charged bolt is about to spend.
	if caster and caster.charging:
		var cost := lerpf(caster.charged_min_energy_cost, caster.charged_energy_cost, caster.charge)
		var c_frac := minf(cost / stats.max_energy, e_frac)
		var x0 := e_origin.x + 260.0 * (e_frac - c_frac)
		var pulse := 0.55 + sin(_spin * 10.0) * 0.25
		draw_rect(Rect2(x0, e_origin.y, 260.0 * c_frac, 6.0), Color(1, 1, 1, pulse))


## The shield bash's cooldown, after the energy bar: a small rune diamond that fills as it
## recharges, gold when ready, red when a bash was refused. "BLOCK" lights up while guarding.
func _draw_bash(caster, at: Vector2) -> void:
	var r := 7.0
	var ready: bool = caster.bash_left <= 0.0
	var frac: float = 1.0 - caster.bash_left / caster.bash_cooldown
	var col := Color(GOLD, 0.9) if ready else Color(1, 1, 1, 0.35)
	col = col.lerp(DENIED_COLOR, caster.bash_denied)
	var pts := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)])
	if ready:
		draw_colored_polygon(pts, Color(col, 0.5))
	else:
		draw_rect(Rect2(at.x - r * 0.5, at.y + r - 2.0 * r * frac, r, 2.0 * r * frac), Color(1, 1, 1, 0.25))
	pts.append(pts[0])
	draw_polyline(pts, col, 1.2, true)
	var label := "bash" if ready else "bash %d" % ceilf(caster.bash_left)
	draw_string(_font, at + Vector2(12.0, 4.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)
	if caster.blocking:
		draw_string(_font, at + Vector2(64.0, 4.0), "BLOCK", HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
				Color(caster.block_color, 0.9))


## A thin bar with a dark backing, a fading "chip" of recently lost value, a hairline
## gold frame, and a small diamond at its head like the reticle's shards.
func _draw_bar(pos: Vector2, w: float, h: float, frac: float, chip: float, col: Color, shake: float) -> void:
	pos.x += sin(_spin * 60.0) * 2.0 * shake
	frac = clampf(frac, 0.0, 1.0)
	chip = clampf(chip, frac, 1.0)
	draw_rect(Rect2(pos, Vector2(w, h)), Color(0, 0, 0, 0.45))
	if chip > frac:
		draw_rect(Rect2(pos.x + w * frac, pos.y, w * (chip - frac), h), Color(1.0, 0.9, 0.75, 0.55))
	draw_rect(Rect2(pos, Vector2(w * frac, h)), col)
	draw_rect(Rect2(pos, Vector2(w * frac, h * 0.35)), Color(1, 1, 1, 0.18)) # soft top sheen
	draw_rect(Rect2(pos - Vector2(1, 1), Vector2(w + 2, h + 2)), Color(GOLD, 0.55), false, 1.0)

	# Diamond cap on the left end, and a tick at the bar's head.
	var mid := pos + Vector2(-8.0, h * 0.5)
	var r := h * 0.5 + 3.0
	draw_colored_polygon(PackedVector2Array([
		mid + Vector2(-r, 0), mid + Vector2(0, -r), mid + Vector2(r, 0), mid + Vector2(0, r)]),
		Color(GOLD, 0.9))
	if frac > 0.0:
		var hx := pos.x + w * frac
		draw_line(Vector2(hx, pos.y - 2.0), Vector2(hx, pos.y + h + 2.0), Color(1, 1, 1, 0.8), 1.0)


## Red bands that fade in from the screen edges; the centre stays clear.
func _draw_hurt(view: Vector2) -> void:
	if _hurt <= 0.0:
		return
	var bands := 8
	var depth := 70.0
	for i in bands:
		var inset := depth * i / bands
		var a := _hurt * 0.22 * (1.0 - float(i) / bands)
		var col := Color(0.8, 0.05, 0.05, a)
		var t := depth / bands
		draw_rect(Rect2(inset, inset, view.x - inset * 2, t), col)
		draw_rect(Rect2(inset, view.y - inset - t, view.x - inset * 2, t), col)
		draw_rect(Rect2(inset, inset + t, t, view.y - (inset + t) * 2), col)
		draw_rect(Rect2(view.x - inset - t, inset + t, t, view.y - (inset + t) * 2), col)
