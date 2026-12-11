## Sound loading, the audio buses, and the 3D sound sources.
##
## 3D sources use Valve's Steam Audio (through the godot-steam-audio
## extension) so that every sound passes through a head related transfer
## function (HRTF): you hear left and right, and also front, behind, above
## and below, in headphones. If the extension is missing, Godot's own 3D
## sound is used instead, which only pans left and right.
class_name Sfx
extends Node

const SOUND_DIR := "res://sounds/"
const POOL_SIZE := 12

var steam := false
var streams := {}
var _pool: Array = []
var _pool_busy_until: Array = []
var _world: Node3D


func setup(world: Node3D) -> void:
	_world = world
	steam = ClassDB.class_exists("SteamAudioPlayer")
	_make_buses()
	_load_all()
	for i in POOL_SIZE:
		var p := make_3d()
		_world.add_child(p)
		_pool.append(p)
		_pool_busy_until.append(0.0)
	print("AUDIO: steam_audio=", steam, " driver=", AudioServer.get_driver_name(), " rate=", AudioServer.get_mix_rate())


func _make_buses() -> void:
	# Master gets a limiter so a big explosion can never clip, and is kept
	# 5 dB down so speech (the screen reader, or our own) still has room.
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, lim)
	AudioServer.set_bus_volume_db(0, -5.0)
	for bus_name in ["Game", "UI", "Cockpit"]:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		# The cockpit's own sounds go through the Game bus, so a pause
		# silences them too.
		AudioServer.set_bus_send(i, "Game" if bus_name == "Cockpit" else "Master")


func _load_all() -> void:
	var dir := DirAccess.open(SOUND_DIR)
	for f in dir.get_files():
		var name := f
		if f.ends_with(".import"):
			name = f.trim_suffix(".import")
		if not name.ends_with(".ogg") or streams.has(name.get_basename()):
			continue
		var s: AudioStream = load(SOUND_DIR + name)
		streams[name.get_basename()] = s


func get_stream(name: String, looping := false) -> AudioStream:
	var s: AudioStreamOggVorbis = streams[name]
	if looping:
		s = s.duplicate()
		s.loop = true
	return s


## A random one of name_1, name_2, ...
func pick(prefix: String) -> String:
	var options := []
	for k in streams:
		if k.begins_with(prefix + "_"):
			options.append(k)
	return options[randi() % options.size()]


## A 3D sound source. Not yet in the tree.
func make_3d() -> AudioStreamPlayer3D:
	var p: AudioStreamPlayer3D
	if steam:
		p = ClassDB.instantiate("SteamAudioPlayer")
		p.set("ambisonics", true)
		p.set("ambisonics_order", 3)
		p.set("occlusion", false)
		p.set("reflection", false)
		# Steam Audio does the direction; Godot only does the distance.
		p.panning_strength = 0.0
	else:
		p = AudioStreamPlayer3D.new()
		p.panning_strength = 1.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.unit_size = 20.0
	p.max_distance = 600.0
	# Far away sounds get duller, as they would through air.
	p.attenuation_filter_cutoff_hz = 9000.0
	p.attenuation_filter_db = -10.0
	p.bus = "Game"
	return p


## Starts a looping or one-shot sound on a 3D source that is already in the tree.
func play_on(p: AudioStreamPlayer3D, name: String, looping := false, volume_db := 0.0, pitch := 1.0) -> void:
	var s := get_stream(name, looping)
	if steam:
		p.volume_db = volume_db
		p.pitch_scale = pitch
		p.call("play_stream", s, 0.0, 0.0, 1.0)
	else:
		p.stream = s
		p.volume_db = volume_db
		p.pitch_scale = pitch
		p.play()


## A one-shot sound at a point in space.
func play_at(name: String, where: Vector3, volume_db := 0.0, pitch := 1.0) -> AudioStreamPlayer3D:
	var now := Time.get_ticks_msec() / 1000.0
	var best := 0
	for i in POOL_SIZE:
		if _pool_busy_until[i] < now:
			best = i
			break
		if _pool_busy_until[i] < _pool_busy_until[best]:
			best = i
	var p: AudioStreamPlayer3D = _pool[best]
	p.global_position = where
	play_on(p, name, false, volume_db, pitch)
	_pool_busy_until[best] = now + streams[name].get_length() / pitch + 0.1
	return p


## A plain (not 3D) sound player, for your own ship and the menus.
func make_flat(bus := "Game") -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	return p


func play_flat(p: AudioStreamPlayer, name: String, looping := false, volume_db := 0.0, pitch := 1.0) -> void:
	p.stream = get_stream(name, looping)
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()
