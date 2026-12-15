class_name ItemSlot
extends Control
## One cell of the bag or the quickslot bar. Draws its item procedurally and handles
## drag-and-drop; the InventoryUI decides what a drop means.

signal hovered(slot: ItemSlot)
signal unhovered(slot: ItemSlot)
signal dropped(slot: ItemSlot, data: Dictionary)
signal right_clicked(slot: ItemSlot)
signal drag_discarded(slot: ItemSlot) ## dragged out and let go over nothing

enum Kind { BAG, QUICK }

const GOLD := Color(1.0, 0.82, 0.45)

var kind: Kind = Kind.BAG
var index := 0
var inventory: Inventory
var flash := 0.0 ## brief highlight after use
var deny := 0.0 ## brief red flash when a use is refused

var _hover := false
var _drag_source := false ## a drag started from this slot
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
	if is_visible_in_tree():
		queue_redraw() # cooldown sweeps animate


func get_item() -> Item:
	if inventory == null:
		return null
	if kind == Kind.QUICK:
		return inventory.quickslots[index]
	var s = inventory.slots[index]
	return s.item if s else null


func get_count() -> int:
	var item := get_item()
	if item == null:
		return 0
	if kind == Kind.QUICK:
		return inventory.count_of(item)
	return inventory.slots[index].count


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		right_clicked.emit(self)
		accept_event()


func _get_drag_data(_at: Vector2) -> Variant:
	var item := get_item()
	if item == null:
		return null
	var preview := Control.new()
	var icon := Control.new()
	icon.size = Vector2(40, 40)
	icon.position = -icon.size / 2
	icon.modulate.a = 0.85
	icon.draw.connect(func() -> void: draw_item_icon(icon, item, Rect2(Vector2.ZERO, icon.size)))
	preview.add_child(icon)
	set_drag_preview(preview)
	_drag_source = true
	return {from = kind, index = index, item = item}


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("from")


func _drop_data(_at: Vector2, data: Variant) -> void:
	dropped.emit(self, data)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		if _drag_source and not get_viewport().gui_is_drag_successful():
			drag_discarded.emit(self)
		_drag_source = false


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var item := get_item()
	var count := get_count()
	draw_rect(rect, Color(0, 0, 0, 0.42 if not _hover else 0.3))
	var border := Color(GOLD, 0.25)
	if _hover:
		border = Color(GOLD, 0.85)
	border = border.lerp(Color(1, 1, 1, 1), flash).lerp(Color(1.0, 0.35, 0.3), deny)
	draw_rect(rect.grow(-0.5), border, false, 1.0)

	if kind == Kind.QUICK:
		draw_string(_font, Vector2(4, 12), Settings.key_label("quickslot_%d" % (index + 1)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
				Color(GOLD, 0.7))
	if item == null:
		return

	# Dim what can't be used right now: none left, or not enough energy.
	var usable := count > 0
	if usable and item.energy_cost > 0.0:
		usable = inventory.stats.can_afford(item.energy_cost)
	var icon_rect := rect.grow(-9.0)
	draw_item_icon(self, item, icon_rect, 1.0 if usable else 0.3)

	# Cooldown: a dark curtain that lifts as it recharges.
	var cd := inventory.cooldown_fraction(item)
	if cd > 0.0:
		draw_rect(Rect2(0, size.y * (1.0 - cd), size.x, size.y * cd), Color(0, 0, 0, 0.6))

	if item.consumable:
		draw_string(_font, Vector2(0, size.y - 4), str(count), HORIZONTAL_ALIGNMENT_RIGHT,
				size.x - 4, 12, Color(1, 1, 1, 0.9 if count > 0 else 0.5))


## Primitive placeholder icons, in the same spirit as the reticle and bars.
static func draw_item_icon(ci: CanvasItem, item: Item, r: Rect2, alpha := 1.0) -> void:
	var c := Color(item.color, alpha)
	var dark := Color(item.color.darkened(0.55), alpha)
	var glass := Color(1, 1, 1, 0.35 * alpha)
	var cx := r.position.x + r.size.x / 2
	match item.icon:
		Item.Icon.POTION:
			var body_r := r.size.x * 0.32
			var body := Vector2(cx, r.end.y - body_r)
			ci.draw_rect(Rect2(cx - r.size.x * 0.09, r.position.y + r.size.y * 0.12,
					r.size.x * 0.18, r.size.y * 0.3), glass)
			ci.draw_circle(body, body_r + 1.5, glass)
			ci.draw_circle(body, body_r, c)
			ci.draw_circle(body + Vector2(-body_r * 0.35, -body_r * 0.35), body_r * 0.22,
					Color(1, 1, 1, 0.5 * alpha))
			ci.draw_rect(Rect2(cx - r.size.x * 0.12, r.position.y, r.size.x * 0.24,
					r.size.y * 0.14), Color(0.55, 0.38, 0.22, alpha)) # cork
		Item.Icon.VIAL:
			var w := r.size.x * 0.36
			var top := r.position.y + r.size.y * 0.16
			var bottom := r.end.y - w / 2
			ci.draw_rect(Rect2(cx - w / 2 - 1.5, top, w + 3, bottom - top), glass)
			ci.draw_circle(Vector2(cx, bottom), w / 2 + 1.5, glass)
			var fill_top := top + (bottom - top) * 0.3
			ci.draw_rect(Rect2(cx - w / 2, fill_top, w, bottom - fill_top), c)
			ci.draw_circle(Vector2(cx, bottom), w / 2, c)
			ci.draw_rect(Rect2(cx - w * 0.7, r.position.y, w * 1.4, r.size.y * 0.16),
					Color(0.55, 0.38, 0.22, alpha))
		Item.Icon.RUNE:
			var m := r.get_center()
			var s := r.size.x * 0.48
			var outer := PackedVector2Array([m + Vector2(0, -s), m + Vector2(s, 0), m + Vector2(0, s),
					m + Vector2(-s, 0), m + Vector2(0, -s)])
			ci.draw_colored_polygon(outer, dark)
			ci.draw_polyline(outer, c, 1.5, true)
			var k := s * 0.45
			ci.draw_line(m + Vector2(0, -k), m + Vector2(0, k), c, 2.0, true)
			ci.draw_line(m + Vector2(-k, 0), m + Vector2(k, 0), c, 2.0, true)
			ci.draw_circle(m, s * 0.12, c)
