## Asteroids, headless, on Normal.
## Run: godot --headless --path game -- --test=asteroid_test
## 1. A rock on your course: the warning starts in time, you hit it, it
##    hurts, you are pushed out of it.
## 2. A rock between you and an enemy: your laser hits rock, not the enemy.
## 3. An enemy behind a rock fires: the shot hits the rock, not you.
## 4. A missile flies into a rock and explodes.
## 5. Enemies steer round rocks: two fighters in a dense field for 60 s.
## 6. The field goes on: 60 s at full speed, the rocks come round again.
extends Node

var game
var fails := 0


func check(what: String, ok: bool) -> void:
	print("ROCKS: ", "PASS: " if ok else "FAIL: ", what)
	if not ok:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func fresh() -> void:
	game.start_game(0)
	game.auto_spawn = false
	game.spawn_timer = -1.0
	game.events_logged.clear()


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Settings.difficulty = "normal"
	# 1. Collision course.
	fresh()
	game.throttle = 1.0
	var r: Asteroid = game.add_asteroid(Vector3(0, 0, -200), 15.0)
	var t0: float = game.clock
	var warned_at := -1.0
	while game.events_logged.count("asteroid_collision") == 0 and game.clock - t0 < 10.0:
		await get_tree().physics_frame
		if warned_at < 0.0 and game.rock_warn.playing:
			warned_at = game.clock
	var hit_at: float = game.clock
	check("the warning started %.1f s before the crash" % (hit_at - warned_at), warned_at > 0.0 and hit_at - warned_at > 1.5)
	check("you hit the rock and lost shields (%d left)" % int(game.shields), game.events_logged.has("asteroid_collision") and game.shields < 80.0)
	await frames(2)
	check("pushed out of it", game.ship.global_position.distance_to(r.global_position) > r.radius + game.SHIP_RADIUS)
	# 2. A rock between you and an enemy.
	fresh()
	game.ship_frozen = true
	var e: Enemy = game.spawn_enemy(Vector3(0, 0, -1), 150.0, "fighter")
	e.hold_local = Vector3(0, 0, -150)
	game.add_asteroid(Vector3(0, 0, -70), 12.0)
	await frames(30)
	var h0: int = e.health
	game.fire_laser()
	await frames(40)
	check("the laser hits the rock, not the enemy", game.events_logged.has("hit") and e.health == h0)
	# 3. The enemy shoots back through the rock.
	var s0: float = game.shields
	game._on_enemy_fired(e, true)
	await frames(90)
	check("its shot hits the rock, not you", game.events_logged.has("bolt") and game.shields == s0)
	# 4. A missile into a rock.
	game.events_logged.clear()
	e.hold_local = Vector3(0, 0, -300)
	game._on_enemy_launched(e)
	await frames(120)
	check("a missile that meets a rock explodes on it", game.events_logged.has("missile_explode") and game.shields == s0)
	game.ship_frozen = false
	# 5. Enemies in a dense field.
	fresh()
	game.ship_frozen = true
	game.spawn_asteroids(16, 160.0)
	var a: Enemy = game.spawn_enemy(Vector3(1, 0, 0), 100.0, "fighter")
	var b: Enemy = game.spawn_enemy(Vector3(-1, 0, 0), 100.0, "fighter")
	for x in [a, b]:
		x.fire_timer = 9999.0
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	var inside := 0
	var samples := 0
	t0 = game.clock
	while game.clock - t0 < 60.0:
		await get_tree().physics_frame
		for x in [a, b]:
			samples += 1
			for rock in game.asteroids:
				if x.global_position.distance_to(rock.global_position) < rock.radius:
					inside += 1
	check("enemies keep out of rocks (inside one %.2f percent of the time)" % (100.0 * inside / samples), inside * 100.0 / samples < 1.0)
	game.ship_frozen = false
	# 6. The field goes on.
	fresh()
	game.spawn_asteroids(12)
	game.throttle = 1.0
	var pilot = load("res://scripts/autopilot.gd").new()
	pilot.game = game
	pilot.mode = "robot"
	game.autopilot = pilot
	game.add_child(pilot)
	var far := 0.0
	var crashes := 0
	t0 = game.clock
	while game.clock - t0 < 60.0:
		await get_tree().physics_frame
		for rock in game.asteroids:
			far = maxf(far, rock.global_position.distance_to(game.ship.global_position))
	crashes = game.events_logged.count("asteroid_collision")
	print("ROCKS: in 60 s the robot flew %d m, warnings %d, crashes %d" % [int(game.ship.global_position.length()), game.events_logged.count("rock_warning"), crashes])
	check("after 60 s at speed there are still %d rocks, none farther than %d m" % [game.asteroids.size(), int(far)], game.asteroids.size() == 12 and far < 560.0)
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	game.autopilot = null
	print("ROCKS RESULT: ", "PASS" if fails == 0 else "FAIL")
	get_tree().quit(0 if fails == 0 else 1)
