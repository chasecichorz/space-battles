## How long the robot pilot needs to shoot down one fighter, and how much
## shield it loses, on each difficulty. Runs at four times speed.
## Run: godot --headless --path game -- --test=difficulty_test
extends Node

var game
const TRIALS := 8
const CAP := 90.0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	var pilot = load("res://scripts/autopilot.gd").new()
	pilot.game = game
	pilot.mode = "robot"
	pilot.use_missiles = false  # lasers only, to compare with test flight one
	game.autopilot = pilot
	game.add_child(pilot)
	var medians := {}
	for diff in Settings.DIFFICULTIES:
		Settings.difficulty = diff
		var times := []
		var lost := []
		for trial in TRIALS:
			game.rng.seed = 5000 + trial
			game.start_game(0)
			game.auto_spawn = false
			game.spawn_timer = -1.0
			game.score = trial * 13  # a different enemy each trial
			var dir := Vector3(game.rng.randf_range(-1, 1), game.rng.randf_range(-0.5, 0.5), game.rng.randf_range(-1, 1))
			var e: Enemy = game.spawn_enemy(dir, 90.0)
			var t0: float = game.clock
			var hits := 0
			while e.alive and game.state == "playing" and game.clock - t0 < CAP:
				await get_tree().physics_frame
			var t: float = game.clock - t0
			var outcome := "killed" if not e.alive else ("ship lost" if game.state != "playing" else "time up")
			times.append(t if not e.alive else CAP)
			lost.append(100.0 - game.shields)
			print("DIFF: %s trial %d: %s after %.1f s, shields lost %d" % [diff, trial, outcome, t, int(100.0 - game.shields)])
		times.sort()
		lost.sort()
		var med: float = (times[TRIALS / 2 - 1] + times[TRIALS / 2]) / 2.0
		medians[diff] = med
		print("DIFFICULTY: %s median time to kill %.1f s, median shields lost %d" % [diff, med, int((lost[TRIALS / 2 - 1] + lost[TRIALS / 2]) / 2.0)])
	var ok: bool = medians["easy"] < medians["normal"] and medians["normal"] < medians["hard"] and medians["normal"] >= 15.0
	print("DIFFICULTY RESULT: ", "PASS" if ok else "FAIL")
	Engine.time_scale = 1.0
	get_tree().quit(0 if ok else 1)
