## The radar sweep: four fighters held still around you (ahead 40 m, right
## 80 m, behind 60 m, left 250 m), their engines silent, then one sweep.
## tests/analyse_radar.py measures where each tone is heard and its pitch.
## Also prints the spoken version.
## Run in the private sound rig: record-run.sh OUT.wav --test=radar_test
extends Node

var game
const LAYOUT := [Vector3(0, 0, -40), Vector3(80, 0, 0), Vector3(0, 0, 60), Vector3(-250, 0, 0)]


func mark(what: String) -> void:
	print("MARK: t=%.3f %s" % [game.clock, what])


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	game.state = "test"
	for l in LAYOUT:
		var e: Enemy = game.spawn_enemy(l.normalized(), l.length())
		e.hold_local = l
		e.engine.stop()
	# Let the arrival sounds die away (they last about 4 s).
	await get_tree().create_timer(7.0).timeout
	for e in game.enemies:
		e.engine.stop()
	mark("start sweep")
	game.radar.sweep()
	await get_tree().create_timer(2.0).timeout
	mark("done")
	print("SAY: ", game.describe_enemies())
	for s in game.radar.last_sweep:
		print("SWEEP: %s at %s pitch %.2f%s" % [s["kind"], s["local"], s["pitch"], " twice" if s["behind"] else ""])
	get_tree().quit()
