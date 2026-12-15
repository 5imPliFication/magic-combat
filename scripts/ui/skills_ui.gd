class_name SkillsUI
extends Control
## The skill book (K) and the always-visible skill bar (Q E R | F | X).
##
## The book sits small on the left (in the satchel's place: opening one closes the other);
## the game keeps running. It lists every known skill; the bar holds the ones in use.
##   Drag a skill onto a bar slot of its type (Q E R basic, F assisted, X ultimate) to use it.
##   Drag a bar skill away, back into the book, or right-click it to put it away.
##   Right-click a book skill: put it on the first free slot of its type.
##   Hover a book skill + Q/E/R/F/X: put it on that slot (if the type matches).

const GOLD := Color(1.0, 0.82, 0.45)
const SOFT := Color(1, 1, 1, 0.6)
const PANEL_POSITION := Vector2(20, 132)
const BAR_OFFSET := Vector2(40, -192) ## from the bottom-left corner, above the quickslots
const BOOK_COLUMNS := 4
const BOOK_MIN_CELLS := 8

var is_open := false

var _player: Player
var _caster: SkillCaster
var _panel: PanelContainer
var _bar: HBoxContainer
var _book_slots: Array[SkillSlot] = []
var _bar_slots: Array[SkillSlot] = []
var _hovered: SkillSlot = null
var _name_label: Label
var _meta_label: Label
var _desc_label: Label
var _note_label: Label


func _ready() -> void:
	add_to_group("left_panel")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_player = get_tree().get_first_node_in_group("player") as Player
	_caster = _player.get_node("SkillCaster")
	_caster.refused.connect(_on_refused)
	_caster.used.connect(_on_used)
	_caster.interrupted.connect(_on_refused)
	_caster.ultimate_ready.connect(_on_ultimate_ready)
	_build_panel()
	_build_bar()
	_panel.visible = false
	_show_info(null)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("skills_menu") or (is_open and event.is_action_pressed("ui_cancel")):
		set_open(not is_open)
		get_viewport().set_input_as_handled()
		return
	if not is_open or _hovered == null or _hovered.kind != SkillSlot.Kind.BOOK:
		return
	var s := _hovered.get_skill()
	if s == null:
		return
	for i in SkillCaster.SLOT_KEYS.size():
		if event.is_action_pressed("skill_" + SkillCaster.SLOT_KEYS[i].to_lower()):
			if _caster.equip(i, s):
				_bar_slots[i].flash = 1.0
			else:
				_hovered.deny = 1.0 # wrong slot type
			get_viewport().set_input_as_handled()
			return


func _process(_delta: float) -> void:
	_bar.position = Vector2(BAR_OFFSET.x, size.y + BAR_OFFSET.y)


func set_open(open: bool) -> void:
	is_open = open
	_panel.visible = open
	_hovered = null
	_show_info(null)
	_player.set_menu_open(&"skills", open)
	if open:
		# After registering this menu, so switching tabs never recaptures the mouse.
		get_tree().call_group("left_panel", "close_if_other", self)


## Called by the tab row: open if it's this panel's tab.
func open_tab(id: StringName) -> void:
	if id == &"skills":
		set_open(true)


## Left-side panels share one spot: opening one closes the others.
func close_if_other(other: Node) -> void:
	if other != self and is_open:
		set_open(false)


# --- Building ----------------------------------------------------------------------

func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.position = PANEL_POSITION
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", UiStyle.panel())
	add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_panel.add_child(col)
	col.add_child(UiStyle.tab_row(self, &"skills"))

	var grid := GridContainer.new()
	grid.columns = BOOK_COLUMNS
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	col.add_child(grid)
	var cells := maxi(BOOK_MIN_CELLS, ceili(_caster.known.size() / float(BOOK_COLUMNS)) * BOOK_COLUMNS)
	for i in cells:
		var slot := _make_slot(SkillSlot.Kind.BOOK, i)
		grid.add_child(slot)
		_book_slots.append(slot)

	var info := VBoxContainer.new()
	info.custom_minimum_size = Vector2(204, 150)
	info.add_theme_constant_override("separation", 3)
	col.add_child(info)
	_name_label = UiStyle.label("", 13, Color(GOLD, 0.95))
	_meta_label = UiStyle.label("", 11, Color(1, 1, 1, 0.45))
	_desc_label = UiStyle.label("", 12, SOFT)
	_note_label = UiStyle.label("", 11, Color(GOLD, 0.5))
	for l in [_name_label, _meta_label, _desc_label, _note_label]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(204, 0)
		info.add_child(l)


func _build_bar() -> void:
	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 6)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	for i in SkillCaster.SLOT_KEYS.size():
		if i == 3 or i == 4: # gaps between the basic, assisted and ultimate groups
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(8, 0)
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_bar.add_child(gap)
		var slot := _make_slot(SkillSlot.Kind.BAR, i)
		_bar.add_child(slot)
		_bar_slots.append(slot)


func _make_slot(kind: SkillSlot.Kind, index: int) -> SkillSlot:
	var slot := SkillSlot.new()
	slot.kind = kind
	slot.index = index
	slot.caster = _caster
	slot.hovered.connect(_on_slot_hovered)
	slot.unhovered.connect(_on_slot_unhovered)
	slot.dropped.connect(_on_drop)
	slot.right_clicked.connect(_on_right_click)
	slot.drag_discarded.connect(_on_drag_discarded)
	return slot


# --- Interaction -------------------------------------------------------------------

func _on_slot_hovered(slot: SkillSlot) -> void:
	_hovered = slot
	_show_info(slot.get_skill())


func _on_slot_unhovered(slot: SkillSlot) -> void:
	if _hovered == slot:
		_hovered = null
		_show_info(null)


func _on_drop(target: SkillSlot, data: Dictionary) -> void:
	if target.kind == SkillSlot.Kind.BAR:
		if _caster.equip(target.index, data.skill):
			target.flash = 1.0
	elif data.from == SkillSlot.Kind.BAR:
		_caster.unequip(data.index) # dragged back into the book: put away
	_show_info(target.get_skill())


func _on_right_click(slot: SkillSlot) -> void:
	var s := slot.get_skill()
	if s == null:
		return
	if slot.kind == SkillSlot.Kind.BAR:
		_caster.unequip(slot.index)
		return
	if _caster.equipped.has(s):
		_caster.unequip(_caster.equipped.find(s))
		return
	var free := _caster.free_slot_for(s)
	if free == -1:
		slot.deny = 1.0 # every slot of that type is taken: drag it onto one to swap
	else:
		_caster.equip(free, s)
		_bar_slots[free].flash = 1.0


func _on_drag_discarded(slot: SkillSlot) -> void:
	if slot.kind == SkillSlot.Kind.BAR:
		_caster.unequip(slot.index)


func _on_refused(s: Skill) -> void:
	var i := _caster.equipped.find(s)
	if i != -1:
		_bar_slots[i].deny = 1.0


func _on_ultimate_ready() -> void:
	var slot := _bar_slots[SkillCaster.SLOT_KEYS.find("X")]
	slot.burst = 1.0
	slot.flash = 1.0
	# A white flare around the player in the world, too.
	var p := _player
	Fx.ring(p.get_parent(), p.global_position + Vector3.UP * 1.0, Vector3.UP, 3.0, Color(1, 1, 1, 0.8), 0.5)
	Fx.burst(p.get_parent(), p.global_position + Vector3.UP * 1.0, 2.5, Color(1, 1, 1, 0.4), 0.3)


func _on_used(s: Skill) -> void:
	var i := _caster.equipped.find(s)
	if i != -1:
		_bar_slots[i].flash = 1.0


func _show_info(s: Skill) -> void:
	if s == null:
		_name_label.text = ""
		_meta_label.text = ""
		_desc_label.text = "Drag a skill onto a bar slot of its type: Q E R basic, F assisted, X ultimate.\nDrag it away or right-click to put it away.\nHover + key: equip there."
		_note_label.text = ""
		return
	_name_label.text = s.name
	var parts := [Skill.kind_name(s.kind)]
	if s.kind == Skill.Kind.ULTIMATE:
		parts.append("full gauge")
	else:
		parts.append("%d energy" % s.energy_cost)
		parts.append("%d s cooldown" % s.cooldown)
	parts.append("%.1f s cast" % s.cast_time if s.cast_time > 0.0 else "instant")
	if s.requires_target:
		parts.append("needs a target")
	_meta_label.text = "  ·  ".join(PackedStringArray(parts))
	_desc_label.text = s.description
	_note_label.text = s.note
