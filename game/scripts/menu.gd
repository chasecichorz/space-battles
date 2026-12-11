## Spoken menus. The game window is not read by a screen reader, so every
## menu speaks for itself: the title when it opens, then each item as you
## move to it. Works with the keyboard and with a controller.
##
## Keys (fixed, not remappable):
##   Up, Down (arrows, d-pad, left stick)    move
##   Home, End                                first, last
##   Left, Right (arrows, d-pad, left stick)  change a setting
##   Enter, Space, bottom button (Cross, A)   choose
##   Escape, Backspace, right button (Circle, B)   back
##   F1 or H                                  say how menus work
##
## An item is a Dictionary: {"text": String or Callable -> String,
## "do": Callable, optional "adjust": Callable(direction: int)}.
class_name MenuSystem
extends Node

signal changed

const STICK_ON := 0.6
const STICK_OFF := 0.3
const CAPTURE_SECONDS := 10.0

var sfx: Sfx
var ui: AudioStreamPlayer
var stack: Array = []
## While set, the next key (kind "key") or button (kind "joy") goes here.
var capture_cb := Callable()
var capture_kind := ""
var capture_left := 0.0
var _stick_y := 0
var _stick_x := 0


func setup(p_sfx: Sfx) -> void:
	sfx = p_sfx
	ui = sfx.make_flat("UI")
	add_child(ui)


func active() -> bool:
	return not stack.is_empty()


## Opens a menu on top of the others. on_back is called by Escape; without
## it Escape goes back to the menu below (or does nothing at the bottom).
func open(title: String, items: Array, on_back := Callable(), start := 0, intro := "") -> void:
	Speech.menu_open = true
	stack.append({"title": title, "items": items, "index": clampi(start, 0, items.size() - 1), "on_back": on_back})
	_play("menu_open")
	var head := title if title.ends_with(".") else title + "."
	var first := head + " " + (intro + " " if intro != "" else "") + _item_text(_top()["index"]) + ", " + _position()
	Speech.say(first)
	changed.emit()


## Replaces the items of the top menu (for texts that changed) and keeps
## the place. say: speak the current item again.
func refresh(items: Array, say := false) -> void:
	if stack.is_empty():
		return
	var m: Dictionary = _top()
	m["items"] = items
	m["index"] = clampi(m["index"], 0, items.size() - 1)
	if say:
		Speech.say(_item_text(m["index"]))
	changed.emit()


func close_top() -> void:
	if not stack.is_empty():
		stack.pop_back()
	Speech.menu_open = not stack.is_empty()
	changed.emit()


func close_all() -> void:
	stack.clear()
	capture_cb = Callable()
	Speech.menu_open = false
	changed.emit()


func back() -> void:
	if stack.is_empty():
		return
	var m: Dictionary = _top()
	var cb: Callable = m["on_back"]
	if cb.is_valid():
		_play("menu_close")
		cb.call()
		return
	if stack.size() > 1:
		stack.pop_back()
		_play("menu_close")
		Speech.say(_top()["title"] + ". " + _item_text(_top()["index"]))
		changed.emit()
	else:
		_play("menu_edge")


## Asks for one key or controller button. cb gets the InputEvent; Escape
## (or Start, for a button) cancels.
func capture(kind: String, prompt: String, cb: Callable) -> void:
	capture_kind = kind
	capture_cb = cb
	capture_left = CAPTURE_SECONDS
	Speech.say(prompt)


func _process(delta: float) -> void:
	if capture_cb.is_valid():
		capture_left -= delta
		if capture_left <= 0.0:
			capture_cb = Callable()
			_play("menu_edge")
			Speech.say("Nothing pressed. Nothing changed.")


func current_title() -> String:
	return _top()["title"] if not stack.is_empty() else ""


func current_text() -> String:
	return _item_text(_top()["index"]) if not stack.is_empty() else ""


func current_index() -> int:
	return _top()["index"] if not stack.is_empty() else -1


## For the window: the title and every item, the chosen one marked.
func screen_text() -> String:
	if stack.is_empty():
		return ""
	var m: Dictionary = _top()
	var lines := [m["title"], ""]
	for i in m["items"].size():
		lines.append(("> " if i == m["index"] else "   ") + _item_text(i))
	return "\n".join(lines)


## Returns true when the event was used.
func handle(event: InputEvent) -> bool:
	if stack.is_empty() and not capture_cb.is_valid():
		return false
	if capture_cb.is_valid():
		return _handle_capture(event)
	var move := 0
	var side := 0
	var choose := false
	var go_back := false
	var home := false
	var end := false
	var help := false
	if event is InputEventKey and event.pressed:
		match event.physical_keycode:
			KEY_UP: move = -1
			KEY_DOWN: move = 1
			KEY_LEFT: side = -1
			KEY_RIGHT: side = 1
			KEY_HOME: home = true
			KEY_END: end = true
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: choose = not event.echo
			KEY_ESCAPE, KEY_BACKSPACE: go_back = not event.echo
			KEY_F1, KEY_H: help = not event.echo
			_: return false
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_UP: move = -1
			JOY_BUTTON_DPAD_DOWN: move = 1
			JOY_BUTTON_DPAD_LEFT: side = -1
			JOY_BUTTON_DPAD_RIGHT: side = 1
			JOY_BUTTON_A: choose = true
			JOY_BUTTON_B, JOY_BUTTON_START: go_back = true
			JOY_BUTTON_BACK: help = true
			_: return false
	elif event is InputEventJoypadMotion:
		if event.axis == JOY_AXIS_LEFT_Y:
			var s := 0
			if event.axis_value > STICK_ON:
				s = 1
			elif event.axis_value < -STICK_ON:
				s = -1
			elif absf(event.axis_value) > STICK_OFF:
				return true
			if s != _stick_y and s != 0:
				move = s
			_stick_y = s
		elif event.axis == JOY_AXIS_LEFT_X:
			var s := 0
			if event.axis_value > STICK_ON:
				s = 1
			elif event.axis_value < -STICK_ON:
				s = -1
			elif absf(event.axis_value) > STICK_OFF:
				return true
			if s != _stick_x and s != 0:
				side = s
			_stick_x = s
		else:
			return false
	else:
		return false
	var m: Dictionary = _top()
	var n: int = m["items"].size()
	if move != 0:
		var i: int = m["index"] + move
		if i < 0 or i >= n:
			_play("menu_edge")
			i = posmod(i, n)
		else:
			_play("menu_move")
		m["index"] = i
		Speech.say(_item_text(i))
		changed.emit()
	elif home or end:
		m["index"] = 0 if home else n - 1
		_play("menu_move")
		Speech.say(_item_text(m["index"]))
		changed.emit()
	elif side != 0:
		var it: Dictionary = m["items"][m["index"]]
		if it.has("adjust"):
			_play("menu_move")
			it["adjust"].call(side)
			changed.emit()
		else:
			_play("menu_edge")
	elif choose:
		var it: Dictionary = m["items"][m["index"]]
		_play("menu_select")
		if it.has("do"):
			it["do"].call()
		elif it.has("adjust"):
			it["adjust"].call(1)
		changed.emit()
	elif go_back:
		back()
	elif help:
		Speech.say("Up and down choose. Left and right change a setting. Enter, Space or the bottom button selects. Escape, Backspace or the right button goes back. You are on " + _item_text(m["index"]) + ", " + _position())
	return true


func _handle_capture(event: InputEvent) -> bool:
	if capture_kind == "key" and event is InputEventKey and event.pressed and not event.echo:
		var cb := capture_cb
		capture_cb = Callable()
		if event.physical_keycode == KEY_ESCAPE:
			_play("menu_close")
			Speech.say("Cancelled. Nothing changed.")
		else:
			_play("menu_select")
			cb.call(event)
		changed.emit()
		return true
	if capture_kind == "joy" and event is InputEventJoypadButton and event.pressed:
		var cb := capture_cb
		capture_cb = Callable()
		if event.button_index == JOY_BUTTON_START:
			_play("menu_close")
			Speech.say("Cancelled. Nothing changed.")
		else:
			_play("menu_select")
			cb.call(event)
		changed.emit()
		return true
	if capture_kind == "joy" and event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		capture_cb = Callable()
		_play("menu_close")
		Speech.say("Cancelled. Nothing changed.")
		return true
	# Everything else is swallowed while we wait.
	return true


func _top() -> Dictionary:
	return stack[stack.size() - 1]


func _position() -> String:
	var m: Dictionary = _top()
	return "%d of %d" % [m["index"] + 1, m["items"].size()]


func _item_text(i: int) -> String:
	var m: Dictionary = _top()
	if i < 0 or i >= m["items"].size():
		return ""
	var t = m["items"][i]["text"]
	return t.call() if t is Callable else str(t)


func _play(name: String) -> void:
	if sfx and sfx.streams.has(name):
		sfx.play_flat(ui, name, false, -10.0)
