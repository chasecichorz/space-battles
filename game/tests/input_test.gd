## Checks the controls with made-up key presses and controller events.
## Run: godot --headless --path game -- --test-input
## Controllers use Godot's standard layout, which SDL fills in the same way
## for a PlayStation DualSense and an Xbox controller. So these events are
## what either controller sends after that mapping.
extends Node

var game
var failures := 0
var checks := 0


func check(what: String, ok: bool) -> void:
	checks += 1
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func send(ev: InputEvent) -> void:
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = down
	send(e)


func button(b: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = b
	e.pressed = down
	send(e)


func axis(a: JoyAxis, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = 0
	e.axis = a
	e.axis_value = v
	send(e)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	# Keyboard.
	key(KEY_UP, true)
	check("Up arrow raises the nose", is_equal_approx(Controls.pitch(), 1.0))
	key(KEY_UP, false)
	key(KEY_DOWN, true)
	check("Down arrow lowers the nose", is_equal_approx(Controls.pitch(), -1.0))
	key(KEY_DOWN, false)
	key(KEY_LEFT, true)
	check("Left arrow turns left", is_equal_approx(Controls.yaw(), -1.0))
	key(KEY_LEFT, false)
	key(KEY_RIGHT, true)
	check("Right arrow turns right", is_equal_approx(Controls.yaw(), 1.0))
	key(KEY_RIGHT, false)
	check("Nothing pressed: no turn", Controls.pitch() == 0.0 and Controls.yaw() == 0.0)
	key(KEY_A, true)
	check("A speeds up", Controls.throttle_change() > 0.9)
	key(KEY_A, false)
	key(KEY_Z, true)
	check("Z slows down", Controls.throttle_change() < -0.9)
	key(KEY_Z, false)
	key(KEY_SPACE, true)
	check("Space fires", Controls.firing())
	key(KEY_SPACE, false)
	check("Space released: no fire", not Controls.firing())
	for pair in [[KEY_S, "say_shields"], [KEY_D, "say_enemy"], [KEY_C, "say_score"], [KEY_T, "say_throttle"],
			[KEY_F1, "help"], [KEY_ESCAPE, "pause"], [KEY_Q, "quit"], [KEY_ENTER, "accept"], [KEY_V, "speech_toggle"],
			[KEY_M, "missile"], [KEY_F, "flare"], [KEY_SHIFT, "boost"], [KEY_R, "radar"], [KEY_O, "say_objective"],
			[KEY_W, "say_weapons"]]:
		key(pair[0], true)
		check("Key %s gives %s" % [OS.get_keycode_string(pair[0]), pair[1]], Input.is_action_pressed(pair[1]))
		key(pair[0], false)

	# Controller sticks.
	axis(JOY_AXIS_LEFT_Y, -1.0)
	check("Left stick forward raises the nose", is_equal_approx(Controls.pitch(), 1.0))
	axis(JOY_AXIS_LEFT_Y, 0.6)
	check("Left stick back part way lowers the nose part way", Controls.pitch() < -0.4 and Controls.pitch() > -0.8)
	axis(JOY_AXIS_LEFT_Y, 0.1)
	check("Small stick drift is ignored", Controls.pitch() == 0.0)
	axis(JOY_AXIS_LEFT_Y, 0.0)
	axis(JOY_AXIS_LEFT_X, -1.0)
	check("Left stick left turns left", is_equal_approx(Controls.yaw(), -1.0))
	axis(JOY_AXIS_LEFT_X, 1.0)
	check("Left stick right turns right", is_equal_approx(Controls.yaw(), 1.0))
	axis(JOY_AXIS_LEFT_X, 0.0)
	axis(JOY_AXIS_RIGHT_Y, -1.0)
	check("Right stick forward speeds up", Controls.throttle_change() > 0.9)
	axis(JOY_AXIS_RIGHT_Y, 1.0)
	check("Right stick back slows down", Controls.throttle_change() < -0.9)
	axis(JOY_AXIS_RIGHT_Y, 0.0)
	axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	check("Right trigger fires", Controls.firing())
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.3)
	check("Right trigger touched lightly: no fire", not Controls.firing())
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)

	# Controller buttons.
	for pair in [[JOY_BUTTON_A, "fire"], [JOY_BUTTON_Y, "say_shields"], [JOY_BUTTON_X, "radar"],
			[JOY_BUTTON_B, "say_score"], [JOY_BUTTON_START, "pause"], [JOY_BUTTON_BACK, "help"],
			[JOY_BUTTON_DPAD_UP, "throttle_up"], [JOY_BUTTON_DPAD_DOWN, "throttle_down"], [JOY_BUTTON_DPAD_RIGHT, "say_throttle"],
			[JOY_BUTTON_DPAD_LEFT, "say_enemy"], [JOY_BUTTON_RIGHT_SHOULDER, "missile"], [JOY_BUTTON_LEFT_SHOULDER, "flare"],
			[JOY_BUTTON_LEFT_STICK, "boost"], [JOY_BUTTON_RIGHT_STICK, "say_objective"]]:
		button(pair[0], true)
		check("Controller button %d gives %s" % [pair[0], pair[1]], Input.is_action_pressed(pair[1]))
		button(pair[0], false)
	button(JOY_BUTTON_A, true)
	check("Bottom button fires", Controls.firing())
	button(JOY_BUTTON_A, false)
	# A second controller works too.
	var e := InputEventJoypadButton.new()
	e.device = 1
	e.button_index = JOY_BUTTON_A
	e.pressed = true
	send(e)
	check("Second controller's bottom button fires", Controls.firing())
	var e2 := InputEventJoypadButton.new()
	e2.device = 1
	e2.button_index = JOY_BUTTON_A
	e2.pressed = false
	send(e2)

	axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	check("Left trigger boosts", Controls.boosting())
	axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	check("Left trigger released: no boost", not Controls.boosting())

	# Inverted pitch: the Up arrow and the stick pushed forward lower the nose.
	Settings.invert_pitch = true
	key(KEY_UP, true)
	check("Inverted: Up arrow lowers the nose", is_equal_approx(Controls.pitch(), -1.0))
	key(KEY_UP, false)
	axis(JOY_AXIS_LEFT_Y, 1.0)
	check("Inverted: stick pulled back raises the nose", is_equal_approx(Controls.pitch(), 1.0))
	axis(JOY_AXIS_LEFT_Y, 0.0)
	Settings.invert_pitch = false

	# Remapping keys: a new key works, the old one does not; taking another
	# action's key swaps the two; menu keys cannot be taken.
	print("SAY: ", Controls.rebind_key("fire", KEY_J))
	key(KEY_J, true)
	check("Fire moved to J: J fires", Controls.firing())
	key(KEY_J, false)
	key(KEY_SPACE, true)
	check("Fire moved to J: Space no longer fires", not Controls.firing())
	key(KEY_SPACE, false)
	var said := Controls.rebind_key("missile", KEY_J)
	print("SAY: ", said)
	check("Missile takes J, fire gets missile's old M", Controls.keys_of("missile") == [KEY_J] and Controls.keys_of("fire") == [KEY_M])
	check("The swap is spoken", "Fire lasers is now M" in said)
	said = Controls.rebind_key("fire", KEY_ESCAPE)
	check("Escape cannot be taken", "kept for the menus" in said and Controls.keys_of("fire") == [KEY_M])
	print("SAY: ", Controls.rebind_key("pitch_up", KEY_I))
	key(KEY_I, true)
	check("Nose up moved to I", is_equal_approx(Controls.pitch(), 1.0))
	key(KEY_I, false)
	# Remapping buttons.
	said = Controls.rebind_button("fire", JOY_BUTTON_B)
	print("SAY: ", said)
	check("Fire moved to the right button, say score gets the bottom one",
		Controls.buttons_of("fire") == [JOY_BUTTON_B] and Controls.buttons_of("say_score") == [JOY_BUTTON_A])
	button(JOY_BUTTON_B, true)
	check("Right button now fires", Controls.firing())
	button(JOY_BUTTON_B, false)
	check("Start cannot be taken", "kept for pausing" in Controls.rebind_button("fire", JOY_BUTTON_START))
	# Saved and loaded again.
	Settings.difficulty = "hard"
	Settings.invert_pitch = true
	Settings.save_all()
	Settings.bindings = {}
	Settings.difficulty = "easy"
	Settings.invert_pitch = false
	Settings.load_all()
	Controls.install()
	check("Settings file round trip: difficulty, invert, keys and buttons",
		Settings.difficulty == "hard" and Settings.invert_pitch and Controls.keys_of("fire") == [KEY_M]
		and Controls.buttons_of("fire") == [JOY_BUTTON_B])
	Controls.reset()
	Settings.difficulty = "normal"
	Settings.invert_pitch = false
	Settings.save_all()
	key(KEY_SPACE, true)
	check("After reset: Space fires again", Controls.firing())
	key(KEY_SPACE, false)
	check("After reset: missile is M", Controls.keys_of("missile") == [KEY_M])

	# The pause key reaches the game: a press event is an action press.
	var p := InputEventKey.new()
	p.physical_keycode = KEY_ESCAPE
	p.pressed = true
	check("Escape press event is the pause action", p.is_action_pressed("pause"))

	print("INPUT TEST: %d checks, %d failed" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)
