class_name UiStyle
## Shared look for menu panels: dark translucent fill, gold hairlines.

const GOLD := Color(1.0, 0.82, 0.45)
const SOFT := Color(1, 1, 1, 0.6)


static func panel() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.04, 0.04, 0.06, 0.55)
	s.border_color = Color(GOLD, 0.5)
	s.set_border_width_all(1)
	s.set_content_margin_all(10)
	return s


static func label(text: String, font_size := 13, color := SOFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Flat buttons with a hairline border that brightens on hover and when toggled on.
static func style_button(b: BaseButton, font_size := 12) -> void:
	var states := {
		"normal": [Color(0, 0, 0, 0.35), Color(GOLD, 0.3)],
		"hover": [Color(1, 1, 1, 0.06), Color(GOLD, 0.8)],
		"pressed": [Color(GOLD, 0.22), Color(GOLD, 0.95)],
		"hover_pressed": [Color(GOLD, 0.28), Color(GOLD, 1.0)],
		"focus": [Color(0, 0, 0, 0), Color(0, 0, 0, 0)],
	}
	for state: String in states:
		var s := StyleBoxFlat.new()
		s.bg_color = states[state][0]
		s.border_color = states[state][1]
		s.set_border_width_all(1)
		s.content_margin_left = 8
		s.content_margin_right = 8
		s.content_margin_top = 4
		s.content_margin_bottom = 4
		b.add_theme_stylebox_override(state, s)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
	b.add_theme_color_override("font_pressed_color", Color(1, 0.95, 0.85))
	b.add_theme_color_override("font_hover_pressed_color", Color(1, 0.95, 0.85))
	b.focus_mode = Control.FOCUS_NONE # keys stay with the game


## The left-side menus share one panel spot; this row of tabs switches between them.
## Each panel is in the "left_panel" group and implements open_tab(id).
const LEFT_TABS := [["Satchel  (I)", &"satchel"], ["Skills  (K)", &"skills"]]


static func tab_row(owner: Node, active: StringName) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	for tab in LEFT_TABS:
		var b := Button.new()
		b.text = tab[0]
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		style_button(b, 13)
		if tab[1] == active:
			b.button_pressed = true
			b.mouse_filter = Control.MOUSE_FILTER_IGNORE # the open tab isn't clickable
		else:
			var id: StringName = tab[1]
			b.pressed.connect(func() -> void: owner.get_tree().call_group("left_panel", "open_tab", id))
		row.add_child(b)
	return row
