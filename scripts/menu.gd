extends CanvasLayer
## Main menu, pause menu and a fully functional settings screen.
## Built in code so it scales on any phone resolution.

signal play_pressed
signal resume_pressed
signal restart_pressed
signal main_menu_pressed
signal quit_pressed

const ACCENT := Color(0.35, 1.0, 0.78)
const ACCENT_DIM := Color(0.18, 0.55, 0.44)
const TEXT_COLOR := Color(0.88, 0.95, 0.94)
const PANEL_BG := Color(0.025, 0.045, 0.05, 0.94)

var _root: Control
var _main_panel: Control
var _pause_panel: Control
var _settings_panel: Control
var _settings_from_pause := false

var _quality_option: OptionButton
var _fps_option: OptionButton
var _fov_slider: HSlider
var _fov_value: Label
var _scale_slider: HSlider
var _scale_value: Label
var _touch_slider: HSlider
var _touch_value: Label
var _mouse_slider: HSlider
var _mouse_value: Label
var _invert_check: CheckBox
var _assist_check: CheckBox
var _fps_check: CheckBox
var _master_slider: HSlider
var _master_value: Label
var _sfx_slider: HSlider
var _sfx_value: Label
var _music_slider: HSlider
var _music_value: Label


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	hide_all()


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------
func show_main_menu() -> void:
	_show_only(_main_panel)
	_root.visible = true


func show_pause_menu() -> void:
	_show_only(_pause_panel)
	_root.visible = true


func hide_all() -> void:
	_root.visible = false
	_main_panel.visible = false
	_pause_panel.visible = false
	_settings_panel.visible = false


func _show_only(panel: Control) -> void:
	_main_panel.visible = panel == _main_panel
	_pause_panel.visible = panel == _pause_panel
	_settings_panel.visible = panel == _settings_panel


# ---------------------------------------------------------------------------
# UI
# ---------------------------------------------------------------------------
func _build_ui() -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	_main_panel = _build_main_panel()
	_root.add_child(_main_panel)
	_pause_panel = _build_pause_panel()
	_root.add_child(_pause_panel)
	_settings_panel = _build_settings_panel()
	_root.add_child(_settings_panel)


func _build_main_panel() -> Control:
	var panel := Control.new()
	panel.name = "MainPanel"
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP

	var background := ColorRect.new()
	background.color = Color(0.012, 0.022, 0.026, 0.97)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_child(background)

	var glow := ColorRect.new()
	glow.color = Color(0.05, 0.2, 0.16, 0.4)
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.modulate = Color(1, 1, 1, 0.3)
	panel.add_child(glow)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(center)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.custom_minimum_size = Vector2(430, 0)
	center.add_child(box)

	var title := _make_label("OFFLINE STRIKE", 58, Color(0.92, 1.0, 0.98))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_constant_override("outline_size", 12)
	box.add_child(title)

	var subtitle := _make_label("TACTICAL ARENA  //  FULLY OFFLINE", 16, ACCENT)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(subtitle)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 26)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(spacer)

	var play := _make_button("PLAY", true)
	play.pressed.connect(func() -> void:
		AudioFactory.play_ui("click", -6.0)
		play_pressed.emit()
	)
	box.add_child(play)

	var settings := _make_button("SETTINGS", false)
	settings.pressed.connect(func() -> void:
		AudioFactory.play_ui("click", -6.0)
		_open_settings(false)
	)
	box.add_child(settings)

	if not OS.has_feature("mobile"):
		var quit := _make_button("QUIT", false)
		quit.pressed.connect(func() -> void:
			AudioFactory.play_ui("click", -6.0)
			quit_pressed.emit()
		)
		box.add_child(quit)

	var footer := _make_label("8 bots  •  respawn  •  rifle + pistol  •  touch & keyboard", 13, Color(0.62, 0.75, 0.74, 0.8))
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(footer)

	var version := _make_label("v1.0.0   Godot 4.7 Mobile / Vulkan", 12, Color(0.45, 0.58, 0.57, 0.75))
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(version)

	return panel


func _build_pause_panel() -> Control:
	var panel := Control.new()
	panel.name = "PausePanel"
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.025, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(center)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.custom_minimum_size = Vector2(380, 0)
	center.add_child(box)

	var title := _make_label("PAUSED", 44, Color(0.92, 1.0, 0.98))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_constant_override("outline_size", 10)
	box.add_child(title)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 14)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(spacer)

	var resume := _make_button("RESUME", true)
	resume.pressed.connect(func() -> void:
		AudioFactory.play_ui("click", -6.0)
		resume_pressed.emit()
	)
	box.add_child(resume)

	var settings := _make_button("SETTINGS", false)
	settings.pressed.connect(func() -> void:
		AudioFactory.play_ui("click", -6.0)
		_open_settings(true)
	)
	box.add_child(settings)

	var restart := _make_button("RESTART MATCH", false)
	restart.pressed.connect(func() -> void:
		AudioFactory.play_ui("click", -6.0)
		restart_pressed.emit()
	)
	box.add_child(restart)

	var main_menu := _make_button("MAIN MENU", false)
	main_menu.pressed.connect(func() -> void:
		AudioFactory.play_ui("click", -6.0)
		main_menu_pressed.emit()
	)
	box.add_child(main_menu)

	return panel


func _build_settings_panel() -> Control:
	var panel := Control.new()
	panel.name = "SettingsPanel"
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0.008, 0.018, 0.022, 0.9)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(center)

	var frame := PanelContainer.new()
	var screen_size := get_viewport().get_visible_rect().size
	frame.custom_minimum_size = Vector2(minf(720.0, screen_size.x - 48.0), minf(600.0, screen_size.y - 48.0))
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = PANEL_BG
	frame_style.border_width_left = 2
	frame_style.border_width_top = 2
	frame_style.border_width_right = 2
	frame_style.border_width_bottom = 2
	frame_style.border_color = Color(0.2, 0.42, 0.38, 0.8)
	frame_style.corner_radius_top_left = 10
	frame_style.corner_radius_top_right = 10
	frame_style.corner_radius_bottom_left = 10
	frame_style.corner_radius_bottom_right = 10
	frame_style.content_margin_left = 22
	frame_style.content_margin_top = 16
	frame_style.content_margin_right = 22
	frame_style.content_margin_bottom = 16
	frame.add_theme_stylebox_override("panel", frame_style)
	center.add_child(frame)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	frame.add_child(outer)

	var header := HBoxContainer.new()
	outer.add_child(header)

	var title := _make_label("SETTINGS", 30, Color(0.92, 1.0, 0.98))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var reset := _make_button("RESET", false)
	reset.custom_minimum_size = Vector2(110, 42)
	reset.pressed.connect(_on_reset_pressed)
	header.add_child(reset)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)

	# Graphics.
	grid.add_child(_section_label("GRAPHICS"))
	grid.add_child(_spacer_control())

	_quality_option = OptionButton.new()
	for i in 4:
		_quality_option.add_item(SettingsManager.get_quality_name(i), i)
	_quality_option.item_selected.connect(func(index: int) -> void:
		SettingsManager.set_quality(index)
		AudioFactory.play_ui("click", -8.0, 1.1)
	)
	_add_row(grid, "Quality", _quality_option)

	_fps_option = OptionButton.new()
	var labels := ["30", "60", "90", "120", "144", "Unlimited"]
	for i in SettingsManager.FPS_CHOICES.size():
		_fps_option.add_item(labels[i], SettingsManager.FPS_CHOICES[i])
	_fps_option.item_selected.connect(func(index: int) -> void:
		SettingsManager.set_fps_limit(int(SettingsManager.FPS_CHOICES[index]))
		AudioFactory.play_ui("click", -8.0, 1.1)
	)
	_add_row(grid, "Frame rate cap", _fps_option)

	_fov_slider = _make_slider(65.0, 110.0, 1.0)
	_fov_value = _make_value_label()
	var fov_row := _slider_row(_fov_slider, _fov_value)
	_fov_slider.value_changed.connect(func(value: float) -> void:
		SettingsManager.set_fov(value)
		_fov_value.text = "%d°" % int(value)
	)
	_add_row(grid, "Field of view", fov_row)

	_scale_slider = _make_slider(0.0, 125.0, 5.0)
	_scale_value = _make_value_label()
	var scale_row := _slider_row(_scale_slider, _scale_value)
	_scale_slider.value_changed.connect(func(value: float) -> void:
		SettingsManager.set_render_scale(value / 100.0)
		_scale_value.text = "Auto" if value <= 0.5 else "%d%%" % int(value)
	)
	_add_row(grid, "Render scale", scale_row)

	# Controls.
	grid.add_child(_section_label("CONTROLS"))
	grid.add_child(_spacer_control())

	_touch_slider = _make_slider(0.25, 4.0, 0.05)
	_touch_value = _make_value_label()
	var touch_row := _slider_row(_touch_slider, _touch_value)
	_touch_slider.value_changed.connect(func(value: float) -> void:
		SettingsManager.set_touch_sensitivity(value)
		_touch_value.text = "%.2fx" % value
	)
	_add_row(grid, "Touch sensitivity", touch_row)

	_mouse_slider = _make_slider(0.05, 2.0, 0.05)
	_mouse_value = _make_value_label()
	var mouse_row := _slider_row(_mouse_slider, _mouse_value)
	_mouse_slider.value_changed.connect(func(value: float) -> void:
		SettingsManager.set_mouse_sensitivity(value)
		_mouse_value.text = "%.2fx" % value
	)
	_add_row(grid, "Mouse sensitivity", mouse_row)

	_invert_check = CheckBox.new()
	_invert_check.text = "Invert vertical look"
	_invert_check.toggled.connect(func(value: bool) -> void:
		SettingsManager.set_invert_y(value)
		AudioFactory.play_ui("click", -8.0)
	)
	_add_row(grid, "Invert Y", _invert_check)

	_assist_check = CheckBox.new()
	_assist_check.text = "Subtle aim assist (touch)"
	_assist_check.toggled.connect(func(value: bool) -> void:
		SettingsManager.set_aim_assist(value)
		AudioFactory.play_ui("click", -8.0)
	)
	_add_row(grid, "Aim assist", _assist_check)

	# Interface.
	grid.add_child(_section_label("INTERFACE"))
	grid.add_child(_spacer_control())

	_fps_check = CheckBox.new()
	_fps_check.text = "Show FPS counter"
	_fps_check.toggled.connect(func(value: bool) -> void:
		SettingsManager.set_show_fps(value)
		AudioFactory.play_ui("click", -8.0)
	)
	_add_row(grid, "FPS counter", _fps_check)

	# Audio.
	grid.add_child(_section_label("AUDIO"))
	grid.add_child(_spacer_control())

	_master_slider = _make_slider(0.0, 1.0, 0.01)
	_master_value = _make_value_label()
	var master_row := _slider_row(_master_slider, _master_value)
	_master_slider.value_changed.connect(func(value: float) -> void:
		SettingsManager.set_volume("master", value)
		_master_value.text = "%d%%" % int(round(value * 100.0))
	)
	_add_row(grid, "Master volume", master_row)

	_sfx_slider = _make_slider(0.0, 1.0, 0.01)
	_sfx_value = _make_value_label()
	var sfx_row := _slider_row(_sfx_slider, _sfx_value)
	_sfx_slider.value_changed.connect(func(value: float) -> void:
		SettingsManager.set_volume("sfx", value)
		_sfx_value.text = "%d%%" % int(round(value * 100.0))
		AudioFactory.play_ui("click", -10.0)
	)
	_add_row(grid, "Effects volume", sfx_row)

	_music_slider = _make_slider(0.0, 1.0, 0.01)
	_music_value = _make_value_label()
	var music_row := _slider_row(_music_slider, _music_value)
	_music_slider.value_changed.connect(func(value: float) -> void:
		SettingsManager.set_volume("music", value)
		_music_value.text = "%d%%" % int(round(value * 100.0))
	)
	_add_row(grid, "Ambience volume", music_row)

	var back := _make_button("BACK", true)
	back.pressed.connect(func() -> void:
		AudioFactory.play_ui("click", -6.0)
		if _settings_from_pause:
			show_pause_menu()
		else:
			show_main_menu()
	)
	outer.add_child(back)

	_sync_settings()
	return panel


func _open_settings(from_pause: bool) -> void:
	_settings_from_pause = from_pause
	_sync_settings()
	_show_only(_settings_panel)
	_root.visible = true


func _sync_settings() -> void:
	if _quality_option == null:
		return
	_quality_option.select(SettingsManager.quality)

	var fps_index := SettingsManager.FPS_CHOICES.find(SettingsManager.fps_limit)
	_fps_option.select(maxi(fps_index, 1))

	_fov_slider.set_value_no_signal(SettingsManager.fov)
	_fov_value.text = "%d°" % int(round(SettingsManager.fov))

	_scale_slider.set_value_no_signal(SettingsManager.render_scale_override * 100.0)
	_scale_value.text = "Auto" if SettingsManager.render_scale_override <= 0.005 else "%d%%" % int(round(SettingsManager.render_scale_override * 100.0))

	_touch_slider.set_value_no_signal(SettingsManager.touch_sensitivity)
	_touch_value.text = "%.2fx" % SettingsManager.touch_sensitivity

	_mouse_slider.set_value_no_signal(SettingsManager.mouse_sensitivity)
	_mouse_value.text = "%.2fx" % SettingsManager.mouse_sensitivity

	_invert_check.set_pressed_no_signal(SettingsManager.invert_y)
	_assist_check.set_pressed_no_signal(SettingsManager.aim_assist)
	_fps_check.set_pressed_no_signal(SettingsManager.show_fps)

	_master_slider.set_value_no_signal(SettingsManager.master_volume)
	_master_value.text = "%d%%" % int(round(SettingsManager.master_volume * 100.0))
	_sfx_slider.set_value_no_signal(SettingsManager.sfx_volume)
	_sfx_value.text = "%d%%" % int(round(SettingsManager.sfx_volume * 100.0))
	_music_slider.set_value_no_signal(SettingsManager.music_volume)
	_music_value.text = "%d%%" % int(round(SettingsManager.music_volume * 100.0))


func _on_reset_pressed() -> void:
	AudioFactory.play_ui("click", -6.0, 0.9)
	SettingsManager.reset_defaults()
	_sync_settings()


# ---------------------------------------------------------------------------
# Widget helpers
# ---------------------------------------------------------------------------
func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	return label


func _make_button(text: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 54)
	button.add_theme_font_size_override("font_size", 19)

	var normal := StyleBoxFlat.new()
	normal.bg_color = ACCENT_DIM if primary else Color(0.06, 0.12, 0.13, 0.92)
	normal.border_width_left = 2
	normal.border_width_top = 2
	normal.border_width_right = 2
	normal.border_width_bottom = 2
	normal.border_color = ACCENT if primary else Color(0.22, 0.38, 0.37, 0.9)
	normal.corner_radius_top_left = 6
	normal.corner_radius_top_right = 6
	normal.corner_radius_bottom_left = 6
	normal.corner_radius_bottom_right = 6
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.14, 0.32, 0.28, 0.95) if primary else Color(0.1, 0.2, 0.2, 0.95)
	hover.border_color = Color(0.6, 1.0, 0.86)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.1, 0.24, 0.21, 1.0) if primary else Color(0.07, 0.15, 0.15, 1.0)

	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_color_override("font_color", Color(0.9, 1.0, 0.97) if primary else TEXT_COLOR)
	button.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	button.add_theme_color_override("font_pressed_color", Color(0.8, 1.0, 0.94))
	return button


func _section_label(text: String) -> Label:
	var label := _make_label(text, 16, ACCENT)
	label.custom_minimum_size = Vector2(0, 30)
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	return label


func _spacer_control() -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 10)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer


func _make_slider(minimum: float, maximum: float, step: float) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(180, 30)
	return slider


func _make_value_label() -> Label:
	var label := _make_label("", 15, TEXT_COLOR)
	label.custom_minimum_size = Vector2(74, 0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return label


func _slider_row(slider: HSlider, value_label: Label) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 10)
	row.add_child(slider)
	row.add_child(value_label)
	return row


func _add_row(grid: GridContainer, text: String, control: Control) -> void:
	var label := _make_label(text, 16, Color(0.78, 0.9, 0.88))
	label.custom_minimum_size = Vector2(190, 0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grid.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(control)
