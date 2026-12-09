extends Control
## Dynamic crosshair with hitmarker feedback. Drawn entirely with canvas calls.

var _spread := 0.55
var _hit_timer := 0.0
var _hit_headshot := false
var _reload_alpha := 0.0
var _enabled := true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(true)


func set_spread(value: float) -> void:
	_spread = clampf(value, 0.0, 8.0)


func set_enabled(value: bool) -> void:
	_enabled = value
	visible = value


func flash_hit(headshot: bool) -> void:
	_hit_timer = 0.34 if headshot else 0.22
	_hit_headshot = headshot


func _process(delta: float) -> void:
	if _hit_timer > 0.0:
		_hit_timer = maxf(0.0, _hit_timer - delta)
	queue_redraw()


func _draw() -> void:
	if not _enabled:
		return
	var center := size * 0.5
	var gap := 5.0 + _spread * 4.2
	var length := 11.0
	var color := Color(0.93, 1.0, 0.97, 0.88)
	var shadow := Color(0.0, 0.0, 0.0, 0.55)

	# Shadow pass first for readability on bright surfaces.
	_draw_cross(center, gap, length, 2.6, shadow)
	_draw_cross(center, gap, length, 1.2, color)
	draw_circle(center, 1.6, color)
	draw_circle(center, 0.7, Color(0.05, 0.09, 0.08, 0.9))

	if _hit_timer > 0.0:
		var ratio := clampf(_hit_timer / (0.34 if _hit_headshot else 0.22), 0.0, 1.0)
		var hit_color := Color(1.0, 0.62, 0.18, ratio) if _hit_headshot else Color(1.0, 1.0, 1.0, ratio)
		var inner := 9.0
		var outer := 19.0
		var dirs := [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]
		for d in dirs:
			var dir: Vector2 = (d as Vector2).normalized()
			draw_line(center + dir * inner, center + dir * outer, Color(0, 0, 0, ratio * 0.6), 3.2, true)
			draw_line(center + dir * inner, center + dir * outer, hit_color, 1.8, true)


func _draw_cross(center: Vector2, gap: float, length: float, width: float, color: Color) -> void:
	draw_line(center + Vector2(0, -gap), center + Vector2(0, -gap - length), color, width, true)
	draw_line(center + Vector2(0, gap), center + Vector2(0, gap + length), color, width, true)
	draw_line(center + Vector2(-gap, 0), center + Vector2(-gap - length, 0), color, width, true)
	draw_line(center + Vector2(gap, 0), center + Vector2(gap + length, 0), color, width, true)
