extends Node
## Registers input actions at startup, so the Input Map needs no manual setup.
## Keys use physical keycodes, so WASD stays in place on any keyboard layout.

var actions := {
	"move_forward": [_key(KEY_W)],
	"move_back": [_key(KEY_S)],
	"move_left": [_key(KEY_A)],
	"move_right": [_key(KEY_D)],
	"jump": [_key(KEY_SPACE)],
	"dash": [_key(KEY_SHIFT)],
	"lock_on": [_mouse(MOUSE_BUTTON_MIDDLE), _key(KEY_TAB)],
	"lock_next": [_mouse(MOUSE_BUTTON_WHEEL_DOWN)],
	"lock_prev": [_mouse(MOUSE_BUTTON_WHEEL_UP)],
	"reset_player": [_key(KEY_F5)],
	"skill_q": [_key(KEY_Q)],
	"skill_e": [_key(KEY_E)],
	"skill_r": [_key(KEY_R)],
	"skill_f": [_key(KEY_F)], # assisted
	"skill_x": [_key(KEY_X)], # ultimate
	"skills_menu": [_key(KEY_K)],
	"attack": [_mouse(MOUSE_BUTTON_LEFT)], # homing bolt: press, hold for rapid fire, tap-then-hold to charge
	"block": [_mouse(MOUSE_BUTTON_RIGHT)], # swordsman: hold to block; with left mouse, shield bash
	"inventory": [_key(KEY_I)],
	"quickslot_1": [_key(KEY_1)],
	"quickslot_2": [_key(KEY_2)],
	"quickslot_3": [_key(KEY_3)],
	"quickslot_4": [_key(KEY_4)],
	"test_lab": [_key(KEY_F2)],
	"debug_hurt": [_key(KEY_F6)], # testing: hurt yourself so healing has something to do
}


func _ready() -> void:
	for action: String in actions:
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
		else:
			InputMap.add_action(action)
		for ev: InputEvent in actions[action]:
			InputMap.action_add_event(action, ev)


func _key(key: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	return ev


func _mouse(button: MouseButton) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	return ev
