## Scripted flights for testing, started from the command line:
##   -- --autopilot   the measured test: sounds placed around you, then a
##                    fight with hits, an explosion and damage.
##   -- --demo=45     a typical fight, flown by a simple robot pilot.
## Every step is printed as "MARK: t=<seconds> <name>" on the game clock.
extends Node

var game
var mode := ""
var _pitch := 0.0
var _yaw := 0.0
var _throttle := 0.0
var _fire := false
var _robot := false
var _rng := RandomNumberGenerator.new()


## In mode "hold": the controls given here, held.
var hold := {"pitch": 0.0, "yaw": 0.0, "throttle": 0.0, "fire": false}


var _boost := false
## What the robot may use (tests switch these off to compare).
var use_missiles := true
var use_flares := true
var use_dodge := true
var _flare_cd := 0.0


func controls() -> Dictionary:
	if mode == "hold":
		return hold
	if _robot:
		_fly_robot()
	return {"pitch": _pitch, "yaw": _yaw, "throttle": _throttle, "fire": _fire, "boost": _boost}


func mark(what: String) -> void:
	print("MARK: t=%.3f %s" % [game.clock, what])


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, true).timeout


func _ready() -> void:
	_rng.seed = 777
	if mode == "hold":
		pass
	elif mode == "robot":
		_robot = true
	elif mode.begins_with("--autopilot-flow"):
		_flow.call_deferred()
	elif mode.begins_with("--autopilot-flyby"):
		_flyby.call_deferred()
	elif mode.begins_with("--demo"):
		var secs := 45.0
		if "=" in mode:
			secs = float(mode.split("=")[1])
		_demo.call_deferred(secs)
	else:
		_measured.call_deferred()


const PLACES := {
	"left": Vector3(-1, 0, 0),
	"right": Vector3(1, 0, 0),
	"front": Vector3(0, 0, -1),
	"behind": Vector3(0, 0, 1),
	"above": Vector3(0, 1, 0),
	"below": Vector3(0, -1, 0),
}


func _measured() -> void:
	var sfx: Sfx = game.sfx
	game.state = "test"
	await wait(1.0)
	# Part A: a steady test noise, then part B: the enemy's own engine,
	# each placed 30 metres away in six directions, with silence between.
	var src := sfx.make_3d()
	game.ship.add_child(src)
	var noise: AudioStream = load("res://tests/pink_noise.ogg")
	sfx.streams["test_noise"] = noise
	for part in ["noise", "engine"]:
		for place in PLACES:
			src.position = PLACES[place] * 30.0
			await wait(0.05)
			mark("start %s %s" % [part, place])
			sfx.play_on(src, "test_noise" if part == "noise" else "enemy_engine_" + Settings.enemy_engine, true, 0.0)
			await wait(2.0)
			src.stop()
			mark("stop %s %s" % [part, place])
			await wait(0.7)
	src.stop()  # Steam Audio sources are never freed (see Sfx.borrow_3d)
	# Part C: a fight. The enemy sits in front, 40 metres away, and we fire.
	game.muted_ambience = false
	game.start_game(0)
	game.auto_spawn = false
	game.state = "playing"
	await wait(0.5)
	var e: Enemy = game.spawn_enemy(Vector3(0, 0, -1), 40.0)
	e.hold_local = Vector3(0, 0, -40)
	mark("fight enemy_front")
	await wait(3.0)
	for i in 3:
		mark("fire %d" % i)
		_fire = true
		await wait(0.1)
		_fire = false
		await wait(1.0)
	await wait(4.0)
	# Part D: an enemy behind you on the left shoots: two hits, one miss.
	var e2: Enemy = game.spawn_enemy(Vector3(-1, 0, 1), 50.0)
	e2.hold_local = Vector3(-35, 0, 35)
	e2.ai = false
	await wait(3.0)
	for hit in [true, true, false]:
		mark("enemy_fire hit=%s" % hit)
		game.fire_bolt(e2.global_position, game.ship.global_position if hit else game.ship.global_transform * Vector3(6, 2, 0), hit)
		await wait(2.0)
	await wait(1.0)
	mark("done")
	print("SPEECH_LOG: ", " | ".join(Speech.said))
	get_tree().quit()


# ---------------------------------------------------------------- demo

func _demo(secs: float) -> void:
	game.start_game(0)
	_robot = true
	_throttle = 0.0
	mark("demo start")
	await wait(secs)
	mark("demo end")
	print("SPEECH_LOG: ", " | ".join(Speech.said))
	get_tree().quit()


## A simple pilot: turns towards the enemy a little late, fires when locked,
## and speeds up now and then. It also fires missiles when the seeker is
## locked, drops a flare when a missile comes close, turns hard and boosts
## to dodge, and pulls up when a rock is ahead.
func _fly_robot() -> void:
	_fire = false
	_boost = false
	_flare_cd -= 1.0 / 60.0
	if game.state != "playing":
		_pitch = 0.0
		_yaw = 0.0
		return
	# A missile coming: flare at 300 m, hard turn and boost inside 150 m.
	var threat: Missile = null
	var td := 99999.0
	for m in game.missiles:
		if is_instance_valid(m) and m.alive and m.side == "enemy" and m.target == game.ship:
			var d: float = m.global_position.distance_to(game.ship.global_position)
			if d < td:
				td = d
				threat = m
	if threat != null:
		if use_flares and td < 300.0 and _flare_cd <= 0.0 and game.flares_left > 0:
			game.drop_flare()
			_flare_cd = 2.5
		var closing: float = (threat.vel - game.ship.get_meta("velocity", Vector3.ZERO)).dot((game.ship.global_position - threat.global_position).normalized())
		if use_dodge and closing > 1.0 and td / closing < 1.3:
			var l: Vector3 = game._local(threat.global_position)
			# Turn across its path: away from the side it comes from.
			_yaw = -signf(l.x) if absf(l.x) > 1.0 else 1.0
			_pitch = 0.6
			_boost = true
			_throttle = 1.0
			return
	if game.rock_warn.playing:
		_pitch = 1.0
		_throttle = -0.5
		return
	var e: Enemy = game.enemy
	if e == null or not e.alive:
		_pitch = lerpf(_pitch, 0.0, 0.05)
		_yaw = lerpf(_yaw, 0.0, 0.05)
		return
	var l: Vector3 = game._local(e.global_position)
	var want_yaw := clampf(atan2(l.x, -l.z) * 1.6, -1.0, 1.0)
	var want_pitch := clampf(atan2(l.y, Vector2(l.x, l.z).length()) * 1.6, -1.0, 1.0)
	_yaw = lerpf(_yaw, want_yaw, 0.03)
	_pitch = lerpf(_pitch, want_pitch, 0.03)
	_throttle = 0.3 if game.throttle < 0.6 else -0.3
	_fire = game.locked and _rng.randf() < 0.15
	if use_missiles and game.missile_locked and (e.kind != "drone" or game.living_enemies().size() > 2) and _rng.randf() < 0.05:
		game.fire_missile()


## Only one missed shot flying past, nothing else: for checking the fly-by.
func _flyby() -> void:
	game.state = "playing"
	game.auto_spawn = false
	await wait(1.0)
	mark("start noise left")
	var start: Vector3 = game.ship.global_transform * Vector3(-35, 0, 35)
	game.fire_bolt(start, game.ship.global_transform * Vector3(6, 2, 0), false)
	for i in 12:
		if not game.bolts.is_empty():
			print("BOLT: t=%.2f local=%s" % [game.clock, game._local(game.bolts[0]["pos"])])
		await wait(0.1)
	await wait(1.0)
	get_tree().quit()


## Pause, help, status lines, game over and flying again, without sound checks.
func _flow() -> void:
	var ok := true
	game.start_game()
	await wait(3.5)
	ok = ok and game.enemy != null
	print("FLOW: enemy came: ", game.enemy != null)
	game.toggle_pause()
	ok = ok and game.state == "paused"
	await wait(0.5)
	game.toggle_pause()
	ok = ok and game.state == "playing"
	print("FLOW: pause and go on: ", game.state == "playing")
	Speech.say(game.describe_enemy())
	Speech.say(Controls.flying_help())
	for i in 8:
		game.player_hit(Vector3.LEFT)
		await wait(0.2)
	ok = ok and game.state == "over"
	print("FLOW: game over: ", game.state == "over")
	await wait(3.0)
	game.start_game()
	await wait(3.5)
	ok = ok and game.state == "playing" and game.shields == 100.0 and game.enemy != null
	print("FLOW: flying again: ", game.state == "playing")
	print("FLOW RESULT: ", "PASS" if ok else "FAIL")
	print("SPEECH_LOG: ", " | ".join(Speech.said))
	get_tree().quit(0 if ok else 1)
