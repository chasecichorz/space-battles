## Distance cues: pink noise straight ahead at 15, 40, 100, 200 and 350 m,
## first with Godot's own dulling of far sounds ("godot"), then with Steam
## Audio's air absorption ("air"), which the game uses.
## Run in the private sound rig: record-run.sh OUT.wav --test=distance_test
extends Node

var game
const DISTANCES := [15, 40, 100, 200, 350]


func mark(what: String) -> void:
	print("MARK: t=%.3f %s" % [game.clock, what])


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var sfx: Sfx = game.sfx
	sfx.streams["test_noise"] = load("res://tests/pink_noise.ogg")
	await get_tree().create_timer(1.0).timeout
	for cond in ["godot", "air"]:
		sfx.air_absorption = cond == "air"
		var src := sfx.make_3d()
		game.ship.add_child(src)
		for d in DISTANCES:
			src.position = Vector3(0, 0, -d)
			await get_tree().create_timer(0.1).timeout
			mark("start %s %d" % [cond, d])
			sfx.play_on(src, "test_noise", true, 0.0)
			await get_tree().create_timer(1.6).timeout
			src.stop()
			mark("stop %s %d" % [cond, d])
			await get_tree().create_timer(0.4).timeout
		src.stop()  # never freed: see Sfx.borrow_3d
	sfx.air_absorption = true
	mark("done")
	get_tree().quit()
