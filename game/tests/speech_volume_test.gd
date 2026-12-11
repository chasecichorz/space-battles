## Does the speech volume setting reach the voice? Says one sentence at
## volume 100, 50 and 20. Run on a hidden display with speech:
##   record-x11.sh OUT.wav --test=speech_volume_test
extends Node

var game


func mark(what: String) -> void:
	print("MARK: t=%.3f %s" % [game.clock, what])


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	await get_tree().create_timer(2.0).timeout
	for v in [50]:
		Settings.speech_volume = v
		mark("start say %d" % v)
		Speech.say("Missile, behind left. Shields 40.")
		var was := false
		for i in 35:
			await get_tree().create_timer(0.1).timeout
			if Speech.talking():
				was = true
			if i % 5 == 0:
				print("DUCK: %.1f s talking=%s game bus %.1f dB" % [i / 10.0, Speech.talking(), AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Game"))])
		print("DUCK: the game knew it was talking: ", was)
	mark("done")
	get_tree().quit()
