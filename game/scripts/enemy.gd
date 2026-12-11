## One enemy fighter. It circles the player, makes attack runs, and shoots.
## It flies in the player's moving frame, so it can always keep up.
class_name Enemy
extends Node3D

signal fired(enemy: Enemy, will_hit: bool)

var sfx: Sfx
var ship: Node3D
var level := 1
var health := 3
var alive := true
var ai := true
## When set (tests), the enemy is pinned at this point in the ship's own frame.
var hold_local = null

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


func setup(p_sfx: Sfx, p_ship: Node3D, p_level: int, seed_value: int) -> void:
	sfx = p_sfx
	ship = p_ship
	level = p_level
	rng.seed = seed_value
	engine = sfx.make_3d()
	engine.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	add_child(engine)
	_new_orbit()
	fire_timer = rng.randf_range(3.0, 5.0)


func start_engine(volume_db := 2.0) -> void:
	sfx.play_on(engine, "enemy_engine", true, volume_db, 1.0)


func speed() -> float:
	return 24.0 + 6.0 * level


func _new_orbit() -> void:
	orbit_axis = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
	if orbit_axis.length() < 0.1:
		orbit_axis = Vector3.UP
	orbit_radius = rng.randf_range(40.0, 85.0) - 2.0 * level
	orbit_dir = 1.0 if rng.randf() < 0.5 else -1.0
	state = "orbit"
	state_time = 0.0
	state_len = rng.randf_range(6.0, 10.0) - 0.4 * level


func _physics_process(delta: float) -> void:
	if not alive or ship == null:
		return
	if hold_local != null:
		global_position = ship.global_transform * (hold_local as Vector3)
		return
	if not ai:
		return
	var rel := global_position - ship.global_position
	var dist := rel.length()
	var target_rel := rel
	state_time += delta
	match state:
		"orbit":
			# A point ahead of us on the circle around the player.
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
			# Come at the player, then break away past them.
			target_rel = Vector3.ZERO
			if dist < 22.0 or state_time > 9.0:
				state = "break"
				state_time = 0.0
				var away := rel.normalized()
				var side := away.cross(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))).normalized()
				break_point = -away * 30.0 + side * 55.0
		"break":
			target_rel = break_point
			if (rel - break_point).length() < 12.0 or state_time > 5.0:
				_new_orbit()
	var want := (target_rel - rel)
	var desired := want.normalized() * speed() if want.length() > 1.0 else Vector3.ZERO
	# Never fly straight through the player's head.
	if dist < 14.0:
		desired += rel.normalized() * speed()
	var agility := 1.2 + 0.15 * level
	rel_vel = rel_vel.lerp(desired, clampf(agility * delta, 0.0, 1.0))
	# Move with the player's ship, plus our own motion.
	var ship_vel: Vector3 = ship.get_meta("velocity", Vector3.ZERO)
	global_position += (ship_vel + rel_vel) * delta
	if rel_vel.length() > 0.5:
		look_at(global_position + rel_vel, Vector3.UP if absf(rel_vel.normalized().y) < 0.95 else Vector3.RIGHT)
	engine.pitch_scale = 0.9 + 0.25 * clampf(rel_vel.length() / speed(), 0.0, 1.0)
	_think_fire(delta, dist)


func _think_fire(delta: float, dist: float) -> void:
	fire_timer -= delta
	if fire_timer > 0.0 or dist > 120.0:
		return
	var rate := 1.0 + 0.15 * level
	fire_timer = rng.randf_range(2.5, 5.0) / rate
	if state == "orbit" and rng.randf() < 0.5:
		return  # Circling: only shoots now and then.
	var chance := 0.35 + 0.05 * level
	if state == "attack":
		chance += 0.15
	if dist > 80.0:
		chance -= 0.15
	var evasion: float = ship.get_meta("turning", 0.0)
	chance -= 0.25 * evasion
	fired.emit(self, rng.randf() < clampf(chance, 0.1, 0.8))


## Returns true when this hit destroyed the enemy.
func take_hit() -> bool:
	health -= 1
	if health <= 0:
		alive = false
		engine.stop()
		return true
	# A hit enemy jinks hard to one side and breaks away, so you have to
	# find it again.
	if hold_local == null and ai:
		var rel := global_position - ship.global_position
		var side := rel.cross(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))).normalized()
		rel_vel += side * (22.0 + 3.0 * level)
		state = "break"
		state_time = 0.0
		break_point = rel.normalized() * 60.0 + side * 45.0
	return false
