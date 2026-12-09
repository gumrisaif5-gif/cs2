extends CanvasLayer
## Heads-up display: colored FPS counter, vitals, ammo, kill feed,
## hitmarker, damage vignette, reload bar, death overlay and touch controls.

const CROSSHAIR_SCRIPT := preload("res://scripts/crosshair.gd")
const TOUCH_SCRIPT := preload("res://scripts/touch_controls.gd")
const VIGNETTE_SHADER := preload("res://shaders/vignette.gdshader")

var player: CharacterBody3D = null
var game: Node = null

var _root: Control
var _vignette: ColorRect
var _vignette_material: ShaderMaterial
var _crosshair: Control
var _touch: Control

var _fps_label: Label
var _health_bar: ProgressBar
var _armor_bar: ProgressBar
var _health_text: Label
var _score_label: Label
var _ammo_label: Label
var _weapon_label: Label
var _killfeed: VBoxContainer
var _reload_box: VBoxContainer
var _reload_bar: ProgressBar
var _headshot_label: Label
var _hint_label: Label

var _death_overlay: Control
var _death_countdown: Label

var _health_fill: StyleBoxFlat
var _armor_fill: StyleBoxFlat
var _fps_timer := 0.0
var _damage_flash := 0.0
var _reload_total := 0.0
var _reload_left := 0.0
var _reloading := false
var _hint_time := 0.0
var _current_health := 100.0
var _current_armor := 100.0


func _ready() -> void:
	layer = 1
	_build_ui()
	set_process(true)


func bind(player_ref: CharacterBody3D, game_ref: Node) -> void:
	player = player_ref
	game = game_ref
	if _touch != null and _touch.has_method("setup"):
		_touch.setup(player, game)
	reset_hud()


func set_active(value: bool) -> void:
	if _root != null:
		_root.visible = value
	_crosshair.set_enabled(value)
	if _touch != null:
		_touch.visible = value and _touch.is_touch_device()
	_hint_time = 9.0 if value and not is_touch_device() else 0.0
	_hint_label.visible = _hint_time > 0.0
	_hint_label.modulate.a = 1.0
	set_process(value)


func get_touch_controls() -> Control:
	return _touch


func is_touch_device() -> bool:
	if _touch != null and _touch.has_method("is_touch_device"):
		return bool(_touch.is_touch_device())
	return false


# ---------------------------------------------------------------------------
# UI construction
# ---------------------------------------------------------------------------
func _build_ui() -> void:
	_root = Control.new()
	_root.name = "HUDRoot"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	_vignette = ColorRect.new()
	_vignette.name = "Vignette"
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.color = Color.WHITE
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette_material = ShaderMaterial.new()
	_vignette_material.shader = VIGNETTE_SHADER
	_vignette.material = _vignette_material
	_root.add_child(_vignette)

	# --- Vitals (top left) ---------------------------------------------------
	var vitals := Control.new()
	vitals.position = Vector2(26, 22)
	vitals.size = Vector2(250, 84)
	vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(vitals)

	_health_text = _make_label("HEALTH  100", 14, Color(0.6, 1.0, 0.86, 0.95))
	_health_text.position = Vector2(0, 0)
	_health_text.size = Vector2(250, 20)
	_health_text.add_theme_constant_override("outline_size", 4)
	vitals.add_child(_health_text)

	_health_bar = _make_bar(Color(0.22, 0.95, 0.66), 16, "health")
	_health_bar.position = Vector2(0, 22)
	_health_bar.size = Vector2(232, 14)
	vitals.add_child(_health_bar)

	_armor_bar = _make_bar(Color(0.35, 0.72, 1.0), 8, "armor")
	_armor_bar.position = Vector2(0, 42)
	_armor_bar.size = Vector2(232, 8)
	vitals.add_child(_armor_bar)

	_score_label = _make_label("K 0     D 0", 15, Color(0.85, 0.92, 0.95, 0.9))
	_score_label.position = Vector2(0, 58)
	_score_label.size = Vector2(250, 22)
	_score_label.add_theme_constant_override("outline_size", 4)
	vitals.add_child(_score_label)

	# --- Kill feed -----------------------------------------------------------
	_killfeed = VBoxContainer.new()
	_killfeed.position = Vector2(26, 112)
	_killfeed.size = Vector2(360, 180)
	_killfeed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_killfeed.add_theme_constant_override("separation", 2)
	_root.add_child(_killfeed)

	# --- Performance (top right) --------------------------------------------
	_fps_label = _make_label("60 FPS", 22, Color(0.3, 1.0, 0.74))
	_fps_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_fps_label.offset_left = -330
	_fps_label.offset_top = 18
	_fps_label.offset_right = -26
	_fps_label.offset_bottom = 50
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_label.add_theme_constant_override("outline_size", 6)
	_root.add_child(_fps_label)

	_ammo_label = _make_label("30 / 180", 32, Color(0.95, 1.0, 0.98, 0.97))
	_ammo_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_ammo_label.offset_left = -330
	_ammo_label.offset_top = 54
	_ammo_label.offset_right = -26
	_ammo_label.offset_bottom = 94
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo_label.add_theme_constant_override("outline_size", 6)
	_root.add_child(_ammo_label)

	_weapon_label = _make_label("VK-74", 15, Color(0.62, 0.85, 0.8, 0.9))
	_weapon_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_weapon_label.offset_left = -330
	_weapon_label.offset_top = 96
	_weapon_label.offset_right = -26
	_weapon_label.offset_bottom = 120
	_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weapon_label.add_theme_constant_override("outline_size", 4)
	_root.add_child(_weapon_label)

	# --- Reload bar (bottom center) -----------------------------------------
	_reload_box = VBoxContainer.new()
	_reload_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_reload_box.offset_left = -110
	_reload_box.offset_right = 110
	_reload_box.offset_top = -104
	_reload_box.offset_bottom = -56
	_reload_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reload_box.add_theme_constant_override("separation", 3)
	_reload_box.visible = false
	_root.add_child(_reload_box)

	var reload_label := _make_label("RELOADING", 13, Color(0.95, 0.85, 0.55, 0.95))
	reload_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reload_label.add_theme_constant_override("outline_size", 4)
	_reload_box.add_child(reload_label)

	_reload_bar = _make_bar(Color(1.0, 0.78, 0.28), 8, "reload")
	_reload_bar.custom_minimum_size = Vector2(220, 8)
	_reload_box.add_child(_reload_bar)

	# --- Weapon hints --------------------------------------------------------
	_hint_label = _make_label("WASD move  •  Mouse aim  •  R reload  •  Q swap  •  Ctrl crouch  •  Esc pause", 14, Color(0.8, 0.9, 0.92, 0.7))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.offset_left = -420
	_hint_label.offset_right = 420
	_hint_label.offset_top = -32
	_hint_label.offset_bottom = -8
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_constant_override("outline_size", 4)
	_root.add_child(_hint_label)

	# --- Headshot banner -----------------------------------------------------
	_headshot_label = _make_label("HEADSHOT", 30, Color(1.0, 0.62, 0.16, 1.0))
	_headshot_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_headshot_label.offset_left = -180
	_headshot_label.offset_right = 180
	_headshot_label.offset_top = 92
	_headshot_label.offset_bottom = 136
	_headshot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_headshot_label.add_theme_constant_override("outline_size", 8)
	_headshot_label.modulate.a = 0.0
	_root.add_child(_headshot_label)

	# --- Crosshair -----------------------------------------------------------
	_crosshair = CROSSHAIR_SCRIPT.new()
	_crosshair.name = "Crosshair"
	_root.add_child(_crosshair)

	# --- Death overlay -------------------------------------------------------
	_death_overlay = Control.new()
	_death_overlay.name = "DeathOverlay"
	_death_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_death_overlay.visible = false
	_root.add_child(_death_overlay)

	var death_bg := ColorRect.new()
	death_bg.color = Color(0.16, 0.01, 0.01, 0.5)
	death_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_death_overlay.add_child(death_bg)

	var death_center := CenterContainer.new()
	death_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_overlay.add_child(death_center)

	var death_box := VBoxContainer.new()
	death_box.add_theme_constant_override("separation", 10)
	death_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_center.add_child(death_box)

	var eliminated := _make_label("ELIMINATED", 46, Color(1.0, 0.32, 0.25, 1.0))
	eliminated.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eliminated.add_theme_constant_override("outline_size", 10)
	death_box.add_child(eliminated)

	_death_countdown = _make_label("RESPAWNING IN 3", 20, Color(0.95, 0.88, 0.86, 0.95))
	_death_countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_countdown.add_theme_constant_override("outline_size", 6)
	death_box.add_child(_death_countdown)

	# --- Touch controls (topmost) -------------------------------------------
	_touch = TOUCH_SCRIPT.new()
	_touch.name = "TouchControls"
	_root.add_child(_touch)


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.01, 0.02, 0.02, 0.85))
	return label


func _make_bar(fill_color: Color, height: int, key: String) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 100.0
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.02, 0.05, 0.055, 0.72)
	bg.corner_radius_top_left = 3
	bg.corner_radius_top_right = 3
	bg.corner_radius_bottom_left = 3
	bg.corner_radius_bottom_right = 3
	bg.border_width_left = 1
	bg.border_width_top = 1
	bg.border_width_right = 1
	bg.border_width_bottom = 1
	bg.border_color = Color(0.4, 0.65, 0.62, 0.35)
	bar.add_theme_stylebox_override("background", bg)

	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.corner_radius_top_left = 3
	fill.corner_radius_top_right = 3
	fill.corner_radius_bottom_left = 3
	fill.corner_radius_bottom_right = 3
	bar.add_theme_stylebox_override("fill", fill)
	if key == "health":
		_health_fill = fill
	elif key == "armor":
		_armor_fill = fill
	return bar


# ---------------------------------------------------------------------------
# Runtime updates
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	if not _root.visible:
		return

	_fps_timer -= delta
	if _fps_timer <= 0.0:
		_fps_timer = 0.18
		_update_fps()

	_damage_flash = maxf(0.0, _damage_flash - delta * 1.6)
	var low := clampf(1.0 - _current_health / 42.0, 0.0, 1.0)
	_vignette_material.set_shader_parameter("damage", _damage_flash)
	_vignette_material.set_shader_parameter("low_health", low)
	_vignette_material.set_shader_parameter("enabled", 1.0)

	_crosshair.set_spread(player.get_current_spread())

	if _reloading:
		_reload_left = maxf(0.0, _reload_left - delta)
		_reload_bar.value = 0.0 if _reload_total <= 0.0 else (1.0 - _reload_left / _reload_total) * 100.0

	if _hint_time > 0.0:
		_hint_time -= delta

	_hint_label.visible = _hint_time > 0.0
	_fps_label.visible = SettingsManager.show_fps


func _update_fps() -> void:
	var fps := Engine.get_frames_per_second()
	var target := SettingsManager.get_fps_target()
	var ratio := float(fps) / maxf(float(target), 1.0)
	var color := Color(0.3, 1.0, 0.7)
	if ratio < 0.55:
		color = Color(1.0, 0.32, 0.28)
	elif ratio < 0.85:
		color = Color(1.0, 0.78, 0.25)
	_fps_label.text = "%d FPS" % fps
	_fps_label.add_theme_color_override("font_color", color)


func set_health(hp: float, armor_value: float) -> void:
	_current_health = clampf(hp, 0.0, 100.0)
	_current_armor = clampf(armor_value, 0.0, 100.0)
	_health_bar.value = _current_health
	_armor_bar.value = _current_armor
	_health_text.text = "HEALTH  %d" % int(round(_current_health))
	var color := Color(0.22, 0.95, 0.66)
	if _current_health <= 25.0:
		color = Color(1.0, 0.25, 0.2)
	elif _current_health <= 55.0:
		color = Color(1.0, 0.75, 0.2)
	_health_fill.bg_color = color
	_health_text.add_theme_color_override("font_color", color)


func set_ammo(mag: int, reserve: int, weapon_name: String) -> void:
	_ammo_label.text = "%d / %d" % [mag, reserve]
	_weapon_label.text = weapon_name
	var color := Color(0.95, 1.0, 0.98, 0.97)
	if mag <= 5:
		color = Color(1.0, 0.45, 0.32)
	elif mag <= 10:
		color = Color(1.0, 0.82, 0.32)
	_ammo_label.add_theme_color_override("font_color", color)


func set_score(kills_value: int, deaths_value: int) -> void:
	_score_label.text = "K %d     D %d" % [kills_value, deaths_value]


func on_hit_confirmed(headshot: bool) -> void:
	_crosshair.flash_hit(headshot)


func on_player_damaged(amount: float, _from_position: Vector3) -> void:
	_damage_flash = clampf(_damage_flash + amount / 45.0, 0.0, 0.9)


func on_reload_started(duration: float) -> void:
	_reloading = true
	_reload_total = maxf(duration, 0.01)
	_reload_left = _reload_total
	_reload_bar.value = 0.0
	_reload_box.visible = true


func on_reload_finished() -> void:
	_reloading = false
	_reload_box.visible = false


func push_killfeed(killer: String, victim: String, headshot: bool, player_kill: bool) -> void:
	while _killfeed.get_child_count() >= 5:
		var oldest := _killfeed.get_child(0)
		_killfeed.remove_child(oldest)
		oldest.queue_free()

	var color := Color(0.95, 1.0, 0.98, 0.95)
	if player_kill:
		color = Color(0.45, 1.0, 0.8, 1.0)
	if headshot:
		color = Color(1.0, 0.68, 0.25, 1.0) if player_kill else Color(0.9, 0.55, 0.3, 0.95)

	var label := _make_label("%s   ->   %s%s" % [killer, victim, "   [HS]" if headshot else ""], 16, color)
	label.add_theme_constant_override("outline_size", 4)
	_killfeed.add_child(label)

	var tween := create_tween()
	tween.tween_interval(4.2)
	tween.tween_property(label, "modulate:a", 0.0, 0.7)
	tween.tween_callback(label.queue_free)


func show_headshot_banner() -> void:
	_headshot_label.modulate.a = 1.0
	_headshot_label.scale = Vector2(1.18, 1.18)
	_headshot_label.pivot_offset = _headshot_label.size * 0.5
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(_headshot_label, "scale", Vector2.ONE, 0.18)
	tween.tween_property(_headshot_label, "modulate:a", 0.0, 0.55).set_delay(0.35)


func show_death_overlay(seconds: float) -> void:
	if _death_overlay == null:
		return
	_death_overlay.visible = true
	update_death_overlay(seconds)


func update_death_overlay(seconds: float) -> void:
	if _death_countdown == null:
		return
	_death_countdown.text = "RESPAWNING IN %d" % maxi(int(ceil(seconds)), 0)


func hide_death_overlay() -> void:
	if _death_overlay != null:
		_death_overlay.visible = false


func reset_hud() -> void:
	_current_health = 100.0
	_current_armor = 100.0
	_health_bar.value = 100.0
	_armor_bar.value = 100.0
	_health_text.text = "HEALTH  100"
	_health_text.add_theme_color_override("font_color", Color(0.6, 1.0, 0.86, 0.95))
	_health_fill.bg_color = Color(0.22, 0.95, 0.66)
	_ammo_label.text = "30 / 180"
	_weapon_label.text = "VK-74"
	_score_label.text = "K 0     D 0"
	_reloading = false
	_reload_box.visible = false
	hide_death_overlay()
	_headshot_label.modulate.a = 0.0
	_damage_flash = 0.0
	for child in _killfeed.get_children():
		child.queue_free()
	_hint_time = 0.0
	_hint_label.visible = false
