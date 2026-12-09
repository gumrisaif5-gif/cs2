extends CharacterBody3D
## First-person controller, hitscan weapons, view model, recoil and touch input.

signal health_changed(hp: float, armor_value: float)
signal ammo_changed(mag: int, reserve: int, weapon_name: String)
signal hit_confirmed(headshot: bool)
signal damaged(amount: float, from_position: Vector3)
signal died
signal respawned
signal reload_started(duration: float)
signal reload_finished
signal weapon_changed(weapon_name: String)
signal score_changed(kills_value: int, deaths_value: int)

const WALK_SPEED := 6.0
const CROUCH_SPEED := 3.0
const GROUND_ACCEL := 15.0
const AIR_ACCEL := 3.2
const JUMP_VELOCITY := 6.9
const MAX_HEALTH := 100.0
const MAX_ARMOR := 100.0
const TOUCH_LOOK_BASE := 0.0027
const MOUSE_LOOK_BASE := 0.0040
const WEAPON_BASE_ROT := Vector3(0.0, 0.05, 0.02)

const WEAPONS := [
	{
		"name": "VK-74",
		"damage": 29.0,
		"rpm": 620.0,
		"mag": 30,
		"reserve": 180,
		"reload": 2.15,
		"spread": 0.55,
		"spread_shot": 0.28,
		"max_spread": 4.2,
		"recoil_pitch": 0.62,
		"recoil_yaw": 0.18,
		"range": 170.0,
		"tracer": Color(1.0, 0.82, 0.38),
		"muzzle": -0.86,
	},
	{
		"name": "P-19",
		"damage": 36.0,
		"rpm": 330.0,
		"mag": 12,
		"reserve": 72,
		"reload": 1.55,
		"spread": 0.7,
		"spread_shot": 0.55,
		"max_spread": 5.8,
		"recoil_pitch": 0.9,
		"recoil_yaw": 0.25,
		"range": 100.0,
		"tracer": Color(1.0, 0.9, 0.58),
		"muzzle": -0.34,
	},
]

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var collision: CollisionShape3D = $CollisionShape3D

var game: Node = null
var alive := true
var health := MAX_HEALTH
var armor := MAX_ARMOR
var kills := 0
var deaths := 0

var move_input := Vector2.ZERO
var fire_held := false
var jump_queued := false
var crouched := false

var _yaw := 0.0
var _pitch := 0.0
var _recoil_offset := Vector2.ZERO
var _gravity := 20.0
var _crouch_blend := 0.0
var _bob_time := 0.0
var _land_dip := 0.0
var _was_on_floor := true
var _step_distance := 0.0

var _weapon_index := 0
var _mag := [30, 12]
var _reserve := [180, 72]
var _fire_cooldown := 0.0
var _spread := 0.55
var _reloading := false
var _reload_remaining := 0.0
var _reload_total := 0.0
var _weapon_root: Node3D
var _weapon_models: Array[Node3D] = []
var _muzzles: Array[Marker3D] = []
var _flash_pivot: Node3D
var _flash_mesh: MeshInstance3D
var _flash_light: OmniLight3D
var _flash_time := 0.0
var _weapon_base := Vector3(0.2, -0.16, -0.68)
var _weapon_kick := Vector3.ZERO
var _sway := Vector2.ZERO
var _effects_cache = null
var _is_mobile := false
var _hint_timer := 0.0


func _ready() -> void:
	add_to_group("player")
	collision_layer = 4
	collision_mask = 3
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 20.0))
	_is_mobile = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	_build_view_model()
	SettingsManager.settings_changed.connect(_on_settings_changed)
	_on_settings_changed()
	_emit_all_hud()
	set_physics_process(true)
	set_process(true)


func _on_settings_changed() -> void:
	camera.fov = SettingsManager.fov
	camera.near = 0.04
	camera.far = 220.0


func _unhandled_input(event: InputEvent) -> void:
	if not alive:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_apply_look(event.relative, MOUSE_LOOK_BASE * SettingsManager.mouse_sensitivity)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		fire_held = false
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_R:
			start_reload()
		elif event.physical_keycode == KEY_Q:
			switch_weapon()
		elif event.physical_keycode == KEY_CTRL:
			toggle_crouch()
		elif event.physical_keycode == KEY_SPACE:
			request_jump()


func _physics_process(delta: float) -> void:
	if not alive:
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
		if not is_on_floor():
			velocity.y -= _gravity * delta
		move_and_slide()
		return

	var keyboard := Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	)
	var combined := keyboard + move_input
	if combined.length() > 1.0:
		combined = combined.normalized()

	var speed := CROUCH_SPEED if crouched else WALK_SPEED
	var wish_dir := (transform.basis * Vector3(combined.x, 0.0, -combined.y)).normalized() * speed
	var accel := GROUND_ACCEL if is_on_floor() else AIR_ACCEL
	velocity.x = move_toward(velocity.x, wish_dir.x, accel * delta)
	velocity.z = move_toward(velocity.z, wish_dir.z, accel * delta)

	if is_on_floor():
		if jump_queued:
			velocity.y = JUMP_VELOCITY
			jump_queued = false
			AudioFactory.play_3d("footstep", global_position, -15.0, 0.7)
	else:
		velocity.y -= _gravity * delta
		if jump_queued:
			jump_queued = false

	_was_on_floor = is_on_floor()
	move_and_slide()

	if not _was_on_floor and is_on_floor():
		_land_dip = 0.10
	if is_on_floor():
		var planar := Vector2(velocity.x, velocity.z).length()
		if planar > 0.4:
			_step_distance += planar * delta
			if _step_distance > 2.7:
				_step_distance = 0.0
				AudioFactory.play_3d("footstep", global_position + Vector3.DOWN * 0.7, -13.0, randf_range(0.9, 1.08))


func _process(delta: float) -> void:
	if not alive:
		return
	_update_crouch(delta)
	_update_view_animation(delta)
	_handle_desktop_actions()

	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	_spread = maxf(0.0, _spread - 4.5 * delta)
	_hint_timer += delta

	if _reloading:
		_reload_remaining -= delta
		if _reload_remaining <= 0.0:
			_finish_reload()

	if fire_held and _fire_cooldown <= 0.0 and not _reloading:
		_fire()

	_update_flash(delta)


func _handle_desktop_actions() -> void:
	if Input.is_action_just_pressed("reload"):
		start_reload()
	if Input.is_action_just_pressed("swap_weapon"):
		switch_weapon()
	if Input.is_action_just_pressed("crouch"):
		toggle_crouch()
	if Input.is_action_just_pressed("jump"):
		request_jump()
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_action_pressed("fire"):
		fire_held = true


func _update_crouch(delta: float) -> void:
	var target := 1.0 if crouched else 0.0
	_crouch_blend = move_toward(_crouch_blend, target, delta * 9.0)
	var capsule := collision.shape as CapsuleShape3D
	if capsule != null:
		var height := lerpf(1.8, 1.22, _crouch_blend)
		capsule.height = height
		collision.position.y = height * 0.5
	var base_head := lerpf(1.62, 1.08, _crouch_blend)
	var planar := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and planar > 0.5:
		_bob_time += delta * (planar / WALK_SPEED) * 10.0
	else:
		_bob_time = lerpf(_bob_time, 0.0, delta * 4.0)
	var bob := sin(_bob_time) * 0.018 * clampf(planar / WALK_SPEED, 0.0, 1.0)
	var side := cos(_bob_time * 0.5) * 0.008 * clampf(planar / WALK_SPEED, 0.0, 1.0)
	_land_dip = move_toward(_land_dip, 0.0, delta * 0.8)
	head.position = Vector3(side, base_head + bob - _land_dip, 0.0)


func _update_view_animation(delta: float) -> void:
	_recoil_offset = _recoil_offset.lerp(Vector2.ZERO, clampf(delta * 11.0, 0.0, 1.0))
	camera.rotation = Vector3(_recoil_offset.x, _recoil_offset.y, 0.0)
	head.rotation.x = _pitch
	rotation.y = _yaw

	_sway = _sway.lerp(Vector2.ZERO, clampf(delta * 7.0, 0.0, 1.0))
	_weapon_kick = _weapon_kick.lerp(Vector3.ZERO, clampf(delta * 12.0, 0.0, 1.0))
	var planar := Vector2(velocity.x, velocity.z).length()
	var bob_amount := clampf(planar / WALK_SPEED, 0.0, 1.0)
	var bob := Vector3(
		sin(_bob_time * 0.5) * 0.012 * bob_amount,
		absf(sin(_bob_time)) * 0.014 * bob_amount,
		0.0
	)
	var target_pos := _weapon_base + bob + Vector3(_sway.x, _sway.y, 0.0) + _weapon_kick
	_weapon_root.position = _weapon_root.position.lerp(target_pos, clampf(delta * 13.0, 0.0, 1.0))
	var target_rot := WEAPON_BASE_ROT + Vector3(
		-_sway.y * 0.5 + _weapon_kick.z * 2.0,
		_sway.x * 0.8,
		-_sway.x * 0.4
	)
	_weapon_root.rotation = _weapon_root.rotation.lerp(target_rot, clampf(delta * 13.0, 0.0, 1.0))

func _update_flash(delta: float) -> void:
	if _flash_time > 0.0:
		_flash_time -= delta
		var t := maxf(_flash_time, 0.0)
		_flash_light.light_energy = 2.6 * (t / 0.055)
		_flash_mesh.scale = Vector3.ONE * (0.7 + t * 6.0)
		if _flash_time <= 0.0:
			_flash_mesh.visible = false
			_flash_light.visible = false


func _apply_look(relative: Vector2, sensitivity: float) -> void:
	var invert := -1.0 if SettingsManager.invert_y else 1.0
	_yaw -= relative.x * sensitivity
	_pitch -= relative.y * sensitivity * invert
	_pitch = clampf(_pitch, deg_to_rad(-86.0), deg_to_rad(86.0))
	_sway += Vector2(relative.x, relative.y) * 0.00022
	_sway = _sway.clamp(Vector2(-0.035, -0.03), Vector2(0.035, 0.03))


func add_touch_look(relative: Vector2) -> void:
	if not alive:
		return
	var magnitude := relative.length()
	if magnitude > 150.0:
		relative = relative.normalized() * 150.0
	_apply_look(relative, TOUCH_LOOK_BASE * SettingsManager.touch_sensitivity)


func set_move_input(value: Vector2) -> void:
	move_input = value.limit_length(1.0)


func set_fire_held(value: bool) -> void:
	if value and not alive:
		return
	fire_held = value
	if value:
		_hint_timer = 999.0


func request_jump() -> void:
	if alive and is_on_floor():
		jump_queued = true
	elif alive:
		jump_queued = false


func toggle_crouch() -> void:
	crouched = not crouched


func switch_weapon() -> void:
	if not alive:
		return
	_weapon_index = (_weapon_index + 1) % WEAPONS.size()
	_reloading = false
	_spread = float(WEAPONS[_weapon_index]["spread"])
	_weapon_kick = Vector3.ZERO
	for i in _weapon_models.size():
		_weapon_models[i].visible = i == _weapon_index
	_weapon_base = Vector3(0.2, -0.16, -0.68) if _weapon_index == 0 else Vector3(0.19, -0.15, -0.56)
	AudioFactory.play_ui("click", -6.0, 1.2)
	weapon_changed.emit(String(WEAPONS[_weapon_index]["name"]))
	_emit_ammo()


func start_reload() -> void:
	if not alive or _reloading:
		return
	var mag_size := int(WEAPONS[_weapon_index]["mag"])
	if _mag[_weapon_index] >= mag_size or _reserve[_weapon_index] <= 0:
		return
	_reloading = true
	_reload_total = float(WEAPONS[_weapon_index]["reload"])
	_reload_remaining = _reload_total
	reload_started.emit(_reload_total)
	AudioFactory.play_ui("reload", -5.0)


func _finish_reload() -> void:
	var mag_size := int(WEAPONS[_weapon_index]["mag"])
	var needed := mag_size - int(_mag[_weapon_index])
	var available := mini(needed, int(_reserve[_weapon_index]))
	_mag[_weapon_index] = int(_mag[_weapon_index]) + available
	_reserve[_weapon_index] = int(_reserve[_weapon_index]) - available
	_reloading = false
	reload_finished.emit()
	_emit_ammo()
	AudioFactory.play_ui("click", -5.0, 0.9)


func _fire() -> void:
	var weapon: Dictionary = WEAPONS[_weapon_index]
	if int(_mag[_weapon_index]) <= 0:
		AudioFactory.play_ui("empty", -5.0)
		_fire_cooldown = 0.25
		if int(_reserve[_weapon_index]) > 0:
			start_reload()
		return

	_mag[_weapon_index] = int(_mag[_weapon_index]) - 1
	_fire_cooldown = 60.0 / float(weapon["rpm"])
	_emit_ammo()

	var origin := camera.global_position
	var direction := -camera.global_basis.z
	var spread_rad := deg_to_rad(_spread)
	# Uniform disc spread.
	var angle := randf() * TAU
	var radius := sqrt(randf()) * tan(spread_rad)
	direction = (direction + camera.global_basis.x * cos(angle) * radius + camera.global_basis.y * sin(angle) * radius).normalized()
	if SettingsManager.aim_assist and _is_mobile:
		direction = _apply_aim_assist(origin, direction)

	var range_value := float(weapon["range"])
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * range_value, 1 | 2, [get_rid()])
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var end_point := origin + direction * range_value
	if not hit.is_empty():
		end_point = hit["position"]
		var collider = hit["collider"]
		if collider != null and collider.has_method("apply_damage"):
			var headshot := false
			if collider.has_method("is_headshot"):
				headshot = bool(collider.is_headshot(hit["position"]))
			var damage_value := float(weapon["damage"]) * (3.2 if headshot else 1.0)
			collider.apply_damage(damage_value, self, headshot)
			hit_confirmed.emit(headshot)
			AudioFactory.play_ui("headshot" if headshot else "hit", -7.0, 1.0 if headshot else 0.9)
			_spawn_impact(hit["position"], hit.get("normal", Vector3.UP), true)
		else:
			_spawn_impact(hit["position"], hit.get("normal", Vector3.UP), false)

	var muzzle_position := _get_muzzle_position()
	var effects = _get_effects()
	if effects != null:
		effects.spawn_tracer(muzzle_position, end_point, weapon["tracer"], 0.014)
	_show_muzzle_flash()
	AudioFactory.play_ui("rifle" if _weapon_index == 0 else "pistol", -3.5, randf_range(0.97, 1.03))

	_spread = minf(float(weapon["max_spread"]), _spread + float(weapon["spread_shot"]))
	_recoil_offset.x += deg_to_rad(float(weapon["recoil_pitch"]) * randf_range(0.75, 1.25))
	_recoil_offset.y += deg_to_rad(float(weapon["recoil_yaw"]) * randf_range(-1.0, 1.0))
	_weapon_kick.z += 0.07 if _weapon_index == 0 else 0.05
	_weapon_kick.y += 0.012

	if int(_mag[_weapon_index]) == 0:
		start_reload()


func _apply_aim_assist(origin: Vector3, direction: Vector3) -> Vector3:
	var best_dot := 0.992
	var best_target: Vector3 = Vector3.ZERO
	var found := false
	for bot in get_tree().get_nodes_in_group("bots"):
		if not is_instance_valid(bot) or not bot.alive:
			continue
		var target: Vector3 = bot.get_aim_point()
		var to_target := (target - origin).normalized()
		var dot := direction.dot(to_target)
		if dot > best_dot:
			var query := PhysicsRayQueryParameters3D.create(origin, target, 1, [get_rid()])
			var hit := get_world_3d().direct_space_state.intersect_ray(query)
			if hit.is_empty():
				best_dot = dot
				best_target = target
				found = true
	if found:
		return direction.lerp((best_target - origin).normalized(), 0.28).normalized()
	return direction


func _spawn_impact(position: Vector3, normal: Vector3, flesh: bool) -> void:
	var effects = _get_effects()
	if effects != null:
		effects.spawn_impact(position, normal, flesh)


func _get_effects():
	if _effects_cache != null and is_instance_valid(_effects_cache):
		return _effects_cache
	_effects_cache = get_tree().get_first_node_in_group("effects")
	return _effects_cache


func _get_muzzle_position() -> Vector3:
	if _weapon_index < _muzzles.size() and is_instance_valid(_muzzles[_weapon_index]):
		return _muzzles[_weapon_index].global_position
	return camera.global_position - camera.global_basis.z * 0.8


func _show_muzzle_flash() -> void:
	if _flash_pivot == null:
		return
	_flash_pivot.global_position = _get_muzzle_position()
	_flash_pivot.rotation.z = randf() * TAU
	_flash_mesh.visible = true
	_flash_light.visible = true
	_flash_time = 0.055
	_flash_mesh.scale = Vector3.ONE * randf_range(0.8, 1.25)
	_flash_light.light_energy = 2.8


func take_damage(amount: float, from_position: Vector3 = Vector3.ZERO) -> void:
	if not alive:
		return
	var remaining := amount
	if armor > 0.0:
		var absorbed := minf(armor, remaining * 0.5)
		armor -= absorbed
		remaining -= absorbed
	health -= remaining
	health = maxf(health, 0.0)
	health_changed.emit(health, armor)
	damaged.emit(amount, from_position)
	AudioFactory.play_ui("hurt", -4.0, randf_range(0.92, 1.05))
	if health <= 0.0:
		_die()


func _die() -> void:
	if not alive:
		return
	alive = false
	fire_held = false
	_reloading = false
	deaths += 1
	health = 0.0
	_weapon_root.visible = false
	collision.set_deferred("disabled", true)
	camera.rotation.z = deg_to_rad(14.0)
	head.rotation.x = _pitch - 0.15
	AudioFactory.play_ui("death", -2.0)
	died.emit()
	score_changed.emit(kills, deaths)


func respawn_at(spawn_position: Vector3) -> void:
	global_position = spawn_position
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	alive = true
	health = MAX_HEALTH
	armor = MAX_ARMOR
	crouched = false
	_crouch_blend = 0.0
	_pitch = 0.0
	_yaw = 0.0
	_crouched_reset()
	_recoil_offset = Vector2.ZERO
	camera.rotation = Vector3.ZERO
	head.rotation = Vector3.ZERO
	_weapon_root.visible = true
	collision.set_deferred("disabled", false)
	_weapon_index = 0
	_reloading = false
	_fire_cooldown = 0.2
	_mag = [30, 12]
	_reserve = [180, 72]
	_spread = 0.55
	for i in _weapon_models.size():
		_weapon_models[i].visible = i == 0
	_weapon_base = Vector3(0.2, -0.16, -0.68)
	fire_held = false
	move_input = Vector2.ZERO
	health_changed.emit(health, armor)
	_emit_ammo()
	weapon_changed.emit(String(WEAPONS[0]["name"]))
	respawned.emit()
	var effects = _get_effects()
	if effects != null:
		effects.spawn_respawn_pulse(global_position, Color(0.2, 0.8, 1.0))
	AudioFactory.play_ui("spawn", -6.0)


func _crouched_reset() -> void:
	var capsule := collision.shape as CapsuleShape3D
	if capsule != null:
		capsule.height = 1.8
		collision.position.y = 0.9
	head.position = Vector3(0, 1.62, 0)


func register_kill(headshot: bool) -> void:
	kills += 1
	score_changed.emit(kills, deaths)
	if headshot:
		_reserve[0] = mini(int(_reserve[0]) + 6, 240)


func _emit_ammo() -> void:
	ammo_changed.emit(int(_mag[_weapon_index]), int(_reserve[_weapon_index]), String(WEAPONS[_weapon_index]["name"]))


func _emit_all_hud() -> void:
	health_changed.emit(health, armor)
	_emit_ammo()
	score_changed.emit(kills, deaths)
	weapon_changed.emit(String(WEAPONS[_weapon_index]["name"]))


func get_current_spread() -> float:
	return _spread


# ---------------------------------------------------------------------------
# First-person view model (procedural PBR weapon + arms)
# ---------------------------------------------------------------------------
func _build_view_model() -> void:
	_weapon_root = Node3D.new()
	_weapon_root.name = "WeaponRoot"
	camera.add_child(_weapon_root)
	_weapon_root.position = _weapon_base
	_weapon_root.rotation = WEAPON_BASE_ROT
	_weapon_root.scale = Vector3(0.72, 0.72, 0.72)

	var gunmetal := StandardMaterial3D.new()
	gunmetal.albedo_color = Color(0.22, 0.23, 0.24)
	gunmetal.metallic = 0.4
	gunmetal.roughness = 0.5
	var polymer := StandardMaterial3D.new()
	polymer.albedo_color = Color(0.1, 0.105, 0.1)
	polymer.metallic = 0.15
	polymer.roughness = 0.65
	var tan_polymer := StandardMaterial3D.new()
	tan_polymer.albedo_color = Color(0.32, 0.27, 0.19)
	tan_polymer.metallic = 0.05
	tan_polymer.roughness = 0.75
	var glove := StandardMaterial3D.new()
	glove.albedo_color = Color(0.1, 0.095, 0.08)
	glove.metallic = 0.0
	glove.roughness = 0.92
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.48, 0.33, 0.24)
	skin.metallic = 0.0
	skin.roughness = 0.85
	var dot := StandardMaterial3D.new()
	dot.albedo_color = Color(0.6, 0.02, 0.01)
	dot.emission_enabled = true
	dot.emission = Color(1.0, 0.08, 0.03)
	dot.emission_energy_multiplier = 3.0

	var rifle := Node3D.new()
	rifle.name = "Rifle"
	_weapon_root.add_child(rifle)
	# Receiver.
	_add_box_mesh(rifle, Vector3(0, 0, 0.02), Vector3(0.062, 0.085, 0.34), gunmetal)
	# Handguard.
	_add_box_mesh(rifle, Vector3(0, 0.003, -0.3), Vector3(0.056, 0.072, 0.27), polymer)
	_add_box_mesh(rifle, Vector3(0, 0.008, -0.46), Vector3(0.03, 0.05, 0.06), gunmetal)
	# Barrel.
	_add_cylinder_mesh(rifle, Vector3(0, 0.014, -0.6), 0.012, 0.28, gunmetal)
	# Stock.
	_add_box_mesh(rifle, Vector3(0, -0.008, 0.26), Vector3(0.052, 0.085, 0.24), polymer, Vector3(0.03, 0, 0))
	_add_box_mesh(rifle, Vector3(0, -0.03, 0.39), Vector3(0.056, 0.11, 0.05), polymer)
	# Pistol grip and trigger guard.
	_add_box_mesh(rifle, Vector3(0, -0.105, 0.06), Vector3(0.05, 0.15, 0.075), polymer, Vector3(deg_to_rad(-12), 0, 0))
	_add_box_mesh(rifle, Vector3(0, -0.055, 0.0), Vector3(0.038, 0.012, 0.08), gunmetal)
	# Magazine.
	_add_box_mesh(rifle, Vector3(0, -0.1, -0.07), Vector3(0.048, 0.17, 0.07), tan_polymer, Vector3(deg_to_rad(-9), 0, 0))
	# Rear sight + red dot.
	_add_box_mesh(rifle, Vector3(0, 0.068, 0.08), Vector3(0.042, 0.03, 0.06), gunmetal)
	_add_box_mesh(rifle, Vector3(0, 0.084, -0.02), Vector3(0.03, 0.032, 0.08), gunmetal)
	_add_box_mesh(rifle, Vector3(0, 0.113, -0.02), Vector3(0.036, 0.03, 0.07), gunmetal)
	_add_box_mesh(rifle, Vector3(0, 0.113, -0.055), Vector3(0.008, 0.008, 0.008), dot)
	# Front sight post.
	_add_box_mesh(rifle, Vector3(0, 0.078, -0.49), Vector3(0.008, 0.028, 0.008), gunmetal)
	# Arms / gloves.
	_add_box_mesh(rifle, Vector3(0.012, -0.105, 0.085), Vector3(0.072, 0.075, 0.085), glove, Vector3(deg_to_rad(-10), 0, 0))
	_add_cylinder_mesh(rifle, Vector3(0.05, -0.175, 0.21), 0.042, 0.28, glove, Vector3(deg_to_rad(74), 0, deg_to_rad(-18)))
	_add_box_mesh(rifle, Vector3(-0.004, -0.055, -0.27), Vector3(0.078, 0.072, 0.095), glove, Vector3(0, deg_to_rad(-6), 0))
	_add_cylinder_mesh(rifle, Vector3(-0.04, -0.135, -0.11), 0.04, 0.32, glove, Vector3(deg_to_rad(70), 0, deg_to_rad(26)))
	var rifle_muzzle := Marker3D.new()
	rifle_muzzle.name = "Muzzle"
	rifle_muzzle.position = Vector3(0, 0.014, -0.76)
	rifle.add_child(rifle_muzzle)
	_weapon_models.append(rifle)
	_muzzles.append(rifle_muzzle)

	var pistol := Node3D.new()
	pistol.name = "Pistol"
	pistol.visible = false
	_weapon_root.add_child(pistol)
	_add_box_mesh(pistol, Vector3(0, 0.018, -0.01), Vector3(0.05, 0.058, 0.21), gunmetal)
	_add_box_mesh(pistol, Vector3(0, -0.022, 0.01), Vector3(0.045, 0.038, 0.17), polymer)
	_add_box_mesh(pistol, Vector3(0, -0.095, 0.07), Vector3(0.044, 0.15, 0.072), polymer, Vector3(deg_to_rad(12), 0, 0))
	_add_cylinder_mesh(pistol, Vector3(0, 0.018, -0.13), 0.011, 0.07, gunmetal)
	_add_box_mesh(pistol, Vector3(0, 0.052, -0.035), Vector3(0.008, 0.016, 0.008), gunmetal)
	_add_box_mesh(pistol, Vector3(0, 0.052, 0.09), Vector3(0.014, 0.016, 0.008), gunmetal)
	_add_box_mesh(pistol, Vector3(0.014, -0.09, 0.075), Vector3(0.07, 0.078, 0.088), glove, Vector3(deg_to_rad(10), 0, 0))
	_add_cylinder_mesh(pistol, Vector3(0.055, -0.165, 0.2), 0.038, 0.26, glove, Vector3(deg_to_rad(70), 0, deg_to_rad(-20)))
	_add_box_mesh(pistol, Vector3(-0.006, -0.07, 0.045), Vector3(0.032, 0.08, 0.075), glove, Vector3(deg_to_rad(16), 0, 0))
	var pistol_muzzle := Marker3D.new()
	pistol_muzzle.name = "Muzzle"
	pistol_muzzle.position = Vector3(0, 0.018, -0.17)
	pistol.add_child(pistol_muzzle)
	_weapon_models.append(pistol)
	_muzzles.append(pistol_muzzle)

	# Muzzle flash rig (repositioned at the active muzzle every shot).
	_flash_pivot = Node3D.new()
	_flash_pivot.name = "MuzzleFlash"
	camera.add_child(_flash_pivot)
	_flash_mesh = MeshInstance3D.new()
	var flash_sphere := SphereMesh.new()
	flash_sphere.radius = 0.055
	flash_sphere.height = 0.11
	flash_sphere.radial_segments = 8
	flash_sphere.rings = 4
	var flash_mat := StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.albedo_color = Color(1.0, 0.55, 0.12)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(1.0, 0.48, 0.08)
	flash_mat.emission_energy_multiplier = 6.0
	flash_sphere.material = flash_mat
	_flash_mesh.mesh = flash_sphere
	_flash_mesh.material_override = flash_mat
	_flash_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash_mesh.visible = false
	_flash_pivot.add_child(_flash_mesh)
	_flash_light = OmniLight3D.new()
	_flash_light.light_color = Color(1.0, 0.56, 0.18)
	_flash_light.light_energy = 0.0
	_flash_light.omni_range = 5.0
	_flash_light.shadow_enabled = false
	_flash_light.visible = false
	_flash_pivot.add_child(_flash_light)

	# Soft view-model lights so the weapon and arms stay readable in dark areas.
	var view_light := OmniLight3D.new()
	view_light.name = "ViewModelLight"
	view_light.light_color = Color(1.0, 0.95, 0.88)
	view_light.light_energy = 1.6
	view_light.omni_range = 2.4
	view_light.omni_attenuation = 1.2
	view_light.shadow_enabled = false
	view_light.position = Vector3(0.02, 0.24, -0.62)
	camera.add_child(view_light)

	var view_fill := OmniLight3D.new()
	view_fill.name = "ViewModelFill"
	view_fill.light_color = Color(0.62, 0.72, 0.9)
	view_fill.light_energy = 0.45
	view_fill.omni_range = 1.8
	view_fill.omni_attenuation = 1.4
	view_fill.shadow_enabled = false
	view_fill.position = Vector3(-0.08, -0.16, -0.5)
	camera.add_child(view_fill)


func _add_box_mesh(parent: Node3D, pos: Vector3, size: Vector3, material: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	mesh_instance.material_override = material
	mesh_instance.position = pos
	mesh_instance.rotation = rot
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh_instance)
	return mesh_instance


func _add_cylinder_mesh(parent: Node3D, pos: Vector3, radius: float, height: float, material: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	cylinder.radial_segments = 10
	mesh_instance.mesh = cylinder
	mesh_instance.material_override = material
	mesh_instance.position = pos
	mesh_instance.rotation = rot
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh_instance)
	return mesh_instance
