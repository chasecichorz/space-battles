## Asteroids block sound. Pink noise 80 m ahead, as the game does it:
##   clear: nothing between
##   rock: an asteroid (radius 15 m) 40 m ahead, right between
##   moved: the asteroid moved 60 m aside (its shape moves with it)
##   back: moved back between again
## tests/analyse_occlusion.py measures how much quieter and duller it is.
## Run in the private sound rig: record-run.sh OUT.wav --test=occlusion_test
extends Node

var game


func mark(what: String) -> void:
	print("MARK: t=%.3f %s" % [game.clock, what])


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var sfx: Sfx = game.sfx
	game.ship_frozen = true
	sfx.streams["test_noise"] = load("res://tests/pink_noise.ogg")
	if "--no-occlusion" in OS.get_cmdline_user_args():
		sfx.occlusion = false
	var src := sfx.make_3d()
	game.world.add_child(src)
	src.global_position = Vector3(0, 0, -80)
	print("OCCLUSION: player transmission_type=", src.get("transmission_type"), " occlusion=", src.get("occlusion"))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tt="):
			src.set("transmission_type", int(a.split("=")[1]))
			print("OCCLUSION: transmission_type now ", src.get("transmission_type"))
		if a == "--godot-filter":
			src.attenuation_filter_cutoff_hz = 1000.0
			src.attenuation_filter_db = -40.0
	# The game's own way: the source can be blocked (Steam Audio's
	# occlusion makes it quieter, the game's line of sight check duller).
	game.register_occludable(src)
	var rock := Asteroid.new()
	game.world.add_child(rock)
	rock.setup(sfx, 15.0)
	rock.place(Vector3(60, 0, -40))
	game.asteroids.append(rock)
	rock.rumble_db = -80.0  # only the test sound is measured
	game.state = "test"
	print("OCCLUSION: steam audio geometry: ", rock.geometry != null)
	await get_tree().create_timer(1.0).timeout
	for step in ["clear", "rock", "moved", "back"]:
		match step:
			"rock", "back":
				rock.place(Vector3(0, 0, -40))
			"moved":
				rock.place(Vector3(60, 0, -40))
		await get_tree().create_timer(0.3).timeout
		mark("start " + step)
		sfx.play_on(src, "test_noise", true, 0.0)
		await get_tree().create_timer(1.0).timeout
		print("OCCLUSION: %s: bus %s, blocked %s" % [step, src.bus, game.line_blocked(game.ship.global_position, src.global_position)])
		await get_tree().create_timer(1.0).timeout
		src.stop()
		mark("stop " + step)
		await get_tree().create_timer(0.5).timeout
	mark("done")
	get_tree().quit()
