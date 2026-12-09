extends Node3D
## Game bootstrap: environment, arena, player, bots, HUD and menus.
## The whole level is generated at runtime so the project has no external assets.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const LEVEL_SCRIPT := preload("res://scripts/level_builder.gd")
const EFFECTS_SCRIPT := preload("res://scripts/effects.gd")
const BOT_SCRIPT := preload("res://scripts/bot.gd")
const HUD_SCRIPT := preload("res://scripts/hud.gd")
const MENU_SCRIPT := preload("res://scripts/menu.gd")

const BOT_COUNT := 8
const PLAYER_RESPAWN_TIME := 3.0

var environment: Environment
var sun: DirectionalLight3D
var level: Node3D
var effects: Node3D
var player: CharacterBody3D
var hud: CanvasLayer
var menu: CanvasLayer
var bots: Array = []

var _started := false
var _player_dead := false
var _player_respawn_timer := 0.0
var _kills := 0
var _deaths := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_environment()
	_build_level()
	_build_effects()
	_build_player()
	_build_bots()
	_build_ui()
	SettingsManager.settings_changed.connect(_apply_graphics)
	_apply_graphics()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show_main_menu()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _started:
			toggle_pause()
		else:
			get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if _started and not get_tree().paused:
			pause_game()


# ---------------------------------------------------------------------------
# Construction
# ---------------------------------------------------------------------------
func _build_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.16, 0.31, 0.48)
	sky_material.sky_horizon_color = Color(0.6, 0.68, 0.75)
	sky_material.sky_curve = 0.22
	sky_material.sky_energy_multiplier = 1.0
	sky_material.ground_bottom_color = Color(0.09, 0.1, 0.11)
	sky_material.ground_horizon_color = Color(0.4, 0.43, 0.46)
	sky_material.ground_curve = 0.08
	sky_material.sun_angle_max = 22.0
	sky_material.sun_curve = 0.14

	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_sky_contribution = 0.85
	environment.ambient_light_energy = 0.95
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 0.95
	environment.tonemap_white = 6.0
	environment.glow_enabled = true
	environment.glow_intensity = 0.55
	environment.glow_strength = 1.0
	environment.glow_bloom = 0.08
	environment.glow_hdr_threshold = 1.05
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.55, 0.62, 0.7)
	environment.fog_light_energy = 0.8
	environment.fog_density = 0.0038
	environment.fog_aerial_perspective = 0.35
	environment.fog_sky_affect = 0.25
	environment.fog_sun_scatter = 0.18
	environment.adjustment_enabled = true
	environment.adjustment_brightness = 1.02
	environment.adjustment_contrast = 1.08
	environment.adjustment_saturation = 1.12

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = environment
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation = Vector3(deg_to_rad(-48.0), deg_to_rad(-38.0), 0.0)
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.85
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 100.0
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.4
	add_child(sun)

	# Cool bounce light from the opposite side for readable silhouettes.
	var fill := DirectionalLight3D.new()
	fill.name = "Fill"
	fill.rotation = Vector3(deg_to_rad(-28.0), deg_to_rad(148.0), 0.0)
	fill.light_color = Color(0.45, 0.62, 0.85)
	fill.light_energy = 0.38
	fill.shadow_enabled = false
	add_child(fill)


func _build_level() -> void:
	level = LEVEL_SCRIPT.new()
	level.name = "Arena"
	level.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(level)


func _build_effects() -> void:
	effects = EFFECTS_SCRIPT.new()
	effects.name = "Effects"
	effects.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(effects)


func _build_player() -> void:
	player = PLAYER_SCENE.instantiate()
	player.name = "Player"
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.game = self
	add_child(player)
	player.global_position = level.get_player_spawn(0)
	player.global_rotation = Vector3.ZERO

	player.health_changed.connect(_on_player_health)
	player.ammo_changed.connect(_on_player_ammo)
	player.hit_confirmed.connect(_on_player_hit)
	player.damaged.connect(_on_player_damaged)
	player.died.connect(_on_player_died)
	player.respawned.connect(_on_player_respawned)
	player.reload_started.connect(_on_reload_started)
	player.reload_finished.connect(_on_reload_finished)
	player.score_changed.connect(_on_score_changed)


func _build_bots() -> void:
	bots.clear()
	for i in BOT_COUNT:
		var bot := CharacterBody3D.new()
		bot.name = "Bot%02d" % (i + 1)
		bot.set_script(BOT_SCRIPT)
		bot.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(bot)
		bots.append(bot)
		var spawn: Vector3 = level.get_random_bot_spawn()
		bot.setup(self, spawn, i, 1.0)
		bot.died.connect(_on_bot_died)


func _build_ui() -> void:
	hud = HUD_SCRIPT.new()
	hud.name = "HUD"
	hud.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(hud)
	hud.bind(player, self)

	menu = MENU_SCRIPT.new()
	menu.name = "Menu"
	add_child(menu)
	menu.play_pressed.connect(start_game)
	menu.resume_pressed.connect(resume_game)
	menu.restart_pressed.connect(restart_game)
	menu.main_menu_pressed.connect(show_main_menu)
	menu.quit_pressed.connect(func() -> void: get_tree().quit())


# ---------------------------------------------------------------------------
# Game flow
# ---------------------------------------------------------------------------
func start_game() -> void:
	_started = true
	_player_dead = false
	_kills = 0
	_deaths = 0
	get_tree().paused = false
	menu.hide_all()
	hud.set_active(true)
	hud.reset_hud()
	_respawn_player_safely()
	for bot in bots:
		if is_instance_valid(bot):
			bot.alive = true
			bot.global_position = get_bot_spawn_position(bot)
			bot.setup(self, bot.global_position, bots.find(bot), 1.0)
	if not OS.has_feature("mobile") and DisplayServer.is_touchscreen_available() == false:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func restart_game() -> void:
	start_game()


func show_main_menu() -> void:
	_started = false
	_player_dead = false
	get_tree().paused = true
	menu.show_main_menu()
	hud.set_active(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.fire_held = false
	player.move_input = Vector2.ZERO


func toggle_pause() -> void:
	if not _started:
		return
	if get_tree().paused:
		resume_game()
	else:
		pause_game()


func pause_game() -> void:
	if not _started:
		return
	get_tree().paused = true
	menu.show_pause_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.fire_held = false
	player.move_input = Vector2.ZERO


func resume_game() -> void:
	if not _started:
		return
	get_tree().paused = false
	menu.hide_all()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var touch: Control = hud.get_touch_controls()
	if touch != null and touch.is_touch_device():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _apply_graphics() -> void:
	if environment != null and sun != null:
		SettingsManager.apply_graphics(environment, sun)


func is_paused() -> bool:
	return get_tree().paused and _started


func is_started() -> bool:
	return _started


func get_effects() -> Node3D:
	return effects


func get_patrol_point() -> Vector3:
	return level.get_random_patrol_point()


func get_bot_spawn_position(for_bot: Node) -> Vector3:
	var candidates: Array = level.bot_spawns.duplicate()
	candidates.shuffle()
	var player_pos: Vector3 = player.global_position if is_instance_valid(player) else Vector3.ZERO
	var best: Vector3 = candidates[0]
	var best_score := -1.0
	for candidate in candidates:
		var dist_player: float = candidate.distance_to(player_pos)
		var min_bot := 1000.0
		for other in bots:
			if other == for_bot or not is_instance_valid(other) or not other.alive:
				continue
			min_bot = minf(min_bot, candidate.distance_to(other.global_position))
		var score := minf(dist_player, 40.0) * 0.8 + minf(min_bot, 30.0) * 0.2
		if score > best_score:
			best_score = score
			best = candidate
	return best


func _respawn_player_safely() -> void:
	var spawn: Vector3 = level.get_player_spawn(randi() % level.player_spawns.size())
	var best := spawn
	var best_dist := -1.0
	for candidate in level.player_spawns:
		var min_dist := 1000.0
		for bot in bots:
			if is_instance_valid(bot) and bot.alive:
				min_dist = minf(min_dist, candidate.distance_to(bot.global_position))
		if min_dist > best_dist:
			best_dist = min_dist
			best = candidate
	player.respawn_at(best)
	_player_dead = false
	_player_respawn_timer = 0.0


# ---------------------------------------------------------------------------
# Signal handlers
# ---------------------------------------------------------------------------
func _on_bot_died(bot: Node, headshot: bool, killer: Node) -> void:
	if killer == player:
		player.register_kill(headshot)
		hud.push_killfeed("YOU", bot.bot_name, headshot, true)
		if headshot:
			hud.show_headshot_banner()
	else:
		var others := ["BOT-ALPHA", "BOT-BRAVO", "BOT-CHARLIE"]
		hud.push_killfeed(String(others[randi() % others.size()]), bot.bot_name, headshot, false)


func _on_player_died() -> void:
	if _player_dead:
		return
	_player_dead = true
	_player_respawn_timer = PLAYER_RESPAWN_TIME
	hud.show_death_overlay(PLAYER_RESPAWN_TIME)
	hud.push_killfeed("BOT", "YOU", false, false)


func _on_player_respawned() -> void:
	_player_dead = false
	_player_respawn_timer = 0.0
	hud.hide_death_overlay()


func _on_player_health(hp: float, armor_value: float) -> void:
	hud.set_health(hp, armor_value)


func _on_player_ammo(mag: int, reserve: int, weapon_name: String) -> void:
	hud.set_ammo(mag, reserve, weapon_name)


func _on_player_hit(headshot: bool) -> void:
	hud.on_hit_confirmed(headshot)


func _on_player_damaged(amount: float, from_position: Vector3) -> void:
	hud.on_player_damaged(amount, from_position)


func _on_reload_started(duration: float) -> void:
	hud.on_reload_started(duration)


func _on_reload_finished() -> void:
	hud.on_reload_finished()


func _on_score_changed(kills_value: int, deaths_value: int) -> void:
	_kills = kills_value
	_deaths = deaths_value
	hud.set_score(kills_value, deaths_value)


# ---------------------------------------------------------------------------
# Process
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	if not _started or get_tree().paused:
		return
	if _player_dead:
		_player_respawn_timer -= delta
		hud.update_death_overlay(_player_respawn_timer)
		if _player_respawn_timer <= 0.0:
			_respawn_player_safely()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if _started:
			toggle_pause()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and _started and not get_tree().paused:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not hud.is_touch_device():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
