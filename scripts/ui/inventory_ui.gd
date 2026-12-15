class_name InventoryUI
extends Control
## The bag panel (toggled with I) and the always-visible quickslot bar.
##
## The bag sits small on the left so the middle of the screen stays clear; the game keeps
## running while it's open. Opening it frees the mouse (movement keys still work).
##   Drag in the bag:            rearrange / merge stacks.
##   Drag onto a quickslot:      assign it.   Drag a quickslot away: clear it.
##   Hover an item + 1-4:        assign it to that quickslot.
##   Right-click an item:        use it.      Right-click a quickslot: clear it.

const GOLD := Color(1.0, 0.82, 0.45)
const SOFT := Color(1, 1, 1, 0.6)
const COLUMNS := 4
const BAG_POSITION := Vector2(20, 132) ## below the help text
const QUICKBAR_OFFSET := Vector2(40, -128) ## from the bottom-left corner, above the bars

var is_open := false

var _player: Player
var _inventory: Inventory
var _bag: PanelContainer
var _quickbar: HBoxContainer
var _bag_slots: Array[ItemSlot] = []
var _quick_slots: Array[ItemSlot] = []
var _hovered: ItemSlot = null
var _name_label: Label
var _desc_label: Label


func _ready() -> void:
	add_to_group("left_panel")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_player = get_tree().get_first_node_in_group("player") as Player
	_inventory = _player.get_node("Inventory")
	_inventory.changed.connect(_refresh)
	_inventory.item_used.connect(_on_item_used)
	_inventory.use_refused.connect(_on_use_refused)
	_build_bag()
	_build_quickbar()
	_bag.visible = false
	_show_info(null)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory") or (is_open and event.is_action_pressed("ui_cancel")):
		set_open(not is_open)
		get_viewport().set_input_as_handled()
		return
	if not is_open or _hovered == null or _hovered.kind != ItemSlot.Kind.BAG:
		return
	# Hover a bag item and press a quickslot key to assign it there.
	var item := _hovered.get_item()
	if item == null:
		return
	for i in Inventory.QUICKSLOT_COUNT:
		if event.is_action_pressed("quickslot_%d" % (i + 1)):
			_inventory.set_quickslot(i, item)
			_quick_slots[i].flash = 1.0
			get_viewport().set_input_as_handled()
			return


func _process(_delta: float) -> void:
	_quickbar.position = Vector2(QUICKBAR_OFFSET.x, size.y + QUICKBAR_OFFSET.y)


func set_open(open: bool) -> void:
	is_open = open
	_bag.visible = open
	_hovered = null
	_show_info(null)
	_player.set_menu_open(&"satchel", open)
	if open:
		# After registering this menu, so switching tabs never recaptures the mouse.
		get_tree().call_group("left_panel", "close_if_other", self)


## Called by the tab row: open if it's this panel's tab.
func open_tab(id: StringName) -> void:
	if id == &"satchel":
		set_open(true)


## Left-side panels share one spot: opening one closes the others.
func close_if_other(other: Node) -> void:
	if other != self and is_open:
		set_open(false)


# --- Building ----------------------------------------------------------------------

func _build_bag() -> void:
	_bag = PanelContainer.new()
	_bag.position = BAG_POSITION
	_bag.mouse_filter = Control.MOUSE_FILTER_STOP
	_bag.add_theme_stylebox_override("panel", UiStyle.panel())
	add_child(_bag)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_bag.add_child(col)

	col.add_child(UiStyle.tab_row(self, &"satchel"))

	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	col.add_child(grid)
	for i in Inventory.BAG_SIZE:
		var slot := _make_slot(ItemSlot.Kind.BAG, i)
		grid.add_child(slot)
		_bag_slots.append(slot)

	# Info about the hovered item; fixed height so the panel never jumps around.
	var info := VBoxContainer.new()
	info.custom_minimum_size = Vector2(0, 74)
	info.add_theme_constant_override("separation", 2)
	col.add_child(info)
	_name_label = _label(13, Color(GOLD, 0.95))
	info.add_child(_name_label)
	_desc_label = _label(12, SOFT)
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.custom_minimum_size = Vector2(204, 0)
	info.add_child(_desc_label)


func _build_quickbar() -> void:
	_quickbar = HBoxContainer.new()
	_quickbar.add_theme_constant_override("separation", 6)
	_quickbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_quickbar)
	for i in Inventory.QUICKSLOT_COUNT:
		var slot := _make_slot(ItemSlot.Kind.QUICK, i)
		_quickbar.add_child(slot)
		_quick_slots.append(slot)


func _make_slot(kind: ItemSlot.Kind, index: int) -> ItemSlot:
	var slot := ItemSlot.new()
	slot.kind = kind
	slot.index = index
	slot.inventory = _inventory
	slot.hovered.connect(_on_slot_hovered)
	slot.unhovered.connect(_on_slot_unhovered)
	slot.dropped.connect(_on_drop)
	slot.right_clicked.connect(_on_right_click)
	slot.drag_discarded.connect(_on_drag_discarded)
	return slot


func _label(font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# --- Interaction -------------------------------------------------------------------

func _on_slot_hovered(slot: ItemSlot) -> void:
	_hovered = slot
	_show_info(slot.get_item())


func _on_slot_unhovered(slot: ItemSlot) -> void:
	if _hovered == slot:
		_hovered = null
		_show_info(null)


func _on_drop(target: ItemSlot, data: Dictionary) -> void:
	var from_kind: ItemSlot.Kind = data.from
	var from_index: int = data.index
	if target.kind == ItemSlot.Kind.BAG:
		if from_kind == ItemSlot.Kind.BAG:
			_inventory.move(from_index, target.index)
		# Dropping a quickslot back into the bag just leaves the bag as it was.
	else:
		if from_kind == ItemSlot.Kind.QUICK:
			_inventory.swap_quickslots(from_index, target.index)
		else:
			_inventory.set_quickslot(target.index, data.item)
		target.flash = 1.0
	_show_info(target.get_item())


func _on_right_click(slot: ItemSlot) -> void:
	if slot.kind == ItemSlot.Kind.QUICK:
		_inventory.quickslots[slot.index] = null
		_inventory.changed.emit()
	else:
		_inventory.use(slot.get_item())


func _on_drag_discarded(slot: ItemSlot) -> void:
	if slot.kind == ItemSlot.Kind.QUICK:
		_inventory.quickslots[slot.index] = null
		_inventory.changed.emit()


func _on_item_used(item: Item) -> void:
	for s in _quick_slots:
		if s.get_item() == item:
			s.flash = 1.0


func _on_use_refused(item: Item) -> void:
	for s in _quick_slots + _bag_slots:
		if s.get_item() == item:
			s.deny = 1.0


func _refresh() -> void:
	for s in _bag_slots:
		s.queue_redraw()
	for s in _quick_slots:
		s.queue_redraw()
	if _hovered:
		_show_info(_hovered.get_item())


func _show_info(item: Item) -> void:
	if item == null:
		_name_label.text = ""
		_desc_label.text = "Drag to arrange or onto a quickslot.\nHover + 1-4: assign.  Right-click: use."
		return
	_name_label.text = item.name
	_desc_label.text = item.description
