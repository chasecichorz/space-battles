## An enemy ship: a fighter, a heavy gunship or a small drone. It circles
## its target (you, or the ship you guard), makes attack runs, and shoots.
## It flies in its target's moving frame, so it can always keep up.
class_name Enemy
extends Node3D

signal fired(enemy: Enemy, will_hit: bool)
signal launched(enemy: Enemy)

## What makes each kind different. radius: how close a shot must pass to
## hit it. orbit: how far out it circles. missiles: seconds between its
## homing missiles (0: none; fighters fire them on Hard only).
const KINDS := {
	"fighter": {"name": "fighter", "health": 3, "speed": 30.0, "agility": 1.0, "radius": 7.0,
		"fire": 1.0, "aim": 0.0, "damage": 18.0, "orbit": [40.0, 85.0], "engine_db": -1.0,
		"laser": "laser_enemy", "missiles": 0.0, "points": 25, "unit": 20.0},
	"gunship": {"name": "gunship", "health": 14, "speed": 17.0, "agility": 0.55, "radius": 12.0,
		"fire": 0.8, "aim": 0.1, "damage": 30.0, "orbit": [70.0, 120.0], "engine_db": 1.0,
		"laser": "cannon_gunship", "missiles": 11.0, "points": 60, "unit": 30.0},
	"drone": {"name": "drone", "health": 1, "speed": 36.0, "agility": 1.8, "radius": 4.5,
		"fire": 0.8, "aim": -0.1, "damage": 8.0, "orbit": [25.0, 55.0], "engine_db": -7.0,
		"laser": "laser_drone", "missiles": 0.0, "points": 10, "unit": 12.0},
}

var kind := "fighter"
var info: Dictionary = KINDS["fighter"]
var sfx: Sfx
var ship: Node3D            # the player: for aim and evasion
var target: Node3D          # what it attacks (the player, or the guarded ship)
var level := 1
var health := 3
var alive := true
var ai := true
## When set (tests), the enemy is pinned at this point in the ship's own frame.
var hold_local = null
## Other drones of the same swarm (drones keep together).
var swarm: Array = []

var rng := RandomNumberGenerator.new()
var engine: AudioStreamPlayer3D
var rel_vel := Vector3.ZERO
var state := "orbit"
var state_time := 0.0
var state_len := 8.0
var orbit_axis := Vector3.UP
var orbit_radius := 60.0
var orbit_dir := 1.0
var fire_timer := 3.0
var break_point := Vector3.ZERO
var aimed_at := 0.0         # seconds the player has held their nose on us
var missile_cd := 99.0
## Things to keep away from (asteroids): set by the game.
var obstacles: Array = []


func setup(p_sfx: Sfx, p_ship: Node3D, p_level: int, seed_value: int, p_kind := "fighter", p_target: Node3D = null) -> void:
	sfx = p_sfx
	ship = p_ship
	target = p_target if p_target != null else p_ship
	level = p_level
	kind = p_kind
	info = KINDS[kind]
	rng.seed = seed_value
	var d := Settings.level()
	health = info["health"]
	if kind == "fighter":
		health += d["health"]
	elif kind == "gunship":
		health += 3 * d["health"]
	elif kind == "drone" and Settings.difficulty == "hard":
		health += 1
	engine = sfx.borrow_3d()
	engine.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	engine.unit_size = info["unit"]
	_new_orbit()
	fire_timer = rng.randf_range(3.0, 5.0)
	var every := missile_every()
	missile_cd = rng.randf_range(4.0, 7.0) if every > 0.0 else 99999.0


func engine_sound() -> String:
	match kind:
		"gunship": return "gunship_engine"
		"drone": return "drone_engine"
	return "enemy_engine_" + Settings.enemy_engine


func start_engine(volume_db := 999.0) -> void:
	if volume_db == 999.0:
		volume_db = info["engine_db"]
	# Drones of one swarm should not drone in unison.
	var pitch := 1.0 if kind != "drone" else rng.randf_range(0.92, 1.1)
	sfx.play_on(engine, engine_sound(), true, volume_db, pitch)
	if kind == "drone":
		engine.set_meta("base_pitch", pitch)


## Seconds between homing missiles, 0 for none.
func missile_every() -> float:
	if kind == "fighter" and Settings.difficulty == "hard":
		return 18.0
	return info["missiles"] / Settings.level()["fire"] if info["missiles"] > 0.0 else 0.0


func speed() -> float:
	return info["speed"] * Settings.level()["speed"] * (1.0 + 0.05 * mini(level - 1, 8))


func hit_radius() -> float:
	return info["radius"]


func _new_orbit() -> void:
	orbit_axis = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
	if orbit_axis.length() < 0.1:
		orbit_axis = Vector3.UP
	var o: Array = info["orbit"]
	orbit_radius = rng.randf_range(o[0], o[1]) - 2.0 * mini(level, 8)
	orbit_dir = 1.0 if rng.randf() < 0.5 else -1.0
	state = "orbit"
	state_time = 0.0
	state_len = rng.randf_range(6.0, 10.0) - 0.4 * mini(level, 8)


func _exit_tree() -> void:
	sfx.give_back(engine)


func _physics_process(delta: float) -> void:
	engine.global_position = global_position
	if not alive or ship == null:
		return
	if hold_local != null:
		global_position = ship.global_transform * (hold_local as Vector3)
		engine.global_position = global_position
		return
	if not ai:
		return
	if not is_instance_valid(target):
		target = ship
	var rel := global_position - target.global_position
	var dist := rel.length()
	var target_rel := rel
	state_time += delta
	match state:
		"orbit":
			# A point ahead of us on the circle around the target.
			var radial := (rel - orbit_axis * rel.dot(orbit_axis))
			if radial.length() < 1.0:
				radial = orbit_axis.cross(Vector3.RIGHT)
			radial = radial.normalized()
			var tangent := orbit_axis.cross(radial) * orbit_dir
			target_rel = radial * orbit_radius + tangent * 25.0
			if state_time > state_len:
				state = "attack"
				state_time = 0.0
		"attack":
			# Come at the target, then break away past it.
			target_rel = Vector3.ZERO
			var close := 22.0 if kind != "gunship" else 45.0
			if dist < close or state_time > 9.0:
				_break_away(rel)
		"break":
			target_rel = break_point
			if (rel - break_point).length() < 12.0 or state_time > 5.0:
				_new_orbit()
	var want := (target_rel - rel)
	var desired := want.normalized() * speed() if want.length() > 1.0 else Vector3.ZERO
	# Never fly straight through the target.
	var keep_off := 14.0 if kind != "gunship" else 30.0
	if dist < keep_off:
		desired += rel.normalized() * speed()
	# Drones keep their swarm together.
	if kind == "drone" and swarm.size() > 1:
		var centre := Vector3.ZERO
		var n := 0
		for d in swarm:
			if is_instance_valid(d) and d.alive and d != self:
				centre += d.global_position
				n += 1
		if n > 0:
			centre /= n
			var to_c := centre - global_position
			if to_c.length() > 18.0:
				desired += to_c.normalized() * speed() * 0.6
			elif to_c.length() < 6.0:
				desired -= to_c.normalized() * speed() * 0.4
	# Steer round asteroids.
	for o in obstacles:
		if not is_instance_valid(o):
			continue
		var away: Vector3 = global_position - o.global_position
		var room: float = o.radius + 12.0
		if away.length() < room:
			desired += away.normalized() * speed() * 1.5 * (1.0 - away.length() / room + 0.3)
	var agility: float = (1.2 + 0.1 * mini(level, 8)) * info["agility"] * Settings.level()["agility"]
	rel_vel = rel_vel.lerp(desired, clampf(agility * delta, 0.0, 1.0))
	_evade(delta)
	# Move with the target, plus our own motion.
	var target_vel: Vector3 = target.get_meta("velocity", Vector3.ZERO)
	global_position += (target_vel + rel_vel) * delta
	engine.global_position = global_position
	if rel_vel.length() > 0.5:
		look_at(global_position + rel_vel, Vector3.UP if absf(rel_vel.normalized().y) < 0.95 else Vector3.RIGHT)
	var base: float = engine.get_meta("base_pitch", 1.0)
	engine.pitch_scale = base * (0.9 + 0.25 * clampf(rel_vel.length() / speed(), 0.0, 1.0))
	_think_fire(delta, dist)


func _break_away(rel: Vector3) -> void:
	state = "break"
	state_time = 0.0
	var away := rel.normalized()
	var side := away.cross(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))).normalized()
	break_point = -away * 30.0 + side * 55.0


## On Normal and Hard, an enemy that feels your aim on it for too long
## jinks hard to one side.
func _evade(delta: float) -> void:
	var limit: float = Settings.level()["evade"]
	if limit <= 0.0 or kind == "gunship":
		return
	var to_me := global_position - ship.global_position
	var angle := rad_to_deg((-ship.global_basis.z).angle_to(to_me))
	if angle < 9.0 and to_me.length() < 200.0:
		aimed_at += delta
	else:
		aimed_at = maxf(0.0, aimed_at - delta * 0.5)
	if aimed_at > limit:
		aimed_at = 0.0
		var side := to_me.cross(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))).normalized()
		rel_vel += side * speed() * 1.1
		if state == "orbit":
			state_time = 0.0


func _think_fire(delta: float, dist: float) -> void:
	# Homing missiles, from range, every so often.
	missile_cd -= delta
	if missile_cd <= 0.0 and dist > 60.0 and dist < 380.0:
		missile_cd = missile_every() * rng.randf_range(0.85, 1.2)
		launched.emit(self)
		return
	fire_timer -= delta
	if fire_timer > 0.0 or dist > 130.0:
		return
	var d := Settings.level()
	var rate: float = d["fire"] * info["fire"] * (1.0 + 0.06 * mini(level, 8))
	fire_timer = rng.randf_range(2.5, 5.0) / rate
	if state == "orbit" and rng.randf() < 0.5:
		return  # Circling: only shoots now and then.
	var chance: float = d["aim"] + info["aim"] + 0.03 * mini(level, 8)
	if state == "attack":
		chance += 0.15
	if dist > 80.0:
		chance -= 0.15
	var evasion: float = target.get_meta("turning", 0.0)
	chance -= 0.25 * evasion
	fired.emit(self, rng.randf() < clampf(chance, 0.05, 0.85))


## Returns true when this hit destroyed the enemy.
func take_hit(amount := 1) -> bool:
	health -= amount
	if health <= 0:
		alive = false
		engine.stop()
		return true
	# A hit fighter or drone jinks hard to one side and breaks away, so you
	# have to find it again. A gunship just takes it.
	if hold_local == null and ai and kind != "gunship":
		var rel := global_position - ship.global_position
		var side := rel.cross(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))).normalized()
		rel_vel += side * (22.0 + 3.0 * mini(level, 8))
		state = "break"
		state_time = 0.0
		break_point = rel.normalized() * 60.0 + side * 45.0
	return false
