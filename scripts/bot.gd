extends CharacterBody3D
## Offline arena bot. Fully procedural body, simple steering AI with
## line-of-sight, burst fire, headshot hit detection and timed respawn.

signal died(bot: Node, headshot: bool, killer: Node)

const MAX_HEALTH := 100.0
const GRAVITY := 20.0
const PATROL_SPEED := 2.7
const CHASE_SPEED := 4.4
const ATTACK_SPEED := 2.4
const SIGHT_RANGE := 58.0
const ATTACK_RANGE := 42.0
const LOSE_RANGE := 70.0
const FIRE_INTERVAL := 0.135
const HEAD_HEIGHT := 1.63
const HEAD_RADIUS := 0.36
const RESPAWN_DELAY := 4.5

var game: Node = null
var bot_name := "BOT"
var alive := true
var health := MAX_HEALTH
var difficulty := 1.0

var _state := "patrol"
var _target: Node3D = null
var _patrol_point := Vector3.ZERO
var _think_timer := 0.0
var _fire_cooldown := 0.0
var _burst_left := 0
var _reaction := 0.0
var _has_seen := false
var _stuck_check := 0.0
var _last_pos := Vector3.ZERO
var _strafe_dir := 1.0
var _strafe_timer := 0.0
var _avoid_timer := 0.0
var _avoid_dir := Vector3.ZERO
var _respawn_timer := 0.0
var _death_time := 0.0
var _facing := 0.0
var _walk_cycle := 0.0
var _step_distance := 0.0
var _hit_flash := 0.0
var _flash_time := 0.0
var _move_amount := 0.0

var _collision: CollisionShape3D
var _visual: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _muzzle: Marker3D
var _flash_light: OmniLight3D
var _materials: Array[StandardMaterial3D] = []
var _base_colors: Array[Color] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("bots")
	collision_layer = 2
	collision_mask = 1 | 4
	floor_max_angle = deg_to_rad(50.0)
	_rng.randomize()
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	_build_body()
	_build_collision()
	_last_pos = global_position
	_patrol_point = global_position


func setup(game_ref: Node, spawn_position: Vector3, index: int, diff: float = 1.0) -> void:
	game = game_ref
	difficulty = clampf(diff, 0.6, 1.8)
	bot_name = "BOT-%02d" % (index + 1)
	global_position = spawn_position
	reset_physics_interpolation()
	_last_pos = spawn_position
	_patrol_point = spawn_position
	alive = true
	health = MAX_HEALTH
	_visual.rotation = Vector3.ZERO
	_visual.position = Vector3.ZERO
	_visual.visible = true
	_collision.set_deferred("disabled", false)
	_state = "patrol"
	_has_seen = false
	_hit_flash = 0.0
	_flash_time = 0.0
	_move_amount = 0.0
	_strafe_dir = 1.0
	_strafe_timer = 0.0
	_avoid_timer = 0.0


# ---------------------------------------------------------------------------
# Public combat API
# ---------------------------------------------------------------------------
func apply_damage(amount: float, source: Node = null, headshot: bool = false) -> void:
	if not alive:
		return
	health -= amount
	_hit_flash = 1.0
	if health <= 0.0:
		health = 0.0
		_die(source, headshot)
	else:
		AudioFactory.play_3d("hurt", global_position + Vector3.UP * 1.3, -9.0, _rng.randf_range(0.95, 1.1))
		# Being shot makes bots turn and fight back.
		if source != null and _target == null:
			_target = source as Node3D
		_has_seen = true


func is_headshot(hit_position: Vector3) -> bool:
	var head_pos := _visual.global_position + Vector3(0, 1.63, 0)
	return hit_position.distance_to(head_pos) <= HEAD_RADIUS


func get_aim_point() -> Vector3:
	var aim_height := 1.42 if _rng.randf() < 0.65 else 1.64
	return _visual.global_position + Vector3(0, aim_height, 0)


func get_health_ratio() -> float:
	return clampf(health / MAX_HEALTH, 0.0, 1.0)


func _die(killer: Node, headshot: bool) -> void:
	if not alive:
		return
	alive = false
	velocity = Vector3.ZERO
	_death_time = 0.0
	_respawn_timer = RESPAWN_DELAY
	_burst_left = 0
	_fire_cooldown = 1.0
	_flash_light.visible = false
	_collision.set_deferred("disabled", true)
	AudioFactory.play_3d("death", global_position + Vector3.UP * 1.0, -5.0, _rng.randf_range(0.9, 1.05))
	var effects = _get_effects()
	if effects != null:
		effects.spawn_impact(global_position + Vector3.UP * 1.25, Vector3.UP, true)
		effects.spawn_respawn_pulse(global_position + Vector3.UP * 1.0, Color(1.0, 0.25, 0.15))
	died.emit(self, headshot, killer)


# ---------------------------------------------------------------------------
# Simulation
# ---------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	if not alive:
		_update_dead(delta)
		return

	_think_timer -= delta
	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	_reaction = maxf(0.0, _reaction - delta)
	_strafe_timer -= delta
	_avoid_timer -= delta
	_stuck_check += delta

	if _think_timer <= 0.0:
		_think()
		_think_timer = _rng.randf_range(0.16, 0.26)

	if _target == null:
		_target = _find_player()

	var desired := _compute_desired_direction()
	if _avoid_timer > 0.0:
		desired = _avoid_dir
	else:
		desired = _avoid_walls(desired)

	var speed := PATROL_SPEED
	match _state:
		"chase":
			speed = CHASE_SPEED
		"attack":
			speed = ATTACK_SPEED
		_:
			speed = PATROL_SPEED

	var planar_target := Vector2(desired.x, desired.z).normalized() * speed * clampf(desired.length(), 0.0, 1.0)
	velocity.x = move_toward(velocity.x, planar_target.x, 18.0 * delta)
	velocity.z = move_toward(velocity.z, planar_target.y, 18.0 * delta)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	var before := global_position
	move_and_slide()
	var moved := global_position.distance_to(before)
	_move_amount = lerpf(_move_amount, moved / maxf(delta, 0.001), 0.2)

	if _stuck_check >= 0.55:
		_stuck_check = 0.0
		var want_to_move := desired.length() > 0.25
		if want_to_move and moved < 0.06:
			_avoid_dir = desired.rotated(Vector3.UP, PI * 0.5 * _rng.randf_range(0.6, 1.4)).normalized()
			_avoid_timer = _rng.randf_range(0.6, 1.1)
			_strafe_dir *= -1.0

	_update_facing(desired, delta)
	_update_animation(delta)
	_update_flash(delta)

	if _state == "attack":
		_update_attack(delta)


func _think() -> void:
	var player := _find_player()
	if player == null or not bool(player.alive):
		_target = null
		_state = "patrol"
		if global_position.distance_to(_patrol_point) < 2.2:
			_choose_patrol_point()
		return

	_target = player
	var to_player := player.global_position - global_position
	var dist := to_player.length()
	var see := dist < SIGHT_RANGE and _has_line_of_sight(player.global_position + Vector3.UP * 1.45)

	if see:
		if not _has_seen:
			_has_seen = true
			_reaction = _rng.randf_range(0.22, 0.45) / difficulty
			# First contact: alert nearby bots (simple shared awareness).
			for other in get_tree().get_nodes_in_group("bots"):
				if other != self and is_instance_valid(other) and other.global_position.distance_to(global_position) < 16.0:
					other.alert_towards(global_position)
		if dist <= ATTACK_RANGE and _reaction <= 0.0:
			_state = "attack"
		else:
			_state = "chase"
	else:
		if _state == "attack" or _state == "chase":
			if dist > LOSE_RANGE:
				_state = "patrol"
				_has_seen = false
				_choose_patrol_point()
			elif dist > ATTACK_RANGE * 1.15:
				_state = "chase"
		elif _state == "patrol":
			if global_position.distance_to(_patrol_point) < 2.2:
				_choose_patrol_point()


func alert_towards(source_position: Vector3) -> void:
	if not alive:
		return
	if _state == "patrol":
		_state = "chase"
		_has_seen = true
		_reaction = maxf(_reaction, 0.25)
		_patrol_point = source_position


func _choose_patrol_point() -> void:
	if game != null and game.has_method("get_patrol_point"):
		_patrol_point = game.get_patrol_point()
	else:
		_patrol_point = global_position + Vector3(_rng.randf_range(-20, 20), 0, _rng.randf_range(-20, 20))


func _compute_desired_direction() -> Vector3:
	if _target == null or not is_instance_valid(_target):
		var to_point := _patrol_point - global_position
		to_point.y = 0.0
		return to_point.normalized() if to_point.length() > 1.0 else Vector3.ZERO

	var to_target := _target.global_position - global_position
	to_target.y = 0.0
	var dist := to_target.length()
	var dir := to_target.normalized()

	match _state:
		"patrol":
			var to_point := _patrol_point - global_position
			to_point.y = 0.0
			return to_point.normalized() if to_point.length() > 1.0 else Vector3.ZERO
		"chase":
			return dir
		"attack":
			if dist > 24.0:
				return dir
			if dist < 7.0:
				return -dir
			if _strafe_timer <= 0.0:
				_strafe_timer = _rng.randf_range(0.7, 1.7)
				_strafe_dir = 1.0 if _rng.randf() < 0.5 else -1.0
			var side := Vector3(-dir.z, 0.0, dir.x) * _strafe_dir
			return side * 0.85
	return Vector3.ZERO


func _avoid_walls(desired: Vector3) -> Vector3:
	if desired.length_squared() < 0.01:
		return desired
	var from := global_position + Vector3.UP * 0.95
	var dir := desired.normalized()
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 1.5, 1, [get_rid()])
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return desired
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	normal.y = 0.0
	if normal.length_squared() < 0.01:
		return desired
	var slide := dir.slide(normal.normalized()).normalized()
	if slide.length_squared() < 0.01:
		slide = dir.rotated(Vector3.UP, PI * 0.5 * _strafe_dir)
	return slide


func _update_facing(desired: Vector3, delta: float) -> void:
	var look_dir := desired
	if _target != null and is_instance_valid(_target):
		if _state == "attack" or _state == "chase":
			look_dir = _target.global_position - global_position
			look_dir.y = 0.0
	if look_dir.length_squared() > 0.01:
		var target_yaw := atan2(-look_dir.x, -look_dir.z)
		_facing = lerp_angle(_facing, target_yaw, clampf(delta * 7.0, 0.0, 1.0))
	rotation.y = _facing


func _update_animation(delta: float) -> void:
	var planar := Vector2(velocity.x, velocity.z).length()
	var amount := clampf(planar / CHASE_SPEED, 0.0, 1.0)
	_walk_cycle += delta * (2.0 + planar * 1.8)
	var swing := sin(_walk_cycle) * 0.55 * amount
	_leg_l.rotation.x = swing
	_leg_r.rotation.x = -swing
	_visual.position.y = absf(sin(_walk_cycle)) * 0.03 * amount
	if planar > 0.5:
		_step_distance += planar * delta
		if _step_distance > 3.0:
			_step_distance = 0.0
			AudioFactory.play_3d("footstep", global_position + Vector3.DOWN * 0.7, -18.0, _rng.randf_range(0.95, 1.1))
	_hit_flash = maxf(0.0, _hit_flash - delta * 5.0)
	for i in _materials.size():
		var mat := _materials[i]
		if _hit_flash > 0.01:
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.15, 0.1)
			mat.emission_energy_multiplier = _hit_flash * 1.6
		elif mat.emission_enabled:
			mat.emission_enabled = false


func _update_attack(delta: float) -> void:
	if _target == null or not is_instance_valid(_target) or not bool(_target.alive):
		return
	if not _has_line_of_sight(_target.global_position + Vector3.UP * 1.45):
		return
	if _fire_cooldown > 0.0 or _reaction > 0.0:
		return

	if _burst_left <= 0:
		_burst_left = _rng.randi_range(3, 6)
		_fire_cooldown = _rng.randf_range(0.75, 1.35) / difficulty
		return

	_burst_left -= 1
	_fire_cooldown = FIRE_INTERVAL
	_shoot()


func _shoot() -> void:
	var origin := _muzzle.global_position
	var target_pos: Vector3 = _target.global_position + Vector3.UP * (1.45 if _rng.randf() < 0.55 else 1.1)
	var to_target := target_pos - origin
	var dist := to_target.length()
	var dir := to_target.normalized()
	var spread_deg := clampf(1.4 + dist * 0.075, 1.4, 5.5) / difficulty
	var spread := deg_to_rad(spread_deg)
	var angle := _rng.randf() * TAU
	var radius := sqrt(_rng.randf()) * tan(spread)
	var right := dir.cross(Vector3.UP)
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	right = right.normalized()
	var up := right.cross(dir).normalized()
	dir = (dir + right * cos(angle) * radius + up * sin(angle) * radius).normalized()

	var range_value := 90.0
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * range_value, 1 | 4, [get_rid()])
	query.collide_with_areas = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var end_point := origin + dir * range_value
	var hit_player := false
	if not hit.is_empty():
		end_point = hit["position"]
		var collider = hit["collider"]
		if collider != null and collider == _target and collider.has_method("take_damage"):
			hit_player = true
			var damage_value := _rng.randf_range(7.0, 11.5) * difficulty
			collider.take_damage(damage_value, origin)

	var effects = _get_effects()
	if effects != null:
		effects.spawn_tracer(origin, end_point, Color(1.0, 0.55, 0.25), 0.011)
		if not hit.is_empty():
			effects.spawn_impact(hit["position"], hit.get("normal", Vector3.UP), hit_player)
	_flash_time = 0.05
	_flash_light.visible = true
	_flash_light.light_energy = 2.2
	AudioFactory.play_3d("bot_rifle", origin, -9.0, _rng.randf_range(0.96, 1.05))


func _update_flash(delta: float) -> void:
	if _flash_time > 0.0:
		_flash_time -= delta
		_flash_light.light_energy = maxf(0.0, 2.0 * (_flash_time / 0.05))
		if _flash_time <= 0.0:
			_flash_light.visible = false


func _update_dead(delta: float) -> void:
	_death_time += delta
	_respawn_timer -= delta
	var fall := clampf(_death_time / 0.42, 0.0, 1.0)
	_visual.rotation.x = -PI * 0.5 * ease(fall, 0.35)
	if _death_time > 1.6:
		_visual.position.y = -clampf((_death_time - 1.6) * 1.4, 0.0, 1.6)
	if _respawn_timer <= 0.0:
		_respawn()


func _respawn() -> void:
	var spawn := global_position
	if game != null and game.has_method("get_bot_spawn_position"):
		spawn = game.get_bot_spawn_position(self)
	global_position = spawn
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	health = MAX_HEALTH
	alive = true
	_death_time = 0.0
	_visual.rotation = Vector3.ZERO
	_visual.position = Vector3.ZERO
	_visual.visible = true
	_collision.set_deferred("disabled", false)
	_state = "patrol"
	_has_seen = false
	_fire_cooldown = 0.8
	_reaction = 0.0
	_hit_flash = 0.0
	_burst_left = 0
	_last_pos = spawn
	_choose_patrol_point()
	var effects = _get_effects()
	if effects != null:
		effects.spawn_respawn_pulse(global_position + Vector3.UP * 1.0, Color(0.2, 0.7, 1.0))


func _find_player() -> Node3D:
	var players := get_tree().get_nodes_in_group("player")
	if players.is_empty():
		return null
	return players[0] as Node3D


func _has_line_of_sight(target_pos: Vector3) -> bool:
	var from := global_position + Vector3.UP * 1.5
	var query := PhysicsRayQueryParameters3D.create(from, target_pos, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty()


func _get_effects():
	if game != null and game.has_method("get_effects"):
		return game.get_effects()
	return null


# ---------------------------------------------------------------------------
# Procedural body
# ---------------------------------------------------------------------------
func _build_body() -> void:
	var armor_color := Color(0.18, 0.23, 0.26).lerp(Color(0.32, 0.18, 0.12), _rng.randf() * 0.7)
	var cloth_color := Color(0.09, 0.11, 0.1).lerp(Color(0.24, 0.22, 0.15), _rng.randf() * 0.6)
	var accent_color := Color(1.0, 0.35, 0.1) if _rng.randf() < 0.35 else Color(0.15, 0.75, 0.55)

	var armor := _make_material(armor_color, 0.35, 0.55, accent_color)
	var cloth := _make_material(cloth_color, 0.0, 0.9, accent_color)
	var gunmetal := _make_material(Color(0.06, 0.065, 0.07), 0.85, 0.3, accent_color)
	var skin_mat := _make_material(Color(0.46, 0.31, 0.23), 0.0, 0.78, accent_color)

	# Torso.
	var torso := MeshInstance3D.new()
	var torso_mesh := CapsuleMesh.new()
	torso_mesh.radius = 0.26
	torso_mesh.height = 0.95
	torso_mesh.radial_segments = 12
	torso_mesh.rings = 4
	torso.mesh = torso_mesh
	torso.position = Vector3(0, 1.16, 0)
	torso.scale = Vector3(1.18, 1.0, 0.8)
	torso.material_override = armor
	torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_visual.add_child(torso)

	# Vest plate with emissive stripe so the bot is readable on mobile.
	var vest := MeshInstance3D.new()
	var vest_mesh := BoxMesh.new()
	vest_mesh.size = Vector3(0.46, 0.48, 0.3)
	vest.mesh = vest_mesh
	vest.position = Vector3(0, 1.25, 0.02)
	vest.material_override = armor
	_visual.add_child(vest)

	var stripe := MeshInstance3D.new()
	var stripe_mesh := BoxMesh.new()
	stripe_mesh.size = Vector3(0.34, 0.05, 0.02)
	stripe.mesh = stripe_mesh
	stripe.position = Vector3(0, 1.33, 0.18)
	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = accent_color
	stripe_mat.emission_enabled = true
	stripe_mat.emission = accent_color
	stripe_mat.emission_energy_multiplier = 2.4
	stripe.material_override = stripe_mat
	_visual.add_child(stripe)

	# Head + helmet.
	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.185
	head_mesh.height = 0.37
	head_mesh.radial_segments = 12
	head_mesh.rings = 6
	head.mesh = head_mesh
	head.position = Vector3(0, 1.62, 0)
	head.material_override = skin_mat
	_visual.add_child(head)

	var helmet := MeshInstance3D.new()
	var helmet_mesh := SphereMesh.new()
	helmet_mesh.radius = 0.205
	helmet_mesh.height = 0.3
	helmet_mesh.radial_segments = 12
	helmet_mesh.rings = 6
	helmet_mesh.is_hemisphere = true
	helmet.mesh = helmet_mesh
	helmet.position = Vector3(0, 1.66, 0)
	helmet.material_override = armor
	_visual.add_child(helmet)

	var visor := MeshInstance3D.new()
	var visor_mesh := BoxMesh.new()
	visor_mesh.size = Vector3(0.26, 0.055, 0.06)
	visor.mesh = visor_mesh
	visor.position = Vector3(0, 1.63, -0.165)
	var visor_mat := StandardMaterial3D.new()
	visor_mat.albedo_color = accent_color
	visor_mat.emission_enabled = true
	visor_mat.emission = accent_color
	visor_mat.emission_energy_multiplier = 3.0
	visor.material_override = visor_mat
	_visual.add_child(visor)

	# Hip / legs pivots so they can swing while walking.
	_leg_l = Node3D.new()
	_leg_l.position = Vector3(-0.14, 0.84, 0)
	_visual.add_child(_leg_l)
	_leg_r = Node3D.new()
	_leg_r.position = Vector3(0.14, 0.84, 0)
	_visual.add_child(_leg_r)
	for leg in [_leg_l, _leg_r]:
		var leg_mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.19, 0.8, 0.22)
		leg_mesh.mesh = box
		leg_mesh.position = Vector3(0, -0.4, 0)
		leg_mesh.material_override = cloth
		leg.add_child(leg_mesh)
		var boot := MeshInstance3D.new()
		var boot_mesh := BoxMesh.new()
		boot_mesh.size = Vector3(0.21, 0.14, 0.32)
		boot.mesh = boot_mesh
		boot.position = Vector3(0, -0.76, -0.05)
		boot.material_override = gunmetal
		leg.add_child(boot)

	# Arms holding the rifle.
	var arm_l := MeshInstance3D.new()
	var arm_l_mesh := BoxMesh.new()
	arm_l_mesh.size = Vector3(0.13, 0.13, 0.5)
	arm_l.mesh = arm_l_mesh
	arm_l.position = Vector3(-0.28, 1.32, -0.22)
	arm_l.rotation = Vector3(deg_to_rad(72), 0, deg_to_rad(-12))
	arm_l.material_override = armor
	_visual.add_child(arm_l)

	var arm_r := MeshInstance3D.new()
	var arm_r_mesh := BoxMesh.new()
	arm_r_mesh.size = Vector3(0.13, 0.13, 0.42)
	arm_r.mesh = arm_r_mesh
	arm_r.position = Vector3(0.28, 1.2, -0.18)
	arm_r.rotation = Vector3(deg_to_rad(62), 0, deg_to_rad(14))
	arm_r.material_override = armor
	_visual.add_child(arm_r)

	var rifle := MeshInstance3D.new()
	var rifle_mesh := BoxMesh.new()
	rifle_mesh.size = Vector3(0.09, 0.11, 0.62)
	rifle.mesh = rifle_mesh
	rifle.position = Vector3(0.14, 1.16, -0.46)
	rifle.material_override = gunmetal
	_visual.add_child(rifle)

	var mag := MeshInstance3D.new()
	var mag_mesh := BoxMesh.new()
	mag_mesh.size = Vector3(0.06, 0.18, 0.1)
	mag.mesh = mag_mesh
	mag.position = Vector3(0.14, 1.02, -0.4)
	mag.rotation.x = deg_to_rad(-12)
	mag.material_override = gunmetal
	_visual.add_child(mag)

	_muzzle = Marker3D.new()
	_muzzle.position = Vector3(0.14, 1.17, -0.8)
	_visual.add_child(_muzzle)

	_flash_light = OmniLight3D.new()
	_flash_light.position = Vector3(0.14, 1.17, -0.86)
	_flash_light.light_color = Color(1.0, 0.6, 0.25)
	_flash_light.light_energy = 0.0
	_flash_light.omni_range = 6.0
	_flash_light.shadow_enabled = false
	_flash_light.visible = false
	_visual.add_child(_flash_light)


func _make_material(color: Color, metallic: float, roughness: float, accent: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	mat.metallic_specular = 0.45
	_materials.append(mat)
	_base_colors.append(accent)
	return mat


func _build_collision() -> void:
	_collision = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = 1.8
	_collision.shape = capsule
	_collision.position = Vector3(0, 0.9, 0)
	add_child(_collision)
