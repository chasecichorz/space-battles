## Space Battles: the game itself. Flight, combat, the menus and the flow.
class_name Game
extends Node

const MAX_TURN := 70.0          # degrees a second
const TURN_ACCEL := 5.0
const TRACK_ANGLE := 18.0       # soft ticking inside this angle
const LOCK_MIN_ANGLE := 3.0
const LASER_SPEED := 350.0
const ENEMY_LASER_SPEED := 140.0
const BOLT_PLAYERS := 8
const MISSILE_CONE := 12.0      # degrees: the seeker sees inside this
const MISSILE_RANGE := 450.0
const BOOST_SPEED := 45.0
const SHIP_RADIUS := 3.0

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
var seeker: AudioStreamPlayer
var locked_tone: AudioStreamPlayer
var boost_snd: AudioStreamPlayer
var launch_snd: AudioStreamPlayer
## Warnings on your hull, placed in the direction of the danger.
var missile_warn: AudioStreamPlayer3D
var rock_warn: AudioStreamPlayer3D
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
## Tests: the ship stays where it is.
var ship_frozen := false
var kills := 0
var wave := 0
## Missiles, flares, boost.
var missiles: Array = []
var flares: Array = []
var missiles_left := 4
var max_missiles := 4
var flares_left := 3
var max_flares := 3
var lock_target: Enemy = null
var lock_progress := 0.0
var missile_locked := false
var boost_fuel := 1.0
var boost_level := 0.0
var since_boost := 99.0
var boost_empty_said := false
var missile_warn_timer := 0.0
var rock_warn_timer := 0.0
var max_speed := 60.0
## Asteroids, and the sources whose sound they can block.
var asteroids: Array = []
var occludables: Array = []
var collide_cd := 0.0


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
	seeker = sfx.make_flat("Cockpit")
	locked_tone = sfx.make_flat("Cockpit")
	boost_snd = sfx.make_flat()
	launch_snd = sfx.make_flat("Cockpit")
	for p in [seeker, locked_tone, boost_snd, launch_snd]:
		add_child(p)
	missile_warn = sfx.make_3d()
	missile_warn.unit_size = 3.0
	rock_warn = sfx.make_3d()
	rock_warn.unit_size = 3.0
	for p in [missile_warn, rock_warn]:
		if sfx.steam:
			p.set("occlusion", false)
		ship.add_child(p)
	for i in BOLT_PLAYERS:
		var b := sfx.make_3d()
		b.unit_size = 6.0
		b.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
		world.add_child(b)
		bolt_players.append(b)
		register_occludable(b)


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
		{"text": func(): return "Game sound dips while the game speaks: " + ("on" if Settings.duck else "off"),
			"adjust": func(_d):
				Settings.duck = not Settings.duck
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
	for m in missiles:
		if is_instance_valid(m):
			m.queue_free()
	missiles.clear()
	for f in flares:
		if is_instance_valid(f):
			f.queue_free()
	flares.clear()
	clear_asteroids()
	for p in [seeker, locked_tone, boost_snd, missile_warn, rock_warn]:
		p.stop()
	lock_target = null
	lock_progress = 0.0
	missile_locked = false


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


## Endless waves (Play). rocks: how many asteroids float around.
func start_game(rocks := 12) -> void:
	_begin_flight()
	if rocks > 0:
		spawn_asteroids(rocks)
	Speech.say(Settings.level()["name"] + ". Here comes the enemy.")
	set_status("Get ready")
	state = "playing"
	spawn_timer = 2.5


## Everything a fresh flight needs, whatever the mode.
func _begin_flight() -> void:
	menus.close_all()
	_clear_battle()
	state = "intro"
	level = 1
	wave = 0
	score = 0
	kills = 0
	shields = max_shields
	since_hit = 99.0
	throttle = 0.4
	turn_rate = Vector2.ZERO
	missiles_left = max_missiles
	flares_left = max_flares
	boost_fuel = 1.0
	boost_level = 0.0
	auto_spawn = true
	ship.transform = Transform3D.IDENTITY
	set_game_muted(false)
	sfx.play_flat(ambience, "ambience_space", true, -17.0 if not muted_ambience else -80.0)
	_ship_sounds(true)


func spawn_enemy(local_dir := Vector3.ZERO, distance := 90.0, kind := "fighter", target: Node3D = null) -> Enemy:
	var e := Enemy.new()
	world.add_child(e)
	e.setup(sfx, ship, level, rng.randi(), kind, target)
	e.fired.connect(_on_enemy_fired)
	e.launched.connect(_on_enemy_launched)
	e.obstacles = asteroids
	register_occludable(e.engine)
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


## The enemies of wave n in endless play: it grows, and the kinds mix.
static func endless_wave(n: int) -> Array:
	match n:
		1: return ["fighter"]
		2: return ["fighter", "fighter"]
		3: return ["fighter", "drone", "drone", "drone"]
		4: return ["gunship", "fighter"]
		5: return ["fighter", "fighter", "drone", "drone", "drone"]
		6: return ["gunship", "fighter", "fighter"]
	var list := []
	for i in 1 + n / 4:
		list.append("fighter")
	if n % 2 == 1:
		for i in 3 + n / 6:
			list.append("drone")
	for i in (n - 2) / 4:
		list.append("gunship")
	return list.slice(0, 9)


## Brings in a wave: each enemy from its own direction, drones as a swarm.
func spawn_wave(kinds: Array, target: Node3D = null) -> void:
	wave += 1
	level = wave
	sfx.play_flat(ui_snd, "wave_alert", false, -10.0)
	var swarm: Array = []
	var swarm_dir := Vector3.ZERO
	for k in kinds:
		if k == "drone":
			if swarm_dir == Vector3.ZERO:
				swarm_dir = _random_dir()
			var d := spawn_enemy((swarm_dir + _random_dir() * 0.06).normalized(), rng.randf_range(170.0, 190.0), "drone", target)
			swarm.append(d)
			d.swarm = swarm
		else:
			spawn_enemy(_random_dir(), rng.randf_range(160.0, 230.0), k, target)
	Speech.say("Wave %d: %s." % [wave, count_words(kinds)])
	log_event("wave %d %s" % [wave, ",".join(kinds)])


func _random_dir() -> Vector3:
	return Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 0.6), rng.randf_range(-1, 1)).normalized()


## ["fighter", "drone", "drone"] -> "one fighter and two drones"
static func count_words(kinds: Array) -> String:
	const NUMBERS := ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]
	var parts := []
	for k in ["fighter", "gunship", "drone"]:
		var n := kinds.count(k)
		if n > 0:
			parts.append(NUMBERS[mini(n, 9)] + " " + k + ("s" if n > 1 else ""))
	if parts.size() > 1:
		return ", ".join(parts.slice(0, parts.size() - 1)) + " and " + parts[-1]
	return parts[0] if parts.size() > 0 else "nothing"


func living_enemies() -> Array:
	return enemies.filter(func(e): return is_instance_valid(e) and e.alive)


## The game's sound dips 6 dB while the game speaks, so speech stays clear
## and the two together stay below full scale.
const DUCK_DB := -6.0
var duck_db := 0.0


func _exit_tree() -> void:
	Speech.shutdown()


func _process(delta: float) -> void:
	var want := DUCK_DB if Settings.duck and Speech.talking() else 0.0
	duck_db = move_toward(duck_db, want, delta * (40.0 if want < duck_db else 15.0))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Game"), duck_db)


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
	_update_missiles(delta)
	_update_asteroids(delta)
	_update_occlusion(delta)
	if state == "playing":
		_aim(delta)
		_seeker(delta)
		_guns(delta, c)
		_shields(delta)
		if spawn_timer > 0.0:
			spawn_timer -= delta
			if spawn_timer <= 0.0 and auto_spawn:
				spawn_wave(endless_wave(wave + 1))
	if not menus.active():
		label.text = status_line + "\n\nShields " + str(int(shields)) + "   Score " + str(score) + "   Speed " + str(int(throttle * 100))


## The controls this frame: from the player, or from the autopilot in tests.
func read_controls() -> Dictionary:
	if autopilot != null:
		return autopilot.controls()
	if menus.active():
		return {"pitch": 0.0, "yaw": 0.0, "throttle": 0.0, "fire": false, "boost": false}
	return {
		"pitch": Controls.pitch(),
		"yaw": Controls.yaw(),
		"throttle": Controls.throttle_change(),
		"fire": Controls.firing(),
		"boost": Controls.boosting(),
	}


func _fly(delta: float, c: Dictionary) -> void:
	if ship_frozen:
		ship.set_meta("velocity", Vector3.ZERO)
		return
	if state == "over":
		c = {"pitch": 0.0, "yaw": 0.0, "throttle": 0.0, "fire": false}
	_boost(delta, c.get("boost", false) and state == "playing")
	var want := Vector2(c["pitch"], c["yaw"])
	turn_rate = turn_rate.lerp(want, clampf(TURN_ACCEL * delta, 0.0, 1.0))
	ship.rotate_object_local(Vector3.RIGHT, deg_to_rad(turn_rate.x * MAX_TURN) * delta)
	ship.rotate_object_local(Vector3.UP, -deg_to_rad(turn_rate.y * MAX_TURN) * delta)
	ship.transform = ship.transform.orthonormalized()
	throttle = clampf(throttle + c["throttle"] * 0.5 * delta, 0.0, 1.0)
	var speed := 8.0 + (max_speed - 8.0) * throttle + BOOST_SPEED * boost_level
	var vel := -ship.global_basis.z * speed
	ship.global_position += vel * delta
	ship.set_meta("velocity", vel)
	var turning := clampf(turn_rate.length(), 0.0, 1.0)
	ship.set_meta("turning", turning)
	if state != "over":
		# Your engine: a low rumble always, the thrust grows with the throttle.
		engine_low.pitch_scale = 0.85 + 0.3 * throttle
		engine_low.volume_db = -17.0 + 4.0 * throttle
		engine_thrust.pitch_scale = 0.85 + 0.4 * throttle
		engine_thrust.volume_db = linear_to_db(0.03 + 0.5 * throttle * throttle) - 7.0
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
		sfx.play_flat(pip, "aim_pip", false, -17.0 if not locked else -14.0, pitch)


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
	sfx.play_flat(gun, sfx.pick("laser_player"), false, -11.0, rng.randf_range(0.96, 1.04))
	rumble(0.35, 0.0, 0.08)
	log_event("fire")
	var t := shot_target()
	var nose := -ship.global_basis.z
	var rock_d := -1.0
	for r in asteroids:
		var d: float = r.ray_hit(ship.global_position, nose)
		if d >= 0.0 and d < 600.0 and (rock_d < 0.0 or d < rock_d):
			rock_d = d
	if rock_d >= 0.0 and (not t.has("enemy") or rock_d < t["dist"]):
		# The rock is in the way: the shot hits rock.
		pending_hits.append({"rock": ship.global_position + nose * rock_d, "t": rock_d / LASER_SPEED})
	elif t.has("enemy"):
		pending_hits.append({"enemy": t["enemy"], "t": t["dist"] / LASER_SPEED})


func _update_hits(delta: float) -> void:
	for h in pending_hits.duplicate():
		h["t"] -= delta
		if h["t"] > 0.0:
			continue
		pending_hits.erase(h)
		if h.has("rock"):
			sfx.play_at(sfx.pick("rock_hit"), h["rock"], 8.0, rng.randf_range(0.9, 1.1))
			log_event("hit rock")
			continue
		var e: Enemy = h["enemy"]
		if not is_instance_valid(e) or not e.alive:
			continue
		sfx.play_at(sfx.pick("hit_enemy"), e.global_position, 16.0, rng.randf_range(0.95, 1.05))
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


## Enemy shots in the last second: however many enemies there are, only
## so many may shoot each second (Easy 1, Normal 2, Hard 3), so a crowd is
## a danger but not a wall.
var recent_shots: Array = []


func _on_enemy_fired(e: Enemy, will_hit: bool) -> void:
	if state != "playing":
		return
	recent_shots = recent_shots.filter(func(t): return clock - t < 1.0)
	if recent_shots.size() >= Settings.level()["max_shots"]:
		return
	recent_shots.append(clock)
	var start := e.global_position
	var target := e.target.global_position if is_instance_valid(e.target) else ship.global_position
	if line_blocked(start, target):
		will_hit = false  # A rock is in the way; the shot will hit it.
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
		var in_rock := false
		for r in asteroids:
			if (b["pos"] as Vector3).distance_to(r.global_position) < r.radius:
				in_rock = true
		if in_rock:
			sfx.play_at(sfx.pick("rock_hit"), b["pos"], 6.0, rng.randf_range(0.8, 1.0))
			log_event("bolt hit rock")
			p.stop()
			bolts.erase(b)
			continue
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
	elif event.is_action_pressed("missile"):
		fire_missile()
	elif event.is_action_pressed("flare"):
		drop_flare()
	elif event.is_action_pressed("say_weapons"):
		Speech.say(weapons_text())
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
	var incoming := ""
	for m in missiles:
		if is_instance_valid(m) and m.alive and m.side == "enemy" and m.target == ship:
			incoming = "Missile coming, " + describe_place(m.global_position) + ". "
			break
	if list.is_empty():
		return incoming + "No enemies right now"
	list.sort_custom(func(a, b): return a.global_position.distance_to(ship.global_position) < b.global_position.distance_to(ship.global_position))
	var parts := []
	for e in list.slice(0, 5):
		var d: float = e.global_position.distance_to(ship.global_position)
		parts.append(e.kind + " " + describe_place(e.global_position) + ", " + distance_word(d))
	var head := "One enemy: " if list.size() == 1 else str(list.size()) + " enemies: "
	return incoming + head + "; ".join(parts)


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


# ---------------------------------------------------------------- boost

func _boost(delta: float, want: bool) -> void:
	var can := want and boost_fuel > 0.02
	if want and not can and not boost_empty_said:
		boost_empty_said = true
		sfx.play_flat(ui_snd, "no_lock", false, -10.0)
		log_event("boost empty")
	if not want:
		boost_empty_said = false
	if can:
		if boost_level < 0.05:
			cockpit.creak(0.6)
			log_event("boost")
		boost_fuel = maxf(0.0, boost_fuel - delta / 3.0)
		since_boost = 0.0
	else:
		since_boost += delta
		if since_boost > 1.0:
			boost_fuel = minf(1.0, boost_fuel + delta / 8.0)
	boost_level = move_toward(boost_level, 1.0 if can else 0.0, delta * 3.0)
	if boost_level > 0.01:
		if not boost_snd.playing:
			sfx.play_flat(boost_snd, "boost_roar", true, -80.0)
		boost_snd.volume_db = -10.0 + linear_to_db(boost_level)
		boost_snd.pitch_scale = 0.8 + 0.3 * boost_level
		if boost_level > 0.5:
			rumble(0.15, 0.25, 0.1)
	elif boost_snd.playing:
		boost_snd.stop()


# ---------------------------------------------------------------- missiles

func _seeker(delta: float) -> void:
	if missiles_left <= 0 or enemy == null:
		lock_progress = 0.0
		lock_target = null
	else:
		var a := angle_to_nose(enemy.global_position)
		var d := enemy.global_position.distance_to(ship.global_position)
		if a < MISSILE_CONE and d < MISSILE_RANGE:
			if lock_target != enemy:
				lock_target = enemy
				lock_progress = 0.0
			lock_progress = minf(1.0, lock_progress + delta / Settings.level()["lock_time"])
		else:
			lock_progress = maxf(0.0, lock_progress - delta * 1.5)
			if lock_progress <= 0.0:
				lock_target = null
	if lock_target != null and not lock_target.alive:
		lock_target = null
		lock_progress = 0.0
	var now_locked := lock_progress >= 1.0 and lock_target != null
	if now_locked and not missile_locked:
		log_event("missile_lock " + lock_target.kind)
	missile_locked = now_locked
	# The seeker tone: a low buzz that rises as the lock firms, then a high
	# steady tone when the missile is locked.
	if missile_locked:
		seeker.stop()
		if not locked_tone.playing:
			sfx.play_flat(locked_tone, "missile_locked", true, -21.0)
	elif lock_progress > 0.0:
		locked_tone.stop()
		if not seeker.playing:
			sfx.play_flat(seeker, "missile_seeker", true, -80.0)
		seeker.pitch_scale = 0.7 + 0.7 * lock_progress
		seeker.volume_db = -30.0 + 9.0 * lock_progress
	else:
		seeker.stop()
		locked_tone.stop()


func fire_missile() -> void:
	if state != "playing":
		return
	if missiles_left <= 0:
		sfx.play_flat(ui_snd, "no_lock", false, -8.0)
		Speech.say("No missiles")
		log_event("missile none")
		return
	if not missile_locked:
		sfx.play_flat(ui_snd, "no_lock", false, -8.0)
		log_event("missile no_lock")
		return
	missiles_left -= 1
	var nose := -ship.global_basis.z
	var m := Missile.new()
	world.add_child(m)
	var ship_vel: Vector3 = ship.get_meta("velocity", Vector3.ZERO)
	m.setup(self, sfx, "player", ship.global_position + nose * 4.0, ship_vel + nose * 40.0, lock_target,
		ship_vel.length() + 140.0, 160.0)
	m.exploded.connect(_on_missile_exploded)
	missiles.append(m)
	sfx.play_flat(launch_snd, "missile_launch", false, -6.0)
	rumble(0.6, 0.4, 0.3)
	log_event("missile_fire at " + lock_target.kind)
	lock_progress = 0.4
	missile_locked = false
	if missiles_left == 0:
		get_tree().create_timer(1.0).timeout.connect(func(): Speech.say("Last missile"))


func _on_enemy_launched(e: Enemy) -> void:
	if state != "playing" or not is_instance_valid(e.target):
		return
	var d := Settings.level()
	var to_t := (e.target.global_position - e.global_position).normalized()
	var m := Missile.new()
	world.add_child(m)
	var tv: Vector3 = e.target.get_meta("velocity", Vector3.ZERO)
	m.setup(self, sfx, "enemy", e.global_position + to_t * 6.0, tv + to_t * 30.0, e.target, d["missile_speed"], d["missile_turn"])
	m.exploded.connect(_on_missile_exploded)
	missiles.append(m)
	sfx.play_at("missile_launch", e.global_position, 6.0)
	log_event("enemy_missile from " + e.kind)
	if e.target == ship:
		Speech.say("Missile, " + describe_place(e.global_position))


func _on_missile_exploded(m: Missile, hit: Node3D) -> void:
	missiles.erase(m)
	var where := m.global_position
	sfx.play_at("explosion_blast", where, 6.0, 1.3)
	if hit == ship:
		player_hit(where - ship.global_position, 32.0 * Settings.level()["damage"])
		log_event("missile_explode hit you")
	elif hit is Enemy:
		log_event("missile_explode hit " + hit.kind)
		if hit.alive and hit.take_hit(3):
			_enemy_destroyed(hit)
		# The blast also catches what is near: good against a swarm.
		for e in living_enemies():
			if e != hit and e.global_position.distance_to(where) < 14.0:
				if e.take_hit(1):
					_enemy_destroyed(e)
	elif hit != null and hit.has_method("on_missile"):
		hit.on_missile(m)
	else:
		log_event("missile_explode " + ("decoyed" if hit is Missile.Flare else "missed"))


func drop_flare() -> void:
	if state != "playing":
		return
	if flares_left <= 0:
		sfx.play_flat(ui_snd, "no_lock", false, -8.0)
		Speech.say("No flares")
		return
	flares_left -= 1
	var f := Missile.Flare.new()
	world.add_child(f)
	var nose := -ship.global_basis.z
	f.global_position = ship.global_position - nose * 3.0
	f.vel = ship.get_meta("velocity", Vector3.ZERO) * 0.3 - nose * 15.0 + _random_dir() * 8.0
	f.sfx = sfx
	f.burn = sfx.borrow_3d()
	f.burn.global_position = f.global_position
	f.burn.unit_size = 8.0
	sfx.start_soon(f.burn, "flare_burn", true, 0.0)
	flares.append(f)
	f.tree_exiting.connect(func(): flares.erase(f))
	sfx.play_flat(launch_snd, "flare_launch", false, -6.0)
	log_event("flare")
	var chance: float = Settings.level()["flare"]
	for m in missiles:
		if m.alive and m.side == "enemy" and m.target == ship and m.global_position.distance_to(ship.global_position) < 400.0:
			if rng.randf() < chance:
				m.target = f
				log_event("flare_decoy")


func _update_missiles(delta: float) -> void:
	# The nearest missile coming for you beeps from its direction, faster as
	# it closes.
	var nearest: Missile = null
	var nd := 99999.0
	for m in missiles:
		if is_instance_valid(m) and m.alive and m.side == "enemy" and m.target == ship:
			var d: float = m.global_position.distance_to(ship.global_position)
			if d < nd:
				nd = d
				nearest = m
	if nearest == null or state != "playing":
		if missile_warn.playing:
			missile_warn.stop()
		missile_warn_timer = 0.0
		return
	if not missile_warn.playing:
		sfx.keep_alive(missile_warn)
	missile_warn.position = _local(nearest.global_position).normalized() * 2.5
	missile_warn_timer -= delta
	if missile_warn_timer <= 0.0:
		missile_warn_timer = lerpf(0.13, 0.9, clampf((nd - 40.0) / 500.0, 0.0, 1.0))
		sfx.play_on(missile_warn, "missile_warning", false, -4.0)
		get_tree().create_timer(0.17).timeout.connect(func():
			if missile_warn.get_meta("stream", "") == "missile_warning":
				sfx.keep_alive(missile_warn))


func weapons_text() -> String:
	return "Missiles %d, flares %d, boost %d percent." % [missiles_left, flares_left, int(boost_fuel * 100)]


# ---------------------------------------------------------------- asteroids

func spawn_asteroids(n: int, spread := 380.0) -> void:
	for i in n:
		var r := Asteroid.new()
		world.add_child(r)
		r.setup(sfx, rng.randf_range(8.0, 24.0))
		r.place(_rock_spot(spread, false))
		asteroids.append(r)


func add_asteroid(local_pos: Vector3, radius: float) -> Asteroid:
	var r := Asteroid.new()
	world.add_child(r)
	r.setup(sfx, radius)
	r.place(ship.global_transform * local_pos)
	asteroids.append(r)
	return r


func clear_asteroids() -> void:
	for r in asteroids:
		if is_instance_valid(r):
			r.queue_free()
	asteroids.clear()


## A free spot for a rock: away from you, ahead if ahead_only.
func _rock_spot(spread: float, ahead_only: bool) -> Vector3:
	for attempt in 20:
		var dir := _random_dir()
		if ahead_only:
			var fwd: Vector3 = ship.get_meta("velocity", -ship.global_basis.z)
			fwd = fwd.normalized() if fwd.length() > 0.1 else -ship.global_basis.z
			if dir.dot(fwd) < 0.3:
				dir = (dir + fwd * 1.2).normalized()
		var p := ship.global_position + dir * rng.randf_range(90.0 if not ahead_only else spread * 0.7, spread)
		var ok := true
		for r in asteroids:
			if p.distance_to(r.global_position) < r.radius + 40.0:
				ok = false
		if ok:
			return p
	return ship.global_position + _random_dir() * spread


func _update_asteroids(delta: float) -> void:
	collide_cd -= delta
	var pos := ship.global_position
	var vel: Vector3 = ship.get_meta("velocity", Vector3.ZERO)
	var speed := vel.length()
	var warn_rock: Asteroid = null
	var warn_time := 99.0
	for r in asteroids:
		var d: float = r.global_position.distance_to(pos)
		# Rocks far behind come round again ahead: the field goes on.
		if d > 520.0 and not ship_frozen:
			r.place(_rock_spot(420.0, true))
			continue
		r.update_rumble(pos)
		if state != "playing":
			continue
		if d < r.radius + SHIP_RADIUS and collide_cd <= 0.0:
			_collide(r)
		elif speed > 1.0:
			var t: float = Asteroid.ray_hit_sphere(pos, vel / speed, r.global_position, r.radius + SHIP_RADIUS)
			if t >= 0.0 and t / speed < 3.0 and t / speed < warn_time:
				warn_time = t / speed
				warn_rock = r
	# A collision warning from the rock ahead, faster as it nears.
	if warn_rock == null or state != "playing":
		if rock_warn.playing:
			rock_warn.stop()
		rock_warn_timer = 0.0
		return
	if not rock_warn.playing:
		sfx.keep_alive(rock_warn)
		log_event("rock_warning %.1f s" % warn_time)
	rock_warn.position = _local(warn_rock.global_position).normalized() * 2.5
	rock_warn_timer -= delta
	if rock_warn_timer <= 0.0:
		rock_warn_timer = lerpf(0.25, 0.8, clampf(warn_time / 3.0, 0.0, 1.0))
		sfx.play_on(rock_warn, "collision_warning", false, -6.0)


func _collide(r: Asteroid) -> void:
	collide_cd = 1.0
	var away := (ship.global_position - r.global_position).normalized()
	ship.global_position = r.global_position + away * (r.radius + SHIP_RADIUS + 4.0)
	var speed: float = (ship.get_meta("velocity", Vector3.ZERO) as Vector3).length()
	throttle = minf(throttle, 0.2)
	boost_level = 0.0
	hull_sound("asteroid_crash", -away, 4.0)
	rumble(1.0, 1.0, 0.6)
	cockpit.creak(1.0)
	log_event("asteroid_collision")
	Speech.say("Rock!")
	player_hit(-away, (10.0 + 25.0 * speed / 60.0) * Settings.level()["damage"])


# ---------------------------------------------------------------- occlusion

## A sound source whose sound a rock can block (enemy engines, shots,
## missiles). Steam Audio's own occlusion, from the rocks' shapes, makes a
## blocked source quieter; this adds the dulling: a blocked source moves to
## the "Behind rock" bus, which lets only the low part through. (The Steam
## Audio build in use lets the same share of every frequency through rock,
## and the player takes Godot's own filter only when a sound starts.)
func register_occludable(p: AudioStreamPlayer3D) -> void:
	if not p in occludables:
		occludables.append(p)


func line_blocked(a: Vector3, b: Vector3) -> bool:
	var v := b - a
	var len := v.length()
	if len < 0.01:
		return false
	var dir := v / len
	for r in asteroids:
		var t: float = r.ray_hit(a, dir)
		if t > 0.0 and t < len:
			return true
	return false


func _update_occlusion(delta: float) -> void:
	var listener := ship.global_position
	for p in occludables:
		if not p.playing:
			continue
		var blocked := not asteroids.is_empty() and line_blocked(listener, p.global_position)
		var bus := "Behind rock" if blocked else "Game"
		if p.bus != bus and (p.bus == "Game" or p.bus == "Behind rock"):
			p.bus = bus
			log_event("occluded" if blocked else "unoccluded")
