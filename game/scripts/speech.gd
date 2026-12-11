## Short spoken status lines through the system speech (speech-dispatcher
## on Linux). Every line is also printed as "SAY: ..." so tests can check it.
class_name Speech
extends RefCounted

static var enabled := true
## While a menu is open, menus speak even with speech switched off.
static var menu_open := false
static var said: PackedStringArray = []
static var _voice := ""
static var _checked := false
static var _next_id := 1
## The utterances started and not yet finished (for dipping the game sound).
static var _talking := {}
## Seconds of speech still expected when the speech system does not say
## when it is done.
static var _guess_until := 0.0


static func available() -> bool:
	return DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH)


static func _pick_voice() -> void:
	_checked = true
	if not available():
		return
	DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_STARTED, func(id): _talking[id] = true)
	for kind in [DisplayServer.TTS_UTTERANCE_ENDED, DisplayServer.TTS_UTTERANCE_CANCELED]:
		DisplayServer.tts_set_utterance_callback(kind, func(id): _talking.erase(id))
	var voices := DisplayServer.tts_get_voices_for_language("en")
	if voices.is_empty():
		var all := DisplayServer.tts_get_voices()
		if not all.is_empty():
			_voice = all[0]["id"]
	else:
		_voice = voices[0]


## Says text, cutting off whatever was being said.
static func say(text: String, interrupt := true) -> void:
	said.append(text)
	print("SAY: ", text)
	if not enabled and not menu_open:
		return
	if not _checked:
		_pick_voice()
	if available() and _voice != "":
		if interrupt:
			_talking.clear()
		DisplayServer.tts_speak(text, _voice, Settings.speech_volume, 1.0, 1.15, _next_id, interrupt)
		_next_id += 1
		# A fallback guess of how long it takes, if no "ended" ever comes:
		# about 15 characters a second at this rate.
		_guess_until = Time.get_ticks_msec() / 1000.0 + 0.4 + text.length() / 15.0


## True while the game's own voice is speaking.
static func talking() -> bool:
	if not _talking.is_empty():
		return Time.get_ticks_msec() / 1000.0 < _guess_until + 2.0
	return false


## Before the game ends: the speech system must not call back into a
## script that is gone.
static func shutdown() -> void:
	if available() and _checked:
		DisplayServer.tts_stop()
		for kind in [DisplayServer.TTS_UTTERANCE_STARTED, DisplayServer.TTS_UTTERANCE_ENDED,
				DisplayServer.TTS_UTTERANCE_CANCELED, DisplayServer.TTS_UTTERANCE_BOUNDARY]:
			DisplayServer.tts_set_utterance_callback(kind, Callable())


static func stop() -> void:
	if available():
		DisplayServer.tts_stop()
