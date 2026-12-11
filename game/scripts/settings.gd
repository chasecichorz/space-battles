## The player's choices, kept in user://settings.cfg (a plain text file).
## Difficulty, inverted pitch, the enemy engine sound, speech, and any
## remapped keys and controller buttons.
class_name Settings
extends RefCounted

const PATH := "user://settings.cfg"

## The enemy fighter's engine sound. The first is the default; the others
## can be chosen in Settings (or by editing the file) by ear.
const ENGINES := {
	"whine": "Whine: a jet turbine that sings",
	"growl": "Growl: a deep engine with a turbine hiss",
	"roar": "Roar: a rocket roar",
	"pulse": "Pulse: the first test flight's pulsing engine",
}
const DIFFICULTIES := ["easy", "normal", "hard"]

static var difficulty := "normal"
static var invert_pitch := false
static var enemy_engine := "whine"
static var speech := true
static var speech_volume := 50
## The game's sound dips while the game speaks.
static var duck := true
static var radar_words_after_sweep := false
## Overrides only: action -> {"keys": [physical keycodes], "joy": [buttons]}
static var bindings := {}


static func load_all() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) != OK:
		return
	var d: String = c.get_value("game", "difficulty", difficulty)
	difficulty = d if d in DIFFICULTIES else "normal"
	invert_pitch = bool(c.get_value("game", "invert_pitch", invert_pitch))
	var e: String = c.get_value("sound", "enemy_engine", enemy_engine)
	enemy_engine = e if ENGINES.has(e) else "whine"
	speech = bool(c.get_value("speech", "on", speech))
	speech_volume = clampi(int(c.get_value("speech", "volume", speech_volume)), 10, 100)
	duck = bool(c.get_value("speech", "dip_game_sound", duck))
	radar_words_after_sweep = bool(c.get_value("speech", "radar_words_after_sweep", radar_words_after_sweep))
	var b = c.get_value("controls", "bindings", {})
	bindings = b if b is Dictionary else {}


static func save_all() -> void:
	var c := ConfigFile.new()
	c.set_value("game", "difficulty", difficulty)
	c.set_value("game", "invert_pitch", invert_pitch)
	c.set_value("sound", "enemy_engine", enemy_engine)
	c.set_value("speech", "on", speech)
	c.set_value("speech", "volume", speech_volume)
	c.set_value("speech", "dip_game_sound", duck)
	c.set_value("speech", "radar_words_after_sweep", radar_words_after_sweep)
	c.set_value("controls", "bindings", bindings)
	var err := c.save(PATH)
	if err != OK:
		push_warning("Could not save settings: %d" % err)


## Everything that changes with the difficulty, in one place.
## speed: enemy speed factor. aim: chance that an enemy shot is on target.
## fire: enemy fire rate factor. agility: how fast enemies turn.
## evade: seconds an enemy tolerates your aim before it jinks away (0 = never).
## damage: factor on the damage you take. recharge_delay / recharge_rate:
## your shields. health: extra hits enemies can take. missile_turn: degrees a
## second an enemy missile can turn. flare: chance a flare fools a missile.
static func level() -> Dictionary:
	return LEVELS[difficulty]


const LEVELS := {
	"easy": {"name": "Easy", "speed": 0.8, "aim": 0.25, "fire": 0.7, "agility": 0.9, "evade": 0.0,
		"damage": 0.7, "recharge_delay": 3.0, "recharge_rate": 5.0, "health": 0, "missile_turn": 55.0,
		"flare": 0.85, "points": 0.75, "lock_time": 1.0, "missile_speed": 92.0, "dodge": 0.75, "max_shots": 1,
		"about": "Easy. Slower enemies that often miss. Your shields come back quickly."},
	"normal": {"name": "Normal", "speed": 1.15, "aim": 0.45, "fire": 1.25, "agility": 1.4, "evade": 1.4,
		"damage": 1.0, "recharge_delay": 4.0, "recharge_rate": 2.5, "health": 1, "missile_turn": 75.0,
		"flare": 0.7, "points": 1.0, "lock_time": 1.5, "missile_speed": 106.0, "dodge": 0.55, "max_shots": 2,
		"about": "Normal. Quick enemies that dodge when you aim at them too long."},
	"hard": {"name": "Hard", "speed": 1.4, "aim": 0.6, "fire": 1.6, "agility": 1.8, "evade": 0.8,
		"damage": 1.3, "recharge_delay": 6.0, "recharge_rate": 1.5, "health": 2, "missile_turn": 95.0,
		"flare": 0.55, "points": 1.5, "lock_time": 2.0, "missile_speed": 120.0, "dodge": 0.4, "max_shots": 3,
		"about": "Hard. Fast, sharp shooting enemies that dodge quickly. Shields come back slowly."},
}
