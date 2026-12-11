## A demo for listening: endless waves from wave 3 (a fighter and a drone
## swarm, then a gunship with a fighter...), in an asteroid field, flown by
## the robot pilot with missiles, flares and dodging. About 85 seconds.
## Run on a hidden display with speech: record-x11.sh OUT.wav --test=demo_stage3
extends Node

var game


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var pilot = load("res://scripts/autopilot.gd").new()
	pilot.game = game
	pilot.mode = "robot"
	game.autopilot = pilot
	game.add_child(pilot)
	game.start_game(10)
	game.wave = 2
	for i in 7:
		await get_tree().create_timer(12.0).timeout
		if game.state != "playing":
			break
		game.radar.sweep()
	print("SPEECH_LOG: ", " | ".join(Speech.said))
	get_tree().quit()
