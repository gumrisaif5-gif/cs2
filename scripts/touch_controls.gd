extends Control
## Multitouch mobile controls drawn with canvas calls (no Control nodes),
## which keeps input latency low and allows any number of simultaneous touches.
##
## Left side  : floating virtual joystick
## Right side : drag to look
## Buttons    : fire (hold), reload, jump, crouch, swap weapon, pause

var player: CharacterBody3D = null
var game: Node = null

var _touches: Dictionary = {}
var _move_center := Vector2.ZERO
var _move_vector := Vector2.ZERO
var _move_active := false
var _pressed: Dictionary = {}
var _fire_held := false
var _hint_alpha := 1.0
var _look_used := false
var _touch_device := false
var _scale := 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(true)
	_touch_device = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	visible = _touch_device


func is_touch_device() -> bool:
	return _touch_device


func setup(player_ref: CharacterBody3D, game_ref: Node) -> void:
	player = player_ref
	game = game_ref


func _input(event: InputEvent) -> void:
	if not visible or player == null:
		return
	if game != null and game.has_method("is_paused") and game.is_paused():
		return
	if not player.alive:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_down(event.index, event.position)
		else:
			_touch_up(event.index)
	elif event is InputEventScreenDrag:
		_touch_drag(event.index, event.position, event.relative)


func _touch_down(index: int, position: Vector2) -> void:
	if _touches.has(index):
		return
	_scale = clampf(size.y / 720.0, 0.75, 1.7)

	var button := _button_at(position)
	if button != "":
		_touches[index] = {"role": "button", "button": button, "start": position, "last": position}
		_pressed[button] = true
		_press_button(button)
		queue_redraw()
		return

	if position.x < size.x * 0.5 and position.y > size.y * 0.38:
		_move_center = position
		_move_vector = Vector2.ZERO
		_move_active = true
		_touches[index] = {"role": "move", "start": position, "last": position}
		queue_redraw()
		return

	_touches[index] = {"role": "look", "start": position, "last": position}
	if not _look_used:
		_look_used = true


func _touch_up(index: int) -> void:
	if not _touches.has(index):
		return
	var info: Dictionary = _touches[index]
	var role := String(info.get("role", ""))
	if role == "move":
		_move_active = false
		_move_vector = Vector2.ZERO
		player.set_move_input(Vector2.ZERO)
	elif role == "button":
		var button := String(info.get("button", ""))
		_pressed[button] = false
		if button == "fire":
			_fire_held = false
			player.set_fire_held(false)
	_touches.erase(index)
	queue_redraw()


func _touch_drag(index: int, position: Vector2, relative: Vector2) -> void:
	if not _touches.has(index):
		return
	var info: Dictionary = _touches[index]
	var role := String(info.get("role", ""))
	if role == "move":
		var radius := 86.0 * _scale
		var delta := position - _move_center
		if delta.length() > radius:
			delta = delta.normalized() * radius
			# Drag the base along so the stick never feels stuck at the edge.
			_move_center = position - delta
		_move_vector = delta / radius
		player.set_move_input(Vector2(_move_vector.x, -_move_vector.y))
		info["last"] = position
		queue_redraw()
	elif role == "look":
		var last: Vector2 = info.get("last", position)
		player.add_touch_look(position - last)
		info["last"] = position
	elif role == "button":
		info["last"] = position


func _press_button(button: String) -> void:
	match button:
		"fire":
			_fire_held = true
			player.set_fire_held(true)
		"reload":
			player.start_reload()
		"jump":
			player.request_jump()
		"crouch":
			player.toggle_crouch()
		"swap":
			player.switch_weapon()
		"pause":
			if game != null and game.has_method("toggle_pause"):
				game.toggle_pause()


func _button_at(position: Vector2) -> String:
	for name in _button_layout():
		var data: Dictionary = _button_layout()[name]
		var pos: Vector2 = data["pos"]
		var radius: float = data["radius"] * 1.22
		if position.distance_to(pos) <= radius:
			return name
	return ""


func _button_layout() -> Dictionary:
	_scale = clampf(size.y / 720.0, 0.75, 1.7)
	var s := _scale
	var w := size.x
	var h := size.y
	return {
		"fire": {"pos": Vector2(w - 112.0 * s, h - 122.0 * s), "radius": 62.0 * s, "label": "FIRE"},
		"reload": {"pos": Vector2(w - 232.0 * s, h - 78.0 * s), "radius": 37.0 * s, "label": "RELOAD"},
		"jump": {"pos": Vector2(w - 86.0 * s, h - 258.0 * s), "radius": 35.0 * s, "label": "JUMP"},
		"crouch": {"pos": Vector2(w - 238.0 * s, h - 190.0 * s), "radius": 33.0 * s, "label": "CROUCH"},
		"swap": {"pos": Vector2(w - 340.0 * s, h - 110.0 * s), "radius": 31.0 * s, "label": "SWAP"},
		"pause": {"pos": Vector2(w * 0.5, 34.0 * s), "radius": 22.0 * s, "label": "II"},
	}


func _process(delta: float) -> void:
	if not visible:
		return
	if _hint_alpha > 0.0 and player != null and player.alive:
		_hint_alpha = maxf(0.0, _hint_alpha - delta * 0.18)
		if _look_used:
			_hint_alpha = maxf(0.0, _hint_alpha - delta * 0.7)
	queue_redraw()


func _draw() -> void:
	if not visible:
		return
	var s := clampf(size.y / 720.0, 0.75, 1.7)
	var w := size.x
	var h := size.y

	# Joystick.
	var idle_center := Vector2(150.0 * s, h - 145.0 * s)
	var center := _move_center if _move_active else idle_center
	var base_radius := 86.0 * s
	draw_circle(center, base_radius, Color(0.04, 0.09, 0.09, 0.32))
	draw_arc(center, base_radius, 0.0, TAU, 48, Color(0.45, 1.0, 0.82, 0.34 if _move_active else 0.2), 2.0 * s, true)
	draw_arc(center, base_radius * 0.62, 0.0, TAU, 36, Color(0.45, 1.0, 0.82, 0.14), 1.0 * s, true)
	var knob := center + _move_vector * base_radius * 0.66
	var knob_radius := 34.0 * s
	draw_circle(knob, knob_radius, Color(0.14, 0.35, 0.3, 0.62))
	draw_arc(knob, knob_radius, 0.0, TAU, 32, Color(0.55, 1.0, 0.86, 0.75), 2.0 * s, true)
	if not _move_active:
		_draw_text("MOVE", center + Vector2(0, 4.0 * s), 15.0 * s, Color(0.7, 1.0, 0.9, 0.34))

	# Buttons.
	var layout := _button_layout()
	for name in layout:
		var data: Dictionary = layout[name]
		var pos: Vector2 = data["pos"]
		var radius: float = data["radius"]
		var is_down := bool(_pressed.get(name, false))
		var base_alpha := 0.34 if is_down else 0.19
		var fill := Color(0.03, 0.08, 0.08, base_alpha)
		var ring := Color(0.5, 1.0, 0.86, 0.55 if is_down else 0.32)
		if name == "fire":
			fill = Color(0.35, 0.06, 0.04, 0.45 if is_down else 0.28)
			ring = Color(1.0, 0.42, 0.28, 0.75 if is_down else 0.5)
		draw_circle(pos, radius, fill)
		draw_arc(pos, radius, 0.0, TAU, 40, ring, 2.2 * s, true)
		if name == "fire":
			draw_arc(pos, radius * 0.7, 0.0, TAU, 32, Color(1.0, 0.55, 0.4, 0.22), 1.2 * s, true)
		var font_size := 15.0 * s if String(data["label"]).length() <= 2 else 11.5 * s
		_draw_text(String(data["label"]), pos + Vector2(0, 4.0 * s), font_size, Color(0.92, 1.0, 0.97, 0.85))

	# Look hint.
	if _hint_alpha > 0.01:
		var hint_pos := Vector2(w * 0.72, h * 0.5)
		_draw_text("DRAG TO AIM", hint_pos, 16.0 * s, Color(0.85, 1.0, 0.95, 0.5 * _hint_alpha))


func _draw_text(text: String, center: Vector2, font_size: float, color: Color) -> void:
	var font := ThemeDB.fallback_font
	if font == null:
		return
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(font_size))
	var pos := center + Vector2(-text_size.x * 0.5, text_size.y * 0.32)
	draw_string(font, pos + Vector2(1, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(font_size), Color(0, 0, 0, color.a * 0.7))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(font_size), color)
