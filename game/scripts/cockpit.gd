## Your own ship, heard from inside: a quiet cockpit hum, the hull creaking
## on hard turns, the shields humming as they charge (higher as they fill),
## and the low shield alarm, more urgent when shields are nearly gone.
## Everything here goes through the Cockpit bus, which rings a little like
## a small metal room.
class_name Cockpit
extends Node

const HARD_TURN := 0.8          # turn strength that strains the hull
const STRAIN_SECONDS := 0.35    # how long before it creaks

var game
var sfx: Sfx
var hum: AudioStreamPlayer
var charge: AudioStreamPlayer
var alarm: AudioStreamPlayer
var creak_src: AudioStreamPlayer3D
var rng := RandomNumberGenerator.new()
var strain := 0.0
var creak_cd := 0.0
var charge_level := 0.0         # 0..1, for a smooth fade in and out
var on := false


func setup(p_game, p_sfx: Sfx) -> void:
	game = p_game
	sfx = p_sfx
	rng.seed = 4242
	hum = sfx.make_flat("Cockpit")
	charge = sfx.make_flat("Cockpit")
	alarm = sfx.make_flat("Cockpit")
	for p in [hum, charge, alarm]:
		add_child(p)
	creak_src = sfx.make_3d()
	creak_src.bus = "Cockpit"
	creak_src.unit_size = 2.0
	game.ship.add_child(creak_src)


func start() -> void:
	on = true
	strain = 0.0
	creak_cd = 1.0
	charge_level = 0.0
	sfx.play_flat(hum, "cockpit_hum", true, -22.0)


func stop() -> void:
	on = false
	for p in [hum, charge, alarm]:
		p.stop()
	creak_src.stop()


## turning: 0..1. shields and max_shields: now and full.
## recharging: true while the shields are coming back.
func update(delta: float, turning: float, shields: float, max_shields: float, recharging: bool) -> void:
	if not on:
		return
	# The hull strains on a hard turn that is held.
	if turning > HARD_TURN:
		strain = minf(strain + delta, 1.0)
	elif turning < 0.5:
		strain = 0.0
	else:
		strain = maxf(0.0, strain - delta * 2.0)
	creak_cd -= delta
	if strain > STRAIN_SECONDS and creak_cd <= 0.0:
		creak(clampf((turning - HARD_TURN) / (1.0 - HARD_TURN), 0.3, 1.0))
		creak_cd = rng.randf_range(1.6, 3.2)
	# Shield charging: fades in, its pitch rises with the shield level.
	var want := 1.0 if recharging else 0.0
	charge_level = move_toward(charge_level, want, delta * (2.0 if recharging else 4.0))
	if charge_level > 0.01:
		if not charge.playing:
			sfx.play_flat(charge, "shield_charge", true, -80.0)
		charge.volume_db = -20.0 + linear_to_db(charge_level)
		charge.pitch_scale = 0.8 + 0.5 * clampf(shields / max_shields, 0.0, 1.0)
	elif charge.playing:
		charge.stop()
	# The alarm: below 30 percent; faster and higher below 15.
	var pct := shields / max_shields * 100.0
	if pct < 30.0 and shields > 0.0:
		if not alarm.playing:
			sfx.play_flat(alarm, "shield_alarm", true, -18.0)
			game.log_event("alarm on")
		alarm.pitch_scale = 1.25 if pct < 15.0 else 1.0
	elif alarm.playing:
		alarm.stop()
		game.log_event("alarm off")


## A creak somewhere in the hull around you. strength 0..1.
func creak(strength := 1.0) -> void:
	creak_src.position = Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(-0.6, 0.8), rng.randf_range(-1.0, 1.0))
	sfx.start_soon(creak_src, sfx.pick("hull_creak"), false, -6.0 + 6.0 * strength, rng.randf_range(0.9, 1.1))
	game.log_event("creak")
