extends Node3D
## Procedural tactical arena. No external art assets: PBR materials are
## generated from FastNoiseLite at startup, geometry from primitive meshes.

@export var arena_size: float = 80.0
@export var wall_height: float = 11.0

var player_spawns: Array[Vector3] = [
	Vector3(0, 1.05, 34),
	Vector3(-30, 1.05, 30),
	Vector3(30, 1.05, 29),
	Vector3(0, 1.05, -34),
]

var bot_spawns: Array[Vector3] = [
	Vector3(-32, 1.05, -31),
	Vector3(31, 1.05, -30),
	Vector3(-33, 1.05, 9),
	Vector3(33, 1.05, 12),
	Vector3(0, 1.05, -30),
	Vector3(-20, 1.05, 16),
	Vector3(20, 1.05, 18),
	Vector3(26, 1.05, -23),
	Vector3(-24, 1.05, -19),
	Vector3(8, 1.05, 24),
]

var patrol_points: Array[Vector3] = [
	Vector3(-22, 0.0, 2), Vector3(-10, 0.0, 16), Vector3(4, 0.0, 20),
	Vector3(18, 0.0, 12), Vector3(28, 0.0, 2), Vector3(24, 0.0, -14),
	Vector3(12, 0.0, -26), Vector3(-4, 0.0, -24), Vector3(-18, 0.0, -30),
	Vector3(-30, 0.0, -18), Vector3(-33, 0.0, 20), Vector3(-16, 0.0, 28),
	Vector3(2, 0.0, 10), Vector3(10, 0.0, -6), Vector3(-24, 0.0, -6),
	Vector3(30, 0.0, 26), Vector3(-2, 0.0, -16), Vector3(16, 0.0, 30),
]

var concrete: StandardMaterial3D
var concrete_dark: StandardMaterial3D
var metal: StandardMaterial3D
var crate_metal: StandardMaterial3D
var wood: StandardMaterial3D
var barrel_red: StandardMaterial3D
var accent: StandardMaterial3D
var glass_dark: StandardMaterial3D

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 20260517
	_build_materials()
	_build_arena()
	_build_central_compound()
	_build_warehouse()
	_build_workshop()
	_build_cover()
	_build_lighting_and_details()


func get_random_patrol_point() -> Vector3:
	return patrol_points[_rng.randi_range(0, patrol_points.size() - 1)]


func get_player_spawn(index: int) -> Vector3:
	return player_spawns[index % player_spawns.size()]


func get_random_bot_spawn() -> Vector3:
	return bot_spawns[_rng.randi_range(0, bot_spawns.size() - 1)]


# ---------------------------------------------------------------------------
# Materials
# ---------------------------------------------------------------------------
func _build_materials() -> void:
	concrete = _make_pbr(
		Color(0.45, 0.44, 0.4), 0.02, 0.88, 101, Vector3(0.4, 0.4, 0.4), 0.55
	)
	concrete_dark = _make_pbr(
		Color(0.29, 0.31, 0.3), 0.05, 0.82, 202, Vector3(0.5, 0.5, 0.5), 0.45
	)
	metal = _make_pbr(
		Color(0.32, 0.37, 0.41), 0.72, 0.38, 303, Vector3(0.7, 0.7, 0.7), 0.3
	)
	crate_metal = _make_pbr(
		Color(0.42, 0.33, 0.2), 0.5, 0.52, 404, Vector3(0.9, 0.9, 0.9), 0.4
	)
	wood = _make_pbr(
		Color(0.4, 0.27, 0.15), 0.0, 0.82, 505, Vector3(1.1, 1.1, 1.1), 0.5
	)
	barrel_red = _make_pbr(
		Color(0.52, 0.14, 0.07), 0.55, 0.45, 606, Vector3(1.2, 1.2, 1.2), 0.3
	)

	accent = StandardMaterial3D.new()
	accent.albedo_color = Color(0.05, 0.2, 0.18)
	accent.roughness = 0.35
	accent.metallic = 0.4
	accent.emission_enabled = true
	accent.emission = Color(0.15, 1.0, 0.72)
	accent.emission_energy_multiplier = 2.6

	glass_dark = StandardMaterial3D.new()
	glass_dark.albedo_color = Color(0.03, 0.08, 0.09, 0.55)
	glass_dark.metallic = 0.5
	glass_dark.roughness = 0.08
	glass_dark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


func _make_pbr(
	base_color: Color,
	metallic_value: float,
	roughness_value: float,
	noise_seed: int,
	uv_scale: Vector3,
	normal_strength: float
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = base_color
	mat.metallic = metallic_value
	mat.roughness = roughness_value
	mat.metallic_specular = 0.5
	mat.albedo_texture = _make_noise_texture(noise_seed, false)
	mat.normal_enabled = true
	mat.normal_texture = _make_noise_texture(noise_seed + 77, true)
	mat.normal_scale = normal_strength * 0.55
	mat.uv1_triplanar = true
	mat.uv1_triplanar_sharpness = 1.0
	mat.uv1_scale = uv_scale
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


func _make_noise_texture(seed_value: int, as_normal: bool) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.018 if not as_normal else 0.055
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.5
	noise.fractal_lacunarity = 2.0
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.as_normal_map = as_normal
	tex.bump_strength = 2.0
	tex.normalize = true
	tex.noise = noise
	if not as_normal:
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.8, 0.8, 0.8))
		ramp.set_color(1, Color(1.0, 1.0, 1.0))
		tex.color_ramp = ramp
	return tex


# ---------------------------------------------------------------------------
# Geometry helpers
# ---------------------------------------------------------------------------
func _add_box(
	pos: Vector3,
	size: Vector3,
	material: Material,
	rotation_euler: Vector3 = Vector3.ZERO,
	collision: bool = true,
	parent: Node3D = null
) -> Node3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation = rotation_euler
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_to_group("world")

	var mesh_instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	mesh_instance.material_override = material
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body.add_child(mesh_instance)

	if collision:
		var shape := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = size
		shape.shape = box_shape
		body.add_child(shape)

	if parent == null:
		add_child(body)
	else:
		parent.add_child(body)
	return body


func _add_cylinder(
	pos: Vector3,
	radius: float,
	height: float,
	material: Material,
	collision: bool = true
) -> Node3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_to_group("world")

	var mesh_instance := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	cylinder.radial_segments = 16
	mesh_instance.mesh = cylinder
	mesh_instance.material_override = material
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body.add_child(mesh_instance)

	if collision:
		var shape := CollisionShape3D.new()
		var cylinder_shape := CylinderShape3D.new()
		cylinder_shape.radius = radius
		cylinder_shape.height = height
		shape.shape = cylinder_shape
		body.add_child(shape)

	add_child(body)
	return body


func _add_marker_ring(pos: Vector3, color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0
	var mesh_instance := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.68
	torus.outer_radius = 0.78
	torus.rings = 24
	torus.ring_segments = 8
	mesh_instance.mesh = torus
	mesh_instance.material_override = mat
	mesh_instance.position = pos + Vector3(0, -0.92, 0)
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_instance)


func _add_light(pos: Vector3, color: Color, energy: float, range_value: float) -> void:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_value
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	add_child(light)


# ---------------------------------------------------------------------------
# Arena
# ---------------------------------------------------------------------------
func _build_arena() -> void:
	var half := arena_size * 0.5
	_add_box(Vector3(0, -0.5, 0), Vector3(arena_size, 1.0, arena_size), concrete)
	# Perimeter.
	_add_box(Vector3(0, wall_height * 0.5, -half), Vector3(arena_size, wall_height, 1.6), concrete_dark)
	_add_box(Vector3(0, wall_height * 0.5, half), Vector3(arena_size, wall_height, 1.6), concrete_dark)
	_add_box(Vector3(-half, wall_height * 0.5, 0), Vector3(1.6, wall_height, arena_size), concrete_dark)
	_add_box(Vector3(half, wall_height * 0.5, 0), Vector3(1.6, wall_height, arena_size), concrete_dark)
	# Top trim.
	_add_box(Vector3(0, wall_height - 0.3, -half + 0.1), Vector3(arena_size, 0.35, 2.0), metal, Vector3.ZERO, false)
	_add_box(Vector3(0, wall_height - 0.3, half - 0.1), Vector3(arena_size, 0.35, 2.0), metal, Vector3.ZERO, false)
	# Floor lane stripes.
	for i in 5:
		var z := -28.0 + float(i) * 14.0
		_add_box(Vector3(0, 0.011, z), Vector3(22.0, 0.02, 0.18), accent, Vector3.ZERO, false)
	for spawn in player_spawns:
		_add_marker_ring(spawn, Color(0.12, 0.85, 0.62, 0.65))


func _build_central_compound() -> void:
	# 22 x 16 blockhouse with a walkable roof and two entrances.
	var wall_h := 5.2
	var t := 0.5
	# North wall (full).
	_add_box(Vector3(-3, wall_h * 0.5, -10), Vector3(22, wall_h, t), concrete)
	# South wall with a ramp landing gap on the left half and a doorway.
	_add_box(Vector3(-10.5, wall_h * 0.5, 6), Vector3(7, wall_h, t), concrete)
	_add_box(Vector3(2.5, wall_h * 0.5, 6), Vector3(11, wall_h, t), concrete)
	# West wall.
	_add_box(Vector3(-14, wall_h * 0.5, -2), Vector3(t, wall_h, 16), concrete)
	# East wall with a wide doorway.
	_add_box(Vector3(8, wall_h * 0.5, -7.4), Vector3(t, wall_h, 5.2), concrete)
	_add_box(Vector3(8, wall_h * 0.5, 3.0), Vector3(t, wall_h, 6.0), concrete)
	# Roof slab.
	_add_box(Vector3(-3, wall_h + 0.2, -2), Vector3(22.4, 0.4, 16.4), concrete_dark)
	# Parapet.
	_add_box(Vector3(-3, wall_h + 0.85, -9.8), Vector3(22.4, 0.9, 0.4), concrete)
	_add_box(Vector3(-3, wall_h + 0.85, 5.8), Vector3(22.4, 0.9, 0.4), concrete)
	_add_box(Vector3(-13.8, wall_h + 0.85, -2), Vector3(0.4, 0.9, 16.4), concrete)
	_add_box(Vector3(7.8, wall_h + 0.85, -2), Vector3(0.4, 0.9, 16.4), concrete)
	# Ramp to the roof, 6 m wide, ~22 degrees.
	_add_box(
		Vector3(-3, 2.65, 13.1),
		Vector3(6.0, 0.4, 15.2),
		concrete_dark,
		Vector3(deg_to_rad(21.5), 0, 0)
	)
	# Ramp guard rails (visual only).
	_add_box(Vector3(-6.2, 3.9, 13.1), Vector3(0.25, 0.7, 14.0), metal, Vector3(deg_to_rad(21.5), 0, 0), false)
	_add_box(Vector3(0.2, 3.9, 13.1), Vector3(0.25, 0.7, 14.0), metal, Vector3(deg_to_rad(21.5), 0, 0), false)
	# Interior crates and columns.
	_add_box(Vector3(-9, 1.1, -3), Vector3(2.2, 2.2, 2.2), crate_metal)
	_add_box(Vector3(-9, 3.3, -3), Vector3(1.4, 1.6, 1.6), crate_metal, Vector3(0, 0.3, 0))
	_add_box(Vector3(3.7, 1.0, -5.5), Vector3(1.8, 2.0, 1.8), wood)
	_add_box(Vector3(3.7, 2.9, -5.5), Vector3(1.2, 1.6, 1.4), crate_metal, Vector3(0, 0.15, 0))
	_add_box(Vector3(-1, 2.6, 0.2), Vector3(1.0, 5.2, 1.0), concrete)
	# Roof cover.
	_add_box(Vector3(-8, 6.0, -2), Vector3(2.0, 1.2, 3.2), crate_metal)
	_add_box(Vector3(3, 6.0, -3), Vector3(3.2, 1.2, 2.0), metal)
	# Interior lights.
	_add_light(Vector3(-3, 4.3, -2), Color(0.35, 0.8, 1.0), 2.2, 13.0)
	_add_light(Vector3(-10, 3.0, -8), Color(1.0, 0.55, 0.22), 1.4, 9.0)
	# Door frame accents.
	_add_box(Vector3(8, 3.0, -0.8), Vector3(0.12, 4.5, 0.12), accent, Vector3.ZERO, false)
	_add_box(Vector3(8, 3.0, -0.8), Vector3(0.12, 0.12, 4.2), accent, Vector3.ZERO, false)


func _build_warehouse() -> void:
	# Open-roof warehouse on the east side.
	var h := 6.0
	_add_box(Vector3(24, h * 0.5, -26), Vector3(18, h, 0.6), concrete)
	_add_box(Vector3(15.3, h * 0.5, -19), Vector3(0.6, h, 14.6), concrete)
	_add_box(Vector3(32.7, h * 0.5, -19), Vector3(0.6, h, 14.6), concrete)
	# Partial south wall with entrance.
	_add_box(Vector3(18.5, h * 0.5, -12), Vector3(6.4, h, 0.6), concrete)
	_add_box(Vector3(30.0, h * 0.5, -12), Vector3(5.4, h, 0.6), concrete)
	# Roof beams.
	for i in 4:
		_add_box(Vector3(17 + i * 4.5, 6.2, -19), Vector3(0.4, 0.4, 14.2), metal, Vector3.ZERO, false)
	# Interior cover.
	_add_box(Vector3(21, 1.1, -22), Vector3(3.0, 2.2, 2.0), crate_metal)
	_add_box(Vector3(21, 3.2, -22), Vector3(1.8, 2.0, 1.6), wood, Vector3(0, 0.2, 0))
	_add_box(Vector3(27.5, 1.0, -19), Vector3(2.0, 2.0, 4.0), metal)
	_add_box(Vector3(29.5, 0.7, -24.5), Vector3(2.6, 1.4, 1.6), wood)
	_add_cylinder(Vector3(18, 0.7, -16), 0.55, 1.4, barrel_red)
	_add_cylinder(Vector3(19.2, 0.7, -16.6), 0.55, 1.4, barrel_red)
	_add_light(Vector3(24, 5.2, -19), Color(1.0, 0.62, 0.3), 1.6, 12.0)
	# Accent strip on the west wall.
	_add_box(Vector3(15.65, 3.3, -19), Vector3(0.06, 0.08, 8.0), accent, Vector3.ZERO, false)


func _build_workshop() -> void:
	# L-shaped workshop on the west side.
	var h := 4.6
	_add_box(Vector3(-32, h * 0.5, -14), Vector3(0.5, h, 16), concrete)
	_add_box(Vector3(-25.75, h * 0.5, -22), Vector3(12.5, h, 0.5), concrete)
	_add_box(Vector3(-25.75, h * 0.5, -6), Vector3(12.5, h, 0.5), concrete)
	_add_box(Vector3(-32, 4.8, -14), Vector3(13, 0.4, 16.5), concrete_dark)
	# Doorway pillars + cover.
	_add_box(Vector3(-32, 1.0, -4.2), Vector3(1.1, 2.0, 1.1), crate_metal)
	_add_box(Vector3(-25, 0.9, -14), Vector3(3.0, 1.8, 2.0), metal)
	_add_box(Vector3(-28, 0.6, -18), Vector3(2.4, 1.2, 1.2), wood)
	_add_light(Vector3(-28, 3.6, -14), Color(1.0, 0.5, 0.2), 1.5, 10.0)


func _build_cover() -> void:
	# Containers.
	_add_box(Vector3(25, 1.35, 21), Vector3(9.0, 2.7, 3.2), metal)
	_add_box(Vector3(25, 4.05, 21), Vector3(9.0, 2.7, 3.2), _variant_material(metal, Color(0.24, 0.34, 0.4)))
	_add_box(Vector3(-26, 1.35, 24), Vector3(3.2, 2.7, 9.0), _variant_material(metal, Color(0.43, 0.31, 0.2)))
	_add_box(Vector3(-26, 4.05, 24), Vector3(3.2, 2.7, 9.0), _variant_material(crate_metal, Color(0.3, 0.36, 0.32)))
	# Crate clusters.
	var crate_positions := [
		Vector3(13, 0.8, 8), Vector3(14.8, 0.8, 8.3), Vector3(13.8, 2.4, 8.1),
		Vector3(-13, 0.8, 22), Vector3(-14.6, 0.8, 21.2), Vector3(-13.7, 2.4, 21.6),
		Vector3(5, 0.8, -24), Vector3(6.8, 0.8, -23.4), Vector3(5.9, 2.4, -23.7),
		Vector3(-7, 0.8, -17), Vector3(-5.4, 0.8, -17.8),
		Vector3(34, 0.8, 6), Vector3(34, 2.4, 6),
	]
	for i in crate_positions.size():
		var p: Vector3 = crate_positions[i]
		var size := Vector3(1.7, 1.7, 1.7) if i % 2 == 0 else Vector3(1.5, 1.5, 1.5)
		_add_box(p, size, crate_metal if i % 3 == 0 else wood, Vector3(0, float(i) * 0.23, 0))
	# Low concrete barriers.
	var barriers := [
		Vector3(0, 0.6, 22), Vector3(0, 1.2, 22), Vector3(-18, 0.6, 3),
		Vector3(-18, 1.2, 3), Vector3(20, 0.6, 8), Vector3(20, 1.2, 8),
		Vector3(2, 0.6, -14), Vector3(2, 1.2, -14), Vector3(-28, 0.6, 8),
		Vector3(30, 0.6, 30), Vector3(28, 0.6, 30),
	]
	for b in barriers:
		_add_box(b, Vector3(4.2, 1.2, 0.6), concrete_dark, Vector3(0, 0.0, 0))
	# Barrels.
	for i in 7:
		var p := Vector3(_rng.randf_range(-8.0, 8.0), 0.7, _rng.randf_range(16.0, 26.0))
		_add_cylinder(p, 0.55, 1.4, barrel_red)
	# A couple of tall pillars for silhouette and cover.
	_add_box(Vector3(-20, 3.5, 10), Vector3(1.2, 7.0, 1.2), concrete)
	_add_box(Vector3(13, 3.0, -6), Vector3(1.2, 6.0, 1.2), concrete)
	_add_box(Vector3(13, 3.0, 18), Vector3(1.0, 6.0, 1.0), concrete_dark)
	# Spawn-side sandbag-ish low walls.
	_add_box(Vector3(0, 0.55, 29), Vector3(10, 1.1, 0.8), concrete_dark)
	_add_box(Vector3(-9, 0.55, 31), Vector3(0.8, 1.1, 6), concrete_dark)
	_add_box(Vector3(9, 0.55, 31), Vector3(0.8, 1.1, 6), concrete_dark)


func _variant_material(source: StandardMaterial3D, tint: Color) -> StandardMaterial3D:
	var mat := source.duplicate() as StandardMaterial3D
	mat.albedo_color = tint
	return mat


func _build_lighting_and_details() -> void:
	# Neon strips that read well with glow enabled.
	_add_box(Vector3(0, 0.08, 33.5), Vector3(8.0, 0.04, 0.1), accent, Vector3.ZERO, false)
	_add_box(Vector3(-33, 0.08, 0), Vector3(0.1, 0.04, 12.0), accent, Vector3.ZERO, false)
	_add_box(Vector3(33, 0.08, 0), Vector3(0.1, 0.04, 12.0), accent, Vector3.ZERO, false)
	# Sparse practical lights around the arena.
	_add_light(Vector3(-28, 7, 12), Color(1.0, 0.55, 0.24), 2.0, 15.0)
	_add_light(Vector3(26, 7, 14), Color(0.35, 0.75, 1.0), 2.0, 14.0)
	_add_light(Vector3(26, 7, -28), Color(1.0, 0.45, 0.18), 1.8, 13.0)
	_add_light(Vector3(-28, 6, -28), Color(0.3, 0.75, 1.0), 1.6, 12.0)
