## Every key and controller button the game understands, in one place.
## Built in code so that remapping can be added later by changing this list.
class_name Controls
extends RefCounted

const DEADZONE := 0.18

# Digital actions: keyboard keys and controller buttons (Godot's standard
# layout: A = bottom face button, Cross on PlayStation; B = right face
# button, Circle; X = left, Square; Y = top, Triangle).
const BUTTONS := {
	"fire": {"keys": [KEY_SPACE], "joy": [JOY_BUTTON_A]},
	"throttle_up": {"keys": [KEY_A, KEY_PAGEUP], "joy": [JOY_BUTTON_DPAD_UP]},
	"throttle_down": {"keys": [KEY_Z, KEY_PAGEDOWN], "joy": [JOY_BUTTON_DPAD_DOWN]},
	"say_shields": {"keys": [KEY_S], "joy": [JOY_BUTTON_Y]},
	"say_enemy": {"keys": [KEY_D], "joy": [JOY_BUTTON_X]},
	"say_score": {"keys": [KEY_C], "joy": [JOY_BUTTON_B]},
	"say_throttle": {"keys": [KEY_T], "joy": [JOY_BUTTON_DPAD_RIGHT]},
	"help": {"keys": [KEY_F1, KEY_H], "joy": [JOY_BUTTON_BACK]},
	"pause": {"keys": [KEY_ESCAPE], "joy": [JOY_BUTTON_START]},
	"quit": {"keys": [KEY_Q], "joy": []},
	"accept": {"keys": [KEY_ENTER, KEY_KP_ENTER], "joy": []},
	"speech_toggle": {"keys": [KEY_V], "joy": []},
}

# Analog actions: arrow keys and stick directions.
# Pushing the left stick forward (up) points the nose up, like the Up arrow.
const AXES := {
	"pitch_up": {"keys": [KEY_UP], "axis": JOY_AXIS_LEFT_Y, "sign": -1.0},
	"pitch_down": {"keys": [KEY_DOWN], "axis": JOY_AXIS_LEFT_Y, "sign": 1.0},
	"yaw_left": {"keys": [KEY_LEFT], "axis": JOY_AXIS_LEFT_X, "sign": -1.0},
	"yaw_right": {"keys": [KEY_RIGHT], "axis": JOY_AXIS_LEFT_X, "sign": 1.0},
	"throttle_axis_up": {"keys": [], "axis": JOY_AXIS_RIGHT_Y, "sign": -1.0},
	"throttle_axis_down": {"keys": [], "axis": JOY_AXIS_RIGHT_Y, "sign": 1.0},
	"fire_trigger": {"keys": [], "axis": JOY_AXIS_TRIGGER_RIGHT, "sign": 1.0},
}


static func install() -> void:
	for action in BUTTONS:
		_fresh(action)
		for k in BUTTONS[action]["keys"]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(action, e)
		for b in BUTTONS[action]["joy"]:
			var j := InputEventJoypadButton.new()
			j.button_index = b
			j.device = -1
			InputMap.action_add_event(action, j)
	for action in AXES:
		_fresh(action)
		for k in AXES[action]["keys"]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(action, e)
		var m := InputEventJoypadMotion.new()
		m.axis = AXES[action]["axis"]
		m.axis_value = AXES[action]["sign"]
		m.device = -1
		InputMap.action_add_event(action, m)


static func _fresh(action: String) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, DEADZONE)


## Nose up (+) or down (-), from -1 to 1.
static func pitch() -> float:
	return Input.get_action_strength("pitch_up") - Input.get_action_strength("pitch_down")


## Turn right (+) or left (-), from -1 to 1.
static func yaw() -> float:
	return Input.get_action_strength("yaw_right") - Input.get_action_strength("yaw_left")


## How fast the throttle should move this frame, from -1 to 1.
static func throttle_change() -> float:
	var d := Input.get_action_strength("throttle_axis_up") - Input.get_action_strength("throttle_axis_down")
	if Input.is_action_pressed("throttle_up"):
		d += 1.0
	if Input.is_action_pressed("throttle_down"):
		d -= 1.0
	return clampf(d, -1.0, 1.0)


static func firing() -> bool:
	return Input.is_action_pressed("fire") or Input.get_action_strength("fire_trigger") > 0.5


const HELP := "Space Battles, test flight one. Find the enemy by its sound and shoot it down. \
Keyboard: arrow keys turn the ship. Up arrow raises the nose, down arrow lowers it. \
A speeds up, Z slows down. Space fires. \
A soft ticking means the enemy is nearly in front of you. A two tone chime and fast ticking means it is locked, so fire. \
S says your shields, D says where the enemy is, C says your score, T says your speed. \
V turns speech off or on. Escape pauses. In the pause, Q quits. \
Controller: left stick turns. Right stick or the d pad up and down sets speed. \
Right trigger or the bottom button fires, Cross on PlayStation, A on Xbox. \
Top button says shields, left button says where the enemy is, right button says the score. \
Start pauses. The back button, Create on PlayStation, says this help again."
