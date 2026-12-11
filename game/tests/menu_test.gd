## The spoken menus, driven by made-up key presses and controller events.
## Run: godot --headless --path game -- --test=menu_test
## Checks what is said (the SAY lines) and what happens.
extends Node

var game
var failures := 0
var checks := 0


func check(what: String, ok: bool) -> void:
	checks += 1
	print(("PASS: " if ok else "FAIL: ") + what + ("" if ok else "   (last said: " + last() + ")"))
	if not ok:
		failures += 1


func last() -> String:
	return Speech.said[Speech.said.size() - 1] if Speech.said.size() > 0 else ""


func said_since(n: int) -> String:
	return " | ".join(Speech.said.slice(n))


func send(ev: InputEvent) -> void:
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = down
		send(e)


func button(b: JoyButton) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = 0
		e.button_index = b
		e.pressed = down
		send(e)


func stick_y(v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = 0
	e.axis = JOY_AXIS_LEFT_Y
	e.axis_value = v
	send(e)


func frames(n := 2) -> void:
	for i in n:
		await get_tree().process_frame


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	game.show_main_menu(true)
	check("Main menu speaks its title and first item", "Space Battles" in last() and "Play, 1 of 5" in last())
	key(KEY_DOWN)
	check("Down: Difficulty, said with its value", last() == "Difficulty: Normal")
	key(KEY_RIGHT)
	check("Right: Hard, with what it means", Settings.difficulty == "hard" and last().begins_with("Hard."))
	key(KEY_LEFT)
	key(KEY_LEFT)
	check("Left twice: Easy", Settings.difficulty == "easy" and last().begins_with("Easy."))
	key(KEY_ENTER)
	check("Enter on Difficulty also changes it", Settings.difficulty == "normal")
	key(KEY_UP)
	key(KEY_UP)
	check("Up past the top wraps to Quit", last() == "Quit")
	key(KEY_HOME)
	check("Home: Play", last() == "Play")
	key(KEY_END)
	check("End: Quit", last() == "Quit")
	key(KEY_UP)
	key(KEY_UP)
	check("Up twice: Settings", last() == "Settings")

	# Settings.
	key(KEY_ENTER)
	check("Settings opens and speaks", last().begins_with("Settings. Invert pitch: off, 1 of 10"))
	key(KEY_ENTER)
	check("Invert pitch on", Settings.invert_pitch and "on" in last())
	key(KEY_SPACE)
	check("Space toggles it back off", not Settings.invert_pitch)
	key(KEY_DOWN)
	check("Enemy engine sound item", last().begins_with("Enemy engine sound: Whine"))
	key(KEY_RIGHT)
	check("Right: the next engine, and it plays", Settings.enemy_engine == "growl" and game.preview.playing)
	key(KEY_LEFT)
	check("Left: back to Whine", Settings.enemy_engine == "whine")
	key(KEY_DOWN)
	check("Radar words item", last().begins_with("Radar sweep also says where the enemies are: off"))
	key(KEY_ENTER)
	check("Radar words switched on", Settings.radar_words_after_sweep)
	key(KEY_ENTER)
	key(KEY_DOWN)
	key(KEY_DOWN)
	check("Speech volume item", last() == "Speech volume: 50 percent")
	key(KEY_RIGHT)
	check("Right: louder", Settings.speech_volume == 60 and last() == "Speech volume: 60 percent")
	key(KEY_LEFT)
	key(KEY_DOWN)
	check("Dipping item", last() == "Game sound dips while the game speaks: on")
	key(KEY_UP)
	key(KEY_UP)
	key(KEY_ENTER)
	check("Speech off: the menu still speaks", not Speech.enabled and last() == "Speech: off, except menus")
	key(KEY_ENTER)
	check("Speech on again", Speech.enabled)
	key(KEY_DOWN)
	key(KEY_DOWN)
	key(KEY_DOWN)
	check("Keyboard keys item", last() == "Keyboard keys")
	key(KEY_ENTER)
	check("Keyboard keys menu lists Fire with its key", "Fire lasers: Space, 1 of" in last())
	key(KEY_ENTER)
	check("Asks for the new key", last() == "Press the new key for Fire lasers. Escape cancels.")
	key(KEY_DOWN)
	check("The next key pressed is taken, even an arrow", last().begins_with("Fire lasers is now Down") and Controls.keys_of("fire") == [KEY_DOWN])
	check("Nose down lost Down and got Space", Controls.keys_of("pitch_down") == [KEY_SPACE])
	check("The menu shows the new key", game.menus.current_text() == "Fire lasers: Down")
	key(KEY_ENTER)
	key(KEY_ESCAPE)
	check("Escape cancels a capture", last() == "Cancelled. Nothing changed." and Controls.keys_of("fire") == [KEY_DOWN])
	key(KEY_ENTER)
	await get_tree().create_timer(10.5).timeout
	check("No key for 10 seconds: nothing changes", last() == "Nothing pressed. Nothing changed.")
	key(KEY_ESCAPE)
	check("Escape goes back to Settings", last().begins_with("Settings. Keyboard keys"))

	# Controller: d-pad and stick move, the bottom button selects.
	button(JOY_BUTTON_DPAD_DOWN)
	check("D-pad down: Controller buttons", last() == "Controller buttons")
	button(JOY_BUTTON_A)
	check("Bottom button opens Controller buttons", "Fire lasers: the bottom button, Cross or A or the right trigger, 1 of" in last())
	stick_y(0.9)
	check("Stick down moves once", last().begins_with("Fire a missile:"))
	stick_y(0.95)
	check("Holding the stick does not keep moving", last().begins_with("Fire a missile:"))
	stick_y(0.0)
	stick_y(-0.9)
	stick_y(0.0)
	check("Stick up: back to Fire lasers", last().begins_with("Fire lasers:"))
	button(JOY_BUTTON_A)
	check("Asks for the new button", last() == "Press the new button for Fire lasers. Start cancels.")
	button(JOY_BUTTON_Y)
	check("Top button taken for fire; say shields gets the bottom button",
		Controls.buttons_of("fire") == [JOY_BUTTON_Y] and Controls.buttons_of("say_shields") == [JOY_BUTTON_A])
	button(JOY_BUTTON_B)
	check("Right button goes back", last().begins_with("Settings. Controller buttons"))
	key(KEY_DOWN)
	check("Reset item", last().begins_with("Reset all keys"))
	key(KEY_ENTER)
	check("Reset: defaults again", last() == "All keys and buttons are back to the defaults."
		and Controls.keys_of("fire") == [KEY_SPACE] and Controls.buttons_of("fire") == [JOY_BUTTON_A])
	var cfg := ConfigFile.new()
	check("Settings were saved to user://settings.cfg", cfg.load(Settings.PATH) == OK and cfg.get_value("game", "difficulty") == "normal")
	key(KEY_ESCAPE)
	check("Back in the main menu", last().begins_with("Space Battles. Settings"))

	# Help.
	key(KEY_DOWN)
	key(KEY_ENTER)
	check("Help opens", last().begins_with("Help. Enter reads a topic. How to play"))
	key(KEY_ENTER)
	check("How to play is read", last().begins_with("You fly a fighter"))
	key(KEY_DOWN)
	key(KEY_ENTER)
	check("Flying keys are read from the bindings", "Space fires lasers" in last() and "M fires a missile" in last())
	key(KEY_F1)
	check("F1 explains the menu keys", last().begins_with("Up and down choose"))
	key(KEY_BACKSPACE)

	# Play, pause, end the flight.
	key(KEY_HOME)
	key(KEY_ENTER)
	check("Play starts a flight", game.state == "playing" and not game.menus.active())
	await frames(5)
	key(KEY_ESCAPE)
	check("Escape pauses, with a spoken menu", game.state == "paused" and last().begins_with("Paused. Escape goes on. Go on, 1 of 5"))
	key(KEY_ESCAPE)
	check("Escape again goes on", game.state == "playing" and last() == "Go")
	button(JOY_BUTTON_START)
	check("Start pauses too", game.state == "paused")
	key(KEY_DOWN)
	key(KEY_DOWN)
	key(KEY_DOWN)
	check("End this flight", last() == "End this flight")
	key(KEY_ENTER)
	check("Back to the main menu", game.state == "menu" and last().begins_with("Space Battles. Play"))
	key(KEY_END)
	check("Quit is there", last() == "Quit")

	print("MENU TEST: %d checks, %d failed" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)
