## Missile sounds, recorded in the private sound rig:
##   record-run.sh OUT.wav --test=missile_sound_test
## 1. The seeker: an enemy held ahead, its tone for 2.2 s (it rises, then
##    the steady locked tone).
## 2. A missile from the left, then one from the right, at a ship that
##    holds still: the warning beeps and the missile itself.
## tests/analyse_missiles.py measures it.
extends Node

var game


func mark(what: String) -> void:
	print("MARK: t=%.3f %s" % [game.clock, what])


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Settings.difficulty = "normal"
	game.start_game(0)
	game.auto_spawn = false
	game.spawn_timer = -1.0
	game.ship_frozen = true
	game._ship_sounds(false)
	game.ambience.stop()
	game.state = "playing"
	await wait(1.0)
	mark("start sync")
	game.sfx.play_flat(game.ui_snd, "aim_pip", false, 0.0)
	await wait(1.0)
	var e: Enemy = game.spawn_enemy(Vector3(0, 0, -1), 150.0, "fighter")
	e.hold_local = Vector3(0, 0, -150)
	e.engine.volume_db = -80.0
	e.fire_timer = 9999.0
	e.hold_local = Vector3(0, 300, -150)  # out of the seeker's view
	await wait(4.5)  # the arrival sound fades
	mark("start seeker")
	e.hold_local = Vector3(0, 0, -150)
	await wait(2.2)
	mark("stop seeker")
	e.hold_local = Vector3(0, 300, -150)
	await wait(0.5)
	game.enemies.erase(e)
	e.queue_free()
	await wait(1.0)
	for side in ["left", "right"]:
		var g: Enemy = game.spawn_enemy(Vector3(-1 if side == "left" else 1, 0, 0), 320.0, "gunship")
		g.hold_local = Vector3(-320 if side == "left" else 320, 0, 0)
		g.engine.volume_db = -80.0
		g.fire_timer = 9999.0
		g.missile_cd = 9999.0
		await wait(4.5)
		mark("start missile " + side)
		game._on_enemy_launched(g)
		while game.missiles.size() > 0:
			await get_tree().physics_frame
		mark("stop missile " + side)
		game.shields = 100.0
		game.enemies.erase(g)
		g.queue_free()
		await wait(2.0)
	mark("done")
	get_tree().quit()
