## Your own ship. Recorded in the private sound rig:
##   record-run.sh OUT.wav --test=cockpit_test
## 1. A hit on the hull from the left, right, front and behind, alone.
## 2. A hard turn held for 4 s: the hull creaks. Then 3 s straight: none.
## 3. Shields: the alarm below 30 (higher below 15), the charging hum
##    (rising with the shield level), the chime when full.
## 4. One laser shot dry (Game bus) and in the cockpit (Cockpit bus),
##    for the reverb tail.
## Checks of state are printed as COCKPIT: PASS/FAIL lines; the recording
## is measured by tests/analyse_cockpit.py.
extends Node

var game
var fails := 0


func mark(what: String) -> void:
	print("MARK: t=%.3f %s" % [game.clock, what])


func check(what: String, ok: bool) -> void:
	print("COCKPIT: ", "PASS: " if ok else "FAIL: ", what)
	if not ok:
		fails += 1


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	game.state = "test"
	for h in game.hull_srcs:
		game.sfx.keep_alive(h)
	await wait(1.0)
	# 1. Hits from four sides, in the ship's own frame.
	var sides := {"left": Vector3.LEFT, "right": Vector3.RIGHT, "front": Vector3.FORWARD, "behind": Vector3.BACK}
	for side in sides:
		mark("start hit " + side)
		game.hull_sound("hit_player_1", game.ship.global_basis * sides[side], 2.0)
		await wait(1.5)
	# 2. Hard turn: the robot holds the stick hard right.
	var pilot = load("res://scripts/autopilot.gd").new()
	pilot.game = game
	pilot.mode = "hold"
	game.autopilot = pilot
	game.add_child(pilot)
	game.start_game(0)
	game.auto_spawn = false
	game.spawn_timer = -1.0
	await wait(1.0)
	var creaks_before := count_events("creak")
	mark("start hard turn")
	pilot.hold = {"pitch": 0.0, "yaw": 1.0, "throttle": 0.0, "fire": false}
	await wait(4.0)
	var creaks_turn := count_events("creak") - creaks_before
	pilot.hold = {"pitch": 0.0, "yaw": 0.0, "throttle": 0.0, "fire": false}
	mark("start straight")
	await wait(1.0)
	var c2 := count_events("creak")
	await wait(3.0)
	var creaks_straight := count_events("creak") - c2
	check("a hard turn held 4 s creaks the hull (%d creaks)" % creaks_turn, creaks_turn >= 1 and creaks_turn <= 3)
	check("flying straight: no creaks (%d)" % creaks_straight, creaks_straight == 0)
	# 3. Shields.
	game.shields = 25.0
	game.since_hit = 0.0
	await wait(0.3)
	check("shields 25: the alarm sounds", game.cockpit.alarm.playing and is_equal_approx(game.cockpit.alarm.pitch_scale, 1.0))
	game.shields = 10.0
	await wait(0.3)
	check("shields 10: the alarm is higher and faster", game.cockpit.alarm.pitch_scale > 1.1)
	game.shields = 40.0
	await wait(0.3)
	check("shields 40: the alarm stops", not game.cockpit.alarm.playing)
	check("just hit: no charging hum yet", not game.cockpit.charge.playing)
	game.shields = 50.0
	game.since_hit = 10.0
	await wait(0.8)
	var p1: float = game.cockpit.charge.pitch_scale
	check("recharging: the charging hum plays", game.cockpit.charge.playing)
	mark("start charging")
	await wait(1.0)
	game.shields = 90.0
	await wait(0.5)
	var p2: float = game.cockpit.charge.pitch_scale
	check("its pitch rises with the shields (%.2f to %.2f)" % [p1, p2], p2 > p1 + 0.1)
	game.shields = 99.9
	await wait(1.0)
	check("full: the hum stops", not game.cockpit.charge.playing)
	game.state = "test"
	game._ship_sounds(false)
	game.ambience.stop()
	game.autopilot = null
	await wait(1.5)
	# 4. Reverb: the same shot on the Game bus, then on the Cockpit bus.
	for bus in ["Game", "Cockpit"]:
		game.gun.bus = bus
		mark("start shot " + bus)
		game.sfx.play_flat(game.gun, "laser_player_1", false, -8.0)
		await wait(1.2)
	game.gun.bus = "Cockpit"
	mark("done")
	print("COCKPIT RESULT: ", "PASS" if fails == 0 else "FAIL")
	get_tree().quit(0 if fails == 0 else 1)


var _events := []
func count_events(what: String) -> int:
	return game.events_logged.count(what)
