class_name SettingsPanel
extends PanelContainer
## The settings window: Gameplay, Video, Audio and Controls tabs. Used by the title screen
## and the in-game menu (Esc). Every change applies at once and is saved.

signal closed

const TABS := ["Gameplay", "Video", "Audio", "Controls"]
const WIDTH := 420.0

var _tab := 0
var _tab_buttons: Array[Button] = []
var _body: VBoxContainer
var _listening := "" ## action waiting for a key, or ""
var _listen_button: Button = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", UiStyle.panel())
	custom_minimum_size = Vector2(WIDTH, 0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	add_child(col)

	var head := HBoxContainer.new()
	col.add_child(head)
	var title := UiStyle.label("Settings", 15, Color(UiStyle.GOLD, 0.9))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(_button("Close", func() -> void: closed.emit()))

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	col.add_child(tabs)
	for i in TABS.size():
		var b := _button(TABS[i], _show_tab.bind(i))
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(b)
		_tab_buttons.append(b)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 440)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 6)
	scroll.add_child(_body)
	_show_tab(0)


func _input(event: InputEvent) -> void:
	if _listening == "" or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.physical_keycode == KEY_ESCAPE:
			_stop_listening()
			return
		var k := InputEventKey.new()
		k.physical_keycode = event.physical_keycode
		_bind(k)
	elif event is InputEventMouseButton:
		get_viewport().set_input_as_handled()
		var m := InputEventMouseButton.new()
		m.button_index = event.button_index
		_bind(m)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		_stop_listening()


# --- Tabs ------------------------------------------------------------------------------

func _show_tab(i: int) -> void:
	_stop_listening()
	_tab = i
	for j in _tab_buttons.size():
		_tab_buttons[j].set_pressed_no_signal(j == i)
	for c in _body.get_children():
		c.queue_free()
	match i:
		0: _build_gameplay()
		1: _build_video()
		2: _build_audio()
		3: _build_controls()


func _build_gameplay() -> void:
	_slider("Mouse sensitivity", 0.2, 3.0, 0.05, Settings.sensitivity, "%.2fx",
			func(v: float) -> void: Settings.sensitivity = v)
	_toggle("Invert vertical look", Settings.invert_y,
			func(on: bool) -> void: Settings.invert_y = on)
	_slider("Field of view", 60.0, 100.0, 1.0, Settings.fov, "%d°",
			func(v: float) -> void: Settings.fov = v)
	_toggle("Show controls help (F1)", Settings.show_help,
			func(on: bool) -> void: Settings.show_help = on)


func _build_video() -> void:
	_cycle("Display", Settings.WINDOW_MODES, Settings.window_mode,
			func(i: int) -> void: Settings.window_mode = i)
	_toggle("VSync", Settings.vsync, func(on: bool) -> void: Settings.vsync = on)
	var caps: Array = Settings.FPS_CAPS.map(func(c: int) -> String: return "Off" if c == 0 else str(c))
	_cycle("Frame rate cap", caps, Settings.fps_cap, func(i: int) -> void: Settings.fps_cap = i)
	_slider("Render scale", 0.5, 1.0, 0.05, Settings.render_scale, "%.0f%%",
			func(v: float) -> void: Settings.render_scale = v, 100.0)
	_cycle("Anti-aliasing (MSAA)", Settings.MSAA, Settings.msaa,
			func(i: int) -> void: Settings.msaa = i)
	_cycle("Shadow quality", Settings.SHADOWS, Settings.shadows,
			func(i: int) -> void: Settings.shadows = i)


func _build_audio() -> void:
	for bus: String in Settings.BUSES:
		var shown: String = {"Master": "Master volume", "Music": "Music", "SFX": "Effects"}[bus]
		_slider(shown, 0.0, 1.0, 0.01, Settings.volume[bus], "%.0f%%",
				func(v: float) -> void: Settings.volume[bus] = v, 100.0)
	_body.add_child(_note("No sounds are in the game yet: these drive the Master, Music and SFX buses."))


func _build_controls() -> void:
	_body.add_child(_note("Click a binding, then press a key or mouse button (Esc cancels). A key already in use swaps over."))
	for pair in Settings.REBINDABLE:
		var row := _row(pair[1])
		var b := _button(Settings.key_label(pair[0]), Callable())
		b.custom_minimum_size.x = 150
		b.pressed.connect(_start_listening.bind(pair[0], b))
		row.add_child(b)
	var reset := _button("Reset to defaults", func() -> void:
		Settings.reset_bindings()
		Settings.save()
		_show_tab(3))
	_body.add_child(reset)


# --- Rebinding -------------------------------------------------------------------------

func _start_listening(action: String, b: Button) -> void:
	_stop_listening()
	_listening = action
	_listen_button = b
	b.text = "press a key..."


func _stop_listening() -> void:
	if _listen_button and is_instance_valid(_listen_button):
		_listen_button.text = Settings.key_label(_listening)
	_listening = ""
	_listen_button = null


func _bind(ev: InputEvent) -> void:
	var action := _listening
	_listening = ""
	_listen_button = null
	Settings.rebind(action, ev)
	Settings.save()
	_show_tab.call_deferred(3) # labels of a swapped action change too


# --- Rows ------------------------------------------------------------------------------

func _commit() -> void:
	Settings.apply()
	Settings.save()


func _row(text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var l := UiStyle.label(text, 13, Color(1, 1, 1, 0.8))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	_body.add_child(row)
	return row


func _slider(text: String, lo: float, hi: float, step: float, value: float, fmt: String,
		on_change: Callable, show_scale := 1.0) -> void:
	var row := _row(text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(150, 20)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	_style_slider(s)
	var shown := UiStyle.label(fmt % (value * show_scale), 12, Color(UiStyle.GOLD, 0.85))
	shown.custom_minimum_size.x = 48
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(v: float) -> void:
		on_change.call(v)
		shown.text = fmt % (v * show_scale)
		_commit())
	row.add_child(s)
	row.add_child(shown)


func _toggle(text: String, value: bool, on_change: Callable) -> void:
	var row := _row(text)
	var b := _button("On" if value else "Off", Callable())
	b.toggle_mode = true
	b.button_pressed = value
	b.custom_minimum_size.x = 80
	b.toggled.connect(func(on: bool) -> void:
		b.text = "On" if on else "Off"
		on_change.call(on)
		_commit())
	row.add_child(b)


## A button that steps through the options; right click steps back.
func _cycle(text: String, options: Array, index: int, on_change: Callable) -> void:
	var row := _row(text)
	var b := _button("", Callable())
	b.custom_minimum_size.x = 170
	b.button_mask = MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var state := {i = index}
	b.text = "‹  %s  ›" % options[index]
	b.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed \
				and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			var step := 1 if e.button_index == MOUSE_BUTTON_LEFT else -1
			state.i = posmod(state.i + step, options.size())
			b.text = "‹  %s  ›" % options[state.i]
			on_change.call(state.i)
			_commit())
	row.add_child(b)


func _note(text: String) -> Label:
	var l := UiStyle.label(text, 11, Color(1, 1, 1, 0.45))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDTH - 30
	return l


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	UiStyle.style_button(b, 12)
	if on_press.is_valid():
		b.pressed.connect(on_press)
	return b


static func _style_slider(s: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.12)
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(UiStyle.GOLD, 0.55)
	fill.content_margin_top = 2
	fill.content_margin_bottom = 2
	var fill_hot := fill.duplicate()
	fill_hot.bg_color = Color(UiStyle.GOLD, 0.9)
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill_hot)
	var knob := _knob_texture()
	s.add_theme_icon_override("grabber", knob)
	s.add_theme_icon_override("grabber_highlight", knob)


static var _knob: Texture2D = null


## A small gold diamond for the slider handle.
static func _knob_texture() -> Texture2D:
	if _knob:
		return _knob
	var n := 12
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := (n - 1) / 2.0
	for y in n:
		for x in n:
			var d := absf(x - c) + absf(y - c)
			if d <= c:
				var col := UiStyle.GOLD if d > c - 1.5 else Color(0.12, 0.1, 0.07)
				img.set_pixel(x, y, col)
	_knob = ImageTexture.create_from_image(img)
	return _knob
