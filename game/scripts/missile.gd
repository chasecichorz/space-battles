## A homing missile, yours or the enemy's. It flies fast, turns at a
## limited rate towards its target, and explodes near it. A hard turn at
## the last moment makes it overshoot; a flare can draw it away.
## You hear it: a rocket hiss with a whistle, placed where it is.
class_name Missile
extends Node3D

signal exploded(missile: Missile, hit: Node3D)

const FUSE := 7.0               # explodes this close to its target
const LIFE := 11.0

var side := "enemy"             # "enemy" (aimed at you) or "player"
var target: Node3D
var vel := Vector3.ZERO
var speed := 105.0
var turn_rate := 75.0           # degrees a second
var age := 0.0
var alive := true
var engine: AudioStreamPlayer3D
var sfx: Sfx
var game
var closest := 99999.0          # nearest it has been to its target
var strain := 0.0               # how long you have pulled a hard turn close to it
var dodge_tried := false


func setup(p_game, p_sfx: Sfx, p_side: String, start: Vector3, start_vel: Vector3, p_target: Node3D, p_speed: float, p_turn: float) -> void:
	game = p_game
	sfx = p_sfx
	side = p_side
	target = p_target
	speed = p_speed
	turn_rate = p_turn
	global_position = start
	vel = start_vel
	engine = sfx.borrow_3d()
	engine.global_position = start
	engine.unit_size = 14.0
	# Godot's own Doppler goes wild for something this fast (it closes at
	# up to 260 m/s, most of the speed of sound): a gentler one of our own.
	engine.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	sfx.start_soon(engine, "missile_engine", true, 0.0 if side == "enemy" else -6.0)
	game.register_occludable(engine)


func _physics_process(delta: float) -> void:
	if not alive:
		return
	age += delta
	if age > LIFE:
		explode(null)
		return
	if is_instance_valid(target) and not (target is Enemy and not target.alive):
		var to_t: Vector3 = target.global_position - global_position
		var d := to_t.length()
		closest = minf(closest, d)
		if d < FUSE:
			explode(target)
			return
		if side == "enemy" and target == game.ship and _dodged(delta, to_t):
			return
		# Lead the target a little, then turn towards it, at most turn_rate.
		var tv: Vector3 = target.get_meta("velocity", Vector3.ZERO)
		var aim := (to_t + tv * clampf(d / speed, 0.0, 1.5) * 0.5).normalized()
		var cur := vel.normalized() if vel.length() > 0.1 else aim
		var ang := cur.angle_to(aim)
		var max_turn := deg_to_rad(turn_rate) * delta
		var dir := cur
		if ang > 0.0001:
			dir = cur.slerp(aim, minf(1.0, max_turn / ang)).normalized()
		vel = dir * move_toward(vel.length(), speed, 80.0 * delta)
		# Missed: it has flown past and is moving away. It loops back only
		# if it still has time; most run out.
		if d > closest + 40.0 and age > 4.0:
			explode(null)
			return
	global_position += vel * delta
	engine.global_position = global_position
	set_meta("velocity", vel)
	# Our Doppler: higher while it closes on you, lower as it goes away.
	var to_you: Vector3 = game.ship.global_position - global_position
	var you_vel: Vector3 = game.ship.get_meta("velocity", Vector3.ZERO)
	var closing := (vel - you_vel).dot(to_you.normalized()) if to_you.length() > 0.1 else 0.0
	engine.pitch_scale = clampf(1.0 / (1.0 - 0.45 * closing / 343.0), 0.75, 1.35)
	for rock in game.asteroids:
		if global_position.distance_to(rock.global_position) < rock.radius:
			explode(null)
			return


## A hard turn held in the last moments before it reaches you can make it
## overshoot: its seeker cannot follow. The chance depends on the
## difficulty, and is better while you boost.
func _dodged(delta: float, to_t: Vector3) -> bool:
	var you_vel: Vector3 = target.get_meta("velocity", Vector3.ZERO)
	var closing := (vel - you_vel).dot(to_t.normalized())
	var tti := to_t.length() / closing if closing > 1.0 else 99.0
	var turning: float = target.get_meta("turning", 0.0)
	if tti < 1.5 and turning > 0.75:
		strain += delta
	if strain > 0.35 and not dodge_tried:
		dodge_tried = true
		var chance: float = Settings.level()["dodge"]
		if game.boost_level > 0.5:
			chance += 0.15
		if game.rng.randf() < chance:
			target = null
			game.log_event("missile_dodged")
			return true
		game.log_event("missile_dodge_failed")
	return false


func explode(hit: Node3D) -> void:
	if not alive:
		return
	alive = false
	sfx.give_back(engine)
	exploded.emit(self, hit)
	get_tree().create_timer(0.5).timeout.connect(queue_free)


## A flare: a burning decoy dropped behind you for a few seconds.
class Flare extends Node3D:
	var vel := Vector3.ZERO
	var life := 3.5
	var burn: AudioStreamPlayer3D
	var sfx: Sfx

	func _physics_process(delta: float) -> void:
		global_position += vel * delta
		burn.global_position = global_position
		vel *= 1.0 - 0.6 * delta
		set_meta("velocity", vel)
		life -= delta
		if life <= 0.0:
			queue_free()

	func _exit_tree() -> void:
		sfx.give_back(burn)
