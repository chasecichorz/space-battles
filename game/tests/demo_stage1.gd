## A demo for listening: the spoken menus, the engine choices, then a fight
## flown by the robot pilot on Normal. About 80 seconds.
## Run on a hidden display with speech: record-x11.sh OUT.wav --test=demo_stage1
extends Node

var game


func send_key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	game.show_main_menu(true)
	await wait(4.0)
	send_key(KEY_DOWN)          # Difficulty: Normal
	await wait(1.8)
	send_key(KEY_RIGHT)         # Hard, and what it means
	await wait(5.0)
	send_key(KEY_LEFT)          # back to Normal
	await wait(4.0)
	send_key(KEY_DOWN)          # Settings
	await wait(1.2)
	send_key(KEY_ENTER)
	await wait(3.5)
	send_key(KEY_DOWN)          # Enemy engine sound: Whine
	await wait(3.0)
	for i in 4:                 # each engine, heard ahead and to the left
		send_key(KEY_RIGHT)
		await wait(3.6)
	send_key(KEY_DOWN)          # Speech
	await wait(1.5)
	send_key(KEY_DOWN)          # Keyboard keys
	await wait(1.5)
	send_key(KEY_ENTER)
	await wait(4.5)
	send_key(KEY_ESCAPE)
	await wait(2.5)
	send_key(KEY_ESCAPE)
	await wait(2.5)
	send_key(KEY_HOME)          # Play
	await wait(1.0)
	send_key(KEY_ENTER)
	var pilot = load("res://scripts/autopilot.gd").new()
	pilot.game = game
	pilot.mode = "robot"
	game.autopilot = pilot
	game.add_child(pilot)
	await wait(40.0)
	print("SPEECH_LOG: ", " | ".join(Speech.said))
	get_tree().quit()
