## Space Battles, test flight one: the game itself.
extends Node

const MAX_TURN := 70.0          # degrees a second
const TURN_ACCEL := 5.0
const TRACK_ANGLE := 18.0       # soft ticking inside this angle
const LOCK_MIN_ANGLE := 3.0
const SHIP_RADIUS := 7.0        # how close a shot must pass to hit
const LASER_SPEED := 350.0
const ENEMY_LASER_SPEED := 140.0
const FIRE_COOLDOWN := 0.22

var sfx: Sfx
var world: Node3D
var ship: Node3D
var camera: Camera3D
var label: Label
var autopilot: Node = null

var engine_low: AudioStreamPlayer
var engine_thrust: AudioStreamPlayer
var ambience: AudioStreamPlayer
var pip: AudioStreamPlayer
var lock_snd: AudioStreamPlayer
var gun: AudioStreamPlayer
var alarm: AudioStreamPlayer
var ui_snd: AudioStreamPlayer
var turn_src: AudioStreamPlayer3D
var bolt_players: Array = []
var bolts: Array = []
var bolt_next := 0
var pending_hits: Array = []

var state := "intro"            # intro, playing, paused, gameover
var enemy: Enemy = null
var level := 1
var score := 0
var shields := 100.0
var since_hit := 99.0
var throttle := 0.4
var turn_rate := Vector2.ZERO   # x = pitch, y = yaw, -1..1
var fire_cd := 0.0
var pip_timer := 0.0
var locked := false
var spawn_timer := -1.0
var rng := RandomNumberGenerator.new()
var status_line := ""
var clock := 0.0
var muted_ambience := false
var auto_spawn := true


func _ready() -> void:
	rng.seed = 12345
	Controls.install()
	_build_world()
	_build_ui()
	sfx = Sfx.new()
	add_child(sfx)
	sfx.setup(world)
	_build_sounds()
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--test-input"):
			state = "test"
			set_process_unhandled_input(false)
			var t = load("res://tests/input_test.gd").new()
			add_child(t)
			return
		if a.begins_with("--autopilot") or a.begins_with("--demo"):
			autopilot = load("res://scripts/autopilot.gd").new()
			autopilot.game = self
			autopilot.mode = a
			add_child(autopilot)
			return
	start_game()


func _build_world() -> void:
	world = Node3D.new()
	world.name = "World"
	add_child(world)
	if ClassDB.class_exists("SteamAudioConfig"):
		var cfg: Node = ClassDB.instantiate("SteamAudioConfig")
		# Scene type 0 is Steam Audio's own ray tracer. The default (Embree)
		# crashes with an empty scene, and open space needs no geometry.
		cfg.set("scene_type", 0)
		cfg.set("max_ambisonics_order", 3)
		world.add_child(cfg)
	ship = Node3D.new()
	ship.name = "Ship"
	world.add_child(ship)
	camera = Camera3D.new()
	camera.doppler_tracking = Camera3D.DOPPLER_TRACKING_PHYSICS_STEP
	camera.current = true
	ship.add_child(camera)
	if ClassDB.class_exists("SteamAudioListener"):
		camera.add_child(ClassDB.instantiate("SteamAudioListener"))


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	label = Label.new()
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 40)
	label.add_theme_color_override("font_color", Color.WHITE)
	layer.add_child(label)


func _build_sounds() -> void:
	engine_low = sfx.make_flat()
	engine_thrust = sfx.make_flat()
	ambience = sfx.make_flat()
	pip = sfx.make_flat()
	lock_snd = sfx.make_flat()
	gun = sfx.make_flat()
	alarm = sfx.make_flat()
	ui_snd = sfx.make_flat("UI")
	for p in [engine_low, engine_thrust, ambience, pip, lock_snd, gun, alarm, ui_snd]:
		add_child(p)
	gun.max_polyphony = 4
	pip.max_polyphony = 2
	turn_src = sfx.make_3d()
	turn_src.unit_size = 3.0
	ship.add_child(turn_src)
	for i in 4:
		var b := sfx.make_3d()
		b.unit_size = 6.0
		b.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
		world.add_child(b)
		bolt_players.append(b)


# ---------------------------------------------------------------- game flow

func start_game() -> void:
	state = "intro"
	level = 1
	score = 0
	shields = 100.0
	since_hit = 99.0
	throttle = 0.4
	locked = false
	bolts.clear()
	pending_hits.clear()
	if enemy:
		enemy.queue_free()
		enemy = null
	sfx.play_flat(ambience, "ambience_space", true, -14.0 if not muted_ambience else -80.0)
	sfx.play_flat(engine_low, "player_engine_low", true, -12.0)
	sfx.play_flat(engine_thrust, "player_engine_thrust", true, -30.0)
	sfx.play_on(turn_src, "turn_thrusters", true, -80.0)
	alarm.stop()
	Speech.say("Test flight one. Press F1 for help. Here comes the enemy.")
	set_status("Get ready")
	state = "playing"
	spawn_timer = 2.5


func spawn_enemy(local_dir := Vector3.ZERO, distance := 90.0) -> Enemy:
	enemy = Enemy.new()
	world.add_child(enemy)
	enemy.setup(sfx, ship, level, 1000 + level * 7 + score)
	enemy.fired.connect(_on_enemy_fired)
	if local_dir == Vector3.ZERO:
		local_dir = Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 0.6), rng.randf_range(-1, 1)).normalized()
	enemy.global_position = ship.global_transform * (local_dir.normalized() * distance)
	sfx.play_at("warp_in", enemy.global_position, 3.0)
	enemy.start_engine()
	set_status("Enemy " + str(level) + " is here")
	return enemy


func _physics_process(delta: float) -> void:
	clock += delta
	if state == "paused":
		return
	var c := read_controls()
	_fly(delta, c)
	_update_bolts(delta)
	_update_hits(delta)
	if state == "playing":
		_aim(delta)
		_guns(delta, c)
		_shields(delta)
		if spawn_timer > 0.0:
			spawn_timer -= delta
			if spawn_timer <= 0.0 and auto_spawn:
				spawn_enemy()
	label.text = status_line + "\n\nShields " + str(int(shields)) + "   Score " + str(score) + "   Speed " + str(int(throttle * 100))


## The controls this frame: from the player, or from the autopilot in tests.
func read_controls() -> Dictionary:
	if autopilot != null:
		return autopilot.controls()
	return {
		"pitch": Controls.pitch(),
		"yaw": Controls.yaw(),
		"throttle": Controls.throttle_change(),
		"fire": Controls.firing(),
	}


func _fly(delta: float, c: Dictionary) -> void:
	if state == "gameover":
		c = {"pitch": 0.0, "yaw": 0.0, "throttle": 0.0, "fire": false}
	var want := Vector2(c["pitch"], c["yaw"])
	turn_rate = turn_rate.lerp(want, clampf(TURN_ACCEL * delta, 0.0, 1.0))
	ship.rotate_object_local(Vector3.RIGHT, deg_to_rad(turn_rate.x * MAX_TURN) * delta)
	ship.rotate_object_local(Vector3.UP, -deg_to_rad(turn_rate.y * MAX_TURN) * delta)
	ship.transform = ship.transform.orthonormalized()
	throttle = clampf(throttle + c["throttle"] * 0.5 * delta, 0.0, 1.0)
	var speed := 8.0 + 52.0 * throttle
	var vel := -ship.global_basis.z * speed
	ship.global_position += vel * delta
	ship.set_meta("velocity", vel)
	var turning := clampf(turn_rate.length(), 0.0, 1.0)
	ship.set_meta("turning", turning)
	if state != "gameover":
		# Your engine: a low rumble always, the thrust grows with the throttle.
		engine_low.pitch_scale = 0.85 + 0.3 * throttle
		engine_low.volume_db = -14.0 + 4.0 * throttle
		engine_thrust.pitch_scale = 0.85 + 0.4 * throttle
		engine_thrust.volume_db = linear_to_db(0.03 + 0.5 * throttle * throttle) - 4.0
		# Turning: a thruster hiss from the side you turn towards.
		turn_src.position = Vector3(turn_rate.y * 2.5, turn_rate.x * 2.0, -1.0)
		turn_src.volume_db = linear_to_db(maxf(turning, 0.001)) - 6.0


func _local(p: Vector3) -> Vector3:
	return ship.global_transform.affine_inverse() * p


func _aim(delta: float) -> void:
	if enemy == null or not enemy.alive:
		locked = false
		return
	var to_e := enemy.global_position - ship.global_position
	var dist := to_e.length()
	var angle := rad_to_deg((-ship.global_basis.z).angle_to(to_e))
	var lock_angle := maxf(LOCK_MIN_ANGLE, rad_to_deg(atan(SHIP_RADIUS / maxf(dist, 1.0))))
	var now_locked := angle < lock_angle
	if now_locked and not locked:
		sfx.play_flat(lock_snd, "lock_on", false, -8.0)
		rumble(0.25, 0.0, 0.08)
		log_event("lock")
	locked = now_locked
	if angle > TRACK_ANGLE:
		pip_timer = 0.0
		return
	pip_timer -= delta
	if pip_timer <= 0.0:
		var closeness := 1.0 - clampf((angle - lock_angle) / (TRACK_ANGLE - lock_angle), 0.0, 1.0)
		pip_timer = 0.09 if locked else lerpf(0.55, 0.16, closeness)
		var pitch := 1.5 if locked else lerpf(0.9, 1.3, closeness)
		sfx.play_flat(pip, "aim_pip", false, -14.0 if not locked else -11.0, pitch)


func _guns(delta: float, c: Dictionary) -> void:
	fire_cd -= delta
	if not c["fire"] or fire_cd > 0.0:
		return
	fire_cd = FIRE_COOLDOWN
	fire_laser()


func fire_laser() -> void:
	sfx.play_flat(gun, sfx.pick("laser_player"), false, -8.0, rng.randf_range(0.96, 1.04))
	rumble(0.35, 0.0, 0.08)
	log_event("fire")
	if enemy == null or not enemy.alive:
		return
	var to_e := enemy.global_position - ship.global_position
	var dist := to_e.length()
	var angle := (-ship.global_basis.z).angle_to(to_e)
	var miss := dist * sin(angle)
	if (locked or miss < SHIP_RADIUS) and angle < PI / 2:
		pending_hits.append({"enemy": enemy, "t": dist / LASER_SPEED})


func _update_hits(delta: float) -> void:
	for h in pending_hits.duplicate():
		h["t"] -= delta
		if h["t"] > 0.0:
			continue
		pending_hits.erase(h)
		var e: Enemy = h["enemy"]
		if not is_instance_valid(e) or not e.alive:
			continue
		sfx.play_at(sfx.pick("hit_enemy"), e.global_position, 14.0, rng.randf_range(0.95, 1.05))
		rumble(0.5, 0.2, 0.12)
		log_event("hit")
		if e.take_hit():
			_enemy_destroyed(e)


func _enemy_destroyed(e: Enemy) -> void:
	sfx.play_at("explosion_blast", e.global_position, 10.0)
	var boom := sfx.make_flat()
	add_child(boom)
	sfx.play_flat(boom, "explosion_boom", false, -6.0)
	boom.finished.connect(boom.queue_free)
	rumble(1.0, 1.0, 0.9)
	log_event("explosion")
	score += 1
	level += 1
	set_status("Enemy destroyed! Score " + str(score))
	locked = false
	get_tree().create_timer(1.3).timeout.connect(func(): Speech.say("Enemy destroyed. Score " + str(score) + "."))
	get_tree().create_timer(3.0).timeout.connect(e.queue_free)
	enemy = null
	spawn_timer = 5.0


func _on_enemy_fired(e: Enemy, will_hit: bool) -> void:
	if state != "playing":
		return
	var start := e.global_position
	var target := ship.global_position
	if not will_hit:
		# Aim beside the player, so the shot whizzes past.
		var side := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		side = (side - side.project((target - start).normalized())).normalized()
		target += side * rng.randf_range(4.0, 8.0)
	fire_bolt(start, target, will_hit)


func fire_bolt(start: Vector3, target: Vector3, will_hit: bool) -> void:
	# The shot's crack stays where it was fired; a hiss flies with the shot.
	sfx.play_at(sfx.pick("laser_enemy"), start, 5.0, rng.randf_range(0.95, 1.05))
	var p: AudioStreamPlayer3D = bolt_players[bolt_next % bolt_players.size()]
	bolt_next += 1
	for b in bolts:
		if b["player"] == p:
			bolts.erase(b)
			break
	var dir := (target - start).normalized()
	var length := (target - start).length()
	p.global_position = start
	sfx.play_on(p, "bolt_whoosh", true, 12.0, rng.randf_range(0.95, 1.05))
	bolts.append({"player": p, "pos": start, "dir": dir, "left": length + (0.0 if will_hit else 50.0), "hit_at": length, "travelled": 0.0, "hit": will_hit, "done": false})
	log_event("enemy_fire hit=" + str(will_hit))


func _update_bolts(delta: float) -> void:
	for b in bolts.duplicate():
		var step: float = ENEMY_LASER_SPEED * delta
		b["pos"] += b["dir"] * step
		b["travelled"] += step
		var p: AudioStreamPlayer3D = b["player"]
		p.global_position = b["pos"]
		if b["hit"] and not b["done"] and b["travelled"] >= b["hit_at"]:
			b["done"] = true
			player_hit(-b["dir"])
		var remaining: float = b["left"] - b["travelled"]
		if remaining < 15.0:
			p.volume_db = 12.0 + linear_to_db(maxf(remaining / 15.0, 0.001))
		if b["travelled"] >= b["left"]:
			p.stop()
			bolts.erase(b)


## Your ship takes a hit; from_dir points towards where the shot came from.
func player_hit(from_dir: Vector3) -> void:
	if state != "playing":
		return
	shields = maxf(0.0, shields - (18.0 + 2.0 * level))
	since_hit = 0.0
	sfx.play_at(sfx.pick("hit_player"), ship.global_position + from_dir.normalized() * 2.5, 2.0)
	rumble(0.6, 0.9, 0.35)
	log_event("player_hit shields=" + str(int(shields)))
	if shields <= 0.0:
		game_over()
	else:
		Speech.say("Shields " + str(int(shields)) + " percent")


func _shields(delta: float) -> void:
	since_hit += delta
	if since_hit > 4.0 and shields < 100.0:
		shields = minf(100.0, shields + 2.5 * delta)
		if shields >= 100.0:
			sfx.play_flat(ui_snd, "shields_full", false, -6.0)
	if shields < 30.0 and not alarm.playing:
		sfx.play_flat(alarm, "shield_alarm", true, -18.0)
	elif shields >= 30.0 and alarm.playing:
		alarm.stop()


func game_over() -> void:
	state = "gameover"
	locked = false
	alarm.stop()
	sfx.play_at("explosion_blast", ship.global_position + Vector3(0, 0, -3), 4.0)
	var boom := sfx.make_flat()
	add_child(boom)
	sfx.play_flat(boom, "explosion_boom", false, -2.0)
	boom.finished.connect(boom.queue_free)
	rumble(1.0, 1.0, 1.5)
	engine_low.stop()
	engine_thrust.stop()
	turn_src.volume_db = -80.0
	if enemy:
		enemy.ai = false
		enemy.engine.volume_db = -12.0
	log_event("game_over")
	set_status("Your ship is destroyed. Score " + str(score) + ". Press Enter or the bottom button to fly again.")
	get_tree().create_timer(1.5).timeout.connect(func(): sfx.play_flat(ui_snd, "game_over", false, -4.0))
	get_tree().create_timer(2.0).timeout.connect(func(): Speech.say("Your ship is destroyed. Score " + str(score) + ". Press Enter, or the bottom button, to fly again."))


# ---------------------------------------------------------------- keys

func _unhandled_input(event: InputEvent) -> void:
	if autopilot != null:
		return
	if event.is_action_pressed("pause"):
		toggle_pause()
	elif state == "paused":
		if event.is_action_pressed("quit") or event.is_action_pressed("say_score"):
			Speech.say("Goodbye.")
			get_tree().create_timer(0.8).timeout.connect(get_tree().quit)
		elif event.is_action_pressed("fire") or event.is_action_pressed("accept"):
			toggle_pause()
	elif state == "gameover":
		if event.is_action_pressed("accept") or event.is_action_pressed("fire"):
			start_game()
	elif event.is_action_pressed("help"):
		Speech.say(Controls.HELP)
	elif event.is_action_pressed("say_shields"):
		Speech.say("Shields " + str(int(shields)) + " percent")
	elif event.is_action_pressed("say_score"):
		Speech.say("Score " + str(score) + ". Enemy " + str(level) + ".")
	elif event.is_action_pressed("say_throttle"):
		Speech.say("Speed " + str(int(throttle * 100)) + " percent")
	elif event.is_action_pressed("say_enemy"):
		Speech.say(describe_enemy())
	elif event.is_action_pressed("speech_toggle"):
		if Speech.enabled:
			Speech.say("Speech off")
			Speech.enabled = false
		else:
			Speech.enabled = true
			Speech.say("Speech on")


func toggle_pause() -> void:
	if state == "paused":
		state = "playing"
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Game"), false)
		sfx.play_flat(ui_snd, "menu_close", false, -6.0)
		Speech.say("Go")
		set_status("")
	elif state == "playing":
		state = "paused"
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Game"), true)
		sfx.play_flat(ui_snd, "menu_open", false, -6.0)
		Speech.say("Paused. Escape or Start goes on. Q, or the right button, quits.")
		set_status("Paused. Escape or Start: go on. Q: quit.")


func describe_enemy() -> String:
	if enemy == null or not enemy.alive:
		return "No enemy right now"
	var l := _local(enemy.global_position)
	var d := l.length()
	var parts := []
	var fb := ""
	if -l.z > d * 0.35:
		fb = "in front"
	elif l.z > d * 0.35:
		fb = "behind"
	var lr := ""
	if l.x > d * 0.35:
		lr = "right"
	elif l.x < -d * 0.35:
		lr = "left"
	var ud := ""
	if l.y > d * 0.35:
		ud = "above"
	elif l.y < -d * 0.35:
		ud = "below"
	for p in [fb, lr, ud]:
		if p != "":
			parts.append(p)
	if parts.is_empty():
		parts.append("very close")
	return "Enemy " + ", ".join(parts) + ", " + str(int(round(d / 10.0) * 10)) + " meters"


# ---------------------------------------------------------------- helpers

func rumble(weak: float, strong: float, seconds: float) -> void:
	print("RUMBLE: weak=", weak, " strong=", strong, " seconds=", seconds)
	for id in Input.get_connected_joypads():
		Input.start_joy_vibration(id, weak, strong, seconds)


func set_status(text: String) -> void:
	status_line = text


func log_event(what: String) -> void:
	print("EVENT: t=%.3f %s" % [clock, what])
