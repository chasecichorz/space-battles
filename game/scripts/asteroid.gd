## An asteroid: a rock floating in space. Near it you hear a faint rumble.
## It blocks shots, and it blocks sound: with Steam Audio, its shape is
## put into Steam Audio's scene, so sounds behind it are heard muffled
## (occlusion and transmission through rock). Flying into it hurts.
class_name Asteroid
extends Node3D

const RUMBLE_RANGE := 160.0
const TRANSMISSION := [0.55, 0.35, 0.2]

var radius := 15.0
var sfx: Sfx
var mesh: MeshInstance3D
var geometry: Node = null
var rumble: AudioStreamPlayer3D
var rumbling := false
var rumble_db := -4.0


func setup(p_sfx: Sfx, p_radius: float, with_geometry := true) -> void:
	sfx = p_sfx
	radius = p_radius
	mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 16
	sm.rings = 8
	mesh.mesh = sm
	add_child(mesh)
	if with_geometry and sfx.steam and ClassDB.class_exists("SteamAudioGeometry"):
		geometry = ClassDB.instantiate("SteamAudioGeometry")
		var mat: Resource = ClassDB.instantiate("SteamAudioMaterial")
		# Not real rock: a game rock that muffles. Sound passes two surfaces
		# (in and out), so these fractions are squared: about -10 dB of the
		# low sound gets through, much less of the high.
		mat.set("absorption_low", 0.1)
		mat.set("absorption_mid", 0.2)
		mat.set("absorption_high", 0.3)
		mat.set("transmission_low", TRANSMISSION[0])
		mat.set("transmission_mid", TRANSMISSION[1])
		mat.set("transmission_high", TRANSMISSION[2])
		geometry.set("material", mat)
		mesh.add_child(geometry)
	rumble = sfx.borrow_3d()
	# The rumble comes from the rock's near side; the rock must not block it.
	if sfx.steam:
		rumble.set("occlusion", false)
	rumble.unit_size = radius * 0.5
	rumble.max_distance = RUMBLE_RANGE + radius


func _exit_tree() -> void:
	sfx.give_back(rumble)


## Moves the rock (and tells Steam Audio its shape moved).
func place(where: Vector3) -> void:
	global_position = where
	if geometry != null:
		geometry.call("recalculate")


## The faint rumble plays only when you are near, to spare the processor.
func update_rumble(listener: Vector3) -> void:
	var near := global_position.distance_to(listener) < RUMBLE_RANGE + radius
	if near:
		rumble.global_position = global_position + (listener - global_position).normalized() * (radius + 1.0)
	if near and not rumbling:
		rumbling = true
		sfx.start_soon(rumble, "asteroid_rumble", true, rumble_db, randf_range(0.85, 1.15))
	elif not near and rumbling:
		rumbling = false
		rumble.stop()


## Where a ray from 'from' along unit 'dir' first meets the rock, as a
## distance, or -1 if it misses.
func ray_hit(from: Vector3, dir: Vector3) -> float:
	var oc := from - global_position
	var b := oc.dot(dir)
	var c := oc.length_squared() - radius * radius
	var h := b * b - c
	if h < 0.0:
		return -1.0
	var t := -b - sqrt(h)
	if t < 0.0:
		t = -b + sqrt(h)
		if t < 0.0:
			return -1.0
		return 0.0  # inside
	return t


static func ray_hit_sphere(from: Vector3, dir: Vector3, centre: Vector3, r: float) -> float:
	var oc := from - centre
	var b := oc.dot(dir)
	var c := oc.length_squared() - r * r
	var h := b * b - c
	if h < 0.0:
		return -1.0
	var t := -b - sqrt(h)
	return t if t >= 0.0 else -1.0
