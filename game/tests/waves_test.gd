## Endless waves, headless: each wave comes after the last is cleared,
## grows, mixes the kinds, and is announced.
## Run: godot --headless --path game -- --test=waves_test
extends Node

var game
var fails := 0


func check(what: String, ok: bool) -> void:
	print("WAVES: ", "PASS: " if ok else "FAIL: ", what)
	if not ok:
		fails += 1


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	game.start_game(0)
	var sizes := []
	var most_at_once := 0
	for w in range(1, 9):
		var t0: float = game.clock
		while game.wave < w and game.clock - t0 < 20.0:
			await get_tree().physics_frame
		await get_tree().physics_frame
		var alive: Array = game.living_enemies()
		most_at_once = maxi(most_at_once, alive.size())
		var kinds := []
		for e in alive:
			kinds.append(e.kind)
		sizes.append(alive.size())
		print("WAVES: wave %d: %s (said: %s)" % [w, ", ".join(kinds), Speech.said[-1]])
		check("wave %d is announced" % w, Speech.said[-1].begins_with("Wave %d:" % w))
		# Clear it.
		for e in alive:
			e.take_hit(999)
			game._enemy_destroyed(e)
		game.shields = 100.0
	check("waves grow: %s" % str(sizes), sizes[7] > sizes[0] and sizes[4] >= 3)
	check("several enemies at once (up to %d)" % most_at_once, most_at_once >= 4)
	check("all three kinds come by wave 4", Game.endless_wave(3).has("drone") and Game.endless_wave(4).has("gunship"))
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	print("WAVES RESULT: ", "PASS" if fails == 0 else "FAIL")
	get_tree().quit(0 if fails == 0 else 1)
