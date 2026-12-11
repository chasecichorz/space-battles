## Every key and controller button the game understands, in one place.
## The flying keys and buttons can be remapped (Settings, Controls); the
## changes are kept in Settings.bindings. The menu keys are fixed, so you
## can never lock yourself out of the menus.
class_name Controls
extends RefCounted

const DEADZONE := 0.18

# Digital actions: keyboard keys and controller buttons (Godot's standard
# layout: A = bottom face button, Cross on PlayStation; B = right face
# button, Circle; X = left, Square; Y = top, Triangle).
const BUTTONS := {
	"fire": {"keys": [KEY_SPACE], "joy": [JOY_BUTTON_A]},
	"missile": {"keys": [KEY_M], "joy": [JOY_BUTTON_RIGHT_SHOULDER]},
	"flare": {"keys": [KEY_F], "joy": [JOY_BUTTON_LEFT_SHOULDER]},
	"boost": {"keys": [KEY_SHIFT], "joy": [JOY_BUTTON_LEFT_STICK]},
	"radar": {"keys": [KEY_R], "joy": [JOY_BUTTON_X]},
	"throttle_up": {"keys": [KEY_A, KEY_PAGEUP], "joy": [JOY_BUTTON_DPAD_UP]},
	"throttle_down": {"keys": [KEY_Z, KEY_PAGEDOWN], "joy": [JOY_BUTTON_DPAD_DOWN]},
	"say_shields": {"keys": [KEY_S], "joy": [JOY_BUTTON_Y]},
	"say_enemy": {"keys": [KEY_D], "joy": [JOY_BUTTON_DPAD_LEFT]},
	"say_score": {"keys": [KEY_C], "joy": [JOY_BUTTON_B]},
	"say_throttle": {"keys": [KEY_T], "joy": [JOY_BUTTON_DPAD_RIGHT]},
	"say_objective": {"keys": [KEY_O], "joy": [JOY_BUTTON_RIGHT_STICK]},
	"say_weapons": {"keys": [KEY_W], "joy": []},
	"help": {"keys": [KEY_F1, KEY_H], "joy": [JOY_BUTTON_BACK]},
	"speech_toggle": {"keys": [KEY_V], "joy": []},
	# Fixed (not remappable):
	"pause": {"keys": [KEY_ESCAPE], "joy": [JOY_BUTTON_START]},
	"quit": {"keys": [KEY_Q], "joy": []},
	"accept": {"keys": [KEY_ENTER, KEY_KP_ENTER], "joy": []},
}

# Analog actions: arrow keys and stick directions. The keys can be remapped,
# the sticks cannot (but pitch can be inverted).
# Pushing the left stick forward (up) points the nose up, like the Up arrow.
const AXES := {
	"pitch_up": {"keys": [KEY_UP], "axis": JOY_AXIS_LEFT_Y, "sign": -1.0},
	"pitch_down": {"keys": [KEY_DOWN], "axis": JOY_AXIS_LEFT_Y, "sign": 1.0},
	"yaw_left": {"keys": [KEY_LEFT], "axis": JOY_AXIS_LEFT_X, "sign": -1.0},
	"yaw_right": {"keys": [KEY_RIGHT], "axis": JOY_AXIS_LEFT_X, "sign": 1.0},
	"throttle_axis_up": {"keys": [], "axis": JOY_AXIS_RIGHT_Y, "sign": -1.0},
	"throttle_axis_down": {"keys": [], "axis": JOY_AXIS_RIGHT_Y, "sign": 1.0},
	"fire_trigger": {"keys": [], "axis": JOY_AXIS_TRIGGER_RIGHT, "sign": 1.0},
	"boost_trigger": {"keys": [], "axis": JOY_AXIS_TRIGGER_LEFT, "sign": 1.0},
}

## The ones offered in Settings, Controls, in this order, with spoken names.
const REMAPPABLE := [
	["fire", "Fire lasers"],
	["missile", "Fire a missile"],
	["flare", "Drop a flare"],
	["boost", "Boost"],
	["radar", "Radar sweep"],
	["say_enemy", "Say where the enemies are"],
	["pitch_up", "Nose up"],
	["pitch_down", "Nose down"],
	["yaw_left", "Turn left"],
	["yaw_right", "Turn right"],
	["throttle_up", "Faster"],
	["throttle_down", "Slower"],
	["say_shields", "Say shields"],
	["say_score", "Say the score"],
	["say_throttle", "Say the speed"],
	["say_objective", "Say the mission goal"],
	["say_weapons", "Say missiles and flares"],
	["help", "Help"],
	["speech_toggle", "Speech on or off"],
]

## Keys that may not be taken for flying: they run the menus and pausing.
const RESERVED_KEYS := [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_Q]
const RESERVED_BUTTONS := [JOY_BUTTON_START]

const BUTTON_NAMES := {
	JOY_BUTTON_A: "the bottom button, Cross or A",
	JOY_BUTTON_B: "the right button, Circle or B",
	JOY_BUTTON_X: "the left button, Square or X",
	JOY_BUTTON_Y: "the top button, Triangle or Y",
	JOY_BUTTON_LEFT_SHOULDER: "the left bumper, L1 or LB",
	JOY_BUTTON_RIGHT_SHOULDER: "the right bumper, R1 or RB",
	JOY_BUTTON_LEFT_STICK: "a click of the left stick",
	JOY_BUTTON_RIGHT_STICK: "a click of the right stick",
	JOY_BUTTON_BACK: "the Create or View button",
	JOY_BUTTON_START: "the Options or Menu button",
	JOY_BUTTON_GUIDE: "the PlayStation or Xbox button",
	JOY_BUTTON_DPAD_UP: "d-pad up",
	JOY_BUTTON_DPAD_DOWN: "d-pad down",
	JOY_BUTTON_DPAD_LEFT: "d-pad left",
	JOY_BUTTON_DPAD_RIGHT: "d-pad right",
	JOY_BUTTON_MISC1: "the mute or share button",
	JOY_BUTTON_TOUCHPAD: "the touchpad",
}


static func install() -> void:
	for action in BUTTONS:
		_fresh(action)
		for k in keys_of(action):
			_add_key(action, k)
		for b in buttons_of(action):
			_add_button(action, b)
	for action in AXES:
		_fresh(action)
		for k in keys_of(action):
			_add_key(action, k)
		var m := InputEventJoypadMotion.new()
		m.axis = AXES[action]["axis"]
		m.axis_value = AXES[action]["sign"]
		m.device = -1
		InputMap.action_add_event(action, m)


static func _add_key(action: String, k: int) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	InputMap.action_add_event(action, e)


static func _add_button(action: String, b: int) -> void:
	var j := InputEventJoypadButton.new()
	j.button_index = b
	j.device = -1
	InputMap.action_add_event(action, j)


static func _fresh(action: String) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, DEADZONE)


static func _defaults(action: String) -> Dictionary:
	if BUTTONS.has(action):
		return BUTTONS[action]
	return {"keys": AXES[action]["keys"], "joy": []}


static func keys_of(action: String) -> Array:
	var o: Dictionary = Settings.bindings.get(action, {})
	return o.get("keys", _defaults(action)["keys"])


static func buttons_of(action: String) -> Array:
	var o: Dictionary = Settings.bindings.get(action, {})
	return o.get("joy", _defaults(action)["joy"])


static func is_axis_action(action: String) -> bool:
	return AXES.has(action)


static func spoken_name(action: String) -> String:
	for r in REMAPPABLE:
		if r[0] == action:
			return r[1]
	return action


static func key_name(k: int) -> String:
	var s := OS.get_keycode_string(k)
	return s if s != "" else "key %d" % k


static func button_name(b: int) -> String:
	return BUTTON_NAMES.get(b, "button %d" % b)


## "Space" or "A or Page Up" or "no key".
static func keys_text(action: String) -> String:
	var names := []
	for k in keys_of(action):
		names.append(key_name(k))
	return " or ".join(names) if not names.is_empty() else "no key"


static func buttons_text(action: String) -> String:
	if action == "pitch_up":
		return "the left stick pulled back" if Settings.invert_pitch else "the left stick pushed forward"
	if action == "pitch_down":
		return "the left stick pushed forward" if Settings.invert_pitch else "the left stick pulled back"
	if action == "yaw_left":
		return "the left stick to the left"
	if action == "yaw_right":
		return "the left stick to the right"
	var names := []
	for b in buttons_of(action):
		names.append(button_name(b))
	if action == "fire":
		names.append("the right trigger")
	if action == "boost":
		names.append("the left trigger")
	if action == "throttle_up":
		names.append("the right stick forward")
	if action == "throttle_down":
		names.append("the right stick back")
	return " or ".join(names) if not names.is_empty() else "no button"


## Gives the action a new key. If another flying action had that key, the
## two swap. Returns what to say.
static func rebind_key(action: String, k: int) -> String:
	if k in RESERVED_KEYS:
		return key_name(k) + " is kept for the menus. Nothing changed."
	var old: Array = keys_of(action)
	if old.size() == 1 and old[0] == k:
		return spoken_name(action) + " is already " + key_name(k) + "."
	var said := ""
	for r in REMAPPABLE:
		var other: String = r[0]
		if other == action:
			continue
		var ok: Array = keys_of(other).duplicate()
		if k in ok:
			ok.erase(k)
			if ok.is_empty() and not old.is_empty():
				ok.append(old[0])
				said = " " + spoken_name(other) + " is now " + key_name(old[0]) + "."
			elif ok.is_empty():
				said = " " + spoken_name(other) + " now has no key."
			_set_override(other, "keys", ok)
	_set_override(action, "keys", [k])
	install()
	return spoken_name(action) + " is now " + key_name(k) + "." + said


static func rebind_button(action: String, b: int) -> String:
	if b in RESERVED_BUTTONS:
		return button_name(b) + " is kept for pausing. Nothing changed."
	if is_axis_action(action):
		return spoken_name(action) + " uses the left stick. Nothing changed."
	var old: Array = buttons_of(action)
	var said := ""
	for r in REMAPPABLE:
		var other: String = r[0]
		if other == action or is_axis_action(other):
			continue
		var ob: Array = buttons_of(other).duplicate()
		if b in ob:
			ob.erase(b)
			if ob.is_empty() and not old.is_empty():
				ob.append(old[0])
				said = " " + spoken_name(other) + " is now " + button_name(old[0]) + "."
			elif ob.is_empty():
				said = " " + spoken_name(other) + " now has no button."
			_set_override(other, "joy", ob)
	_set_override(action, "joy", [b])
	install()
	return spoken_name(action) + " is now " + button_name(b) + "." + said


static func _set_override(action: String, kind: String, list: Array) -> void:
	var o: Dictionary = Settings.bindings.get(action, {}).duplicate()
	o[kind] = list
	Settings.bindings[action] = o


static func reset() -> void:
	Settings.bindings = {}
	install()


## Nose up (+) or down (-), from -1 to 1.
static func pitch() -> float:
	var v := Input.get_action_strength("pitch_up") - Input.get_action_strength("pitch_down")
	return -v if Settings.invert_pitch else v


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


static func boosting() -> bool:
	return Input.is_action_pressed("boost") or Input.get_action_strength("boost_trigger") > 0.5


## The flying help, made from the keys and buttons in use now.
static func flying_help() -> String:
	var t := "Keyboard: %s turn, %s raise and lower the nose. %s faster, %s slower. %s fires lasers. %s fires a missile once the lock tone is steady. %s drops a flare. Hold %s to boost. %s plays the radar sweep. %s says where the enemies are. %s says the mission goal. %s says shields. Escape pauses. " % [
		keys_text("yaw_left") + " and " + keys_text("yaw_right"), keys_text("pitch_up") + " and " + keys_text("pitch_down"),
		keys_text("throttle_up"), keys_text("throttle_down"), keys_text("fire"), keys_text("missile"), keys_text("flare"),
		keys_text("boost"), keys_text("radar"), keys_text("say_enemy"), keys_text("say_objective"), keys_text("say_shields")]
	t += "Controller: the left stick turns. %s fires lasers, %s fires a missile, %s drops a flare, %s boosts, %s plays the radar sweep, %s says where the enemies are. Start pauses." % [
		buttons_text("fire"), buttons_text("missile"), buttons_text("flare"), buttons_text("boost"),
		buttons_text("radar"), buttons_text("say_enemy")]
	return t
