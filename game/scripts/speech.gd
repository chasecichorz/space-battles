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


static func available() -> bool:
	return DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH)


static func _pick_voice() -> void:
	_checked = true
	if not available():
		return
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
		DisplayServer.tts_speak(text, _voice, Settings.speech_volume, 1.0, 1.15, 0, interrupt)


static func stop() -> void:
	if available():
		DisplayServer.tts_stop()
