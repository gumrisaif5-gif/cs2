extends Node
## Persistent, mobile-first settings manager.
## Owns audio buses, input actions, frame cap and graphics quality profiles.

signal settings_changed

const CONFIG_PATH := "user://offline_strike_settings.cfg"

const QUALITY_LOW := 0
const QUALITY_BALANCED := 1
const QUALITY_HIGH := 2
const QUALITY_ULTRA := 3

const FPS_CHOICES := [30, 60, 90, 120, 144, 0]

# Video defaults (Balanced/High is a good compromise for mid-range Android GPUs).
var quality: int = QUALITY_HIGH
var fps_limit: int = 60
var fov: float = 80.0
var render_scale_override: float = 0.0  # 0 = use quality profile

# Controls.
var touch_sensitivity: float = 1.0
var mouse_sensitivity: float = 0.5
var invert_y: bool = false
var aim_assist: bool = true

# HUD.
var show_fps: bool = true

# Audio (linear 0..1).
var master_volume: float = 0.85
var sfx_volume: float = 0.9
var music_volume: float = 0.35

var _save_timer: Timer
var _loading := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	_setup_input_actions()
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.5
	_save_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_save_timer.timeout.connect(_save_now)
	add_child(_save_timer)
	load_settings()
	apply_engine_settings()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		_save_now()


# ---------------------------------------------------------------------------
# Persistence
# ---------------------------------------------------------------------------
func load_settings() -> void:
	_loading = true
	var cfg := ConfigFile.new()
	var err := cfg.load(CONFIG_PATH)
	if err == OK:
		quality = clampi(int(cfg.get_value("video", "quality", quality)), 0, 3)
		fps_limit = int(cfg.get_value("video", "fps_limit", fps_limit))
		fov = clampf(float(cfg.get_value("video", "fov", fov)), 65.0, 110.0)
		render_scale_override = clampf(float(cfg.get_value("video", "render_scale", 0.0)), 0.0, 1.25)
		touch_sensitivity = clampf(float(cfg.get_value("controls", "touch_sensitivity", touch_sensitivity)), 0.25, 4.0)
		mouse_sensitivity = clampf(float(cfg.get_value("controls", "mouse_sensitivity", mouse_sensitivity)), 0.05, 2.0)
		invert_y = bool(cfg.get_value("controls", "invert_y", invert_y))
		aim_assist = bool(cfg.get_value("controls", "aim_assist", aim_assist))
		show_fps = bool(cfg.get_value("hud", "show_fps", show_fps))
		master_volume = clampf(float(cfg.get_value("audio", "master", master_volume)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
		music_volume = clampf(float(cfg.get_value("audio", "music", music_volume)), 0.0, 1.0)
	if not FPS_CHOICES.has(fps_limit):
		fps_limit = 60
	_loading = false


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "fps_limit", fps_limit)
	cfg.set_value("video", "fov", fov)
	cfg.set_value("video", "render_scale", render_scale_override)
	cfg.set_value("controls", "touch_sensitivity", touch_sensitivity)
	cfg.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("controls", "invert_y", invert_y)
	cfg.set_value("controls", "aim_assist", aim_assist)
	cfg.set_value("hud", "show_fps", show_fps)
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.save(CONFIG_PATH)


func _queue_save() -> void:
	if _loading:
		return
	if _save_timer != null:
		_save_timer.start()


func _save_now() -> void:
	save_settings()


# ---------------------------------------------------------------------------
# Setters used by the in-game menu
# ---------------------------------------------------------------------------
func set_quality(value: int) -> void:
	value = clampi(value, 0, 3)
	if quality == value:
		return
	quality = value
	settings_changed.emit()
	_queue_save()


func set_fps_limit(value: int) -> void:
	if not FPS_CHOICES.has(value):
		value = 60
	if fps_limit == value:
		return
	fps_limit = value
	apply_fps_limit()
	settings_changed.emit()
	_queue_save()


func set_fov(value: float) -> void:
	value = clampf(value, 65.0, 110.0)
	if is_equal_approx(fov, value):
		return
	fov = value
	settings_changed.emit()
	_queue_save()


func set_render_scale(value: float) -> void:
	value = clampf(value, 0.0, 1.25)
	if is_equal_approx(render_scale_override, value):
		return
	render_scale_override = value
	settings_changed.emit()
	_queue_save()


func set_touch_sensitivity(value: float) -> void:
	value = clampf(value, 0.25, 4.0)
	if is_equal_approx(touch_sensitivity, value):
		return
	touch_sensitivity = value
	settings_changed.emit()
	_queue_save()


func set_mouse_sensitivity(value: float) -> void:
	value = clampf(value, 0.05, 2.0)
	if is_equal_approx(mouse_sensitivity, value):
		return
	mouse_sensitivity = value
	settings_changed.emit()
	_queue_save()


func set_invert_y(value: bool) -> void:
	if invert_y == value:
		return
	invert_y = value
	settings_changed.emit()
	_queue_save()


func set_aim_assist(value: bool) -> void:
	if aim_assist == value:
		return
	aim_assist = value
	settings_changed.emit()
	_queue_save()


func set_show_fps(value: bool) -> void:
	if show_fps == value:
		return
	show_fps = value
	settings_changed.emit()
	_queue_save()


func set_volume(kind: String, value: float) -> void:
	value = clampf(value, 0.0, 1.0)
	match kind:
		"master":
			master_volume = value
		"sfx":
			sfx_volume = value
		"music":
			music_volume = value
	apply_audio_volumes()
	settings_changed.emit()
	_queue_save()


func reset_defaults() -> void:
	quality = QUALITY_HIGH
	fps_limit = 60
	fov = 80.0
	render_scale_override = 0.0
	touch_sensitivity = 1.0
	mouse_sensitivity = 0.5
	invert_y = false
	aim_assist = true
	show_fps = true
	master_volume = 0.85
	sfx_volume = 0.9
	music_volume = 0.35
	apply_engine_settings()
	settings_changed.emit()
	_queue_save()


func apply_engine_settings() -> void:
	apply_fps_limit()
	apply_audio_volumes()


func apply_fps_limit() -> void:
	Engine.max_fps = fps_limit
	var driver := DisplayServer.get_name()
	if driver == "windows" or driver == "macos" or driver == "linuxbsd" or driver == "x11" or driver == "wayland":
		var vsync_mode := DisplayServer.VSYNC_ENABLED if fps_limit > 0 else DisplayServer.VSYNC_DISABLED
		DisplayServer.window_set_vsync_mode(vsync_mode)


func get_fps_target() -> int:
	if fps_limit > 0:
		return fps_limit
	var refresh := DisplayServer.screen_get_refresh_rate()
	if refresh <= 0.0:
		refresh = 60.0
	return clampi(int(round(refresh)), 60, 240)


func get_quality_name(value: int = -1) -> String:
	if value < 0:
		value = quality
	match value:
		QUALITY_LOW:
			return "Low"
		QUALITY_BALANCED:
			return "Balanced"
		QUALITY_HIGH:
			return "High"
		QUALITY_ULTRA:
			return "Ultra"
	return "High"


# ---------------------------------------------------------------------------
# Audio
# ---------------------------------------------------------------------------
func _setup_buses() -> void:
	if AudioServer.get_bus_index("SFX") == -1:
		AudioServer.add_bus()
		var sfx_idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(sfx_idx, "SFX")
		AudioServer.set_bus_send(sfx_idx, "Master")
	if AudioServer.get_bus_index("Music") == -1:
		AudioServer.add_bus()
		var music_idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(music_idx, "Music")
		AudioServer.set_bus_send(music_idx, "Master")


func apply_audio_volumes() -> void:
	_set_bus_volume("Master", master_volume)
	_set_bus_volume("SFX", sfx_volume)
	_set_bus_volume("Music", music_volume)


func _set_bus_volume(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))


# ---------------------------------------------------------------------------
# Graphics quality profiles
# ---------------------------------------------------------------------------
func apply_graphics(environment: Environment, sun: DirectionalLight3D) -> void:
	var viewport := get_viewport()
	if viewport == null:
		return

	var scale_value := 1.0
	var shadow_size := 2048
	var shadow_distance := 90.0
	var shadow_splits := DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	var soft_shadow := 1
	var glow_intensity := 0.55
	var fog_density := 0.0045
	var lod_threshold := 1.0
	var anisotropy := 2
	var use_fxaa := true
	var use_msaa := false

	match quality:
		QUALITY_LOW:
			scale_value = 0.66
			shadow_size = 1024
			shadow_distance = 45.0
			shadow_splits = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			soft_shadow = 0
			glow_intensity = 0.0
			fog_density = 0.007
			lod_threshold = 1.8
			anisotropy = 1
			use_fxaa = false
		QUALITY_BALANCED:
			scale_value = 0.82
			shadow_size = 2048
			shadow_distance = 70.0
			soft_shadow = 1
			glow_intensity = 0.45
			fog_density = 0.0055
			lod_threshold = 1.3
			anisotropy = 2
		QUALITY_HIGH:
			scale_value = 0.92
			shadow_size = 3072
			shadow_distance = 100.0
			soft_shadow = 2
			glow_intensity = 0.6
			fog_density = 0.0045
			lod_threshold = 1.0
			anisotropy = 3
		QUALITY_ULTRA:
			scale_value = 1.0
			shadow_size = 4096
			shadow_distance = 150.0
			soft_shadow = 3
			glow_intensity = 0.85
			fog_density = 0.0035
			lod_threshold = 0.75
			anisotropy = 4
			use_msaa = true

	if render_scale_override > 0.01:
		scale_value = render_scale_override

	viewport.scaling_3d_scale = scale_value
	viewport.msaa_3d = Viewport.MSAA_2X if use_msaa else Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if use_fxaa else Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.use_debanding = true
	viewport.anisotropic_filtering_level = anisotropy
	viewport.positional_shadow_atlas_size = shadow_size
	viewport.mesh_lod_threshold = lod_threshold
	viewport.fsr_sharpness = 0.2

	RenderingServer.directional_shadow_atlas_set_size(shadow_size, true)

	if environment != null:
		environment.glow_enabled = glow_intensity > 0.0
		environment.glow_intensity = glow_intensity
		environment.glow_bloom = 0.08 if quality >= QUALITY_HIGH else 0.04
		environment.glow_hdr_threshold = 1.05
		environment.glow_strength = 1.0
		environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
		environment.fog_enabled = true
		environment.fog_density = fog_density
		environment.fog_sky_affect = 0.25
		environment.volumetric_fog_enabled = false
		# SSAO/SSIL/SSR are not available in the Mobile renderer.
		environment.ssao_enabled = false
		environment.ssil_enabled = false
		environment.ssr_enabled = false
		environment.sdfgi_enabled = false
		# Keep only the cheaper glow mip levels.
		environment.set("glow_levels/1", 0.0)
		environment.set("glow_levels/2", 1.0 if quality >= QUALITY_HIGH else 0.0)
		environment.set("glow_levels/3", 1.0 if glow_intensity > 0.0 else 0.0)
		environment.set("glow_levels/4", 0.85 if glow_intensity > 0.0 else 0.0)
		environment.set("glow_levels/5", 0.5 if quality == QUALITY_ULTRA else 0.0)
		environment.set("glow_levels/6", 0.0)
		environment.set("glow_levels/7", 0.0)

	if sun != null:
		sun.shadow_enabled = quality >= QUALITY_BALANCED
		sun.directional_shadow_mode = shadow_splits
		sun.directional_shadow_max_distance = shadow_distance
		sun.directional_shadow_blend_splits = quality >= QUALITY_HIGH
		sun.shadow_blur = 1.0 + float(soft_shadow) * 0.35
		sun.shadow_bias = 0.025
		sun.shadow_normal_bias = 1.4
		sun.directional_shadow_fade_start = 0.8

	var camera := get_viewport().get_camera_3d()
	if camera != null:
		camera.fov = fov
		camera.near = 0.04
		camera.far = 220.0


# ---------------------------------------------------------------------------
# Default desktop input (touch input is handled by touch_controls.gd)
# ---------------------------------------------------------------------------
func _setup_input_actions() -> void:
	_add_key("move_forward", [KEY_W, KEY_UP])
	_add_key("move_back", [KEY_S, KEY_DOWN])
	_add_key("move_left", [KEY_A, KEY_LEFT])
	_add_key("move_right", [KEY_D, KEY_RIGHT])
	_add_key("jump", [KEY_SPACE])
	_add_key("crouch", [KEY_CTRL])
	_add_key("reload", [KEY_R])
	_add_key("swap_weapon", [KEY_Q])
	_add_key("pause", [KEY_ESCAPE])
	_add_key("scoreboard", [KEY_TAB])

	if not InputMap.has_action("fire"):
		InputMap.add_action("fire", 0.2)
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("fire", mouse)


func _add_key(action: StringName, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	for key in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		ev.pressed = true
		var exists := false
		for existing in InputMap.action_get_events(action):
			if existing is InputEventKey and existing.physical_keycode == key:
				exists = true
				break
		if not exists:
			InputMap.action_add_event(action, ev)
