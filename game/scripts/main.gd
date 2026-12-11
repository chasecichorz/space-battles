## Space Battles: the game itself. Flight, combat, the menus and the flow.
extends Node

const MAX_TURN := 70.0          # degrees a second
const TURN_ACCEL := 5.0
const TRACK_ANGLE := 18.0       # soft ticking inside this angle
const LOCK_MIN_ANGLE := 3.0
const LASER_SPEED := 350.0
const ENEMY_LASER_SPEED := 140.0
const BOLT_PLAYERS := 8

var sfx: Sfx
var menus: MenuSystem
var cockpit: Cockpit
var radar: Radar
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
var ui_snd: AudioStreamPlayer
var turn_src: AudioStreamPlayer3D
var preview: AudioStreamPlayer3D
## Two sources on your hull, always playing (silence when quiet), so a hit
## is heard on the right side from its very first moment.
var hull_srcs: Array = []
var hull_next := 0
var bolt_players: Array = []
var bolts: Array = []
var bolt_next := 0
var pending_hits: Array = []

## menu, playing, paused, over (ship lost, menu open), test
var state := "menu"
var enemies: Array = []
## The enemy nearest your nose: the one the ticking and the lock are about.
var enemy: Enemy = null
var level := 1
var score := 0
var shields := 100.0
var max_shields := 100.0
var since_hit := 99.0
var throttle := 0.4
var turn_rate := Vector2.ZERO   # x = pitch, y = yaw, -1..1
var fire_cd := 0.0
var fire_cooldown := 0.22
var pip_timer := 0.0
var locked := false
var spawn_timer := -1.0
var rng := RandomNumberGenerator.new()
var status_line := ""
var clock := 0.0
var muted_ambience := false
var auto_spawn := true
var kills := 0


func _ready() -> void:
	rng.seed = 12345
	Settings.load_all()
	Speech.enabled = Settings.speech
	Controls.install()
	_build_world()
	_build_ui()
	sfx = Sfx.new()
	add_child(sfx)
	sfx.setup(world)
	menus = MenuSystem.new()
	add_child(menus)
	menus.setup(sfx)
	menus.changed.connect(_show_menu_text)
	_build_sounds()
	cockpit = Cockpit.new()
	add_child(cockpit)
	cockpit.setup(self, sfx)
	radar = Radar.new()
	add_child(radar)
	radar.setup(self, sfx)
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--test-input"):
			state = "test"
			var t = load("res://tests/input_test.gd").new()
			t.game = self
			add_child(t)
			return
		if a.begins_with("--test="):
			# A test script from res://tests/, which drives the game itself.
			state = "test"
			var script: GDScript = load("res://tests/" + a.split("=")[1] + ".gd")
			if script == null or not script.can_instantiate():
				print("TEST SCRIPT DOES NOT LOAD: ", a)
				get_tree().quit(3)
				return
			var t = script.new()
			t.game = self
			add_child(t)
			return
		if a.begins_with("--autopilot") or a.begins_with("--demo"):
			autopilot = load("res://scripts/autopilot.gd").new()
			autopilot.game = self
			autopilot.mode = a
			add_child(autopilot)
			return
	show_main_menu(true)


func _build_world() -> void:
	world = Node3D.new()
	world.name = "World"
	add_child(world)
	if ClassDB.class_exists("SteamAudioConfig"):
		var cfg: Node = ClassDB.instantiate("SteamAudioConfig")
		# Scene type 0 is Steam Audio's own ray tracer. The default (Embree)
		# crashes with an empty scene.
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
	label.add_theme_font_size_override("font_size", 32)
	label.add_theme_color_override("font_color", Color.WHITE)
	layer.add_child(label)


func _build_sounds() -> void:
	engine_low = sfx.make_flat()
	engine_thrust = sfx.make_flat()
	ambience = sfx.make_flat("UI")
	pip = sfx.make_flat("Cockpit")
	lock_snd = sfx.make_flat("Cockpit")
	gun = sfx.make_flat("Cockpit")
	ui_snd = sfx.make_flat("UI")
	for p in [engine_low, engine_thrust, ambience, pip, lock_snd, gun, ui_snd]:
		add_child(p)
	gun.max_polyphony = 4
	pip.max_polyphony = 2
	turn_src = sfx.make_3d()
	turn_src.unit_size = 3.0
	ship.add_child(turn_src)
	for i in 2:
		var h := sfx.make_3d()
		h.unit_size = 3.0
		ship.add_child(h)
		hull_srcs.append(h)
	preview = sfx.make_3d()
	preview.bus = "UI"
	ship.add_child(preview)
	for i in BOLT_PLAYERS:
		var b := sfx.make_3d()
		b.unit_size = 6.0
		b.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
		world.add_child(b)
		bolt_players.append(b)


# ---------------------------------------------------------------- menus

func _show_menu_text() -> void:
	if menus.active():
		label.text = menus.screen_text()


func show_main_menu(first_time := false) -> void:
	_clear_battle()
	_ship_sounds(false)
	state = "menu"
	set_game_muted(false)
	sfx.play_flat(ambience, "ambience_space", true, -16.0 if not muted_ambience else -80.0)
	menus.close_all()
	var intro := "Use up and down, and Enter." if first_time else ""
	menus.open("Space Battles", main_menu_items(), Callable(), 0, intro)


func main_menu_items() -> Array:
	return [
		{"text": "Play", "do": start_game},
		{"text": func(): return "Difficulty: " + Settings.level()["name"], "adjust": _change_difficulty},
		{"text": "Settings", "do": open_settings},
		{"text": "Help", "do": open_help},
		{"text": "Quit", "do": quit_game},
	]


func _change_difficulty(dir: int) -> void:
	var i := Settings.DIFFICULTIES.find(Settings.difficulty)
	Settings.difficulty = Settings.DIFFICULTIES[posmod(i + dir, Settings.DIFFICULTIES.size())]
	Settings.save_all()
	Speech.say(Settings.level()["about"])


func open_settings() -> void:
	menus.open("Settings", settings_items())


func settings_items() -> Array:
	return [
		{"text": func(): return "Invert pitch: " + ("on. Pulling back raises the nose" if Settings.invert_pitch else "off"),
			"adjust": func(_d):
				Settings.invert_pitch = not Settings.invert_pitch
				Settings.save_all()
				Speech.say(menus.current_text())},
		{"text": func(): return "Enemy engine sound: " + Settings.ENGINES[Settings.enemy_engine],
			"adjust": _change_engine},
		{"text": func(): return "Radar sweep also says where the enemies are: " + ("on" if Settings.radar_words_after_sweep else "off"),
			"adjust": func(_d):
				Settings.radar_words_after_sweep = not Settings.radar_words_after_sweep
				Settings.save_all()
				Speech.say(menus.current_text())},
		{"text": func(): return "Speech: " + ("on" if Settings.speech else "off, except menus"),
			"adjust": func(_d):
				Settings.speech = not Settings.speech
				Speech.enabled = Settings.speech
				Settings.save_all()
				Speech.say(menus.current_text())},
		{"text": func(): return "Speech volume: %d percent" % Settings.speech_volume,
			"adjust": func(d):
				Settings.speech_volume = clampi(Settings.speech_volume + 10 * d, 10, 100)
				Settings.save_all()
				Speech.say(menus.current_text())},
		{"text": "Keyboard keys", "do": func(): menus.open("Keyboard keys", remap_items("key"), Callable(), 0, "Choose one, then press the new key.")},
		{"text": "Controller buttons", "do": func(): menus.open("Controller buttons", remap_items("joy"), Callable(), 0, "Choose one, then press the new button.")},
		{"text": "Reset all keys and buttons to the defaults", "do": func():
			Controls.reset()
			Settings.save_all()
			Speech.say("All keys and buttons are back to the defaults.")},
		{"text": "Back", "do": menus.back},
	]


func _change_engine(dir: int) -> void:
	var names: Array = Settings.ENGINES.keys()
	var i := names.find(Settings.enemy_engine)
	Settings.enemy_engine = names[posmod(i + dir, names.size())]
	Settings.save_all()
	Speech.say(menus.current_text())
	# Let it be heard: ahead and to the left, 30 metres away, for 3 seconds.
	preview.position = Vector3(-21, 0, -21)
	sfx.play_on(preview, "enemy_engine_" + Settings.enemy_engine, true, 0.0)
	var p := preview
	get_tree().create_timer(3.0).timeout.connect(func(): p.stop())


func remap_items(kind: String) -> Array:
	var items := []
	for r in Controls.REMAPPABLE:
		var action: String = r[0]
		if kind == "joy" and Controls.is_axis_action(action):
			continue
		items.append({
			"text": func(): return Controls.spoken_name(action) + ": " + (Controls.keys_text(action) if kind == "key" else Controls.buttons_text(action)),
			"do": func(): _remap(kind, action),
		})
	items.append({"text": "Back", "do": menus.back})
	return items


func _remap(kind: String, action: String) -> void:
	var name := Controls.spoken_name(action)
	if kind == "key":
		menus.capture("key", "Press the new key for " + name + ". Escape cancels.", func(ev: InputEventKey):
			Speech.say(Controls.rebind_key(action, ev.physical_keycode))
			Settings.save_all())
	else:
		menus.capture("joy", "Press the new button for " + name + ". Start cancels.", func(ev: InputEventJoypadButton):
			Speech.say(Controls.rebind_button(action, ev.button_index))
			Settings.save_all())


func open_help() -> void:
	menus.open("Help", help_items(), Callable(), 0, "Enter reads a topic.")


func help_items() -> Array:
	return [
		{"text": "How to play", "do": func(): Speech.say(HELP_PLAY)},
		{"text": "Flying keys and buttons", "do": func(): Speech.say(Controls.flying_help())},
		{"text": "Menu keys", "do": func(): Speech.say(HELP_MENUS)},
		{"text": "What you hear", "do": func(): Speech.say(HELP_SOUNDS)},
		{"text": "Back", "do": menus.back},
	]


const HELP_PLAY := "You fly a fighter in open space. Find enemies by ear, turn until one is in front of you, and shoot it down. A soft ticking means an enemy is nearly in front. A chime and fast ticking means it is locked: fire. Wear headphones: you hear left and right, front and behind, above and below, near and far."
const HELP_MENUS := "In menus: up and down choose, left and right change a setting, Enter, Space or the bottom button selects, Escape, Backspace or the right button goes back. During a flight, Escape or Start pauses."
const HELP_SOUNDS := "Your engine rumbles, and its thrust rises with speed. Turning hisses from the side you turn to. Inside, the cockpit hums, and the hull creaks on hard turns. Enemies have engines placed around you: a fighter's turbine, a deep heavy gunship, and buzzing drones. Far sounds are quieter and duller. Enemy shots crack where they fire and hiss towards you; a miss whizzes past. A hit flares your shields on the side it came from. While shields come back, they hum, higher as they fill, and chime when full. Below 30 percent a warning beeps, faster below 15. The radar sweep plays a tone from each enemy's direction, clockwise from ahead: high means close, low means far, and a tone that sounds twice is behind you. A fighter blips, a gunship buzzes low, a drone ticks."


func quit_game() -> void:
	Speech.say("Goodbye.")
	get_tree().create_timer(0.8).timeout.connect(get_tree().quit)


func pause_menu_items() -> Array:
	return [
		{"text": "Go on", "do": toggle_pause},
		{"text": "Settings", "do": open_settings},
		{"text": "Help", "do": open_help},
		{"text": "End this flight", "do": func(): show_main_menu()},
		{"text": "Quit the game", "do": quit_game},
	]


# ---------------------------------------------------------------- game flow

func _clear_battle() -> void:
	for e in enemies:
		if is_instance_valid(e):
			e.queue_free()
	enemies.clear()
	enemy = null
	bolts.clear()
	for b in bolt_players:
		b.stop()
	pending_hits.clear()
	cockpit.stop()
	locked = false


func _ship_sounds(on: bool) -> void:
	if on:
		sfx.play_flat(engine_low, "player_engine_low", true, -12.0)
		sfx.play_flat(engine_thrust, "player_engine_thrust", true, -30.0)
		sfx.play_on(turn_src, "turn_thrusters", true, -80.0)
		cockpit.start()
		for h in hull_srcs:
			sfx.keep_alive(h)
	else:
		cockpit.stop()
		for h in hull_srcs:
			h.stop()
		engine_low.stop()
		engine_thrust.stop()
		turn_src.stop()


func start_game() -> void:
	menus.close_all()
	_clear_battle()
	state = "intro"
	level = 1
	score = 0
	kills = 0
	shields = max_shields
	since_hit = 99.0
	throttle = 0.4
	set_game_muted(false)
	sfx.play_flat(ambience, "ambience_space", true, -14.0 if not muted_ambience else -80.0)
	_ship_sounds(true)
	Speech.say(Settings.level()["name"] + ". Here comes the enemy.")
	set_status("Get ready")
	state = "playing"
	spawn_timer = 2.5


func spawn_enemy(local_dir := Vector3.ZERO, distance := 90.0, kind := "fighter", target: Node3D = null) -> Enemy:
	var e := Enemy.new()
	world.add_child(e)
	e.setup(sfx, ship, level, 1000 + level * 7 + score + enemies.size() * 31, kind, target)
	e.fired.connect(_on_enemy_fired)
	if local_dir == Vector3.ZERO:
		local_dir = Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 0.6), rng.randf_range(-1, 1)).normalized()
	e.global_position = ship.global_transform * (local_dir.normalized() * distance)
	sfx.play_at("warp_in", e.global_position, 3.0)
	e.start_engine()
	enemies.append(e)
	if enemy == null:
		enemy = e
	set_status("Enemy " + str(level) + " is here")
	return e


func living_enemies() -> Array:
	return enemies.filter(func(e): return is_instance_valid(e) and e.alive)


func _physics_process(delta: float) -> void:
	clock += delta
	if state == "paused" or state == "menu":
		if state == "menu":
			_show_menu_text()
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
	if not menus.active():
		label.text = status_line + "\n\nShields " + str(int(shields)) + "   Score " + str(score) + "   Speed " + str(int(throttle * 100))


## The controls this frame: from the player, or from the autopilot in tests.
func read_controls() -> Dictionary:
	if autopilot != null:
		return autopilot.controls()
	if menus.active():
		return {"pitch": 0.0, "yaw": 0.0, "throttle": 0.0, "fire": false}
	return {
		"pitch": Controls.pitch(),
		"yaw": Controls.yaw(),
		"throttle": Controls.throttle_change(),
		"fire": Controls.firing(),
	}


func _fly(delta: float, c: Dictionary) -> void:
	if state == "over":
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
	if state != "over":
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


func angle_to_nose(p: Vector3) -> float:
	return rad_to_deg((-ship.global_basis.z).angle_to(p - ship.global_position))


func _aim(delta: float) -> void:
	# The enemy nearest your nose is the one the ticking is about.
	var best: Enemy = null
	var best_angle := 999.0
	for e in living_enemies():
		var a := angle_to_nose(e.global_position)
		if a < best_angle:
			best_angle = a
			best = e
	enemy = best
	if enemy == null:
		locked = false
		return
	var dist := (enemy.global_position - ship.global_position).length()
	var angle := best_angle
	var lock_angle := maxf(LOCK_MIN_ANGLE, rad_to_deg(atan(enemy.hit_radius() / maxf(dist, 1.0))))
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
	fire_cd = fire_cooldown
	fire_laser()


## What a shot along the nose hits first: {"enemy": Enemy, "dist": float},
## or an empty Dictionary.
func shot_target() -> Dictionary:
	var nose := -ship.global_basis.z
	var best := {}
	for e in living_enemies():
		var to_e: Vector3 = e.global_position - ship.global_position
		var dist := to_e.length()
		var angle := nose.angle_to(to_e)
		if angle >= PI / 2:
			continue
		var miss := dist * sin(angle)
		if (e == enemy and locked) or miss < e.hit_radius():
			if best.is_empty() or dist < best["dist"]:
				best = {"enemy": e, "dist": dist}
	return best


func fire_laser() -> void:
	sfx.play_flat(gun, sfx.pick("laser_player"), false, -8.0, rng.randf_range(0.96, 1.04))
	rumble(0.35, 0.0, 0.08)
	log_event("fire")
	var t := shot_target()
	if t.has("enemy"):
		pending_hits.append({"enemy": t["enemy"], "t": t["dist"] / LASER_SPEED})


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
		log_event("hit " + e.kind)
		if e.take_hit():
			_enemy_destroyed(e)


func _enemy_destroyed(e: Enemy) -> void:
	sfx.play_at("explosion_blast", e.global_position, 10.0 if e.kind != "drone" else 4.0, 1.0 if e.kind != "gunship" else 0.8)
	var boom := sfx.make_flat()
	add_child(boom)
	sfx.play_flat(boom, "explosion_boom", false, -6.0 if e.kind != "drone" else -14.0)
	boom.finished.connect(boom.queue_free)
	rumble(1.0, 1.0, 0.9)
	log_event("explosion " + e.kind)
	var pts := int(round(e.info["points"] * Settings.level()["points"]))
	score += pts
	kills += 1
	level += 1
	set_status(e.kind.capitalize() + " destroyed! Score " + str(score))
	if e == enemy:
		locked = false
	var line := e.kind.capitalize() + " down. Score " + str(score) + "."
	get_tree().create_timer(1.3).timeout.connect(func(): Speech.say(line))
	# The wreck stays a moment, so its sounds can finish.
	enemies.erase(e)
	get_tree().create_timer(3.0).timeout.connect(e.queue_free)
	if living_enemies().is_empty():
		enemy = null
		spawn_timer = 5.0


func _on_enemy_fired(e: Enemy, will_hit: bool) -> void:
	if state != "playing":
		return
	var start := e.global_position
	var target := e.target.global_position if is_instance_valid(e.target) else ship.global_position
	if not will_hit:
		# Aim beside the target, so the shot whizzes past.
		var side := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		side = (side - side.project((target - start).normalized())).normalized()
		target += side * rng.randf_range(4.0, 8.0)
	fire_bolt(start, target, will_hit, e.kind)


func fire_bolt(start: Vector3, target: Vector3, will_hit: bool, kind := "fighter") -> void:
	# The shot's crack stays where it was fired; a hiss flies with the shot.
	var info: Dictionary = Enemy.KINDS[kind]
	sfx.play_at(sfx.pick(info["laser"]), start, 5.0, rng.randf_range(0.95, 1.05))
	var p: AudioStreamPlayer3D = bolt_players[bolt_next % bolt_players.size()]
	bolt_next += 1
	for b in bolts:
		if b["player"] == p:
			bolts.erase(b)
			break
	var dir := (target - start).normalized()
	var length := (target - start).length()
	p.global_position = start
	var hiss_pitch := 1.0 if kind == "fighter" else (0.7 if kind == "gunship" else 1.35)
	sfx.start_soon(p, "bolt_whoosh", true, 12.0 if kind != "drone" else 6.0, hiss_pitch * rng.randf_range(0.95, 1.05))
	var damage: float = info["damage"] * Settings.level()["damage"]
	bolts.append({"player": p, "pos": start, "dir": dir, "left": length + (0.0 if will_hit else 50.0), "hit_at": length,
		"travelled": 0.0, "hit": will_hit, "done": false, "damage": damage})
	log_event("enemy_fire hit=" + str(will_hit) + " " + kind)


func _update_bolts(delta: float) -> void:
	for b in bolts.duplicate():
		var step: float = ENEMY_LASER_SPEED * delta
		b["pos"] += b["dir"] * step
		b["travelled"] += step
		var p: AudioStreamPlayer3D = b["player"]
		p.global_position = b["pos"]
		if b["hit"] and not b["done"] and b["travelled"] >= b["hit_at"]:
			b["done"] = true
			player_hit(-b["dir"], b["damage"])
		var remaining: float = b["left"] - b["travelled"]
		if remaining < 15.0:
			p.volume_db = 12.0 + linear_to_db(maxf(remaining / 15.0, 0.001))
		if b["travelled"] >= b["left"]:
			p.stop()
			bolts.erase(b)


## Your ship takes a hit; from_dir points towards where the shot came from.
func player_hit(from_dir: Vector3, damage := -1.0) -> void:
	if state != "playing":
		return
	if damage < 0.0:
		damage = (18.0 + 2.0 * mini(level, 8)) * Settings.level()["damage"]
	shields = maxf(0.0, shields - damage)
	since_hit = 0.0
	hull_sound(sfx.pick("hit_player"), from_dir, 2.0)
	rumble(0.6, 0.9, 0.35)
	log_event("player_hit shields=" + str(int(shields)))
	if shields <= 0.0:
		game_over()
	else:
		Speech.say("Shields " + str(int(shields)))


func _shields(delta: float) -> void:
	since_hit += delta
	var d := Settings.level()
	if since_hit > d["recharge_delay"] and shields < max_shields:
		shields = minf(max_shields, shields + d["recharge_rate"] * delta)
		if shields >= max_shields:
			sfx.play_flat(ui_snd, "shields_full", false, -6.0)
	cockpit.update(delta, ship.get_meta("turning", 0.0), shields, max_shields,
		since_hit > d["recharge_delay"] and shields < max_shields)


func game_over() -> void:
	state = "over"
	locked = false
	hull_sound("explosion_blast", -ship.global_basis.z, 4.0)
	var boom := sfx.make_flat()
	add_child(boom)
	sfx.play_flat(boom, "explosion_boom", false, -2.0)
	boom.finished.connect(boom.queue_free)
	rumble(1.0, 1.0, 1.5)
	_ship_sounds(false)
	for e in living_enemies():
		e.ai = false
		e.engine.volume_db = -12.0
	log_event("game_over")
	var text := "Your ship is destroyed. Score " + str(score) + "."
	set_status(text)
	get_tree().create_timer(1.5).timeout.connect(func(): sfx.play_flat(ui_snd, "game_over", false, -4.0))
	get_tree().create_timer(2.0).timeout.connect(func():
		if state == "over":
			menus.open(text, [
				{"text": "Fly again", "do": start_game},
				{"text": "Main menu", "do": func(): show_main_menu()},
				{"text": "Quit", "do": quit_game},
			], func(): show_main_menu()))


# ---------------------------------------------------------------- keys

func _unhandled_input(event: InputEvent) -> void:
	if autopilot != null or state == "test":
		return
	if menus.handle(event):
		if state == "paused" and not menus.active():
			toggle_pause()
		return
	if state != "playing":
		return
	if event.is_action_pressed("pause"):
		toggle_pause()
	elif event.is_action_pressed("help"):
		Speech.say(Controls.flying_help())
	elif event.is_action_pressed("say_shields"):
		Speech.say("Shields " + str(int(shields)) + " percent")
	elif event.is_action_pressed("say_score"):
		Speech.say("Score " + str(score) + ".")
	elif event.is_action_pressed("say_throttle"):
		Speech.say("Speed " + str(int(throttle * 100)) + " percent")
	elif event.is_action_pressed("say_enemy"):
		Speech.say(describe_enemies())
	elif event.is_action_pressed("radar"):
		radar.sweep()
	elif event.is_action_pressed("speech_toggle"):
		if Speech.enabled:
			Speech.say("Speech off")
			Speech.enabled = false
		else:
			Speech.enabled = true
			Speech.say("Speech on")
		Settings.speech = Speech.enabled
		Settings.save_all()


func set_game_muted(m: bool) -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Game"), m)


func toggle_pause() -> void:
	if state == "paused":
		state = "playing"
		menus.close_all()
		set_game_muted(false)
		sfx.play_flat(ui_snd, "menu_close", false, -6.0)
		Speech.say("Go")
		set_status("")
	elif state == "playing":
		state = "paused"
		set_game_muted(true)
		menus.open("Paused", pause_menu_items(), toggle_pause, 0, "Escape goes on.")


## Where one enemy is, in words: "in front, left, 80 meters".
func describe_place(p: Vector3) -> String:
	var l := _local(p)
	var d := l.length()
	var parts := []
	if -l.z > d * 0.35:
		parts.append("ahead")
	elif l.z > d * 0.35:
		parts.append("behind")
	if l.x > d * 0.35:
		parts.append("right")
	elif l.x < -d * 0.35:
		parts.append("left")
	if l.y > d * 0.35:
		parts.append("above")
	elif l.y < -d * 0.35:
		parts.append("below")
	if parts.is_empty():
		parts.append("very close")
	return " ".join(parts)


func distance_word(d: float) -> String:
	if d < 60.0:
		return "close"
	if d < 150.0:
		return str(int(round(d / 10.0) * 10)) + " meters"
	return "far"


func describe_enemies() -> String:
	var list := living_enemies()
	if list.is_empty():
		return "No enemies right now"
	list.sort_custom(func(a, b): return a.global_position.distance_to(ship.global_position) < b.global_position.distance_to(ship.global_position))
	var parts := []
	for e in list.slice(0, 5):
		var d: float = e.global_position.distance_to(ship.global_position)
		parts.append(e.kind + " " + describe_place(e.global_position) + ", " + distance_word(d))
	var head := "One enemy: " if list.size() == 1 else str(list.size()) + " enemies: "
	return head + "; ".join(parts)


## What the radar sweep plays: every enemy (and later the mission's goals).
func radar_contacts() -> Array:
	var list := []
	for e in living_enemies():
		list.append({"node": e, "kind": e.kind, "sound": "radar_" + e.kind})
	return list


## Kept for the older tests: where the nearest enemy is.
func describe_enemy() -> String:
	return describe_enemies()


# ---------------------------------------------------------------- helpers

## A sound on your own hull, on the side of world_dir (a direction in space).
func hull_sound(name: String, world_dir: Vector3, volume_db := 0.0) -> void:
	var h: AudioStreamPlayer3D = hull_srcs[hull_next % hull_srcs.size()]
	hull_next += 1
	h.position = (ship.global_basis.inverse() * world_dir).normalized() * 2.5
	if not h.playing:
		sfx.keep_alive(h)
		await get_tree().physics_frame
	sfx.play_on(h, name, false, volume_db)
	var length: float = sfx.streams[name].get_length()
	get_tree().create_timer(length + 0.1).timeout.connect(func():
		if is_instance_valid(h) and h.playing and h.get_meta("stream", "") == name:
			sfx.keep_alive(h))

func rumble(weak: float, strong: float, seconds: float) -> void:
	print("RUMBLE: weak=", weak, " strong=", strong, " seconds=", seconds)
	for id in Input.get_connected_joypads():
		Input.start_joy_vibration(id, weak, strong, seconds)


func set_status(text: String) -> void:
	status_line = text


## Every event's first word, for the tests.
var events_logged: Array = []


func log_event(what: String) -> void:
	print("EVENT: t=%.3f %s" % [clock, what])
	events_logged.append(what.split(" ")[0])
