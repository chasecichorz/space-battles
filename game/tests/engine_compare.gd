## Plays each enemy engine choice (and the gunship and drone engines) for
## two seconds at six places 30 m away: left, right, front, behind, above,
## below. tests/analyse_places.py measures the recording.
## Run in the private sound rig: record-run.sh OUT.wav --test=engine_compare
extends Node

var game
const PLACES := {
	"left": Vector3(-1, 0, 0), "right": Vector3(1, 0, 0), "front": Vector3(0, 0, -1),
	"behind": Vector3(0, 0, 1), "above": Vector3(0, 1, 0), "below": Vector3(0, -1, 0),
}


func mark(what: String) -> void:
	print("MARK: t=%.3f %s" % [game.clock, what])


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var sfx: Sfx = game.sfx
	await get_tree().create_timer(1.0).timeout
	var src := sfx.make_3d()
	game.ship.add_child(src)
	var names := []
	for e in Settings.ENGINES:
		names.append("enemy_engine_" + e)
	names += ["gunship_engine", "drone_engine"]
	for n in names:
		for place in PLACES:
			src.position = PLACES[place] * 30.0
			await get_tree().create_timer(0.05).timeout
			mark("start %s %s" % [n, place])
			sfx.play_on(src, n, true, 0.0)
			await get_tree().create_timer(2.0).timeout
			src.stop()
			mark("stop %s %s" % [n, place])
			await get_tree().create_timer(0.5).timeout
	mark("done")
	get_tree().quit()
