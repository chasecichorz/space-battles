## How much CPU many playing Steam Audio sources cost. Prints the process
## CPU seconds used over 10 s with N sources playing silence.
## Run: record-run.sh OUT.wav --test=cpu_test N
extends Node

var game


func _ready() -> void:
	_run.call_deferred()


func cpu() -> float:
	var out := []
	OS.execute("cat", ["/proc/%d/stat" % OS.get_process_id()], out)
	var parts: PackedStringArray = str(out[0]).split(" ")
	return (float(parts[13]) + float(parts[14])) / 100.0


func _run() -> void:
	var n := int(OS.get_cmdline_user_args()[-1])
	for i in n:
		var p: AudioStreamPlayer3D = game.sfx.make_3d()
		game.world.add_child(p)
		p.position = Vector3(i, 0, -10)
		game.sfx.keep_alive(p)
	await get_tree().create_timer(2.0).timeout
	var c0 := cpu()
	await get_tree().create_timer(10.0).timeout
	print("CPU: %d sources: %.2f s of CPU in 10 s" % [n, cpu() - c0])
	get_tree().quit()
