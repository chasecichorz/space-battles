## The audio radar. One key plays a quick sweep: a short tone for each
## contact, placed in its direction around your head (6 m away, so it is
## always clear), in order clockwise from straight ahead. The pitch tells
## the distance: high is close, low is far. A contact behind you sounds
## twice, so front and behind cannot be mixed up. Each kind has its own
## tone: a fighter a bright blip, a gunship a low buzz, a drone a tick,
## and the mission's goal (a ship to guard, a jump point) a chime.
class_name Radar
extends Node

const TONE_GAP := 0.2
const DOUBLE_GAP := 0.08
const PLACE := 6.0
const NEAR := 30.0
const FAR := 300.0
const MAX_CONTACTS := 10

var game
var sfx: Sfx
var srcs: Array = []
var start_snd: AudioStreamPlayer
var sweeping := false
## What the last sweep played, for the tests: [{"kind", "local", "pitch"}].
var last_sweep: Array = []


func setup(p_game, p_sfx: Sfx) -> void:
	game = p_game
	sfx = p_sfx
	# One source per contact: Steam Audio updates a source's direction on
	# its own tick, so a source must be in place a moment before it sounds.
	for i in MAX_CONTACTS:
		var p := sfx.make_3d()
		p.unit_size = PLACE
		if sfx.steam:
			p.set("air_absorption", false)
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		game.ship.add_child(p)
		srcs.append(p)
	start_snd = sfx.make_flat()
	add_child(start_snd)


## Pitch for a distance: 1.5 at 30 m or nearer, 0.7 at 300 m or farther.
static func pitch_for(dist: float) -> float:
	var f := clampf((dist - NEAR) / (FAR - NEAR), 0.0, 1.0)
	return lerpf(1.5, 0.7, sqrt(f))


## Clockwise angle from straight ahead, 0 to 360 degrees.
static func bearing(local: Vector3) -> float:
	return fposmod(rad_to_deg(atan2(local.x, -local.z)), 360.0)


func sweep() -> void:
	if sweeping:
		return
	sweeping = true
	var contacts: Array = game.radar_contacts()
	contacts.sort_custom(func(a, b): return bearing(game._local(a["node"].global_position)) < bearing(game._local(b["node"].global_position)))
	contacts = contacts.slice(0, MAX_CONTACTS)
	last_sweep = []
	game.log_event("radar sweep %d" % contacts.size())
	sfx.play_flat(start_snd, "radar_start", false, -8.0)
	for i in contacts.size():
		var node: Node3D = contacts[i]["node"]
		srcs[i].position = game._local(node.global_position).normalized() * PLACE
		sfx.keep_alive(srcs[i])
	await get_tree().create_timer(0.16).timeout
	if contacts.is_empty():
		sfx.play_flat(start_snd, "menu_edge", false, -8.0)
	for i in contacts.size():
		var c: Dictionary = contacts[i]
		var node: Node3D = c["node"]
		if not is_instance_valid(node):
			continue
		var local: Vector3 = game._local(node.global_position)
		var dist := local.length()
		var pitch := pitch_for(dist)
		var behind := local.z > 0.0
		var p: AudioStreamPlayer3D = srcs[i]
		p.position = local.normalized() * PLACE
		sfx.play_on(p, c["sound"], false, c.get("db", 0.0), pitch)
		last_sweep.append({"kind": c["kind"], "local": local, "pitch": pitch, "behind": behind})
		game.log_event("radar_tone %s %s dist=%d pitch=%.2f%s" % [c["kind"], game.describe_place(node.global_position).replace(" ", "_"), int(dist), pitch, " twice" if behind else ""])
		if behind:
			await get_tree().create_timer(DOUBLE_GAP).timeout
			sfx.play_on(p, c["sound"], false, c.get("db", 0.0), pitch)
		await get_tree().create_timer(TONE_GAP).timeout
	await get_tree().create_timer(0.3).timeout
	for p in srcs:
		p.stop()
	sweeping = false
	if Settings.radar_words_after_sweep:
		Speech.say(game.describe_enemies())
