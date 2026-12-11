## Missiles and flares, on Normal, headless.
## Run: godot --headless --path game -- --test=missile_test
## 1. Your lock: an enemy held ahead; the seeker tone starts and rises; the
##    lock comes after the lock time; a missile fired then hits.
## 2. No lock, no missiles: a buzz, nothing fired.
## 3. An enemy missile against a ship that does nothing: it hits.
## 4. Dodging: ten missiles from behind against the robot that turns hard
##    and boosts, ten against one that flies straight.
## 5. Flares: twenty missiles, a flare dropped at 250 m each time.
extends Node

var game
var fails := 0


func check(what: String, ok: bool) -> void:
	print("MISSILE: ", "PASS: " if ok else "FAIL: ", what)
	if not ok:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	_run.call_deferred()


func fresh() -> void:
	game.start_game(0)
	game.auto_spawn = false
	game.spawn_timer = -1.0
	game.events_logged.clear()


func _run() -> void:
	Settings.difficulty = "normal"
	# 1. Lock and fire.
	fresh()
	game.ship_frozen = true
	var e: Enemy = game.spawn_enemy(Vector3(0, 0, -1), 150.0, "fighter")
	e.hold_local = Vector3(0, 0, -150)
	await frames(15)
	var p1: float = game.seeker.pitch_scale
	check("the seeker tone starts within a quarter second", game.seeker.playing)
	await frames(45)
	var p2: float = game.seeker.pitch_scale
	check("the seeker rises as the lock firms (%.2f to %.2f)" % [p1, p2], p2 > p1 + 0.2)
	check("not locked yet after one second", not game.missile_locked)
	await frames(40)
	check("locked after 1.5 s (Normal), with the steady tone", game.missile_locked and game.locked_tone.playing and not game.seeker.playing)
	game.fire_missile()
	check("a missile is fired, three left", game.missiles_left == 3 and game.events_logged.has("missile_fire"))
	var t0: float = game.clock
	while game.events_logged.count("missile_explode") == 0 and game.clock - t0 < 5.0:
		await get_tree().physics_frame
	check("it hits the enemy (after %.1f s)" % (game.clock - t0), game.events_logged.count("missile_explode") == 1 and e.health < 4)
	# 2. No lock; no missiles left.
	e.hold_local = Vector3(100, 0, -100)
	await frames(60)
	game.events_logged.clear()
	game.fire_missile()
	check("enemy 45 degrees off: no lock, nothing fired", game.missiles_left == 3 and game.events_logged.has("missile"))
	game.missiles_left = 0
	game.fire_missile()
	check("no missiles left: said so", Speech.said[-1] == "No missiles")
	game.ship_frozen = false

	# 3. An enemy missile against a ship that does nothing.
	fresh()
	game.ship_frozen = true
	var g: Enemy = game.spawn_enemy(Vector3(-1, 0, 0), 300.0, "gunship")
	g.hold_local = Vector3(-300, 0, 0)
	await frames(10)
	game._on_enemy_launched(g)
	await frames(30)
	check("the incoming warning beeps from the left (%s)" % game.missile_warn.position, game.missile_warn.playing and game.missile_warn.position.x < -2.0)
	check("and it was said: %s" % Speech.said[-1], Speech.said[-1].begins_with("Missile, left"))
	t0 = game.clock
	var s0: float = game.shields
	while game.missiles.size() > 0 and game.clock - t0 < 8.0:
		await get_tree().physics_frame
	check("it hits a ship that does nothing (%d shield points)" % int(s0 - game.shields), s0 - game.shields > 20.0)
	game.ship_frozen = false

	# 4. Dodging, at twice speed.
	Engine.physics_ticks_per_second = 120
	Engine.time_scale = 2.0
	var pilot = load("res://scripts/autopilot.gd").new()
	pilot.game = game
	pilot.mode = "robot"
	pilot.use_flares = false
	pilot.use_missiles = false
	game.autopilot = pilot
	game.add_child(pilot)
	var hits := {}
	for dodge in [false, true]:
		pilot.use_dodge = dodge
		hits[dodge] = 0
		for trial in 10:
			fresh()
			game.rng.seed = 300 + trial
			game.throttle = 0.6
			var side := -1.0 if trial % 2 == 0 else 1.0
			var shooter: Enemy = game.spawn_enemy(Vector3(side, 0.1, 1.0), 300.0, "gunship")
			shooter.ai = false
			shooter.engine.stop()
			await frames(5)
			game._on_enemy_launched(shooter)
			shooter.queue_free()
			game.enemies.erase(shooter)
			var start_shields: float = game.shields
			t0 = game.clock
			var mm: Missile = game.missiles[0] if game.missiles.size() > 0 else null
			var near := 9999.0
			while game.missiles.size() > 0 and game.clock - t0 < 15.0:
				await get_tree().physics_frame
				if is_instance_valid(mm):
					near = minf(near, mm.closest)
			if game.shields < start_shields:
				hits[dodge] += 1
			print("MISSILE: trial %d, %s: closest %.1f m, %s" % [trial, "dodging" if dodge else "straight", near, "hit" if game.shields < start_shields else "missed"])
		print("MISSILE: %s: %d of 10 missiles hit" % ["turning hard and boosting" if dodge else "flying straight", hits[dodge]])
	check("dodging works: %d of 10 hit against %d of 10" % [hits[true], hits[false]], hits[true] <= hits[false] - 3)

	# 5. Flares.
	pilot.use_dodge = false
	pilot.use_flares = false
	var decoyed := 0
	for trial in 20:
		fresh()
		game.rng.seed = 700 + trial
		var shooter: Enemy = game.spawn_enemy(Vector3(0.5, 0, 1.0), 320.0, "gunship")
		shooter.ai = false
		await frames(5)
		game._on_enemy_launched(shooter)
		shooter.queue_free()
		game.enemies.erase(shooter)
		var m: Missile = game.missiles[0]
		while is_instance_valid(m) and m.alive and m.global_position.distance_to(game.ship.global_position) > 250.0:
			await get_tree().physics_frame
		game.drop_flare()
		var start_shields: float = game.shields
		t0 = game.clock
		while game.missiles.size() > 0 and game.clock - t0 < 15.0:
			await get_tree().physics_frame
		if game.events_logged.has("flare_decoy") and game.shields >= start_shields:
			decoyed += 1
	print("MISSILE: a flare drew away %d of 20 missiles (Normal: %d percent chance)" % [decoyed, int(Settings.level()["flare"] * 100)])
	check("flares work about as often as they should", decoyed >= 9 and decoyed <= 19)
	check("flares are counted: %d left of 3" % game.flares_left, game.flares_left == 2)
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	print("MISSILE RESULT: ", "PASS" if fails == 0 else "FAIL")
	get_tree().quit(0 if fails == 0 else 1)
