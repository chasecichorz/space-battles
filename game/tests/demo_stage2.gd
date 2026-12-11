## A demo for listening: two fighters, the robot pilot, radar sweeps (the
## first spoken too), hard turns that creak the hull, hits, the shield
## alarm and the charging hum. About 80 seconds.
## Run on a hidden display with speech: record-x11.sh OUT.wav --test=demo_stage2
extends Node

var game


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var pilot = load("res://scripts/autopilot.gd").new()
	pilot.game = game
	pilot.mode = "robot"
	game.autopilot = pilot
	game.add_child(pilot)
	game.start_game(0)
	game.auto_spawn = false
	game.spawn_timer = -1.0
	await wait(2.0)
	game.spawn_enemy(Vector3(-1, 0.2, -0.3), 120.0)
	game.spawn_enemy(Vector3(0.6, -0.2, 1), 220.0)
	await wait(4.0)
	Settings.radar_words_after_sweep = true
	game.radar.sweep()
	await wait(6.0)
	Settings.radar_words_after_sweep = false
	for i in 7:
		game.radar.sweep()
		await wait(9.0)
		if game.living_enemies().size() < 2:
			game.spawn_enemy(Vector3(game.rng.randf_range(-1, 1), 0, game.rng.randf_range(-1, 1)), 180.0)
	print("SPEECH_LOG: ", " | ".join(Speech.said))
	get_tree().quit()
