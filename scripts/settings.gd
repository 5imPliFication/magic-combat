extends Node
## Player settings, saved to user://settings.cfg. Autoloaded as Settings, after InputSetup,
## so saved key bindings replace the defaults it registers.
## Change a value, then call apply() (applies and emits `changed`) and save().

signal changed

const PATH := "user://settings.cfg"
const WINDOW_MODES := ["Windowed", "Fullscreen", "Exclusive fullscreen"]
const FPS_CAPS := [0, 60, 120, 144, 165, 240] ## 0 = no cap
const MSAA := ["Off", "2x", "4x", "8x"]
const SHADOWS := ["Low", "Medium", "High"]
const BUSES := ["Master", "Music", "SFX"]

## Actions the player may rebind, with their names in the controls list, in display order.
const REBINDABLE := [
	["move_forward", "Move forward"], ["move_back", "Move back"],
	["move_left", "Move left"], ["move_right", "Move right"],
	["jump", "Jump"], ["dash", "Dash"],
	["attack", "Attack"], ["block", "Block (swordsman)"],
	["lock_on", "Lock on"],
	["skill_q", "Skill 1"], ["skill_e", "Skill 2"], ["skill_r", "Skill 3"],
	["skill_f", "Assisted skill"], ["skill_x", "Ultimate"],
	["quickslot_1", "Quickslot 1"], ["quickslot_2", "Quickslot 2"],
	["quickslot_3", "Quickslot 3"], ["quickslot_4", "Quickslot 4"],
	["inventory", "Satchel"], ["skills_menu", "Skill book"],
]

# Gameplay
var sensitivity := 1.0 ## multiplier on the player's mouse_sensitivity
var invert_y := false
var fov := 72.0 ## sprinting adds the same widening as before (+6)
var show_help := true
# Video
var window_mode := 0
var vsync := true
var fps_cap := 0 ## index into FPS_CAPS
var render_scale := 1.0
var msaa := 1
var shadows := 2
# Audio, linear 0..1, by bus name
var volume := {"Master": 0.8, "Music": 0.7, "SFX": 0.8}

var _default_bindings := {} ## action -> Array[InputEvent], as InputSetup made them


func _ready() -> void:
	for pair in REBINDABLE:
		_default_bindings[pair[0]] = InputMap.action_get_events(pair[0]).duplicate()
	_ensure_buses()
	load_settings()
	apply()


func apply() -> void:
	var root := get_tree().root
	if DisplayServer.get_name() != "headless":
		var mode: int = [DisplayServer.WINDOW_MODE_WINDOWED, DisplayServer.WINDOW_MODE_FULLSCREEN,
				DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN][window_mode]
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
		DisplayServer.window_set_vsync_mode(
				DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = FPS_CAPS[fps_cap]
	root.scaling_3d_scale = render_scale
	root.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X,
			Viewport.MSAA_8X][msaa]
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 8192][shadows], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([
			RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
			RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][shadows])
	for bus: String in BUSES:
		var i := AudioServer.get_bus_index(bus)
		var v: float = volume.get(bus, 1.0)
		AudioServer.set_bus_mute(i, v <= 0.001)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)))
	changed.emit()


# --- Key bindings --------------------------------------------------------------------

## Makes `ev` the action's main binding. If another rebindable action used it, that action
## gets this one's old main binding instead (a swap), so no key ends up doing two things.
func rebind(action: String, ev: InputEvent) -> void:
	var events := InputMap.action_get_events(action)
	var old: InputEvent = events[0] if not events.is_empty() else null
	for pair in REBINDABLE:
		var other: String = pair[0]
		if other == action:
			continue
		for e: InputEvent in InputMap.action_get_events(other):
			if _same(e, ev):
				InputMap.action_erase_event(other, e)
				if old:
					InputMap.action_add_event(other, old)
	_set_main(action, ev)
	changed.emit()


func reset_bindings() -> void:
	for action: String in _default_bindings:
		InputMap.action_erase_events(action)
		for e: InputEvent in _default_bindings[action]:
			InputMap.action_add_event(action, e)
	changed.emit()


## Short label for an action's main binding, e.g. "Q", "Shift", "Mouse 4".
func key_label(action: String) -> String:
	var events := InputMap.action_get_events(action)
	return event_label(events[0]) if not events.is_empty() else "-"


static func event_label(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var code: Key = ev.physical_keycode if ev.physical_keycode else ev.keycode
		var shown := DisplayServer.keyboard_get_keycode_from_physical(code) \
				if DisplayServer.get_name() != "headless" else code
		return OS.get_keycode_string(shown if shown else code)
	if ev is InputEventMouseButton:
		match ev.button_index:
			MOUSE_BUTTON_LEFT: return "Left mouse"
			MOUSE_BUTTON_RIGHT: return "Right mouse"
			MOUSE_BUTTON_MIDDLE: return "Middle mouse"
			MOUSE_BUTTON_WHEEL_UP: return "Wheel up"
			MOUSE_BUTTON_WHEEL_DOWN: return "Wheel down"
		return "Mouse %d" % ev.button_index
	return "?"


func _set_main(action: String, ev: InputEvent) -> void:
	var events := InputMap.action_get_events(action)
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, ev)
	for e: InputEvent in events.slice(1):
		if not _same(e, ev):
			InputMap.action_add_event(action, e)


static func _same(a: InputEvent, b: InputEvent) -> bool:
	if a is InputEventKey and b is InputEventKey:
		return a.physical_keycode == b.physical_keycode
	if a is InputEventMouseButton and b is InputEventMouseButton:
		return a.button_index == b.button_index
	return false


static func _encode(ev: InputEvent) -> String:
	if ev is InputEventKey:
		return "key:%d" % ev.physical_keycode
	if ev is InputEventMouseButton:
		return "mouse:%d" % ev.button_index
	return ""


static func _decode(s: String) -> InputEvent:
	var parts := s.split(":")
	if parts.size() != 2 or not parts[1].is_valid_int():
		return null
	if parts[0] == "key":
		var k := InputEventKey.new()
		k.physical_keycode = int(parts[1]) as Key
		return k
	if parts[0] == "mouse":
		var m := InputEventMouseButton.new()
		m.button_index = int(parts[1]) as MouseButton
		return m
	return null


# --- Saving ----------------------------------------------------------------------------

const _FIELDS := {
	"gameplay": ["sensitivity", "invert_y", "fov", "show_help"],
	"video": ["window_mode", "vsync", "fps_cap", "render_scale", "msaa", "shadows"],
}


func save() -> void:
	var cfg := ConfigFile.new()
	for section: String in _FIELDS:
		for key: String in _FIELDS[section]:
			cfg.set_value(section, key, get(key))
	for bus: String in BUSES:
		cfg.set_value("audio", bus, volume[bus])
	for pair in REBINDABLE:
		var codes := PackedStringArray()
		for e: InputEvent in InputMap.action_get_events(pair[0]):
			codes.append(_encode(e))
		cfg.set_value("controls", pair[0], codes)
	cfg.save(PATH)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for section: String in _FIELDS:
		for key: String in _FIELDS[section]:
			var v = cfg.get_value(section, key, get(key))
			if typeof(v) == typeof(get(key)) or (v is int and get(key) is float):
				set(key, v)
	window_mode = clampi(window_mode, 0, WINDOW_MODES.size() - 1)
	fps_cap = clampi(fps_cap, 0, FPS_CAPS.size() - 1)
	msaa = clampi(msaa, 0, MSAA.size() - 1)
	shadows = clampi(shadows, 0, SHADOWS.size() - 1)
	render_scale = clampf(render_scale, 0.5, 1.0)
	for bus: String in BUSES:
		volume[bus] = clampf(float(cfg.get_value("audio", bus, volume[bus])), 0.0, 1.0)
	for pair in REBINDABLE:
		var codes = cfg.get_value("controls", pair[0], null)
		if not codes is PackedStringArray or codes.is_empty():
			continue
		var events: Array[InputEvent] = []
		for c: String in codes:
			var e := _decode(c)
			if e:
				events.append(e)
		if not events.is_empty():
			InputMap.action_erase_events(pair[0])
			for e in events:
				InputMap.action_add_event(pair[0], e)


## Music and SFX buses (also in default_bus_layout.tres); made here if that file is missing.
func _ensure_buses() -> void:
	for bus: String in BUSES:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, &"Master")
