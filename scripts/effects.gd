extends Node3D
## Pooled visual effects: tracers, sparks and bullet holes.
## Everything uses a handful of draw calls and is safe for mobile GPUs.

const MAX_TRACERS := 48
const MAX_SPARKS := 96
const MAX_HOLES := 56

var _tracers: Array[Dictionary] = []

var _tracer_mesh: ImmediateMesh
var _tracer_instance: MeshInstance3D
var _tracer_material: StandardMaterial3D

var _spark_multimesh: MultiMesh
var _spark_instance: MultiMeshInstance3D
var _sparks: Array[Dictionary] = []
var _spark_cursor := 0

var _hole_multimesh: MultiMesh
var _hole_instance: MultiMeshInstance3D
var _hole_cursor := 0

var _rng := RandomNumberGenerator.new()
var _hidden := Transform3D(Basis.IDENTITY.scaled(Vector3(0.001, 0.001, 0.001)), Vector3(0, -500, 0))


func _ready() -> void:
	add_to_group("effects")
	_rng.seed = 0xC0FFEE
	_build_tracer()
	_build_sparks()
	_build_holes()
	set_process(true)


func _process(delta: float) -> void:
	_update_tracers(delta)
	_update_sparks(delta)


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------
func spawn_tracer(from: Vector3, to: Vector3, color: Color = Color(1.0, 0.82, 0.42), width: float = 0.012) -> void:
	if _tracers.size() >= MAX_TRACERS:
		_tracers.pop_front()
	_tracers.append({
		"from": from,
		"to": to,
		"life": 0.055,
		"max_life": 0.055,
		"color": color,
		"width": width,
	})


func spawn_impact(position: Vector3, normal: Vector3, flesh: bool = false) -> void:
	if normal.length_squared() < 0.001:
		normal = Vector3.UP
	normal = normal.normalized()
	var count := 7 if flesh else 5
	var spark_color := Color(0.85, 0.08, 0.04) if flesh else Color(1.0, 0.55, 0.12)
	for i in count:
		_spawn_spark(position + normal * 0.03, normal, spark_color, flesh)
	if not flesh:
		_add_hole(position, normal)


func spawn_respawn_pulse(position: Vector3, color: Color = Color(0.25, 0.75, 1.0)) -> void:
	for i in 18:
		var dir := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.2, 1.0), _rng.randf_range(-1.0, 1.0)).normalized()
		_spawn_spark(position + Vector3.UP * 0.3, dir, color, false, 1.6)


# ---------------------------------------------------------------------------
# Tracers (single ImmediateMesh)
# ---------------------------------------------------------------------------
func _build_tracer() -> void:
	_tracer_mesh = ImmediateMesh.new()
	_tracer_instance = MeshInstance3D.new()
	_tracer_instance.mesh = _tracer_mesh
	_tracer_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tracer_instance.extra_cull_margin = 2.0
	_tracer_material = StandardMaterial3D.new()
	_tracer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tracer_material.vertex_color_use_as_albedo = true
	_tracer_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tracer_material.disable_receive_shadows = true
	_tracer_material.albedo_color = Color.WHITE
	_tracer_instance.material_override = _tracer_material
	add_child(_tracer_instance)


func _update_tracers(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var cam_pos := camera.global_position if camera != null else Vector3.ZERO
	var active: Array[Dictionary] = []
	for tracer in _tracers:
		tracer["life"] = float(tracer["life"]) - delta
		if float(tracer["life"]) > 0.0:
			active.append(tracer)
	_tracers = active

	_tracer_mesh.clear_surfaces()
	if _tracers.is_empty():
		return

	_tracer_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for tracer in _tracers:
		var from: Vector3 = tracer["from"]
		var to: Vector3 = tracer["to"]
		var direction := to - from
		if direction.length_squared() < 0.0001:
			continue
		var view_vec := cam_pos - from
		var side := direction.cross(view_vec)
		if side.length_squared() < 0.000001:
			side = direction.cross(Vector3.UP)
		if side.length_squared() < 0.000001:
			side = Vector3.RIGHT
		side = side.normalized() * float(tracer["width"])
		var color: Color = tracer["color"]
		color.a = clampf(float(tracer["life"]) / float(tracer["max_life"]), 0.0, 1.0)
		var a := from - side
		var b := from + side
		var c := to + side
		var d := to - side
		_tracer_mesh.surface_set_color(color)
		_tracer_mesh.surface_add_vertex(a)
		_tracer_mesh.surface_set_color(color)
		_tracer_mesh.surface_add_vertex(b)
		_tracer_mesh.surface_set_color(color)
		_tracer_mesh.surface_add_vertex(c)
		_tracer_mesh.surface_set_color(color)
		_tracer_mesh.surface_add_vertex(a)
		_tracer_mesh.surface_set_color(color)
		_tracer_mesh.surface_add_vertex(c)
		_tracer_mesh.surface_set_color(color)
		_tracer_mesh.surface_add_vertex(d)
	_tracer_mesh.surface_end()


# ---------------------------------------------------------------------------
# Sparks (one MultiMesh)
# ---------------------------------------------------------------------------
func _build_sparks() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 0.028
	sphere.height = 0.056
	sphere.radial_segments = 6
	sphere.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.disable_receive_shadows = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sphere.material = mat

	_spark_multimesh = MultiMesh.new()
	_spark_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_spark_multimesh.use_colors = true
	_spark_multimesh.mesh = sphere
	_spark_multimesh.instance_count = MAX_SPARKS
	_spark_multimesh.visible_instance_count = MAX_SPARKS
	_sparks.clear()
	for i in MAX_SPARKS:
		_sparks.append({
			"active": false,
			"pos": Vector3.ZERO,
			"vel": Vector3.ZERO,
			"life": 0.0,
			"max_life": 1.0,
			"size": 1.0,
			"color": Color.WHITE,
		})
		_spark_multimesh.set_instance_transform(i, _hidden)
		_spark_multimesh.set_instance_color(i, Color(1, 1, 1, 0))

	_spark_instance = MultiMeshInstance3D.new()
	_spark_instance.multimesh = _spark_multimesh
	_spark_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spark_instance.extra_cull_margin = 8.0
	add_child(_spark_instance)


func _spawn_spark(position: Vector3, normal: Vector3, color: Color, flesh: bool, scale_mul: float = 1.0) -> void:
	var idx := -1
	for i in _sparks.size():
		if not bool(_sparks[i]["active"]):
			idx = i
			break
	if idx < 0:
		idx = _spark_cursor % _sparks.size()
		_spark_cursor += 1
	var tangent := normal.cross(Vector3.UP)
	if tangent.length_squared() < 0.01:
		tangent = Vector3.RIGHT
	tangent = tangent.normalized()
	var bitangent := normal.cross(tangent).normalized()
	var spread := 2.8 if flesh else 2.2
	var velocity := (normal * _rng.randf_range(1.5, 4.2) +
		tangent * _rng.randf_range(-spread, spread) +
		bitangent * _rng.randf_range(-spread, spread) +
		Vector3.UP * _rng.randf_range(0.4, 2.0))
	var life := _rng.randf_range(0.22, 0.48)
	_sparks[idx] = {
		"active": true,
		"pos": position,
		"vel": velocity,
		"life": life,
		"max_life": life,
		"size": _rng.randf_range(0.6, 1.3) * scale_mul,
		"color": color,
	}


func _update_sparks(delta: float) -> void:
	for i in _sparks.size():
		var s: Dictionary = _sparks[i]
		if not bool(s["active"]):
			continue
		var life: float = float(s["life"]) - delta
		if life <= 0.0:
			s["active"] = false
			_spark_multimesh.set_instance_transform(i, _hidden)
			_spark_multimesh.set_instance_color(i, Color(1, 1, 1, 0))
			continue
		var pos: Vector3 = s["pos"]
		var vel: Vector3 = s["vel"]
		vel.y -= 12.0 * delta
		vel *= 0.92
		pos += vel * delta
		s["pos"] = pos
		s["vel"] = vel
		s["life"] = life
		var fade: float = clampf(life / float(s["max_life"]), 0.0, 1.0)
		var size: float = float(s["size"]) * (0.45 + fade * 0.55)
		var basis := Basis.IDENTITY.scaled(Vector3(size, size, size))
		_spark_multimesh.set_instance_transform(i, Transform3D(basis, pos))
		var color: Color = s["color"]
		color.a = fade
		_spark_multimesh.set_instance_color(i, color)


# ---------------------------------------------------------------------------
# Bullet holes (one MultiMesh with a procedurally generated radial texture)
# ---------------------------------------------------------------------------
func _build_holes() -> void:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var uv := Vector2(float(x) + 0.5, float(y) + 0.5) / 64.0
			var d := uv.distance_to(Vector2(0.5, 0.5)) * 2.0
			var alpha := clampf(1.0 - smoothstep(0.35, 1.0, d), 0.0, 1.0)
			alpha *= 0.75 if d > 0.22 else 0.96
			img.set_pixel(x, y, Color(0.025, 0.022, 0.02, alpha))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)

	var quad := QuadMesh.new()
	quad.size = Vector2(0.20, 0.20)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = tex
	mat.albedo_color = Color(1, 1, 1, 0.9)
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	quad.material = mat

	_hole_multimesh = MultiMesh.new()
	_hole_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_hole_multimesh.use_colors = true
	_hole_multimesh.mesh = quad
	_hole_multimesh.instance_count = MAX_HOLES
	_hole_multimesh.visible_instance_count = MAX_HOLES
	for i in MAX_HOLES:
		_hole_multimesh.set_instance_transform(i, _hidden)
		_hole_multimesh.set_instance_color(i, Color(1, 1, 1, 0))

	_hole_instance = MultiMeshInstance3D.new()
	_hole_instance.multimesh = _hole_multimesh
	_hole_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hole_instance.extra_cull_margin = 4.0
	add_child(_hole_instance)


func _add_hole(position: Vector3, normal: Vector3) -> void:
	var up := Vector3.UP
	if absf(normal.dot(up)) > 0.98:
		up = Vector3.RIGHT
	var x_axis := up.cross(normal).normalized()
	var y_axis := normal.cross(x_axis).normalized()
	var basis := Basis(x_axis, y_axis, normal)
	var angle := _rng.randf_range(0.0, TAU)
	basis = basis.rotated(normal, angle)
	var s := _rng.randf_range(0.75, 1.35)
	basis = basis.scaled(Vector3(s, s, s))
	var idx := _hole_cursor % MAX_HOLES
	_hole_cursor += 1
	_hole_multimesh.set_instance_transform(idx, Transform3D(basis, position + normal * 0.012))
	_hole_multimesh.set_instance_color(idx, Color(1, 1, 1, 0.92))
