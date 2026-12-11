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
const POOL_SIZE := 10

var steam := false
## Steam Audio air absorption on new 3D sources (tests compare both).
var air_absorption := true
const AIR := [0.0002, 0.0045, 0.012]
## Steam Audio occlusion by asteroids on new 3D sources.
var occlusion := true
var streams := {}
var _pool: Array = []
var _pool_busy_until: Array = []
var _pool_live: Array = []      # playing a real sound (not the silence)
var _spare: Array = []          # borrowed sources given back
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
		_pool_live.append(false)
	print("AUDIO: steam_audio=", steam, " driver=", AudioServer.get_driver_name(), " rate=", AudioServer.get_mix_rate())


func _make_buses() -> void:
	# Master gets a limiter so a big explosion can never clip, and is kept
	# 5 dB down so speech (the screen reader, or our own) still has room.
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, lim)
	AudioServer.set_bus_volume_db(0, -5.0)
	for bus_name in ["Game", "UI", "Cockpit", "Behind rock"]:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		# The cockpit's own sounds go through the Game bus, so a pause
		# silences them too.
		AudioServer.set_bus_send(i, "Game" if bus_name in ["Cockpit", "Behind rock"] else "Master")
		if bus_name == "Behind rock":
			# Sounds behind an asteroid: the rock lets the low part through.
			var lp := AudioEffectLowPassFilter.new()
			lp.cutoff_hz = 1400.0
			lp.resonance = 0.5
			lp.db = AudioEffectFilter.FILTER_6DB
			AudioServer.add_bus_effect(i, lp)
		if bus_name == "Cockpit":
			# A small, hard room: your own ship's sounds ring a little
			# inside the cockpit. Open space itself has no echo.
			var rv := AudioEffectReverb.new()
			rv.room_size = 0.35
			rv.damping = 0.45
			rv.spread = 0.8
			rv.hipass = 0.1
			rv.predelay_msec = 8.0
			rv.predelay_feedback = 0.3
			rv.dry = 1.0
			rv.wet = 0.3
			AudioServer.add_bus_effect(i, rv)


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
		# Asteroids block sound: Steam Audio traces from the listener to the
		# source through the scene's rock shapes (occlusion) and lets some
		# sound through the rock (transmission; in this build of the
		# extension the same for all frequencies, see Game._update_occlusion).
		p.set("occlusion", occlusion)
		p.set("occlusion_radius", 1.5)
		p.set("occlusion_samples", 16)
		p.set("transmission_rays", 4)
		p.set("reflection", false)
		# Distance makes sounds duller: Steam Audio's air absorption, by
		# frequency band (its default model of real air). Space has no air,
		# but your ears expect it, and it tells near from far.
		p.set("air_absorption", air_absorption)
		# Stronger than real air (exponential model, per metre, for the
		# bands around 400 Hz, 2.5 kHz and 15 kHz), so that 200 m away
		# sounds clearly duller than 20 m away.
		p.set("air_absorption_model", 1)
		p.set("air_absorption_low", AIR[0])
		p.set("air_absorption_mid", AIR[1])
		p.set("air_absorption_high", AIR[2])
		# Steam Audio does the direction; Godot only does the distance.
		p.panning_strength = 0.0
	else:
		p = AudioStreamPlayer3D.new()
		p.panning_strength = 1.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.unit_size = 20.0
	p.max_distance = 600.0
	# Without Steam Audio: Godot's own dulling of far sounds instead.
	if not steam or not air_absorption:
		p.attenuation_filter_cutoff_hz = 9000.0
		p.attenuation_filter_db = -10.0
	else:
		p.attenuation_filter_db = 0.0
	p.bus = "Game"
	return p


## A 3D source for something that comes and goes (an enemy, a missile, a
## flare, a rock). It lives in the world for the whole game and is never
## freed: freeing a Steam Audio source the audio thread may still be using
## corrupted memory (found in the tests). Give it back with give_back();
## the owner keeps its position up to date.
func borrow_3d() -> AudioStreamPlayer3D:
	var p: AudioStreamPlayer3D
	if _spare.is_empty():
		p = make_3d()
		_world.add_child(p)
	else:
		p = _spare.pop_back()
	p.set_meta("gen", int(p.get_meta("gen", 0)) + 1)
	p.set_meta("lent", true)
	p.volume_db = 0.0
	p.pitch_scale = 1.0
	p.unit_size = 20.0
	p.max_distance = 600.0
	p.bus = "Game"
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	p.attenuation_filter_db = 0.0 if steam and air_absorption else -10.0
	p.attenuation_filter_cutoff_hz = 9000.0
	p.set_meta("occluded", 0.0)
	p.set_meta("base_pitch", 1.0)
	if steam:
		p.set("occlusion", occlusion)
	return p


func give_back(p: AudioStreamPlayer3D) -> void:
	if p == null or not is_instance_valid(p) or not p.get_meta("lent", false):
		return
	p.stop()
	p.set_meta("lent", false)
	p.set_meta("gen", int(p.get_meta("gen", 0)) + 1)
	_spare.append(p)


## Starts a looping or one-shot sound on a 3D source that is already in the tree.
func play_on(p: AudioStreamPlayer3D, name: String, looping := false, volume_db := 0.0, pitch := 1.0) -> void:
	var s := get_stream(name, looping)
	p.set_meta("stream", name)
	if steam:
		p.volume_db = volume_db
		p.pitch_scale = pitch
		p.call("play_stream", s, 0.0, 0.0, 1.0)
	else:
		p.stream = s
		p.volume_db = volume_db
		p.pitch_scale = pitch
		p.play()


## Plays silence on a 3D source, so Steam Audio keeps its direction up to
## date until a real sound starts on it.
func keep_alive(p: AudioStreamPlayer3D) -> void:
	play_on(p, "silence", true, -60.0)


## A one-shot sound at a point in space.
##
## Steam Audio only updates a source's direction while the source plays,
## and a stopped source starts late (about 60 ms). So the pool's sources
## always play: silence when idle. A sound starts one physics step after
## its source is moved, so its very first moment is heard in the right place.
func play_at(name: String, where: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var best := 0
	for i in POOL_SIZE:
		if _pool_busy_until[i] < now:
			best = i
			break
		if _pool_busy_until[i] < _pool_busy_until[best]:
			best = i
	var p: AudioStreamPlayer3D = _pool[best]
	_pool_busy_until[best] = now + streams[name].get_length() / pitch + 0.15
	_pool_live[best] = true
	if steam and not p.playing:
		keep_alive(p)
	p.global_position = where
	if steam:
		await get_tree().physics_frame
	p.global_position = where
	play_on(p, name, false, volume_db, pitch)


## Starts a sound on a 3D source that was just placed: with Steam Audio the
## source plays silence for two physics steps first (see play_at).
func start_soon(p: AudioStreamPlayer3D, name: String, looping := false, volume_db := 0.0, pitch := 1.0) -> void:
	var gen: int = p.get_meta("gen", 0)
	if steam:
		keep_alive(p)
		await get_tree().physics_frame
		await get_tree().physics_frame
	# Not if the source was given back (and maybe lent out again) meanwhile.
	if is_instance_valid(p) and p.is_inside_tree() and p.get_meta("gen", 0) == gen:
		play_on(p, name, looping, volume_db, pitch)


func _process(_delta: float) -> void:
	if not steam:
		return
	var now := Time.get_ticks_msec() / 1000.0
	for i in _pool.size():
		var p: AudioStreamPlayer3D = _pool[i]
		if _pool_live[i] and _pool_busy_until[i] < now:
			_pool_live[i] = false
			keep_alive(p)
		elif not p.playing:
			keep_alive(p)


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
