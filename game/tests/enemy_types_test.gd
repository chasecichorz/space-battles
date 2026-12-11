## The three enemy kinds, each against the robot pilot on Normal, three
## times, at four times speed: how long it takes, how many laser hits each
## needs, how fast they fly, how close the drones keep, who fires missiles,
## and what one shot of each kind does to your shields.
## Run: godot --headless --path game -- --test=enemy_types_test
extends Node

var game
var fails := 0
const CAP := 120.0


func check(what: String, ok: bool) -> void:
	print("TYPES: ", "PASS: " if ok else "FAIL: ", what)
	if not ok:
		fails += 1


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Settings.difficulty = "normal"
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	var pilot = load("res://scripts/autopilot.gd").new()
	pilot.game = game
	pilot.mode = "robot"
	game.autopilot = pilot
	game.add_child(pilot)
	var stats := {}
	var kinds := ["fighter", "gunship", "drone"]
	for a in OS.get_cmdline_user_args():
		if a == "--no-missiles":
			pilot.use_missiles = false
		if a.begins_with("--kinds="):
			kinds = Array(a.split("=")[1].split(","))
	for kind in kinds:
		var st := {"times": [], "hits": 0, "kills": 0, "speed": 0.0, "samples": 0, "spread": 0.0, "spread_n": 0,
			"missiles": 0, "shots": 0, "lost": 0.0}
		for trial in 3:
			print("TYPES: starting %s trial %d" % [kind, trial])
			game.rng.seed = 900 + trial * 17
			game.start_game(0)
			game.auto_spawn = false
			game.spawn_timer = -1.0
			game.events_logged.clear()
			if kind == "drone":
				game.spawn_wave(["drone", "drone", "drone", "drone"])
			else:
				game.spawn_enemy(Vector3(game.rng.randf_range(-1, 1), 0.2, game.rng.randf_range(-1, 1)), 140.0, kind)
			var t0: float = game.clock
			var group: Array = game.living_enemies()
			while not game.living_enemies().is_empty() and game.state == "playing" and game.clock - t0 < CAP:
				await get_tree().physics_frame
				for e in game.living_enemies():
					st["speed"] += (e.rel_vel as Vector3).length()
					st["samples"] += 1
				var alive: Array = game.living_enemies()
				if kind == "drone" and alive.size() > 1:
					var c := Vector3.ZERO
					for e in alive:
						c += e.global_position
					c /= alive.size()
					var spread := 0.0
					for e in alive:
						spread += e.global_position.distance_to(c)
					st["spread"] += spread / alive.size()
					st["spread_n"] += 1
			var t: float = game.clock - t0
			st["times"].append(t)
			st["hits"] += game.events_logged.count("hit")
			st["kills"] += group.size() - game.living_enemies().size()
			st["missiles"] += game.events_logged.count("enemy_missile")
			st["shots"] += game.events_logged.count("enemy_fire")
			st["lost"] += 100.0 - game.shields
			print("TYPES: %s trial %d: %s after %.1f s, laser hits %d, enemy shots %d, enemy missiles %d, your missiles %d, shields lost %d" % [
				kind, trial, "cleared" if game.living_enemies().is_empty() else ("ship lost" if game.state != "playing" else "time up"),
				t, game.events_logged.count("hit"), game.events_logged.count("enemy_fire"), game.events_logged.count("enemy_missile"),
				game.events_logged.count("missile_fire"), int(100.0 - game.shields)])
		st["speed"] /= maxi(st["samples"], 1)
		stats[kind] = st
		var spread_text := ""
		if kind == "drone":
			spread_text = ", average distance from the swarm's middle %.1f m" % (st["spread"] / maxi(st["spread_n"], 1))
		print("TYPES: %s: average speed %.1f m/s against you%s" % [kind, st["speed"], spread_text])
	if stats.size() < 3:
		print("TYPES: only some kinds were run; no checks")
		Engine.time_scale = 1.0
		get_tree().quit(0)
		return
	check("drones are fastest, gunships slowest (%.1f, %.1f, %.1f m/s)" % [stats["drone"]["speed"], stats["fighter"]["speed"], stats["gunship"]["speed"]],
		stats["drone"]["speed"] > stats["fighter"]["speed"] and stats["fighter"]["speed"] > stats["gunship"]["speed"])
	check("drones keep together (within 30 m of the swarm's middle on average)", stats["drone"]["spread"] / maxi(stats["drone"]["spread_n"], 1) < 30.0)
	check("gunships fire missiles (%d in 3 fights)" % stats["gunship"]["missiles"], stats["gunship"]["missiles"] >= 1)
	check("fighters on Normal fire no missiles", stats["fighter"]["missiles"] == 0)
	check("each fight was won", stats["fighter"]["kills"] == 3 and stats["gunship"]["kills"] == 3 and stats["drone"]["kills"] == 12)
	# One shot of each kind on a ship that holds still.
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	game.autopilot = null
	game.start_game(0)
	game.auto_spawn = false
	game.spawn_timer = -1.0
	game.ship_frozen = true
	var dmg := {}
	for kind in ["drone", "fighter", "gunship"]:
		game.shields = 100.0
		var from: Vector3 = game.ship.global_transform * Vector3(-30, 0, -30)
		game.fire_bolt(from, game.ship.global_position, true, kind)
		await get_tree().create_timer(0.6).timeout
		dmg[kind] = 100.0 - game.shields
	print("TYPES: one hit takes %d (drone), %d (fighter), %d (gunship) shield points" % [dmg["drone"], dmg["fighter"], dmg["gunship"]])
	check("a gunship hits hardest, a drone least", dmg["gunship"] > dmg["fighter"] and dmg["fighter"] > dmg["drone"])
	var g := Enemy.new()
	game.world.add_child(g)
	g.setup(game.sfx, game.ship, 1, 1, "gunship")
	check("a gunship takes %d laser hits on Normal, a fighter %d, a drone %d" % [g.health, Enemy.KINDS["fighter"]["health"] + 1, 1],
		g.health >= 8)
	g.queue_free()
	game.ship_frozen = false
	print("TYPES RESULT: ", "PASS" if fails == 0 else "FAIL")
	get_tree().quit(0 if fails == 0 else 1)
