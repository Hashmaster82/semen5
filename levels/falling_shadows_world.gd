extends Node3D

const CAT := preload("res://assets/garden/models/semen.glb")
const KATYA_MODEL := preload("res://assets/garden/models/katya.glb")
const WALNUT := preload("res://assets/garden/models/walnut.glb")
const Birds := preload("res://levels/falling_shadows_birds.gd")
const SURFACE := preload("res://levels/garden_surface.gdshader")
const SHADOW := preload("res://levels/falling_shadows.gdshader")
const START := Vector3(0.8, 0.1, 33.0)
const BENCH := Vector3(-1.2, 0.0, 22.0)
const FENCE := Vector3(0.55, 0.0, 20.7)
const TRUNK_CLEARANCE := 0.96
const TREE := Vector3(0.2, 0.0, -8.9)
const KATYA := Vector3(0.50, 0.0, -6.88)
const EXIT := Vector3(3.7, 0.0, -8.7)
const BRANCHES: Array[Vector3] = [Vector3(1.8, 1.0, -7.5), Vector3(3.0, 2.0, -9.1),
	Vector3(1.9, 3.0, -10.9), Vector3(0.1, 4.0, -11.0), Vector3(-1.6, 5.0, -9.8)]
const STAR := Vector3(-1.6, 5.72, -9.8)

var camera: Camera3D
var katya: Node3D
var star: Node3D
var exit_walnut: Node3D
var clock: Node3D
var apple: Node3D
var birds: Birds
var objective: Node3D
var note: AudioStreamPlayer3D
var cloud: Node3D
var shadow_fence: MeshInstance3D
var shadows: Array[MeshInstance3D] = []
var _boughs: Array[MeshInstance3D] = []
var _bough_material: ShaderMaterial
var _leaf_material: StandardMaterial3D
var _leaf_colors: Array[StandardMaterial3D] = []
var _fruit: StandardMaterial3D
var _rng := RandomNumberGenerator.new()
var _shadow_lift := 0.0


func _ready() -> void:
	_rng.seed = 452914
	_build_lighting()
	_build_garden()
	objective = Node3D.new()
	add_child(objective)
	var gem := _gem(objective, Vector3.ZERO, Vector3(0.16, 0.26, 0.16), _lit(Color("ffe2a5"), 0.38))
	gem.rotation.y = PI / 4.0
	objective.hide()


func _process(delta: float) -> void:
	var time := Time.get_ticks_msec() * 0.001
	if star.position.x == STAR.x:
		star.position.y = STAR.y + sin(time * 2.0) * 0.09
	star.rotate_y(delta * 0.7)
	objective.rotation.y = time * 1.5
	shadow_fence.material_override.set_shader_parameter("lift", _shadow_lift)
	for i in shadows.size():
		var t := fposmod(time * 0.16 + float(i) / float(shadows.size()), 1.0)
		shadows[i].position.y = lerpf(0.3, 7.5, t)
		shadows[i].scale.y = maxf(sin(t * PI), 0.025)


func fade_canopy(player: Vector3, target: Vector3, in_garden: bool, delta: float) -> void:
	for bough in _boughs:
		var covers_route := in_garden and (_blocks_view(bough, player + Vector3.UP * 0.43) or _blocks_view(bough, target + Vector3.UP * 0.15))
		var material := bough.material_override as StandardMaterial3D
		var tint := material.albedo_color
		tint.a = move_toward(tint.a, 0.0 if covers_route else 1.0, delta * (20.0 if covers_route else 5.0))
		material.albedo_color = tint
		bough.visible = tint.a > 0.02


func _blocks_view(leaf: MeshInstance3D, point: Vector3) -> bool:
	var ray := Geometry3D.get_closest_point_to_segment(leaf.position, camera.position, point)
	return (leaf.basis.inverse() * (ray - leaf.position)).length_squared() < 0.43


func lift_fence() -> void:
	var tween := create_tween()
	tween.tween_property(self, "_shadow_lift", 8.0, 2.5).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(shadow_fence.hide)


func marker(at: Vector3, time: float) -> void:
	objective.position = at + Vector3.UP * (0.17 + sin(time * 3.0) * 0.06)
	objective.show()


func _build_lighting() -> void:
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("273450")
	sky_material.sky_horizon_color = Color("e8ac91")
	sky_material.ground_horizon_color = sky_material.sky_horizon_color
	sky_material.ground_bottom_color = Color("635b78")
	sky_material.sun_angle_max = 16.0
	sky.sky_material = sky_material
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("afc9dc")
	env.ambient_light_energy = 0.8
	env.fog_enabled = true
	env.fog_light_color = Color("aa919b")
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 12.0
	env.fog_depth_end = 95.0
	env.fog_depth_curve = 1.3
	env.fog_density = 0.91
	env.fog_sky_affect = 0.08
	environment.environment = env
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32.0, -135.0, 0.0)
	sun.light_color = Color("ffd0a2")
	sun.light_energy = 1.22
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 34.0
	add_child(sun)
	camera = Camera3D.new()
	camera.fov = 44.0
	camera.far = 140.0
	add_child(camera)
	camera.make_current()


func _build_garden() -> void:
	var ground := _surface(Color("233f39"), Color("667b54"), Vector3(0.92, 1.8, 0.92))
	_bough_material = _surface(Color("33222c"), Color("8f614a"), Vector3(10, 1.18, 10))
	_leaf_material = _mat(Color("507259"))
	for color in ["294d48", "386450", "567956", "858958"]:
		_leaf_colors.append(_mat(Color(color)))
	_fruit = _mat(Color("bb584e"))
	_box(self, Vector3(0, -0.55, 10.7), Vector3(21.0, 1.1, 54.8), ground, true)
	_box(self, Vector3(0, -3.1, 2.0), Vector3(300.0, 0.80, 300.0), _mat(Color("58646a")))
	for side in [-1.0, 1.0]:
		for i in 10:
			var point := Vector3(side * _rng.randf_range(12.0, 19.0), -1.92, 38.0 - i * 5.45)
			_gem(self, point, Vector3(_rng.randf_range(10, 17), 3.35, _rng.randf_range(8, 14)), ground, 11, 6)
	_build_path()
	birds = Birds.new()
	add_child(birds)
	var rocks := [_mat(Color("667378")), _mat(Color("555466")), _mat(Color("536956"))]
	for i in 95:
		var x := _rng.randf_range(2.3, 7.6) * (-1.0 if i % 2 == 0 else 1.0)
		var p := Vector3(x, 0.04, _rng.randf_range(-13.8, 37.0))
		_gem(self, p, Vector3(0.56, _rng.randf_range(0.17, 0.57), 0.52), rocks[i % rocks.size()]).rotation.y = _rng.randf() * TAU
	for i in 31:
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * _rng.randf_range(6.7, 10.1)
		var z := 37.3 - float(i / 2.0) * 3.25 + _rng.randf_range(-0.6, 0.6)
		if side > 0 and z > -15.0 and z < 5.5:
			continue
		if side > 0 and z > 5.5 and i % 4 != 1:
			continue
		if side < 0 and z < 0.0:
			x = minf(x, -9.45)
		_tree(Vector3(x, -0.06, z), _rng.randf_range(3.1, 5.7), false)
	for i in 13:
		_tree(Vector3(-16.0 + i * 2.6, -2.3, _rng.randf_range(-27.0, -17.0)), _rng.randf_range(3.0, 7.0), false)
	_scatter_plants()
	_build_fireflies()
	_build_bench()
	_build_apple_tree()
	_build_tower()
	katya = model(self, KATYA_MODEL, Vector3.ZERO)
	model(self, WALNUT, START + Vector3(-1.75, -0.10, 0.72), 1.45).rotation.y = -0.34
	exit_walnut = model(self, WALNUT, EXIT, 1.28)
	exit_walnut.hide()
	_build_small_props()
	for i in 9:
		var x := _rng.randf_range(2.6, 6.8) * (-1.0 if i % 2 == 0 else 1.0)
		var ribbon := _ribbon(Vector3(x, 0.0, _rng.randf_range(-14.0, 32.0)), _rng.randf_range(0.24, 0.66),
			_rng.randf_range(0.65, 2.05), float(i))
		shadows.append(ribbon)
	for i in 12:
		var side := -1.0 if i % 2 == 0 else 1.0
		var point := Vector3(side * _rng.randf_range(7.1, 10.0), -0.23, 34.0 - i * 4.0)
		_gem(self, point, Vector3(3.5, 1.1, 2.5), rocks[i % rocks.size()]).rotation.y = _rng.randf() * TAU


func _build_bench() -> void:
	var ivory := _surface(Color("ac9686"), Color("efdfc8"), Vector3(1.8, 17, 18))
	var iron := _mat(Color("4c4155"))
	var hardware := _mat(Color("7d6f6b"))
	_box(self, BENCH + Vector3(-0.75, 0.45, 0), Vector3(1.85, 0.15, 0.60), null, true, false)
	for z in [-0.22, -0.074, 0.074, 0.22]:
		_box(self, BENCH + Vector3(-0.75, 0.47, z), Vector3(1.91, 0.085, 0.129), ivory)
		_box(self, BENCH + Vector3(-0.75, 0.509, z - 0.051), Vector3(1.82, 0.009, 0.011), hardware)
	for x in [-1.53, 0.03]:
		for z in [-0.18, 0.22]:
			_limb(self, BENCH + Vector3(x, 0.026, z * 1.22), BENCH + Vector3(x, 0.47, z), 0.048, 0.065, iron, 12)
			_gem(self, BENCH + Vector3(x, 0.027, z * 1.22), Vector3(0.24, 0.07, 0.19), iron)
		_limb(self, BENCH + Vector3(x, 0.38, 0.21), BENCH + Vector3(x, 1.05, 0.35), 0.041, 0.045, iron, 10)
		_limb(self, BENCH + Vector3(x, 0.73, -0.26), BENCH + Vector3(x, 0.76, 0.30), 0.047, 0.056, iron, 10)
	for y in [0.66, 0.83, 1.01]:
		_box(self, BENCH + Vector3(-0.75, y, 0.30), Vector3(1.91, 0.128, 0.081), ivory)
		for x in [-1.53, 0.03]:
			_gem(self, BENCH + Vector3(x, y, 0.252), Vector3(0.055, 0.055, 0.03), hardware)
	shadow_fence = _ribbon(BENCH + Vector3(1.42, 1.28, -0.25), 3.45, 2.85, 0.0)
	shadow_fence.rotation.y = -0.16
	shadow_fence.material_override.set_shader_parameter("bench_shadow", true)


func _build_apple_tree() -> void:
	_tree(TREE, 7.3, true)
	_box(self, TREE + Vector3(0, 2.5, 0), Vector3(0.98, 5.0, 0.94), null, true, false)
	var pale := _surface(Color("977453"), Color("cea980"), Vector3(2.0, 11.0, 7.0))
	for i in 7:
		var a := float(i) * TAU / 7.0 + 0.3
		var outward := Vector3(sin(a), 0, cos(a))
		var middle := TREE + outward * 0.88 + Vector3.UP * 0.19
		_limb(self, TREE + Vector3.UP * 0.44, middle, 0.20, 0.39, _bough_material, 12)
		_limb(self, middle, TREE + outward * (1.53 + 0.20 * sin(a * 5.0)), 0.038, 0.21, _bough_material, 10)
	for i in BRANCHES.size():
		var p := BRANCHES[i]
		_limb(self, TREE + Vector3(0, p.y - 0.68, 0), p + Vector3.DOWN * 0.22, 0.30, 0.59, _bough_material)
		_box(self, p + Vector3.DOWN * 0.16, Vector3(1.45, 0.32, 1.31), null, true, false)
		_branch_top(p, pale)
	star = Node3D.new()
	add_child(star)
	star.position = STAR
	var starlight := _lit(Color("bbebff"), 0.85)
	_gem(star, Vector3.ZERO, Vector3(0.26, 0.65, 0.26), starlight)
	_gem(star, Vector3.ZERO, Vector3(0.59, 0.16, 0.17), starlight)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("9bd7ff")
	lamp.light_energy = 1.3
	lamp.omni_range = 3.2
	star.add_child(lamp)
	note = AudioStreamPlayer3D.new()
	note.stream = preload("res://assets/garden/star_chime.wav")
	note.unit_size = 8.0
	note.max_distance = 19.0
	note.volume_db = -9.0
	star.add_child(note)


func _build_tower() -> void:
	# Overlapping ridges leave a low saddle behind the spire.
	var far_ridge := _mat(Color("826f84"))
	var near_ridge := _mat(Color("575d72"))
	for i in 8:
		var x := -78.0 + i * 22.0
		var height := 14.0 + 8.0 * sin(i * 1.43)
		_gem(self, Vector3(x, -5.0, -71.0 + 4.0 * cos(i)), Vector3(42, height, 25), far_ridge, 13, 5)
		_gem(self, Vector3(x + 5.0, -4.0, -53.0 + 3.0 * sin(i)), Vector3(36, 12.0 + 5.0 * cos(i * 1.7), 21), near_ridge, 11, 5)
	var rock := _mat(Color("66617c"))
	var roof := _mat(Color("494065"))
	for i in 6:
		_gem(self, Vector3(-17.0 + 6.0 * i, -0.6, -34.0 - i % 2 * 5.0),
			Vector3(14.0, 4.0 + i % 3, 8.0), rock)
	var turret := Vector3(-8.5, 0, -31.0)
	_limb(self, turret + Vector3.DOWN, turret + Vector3.UP * 7.44, 1.28, 1.65, rock, 16)
	for i in 6:
		var y := 0.44 + i * 1.19
		var radius := lerpf(1.66, 1.31, y / 7.6)
		_limb(self, turret + Vector3.UP * y, turret + Vector3.UP * (y + 0.09), radius, radius, roof, 16)
	_limb(self, turret + Vector3.UP * 7.13, turret + Vector3.UP * 7.45, 1.86, 1.52, rock, 16)
	for i in 10:
		var angle := i * TAU / 10.0
		var support := turret + Vector3(sin(angle) * 1.46, 7.10, cos(angle) * 1.46)
		_box(self, support, Vector3(0.41, 0.46, 0.43), rock)
	_limb(self, turret + Vector3.UP * 7.4, turret + Vector3.UP * 10.5, 0.05, 1.86, roof, 16)
	for i in 3:
		_box(self, turret + Vector3(0.0, 2.9 + 1.55 * i, 1.47 - i * 0.055), Vector3(0.28, 0.70, 0.10), _lit(Color("eac491"), 0.22))
	cloud = Node3D.new()
	add_child(cloud)
	cloud.position = turret + Vector3(0.0, 8.7, 0.0)
	var cloud_ink := _mat(Color("514a67"))
	for i in 7:
		_gem(cloud, Vector3(i * 0.83 - 2.5, sin(float(i)) * 0.6, -0.3 + i * 0.21),
			Vector3(3.1, 1.45, 1.8), cloud_ink)
	cloud.hide()


func _tree(origin: Vector3, height: float, apple: bool) -> void:
	var top := origin + Vector3(-0.36, height, -0.24)
	_limb(self, origin, top, 0.22 if apple else 0.09, 0.75 if apple else 0.39, _bough_material, 18 if apple else 11)
	for i in (6 if apple else 4):
		var angle := i * 2.39996
		var reach := 1.9 if apple else 1.1
		var fork := origin + Vector3(0.0, height * (0.43 + 0.06 * i), 0.0)
		var tip := top + Vector3(cos(angle) * reach, -0.4 + _rng.randf(), sin(angle) * reach)
		_limb(self, fork, tip, 0.06, 0.32 if apple else 0.18, _bough_material)
		for j in (5 if apple else 3):
			var a := angle + j * TAU / 5.0
			var lobe := tip + Vector3(sin(a) * 0.93, 0.22 + 0.38 * cos(a * 2.0), cos(a) * 0.87)
			var size := Vector3(2.83, 1.48, 2.40) if apple else Vector3(2.51, 1.24, 2.34)
			var material := _leaf_colors[(i + j) % _leaf_colors.size()]
			var in_camera_range := apple or (absf(origin.x) < 12.0 and origin.z > -17.0)
			if in_camera_range:
				material = material.duplicate()
				material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
			var leaf := _gem(self, lobe, size, material, 11, 6)
			leaf.rotation.y = a
			if in_camera_range:
				_boughs.append(leaf)
			if apple:
				if j < 2:
					var fruit_at := lobe + Vector3(0.22, -0.72, -0.32)
					_limb(self, fruit_at, fruit_at + Vector3(0.04, 0.21, 0.0), 0.015, 0.014, _bough_material)
					_gem(self, fruit_at, Vector3(0.24, 0.22, 0.23), _fruit, 12, 8)


func _scatter_plants() -> void:
	var grass := _grass_mesh()
	var grass_material := _mat(Color.WHITE)
	grass_material.vertex_color_use_as_albedo = true
	grass_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	grass.surface_set_material(0, grass_material)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = grass
	multi.instance_count = 1580
	for i in multi.instance_count:
		var side := -1.0 if i % 2 == 0 else 1.0
		var p := Vector3(_rng.randf_range(2.1, 10.0) * side, 0.005, _rng.randf_range(-14.0, 37.5))
		var patch := 0.5 + 0.5 * sin(p.z * 0.72 + sin(p.x * 1.4) * 2.2)
		multi.set_instance_color(i, Color("477463").lerp(Color("a0a96b"), patch))
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).rotated(Vector3.FORWARD, _rng.randf_range(-0.42, 0.42))
		multi.set_instance_transform(i, Transform3D(basis.scaled(Vector3.ONE * _rng.randf_range(0.45, 1.4)), p))
	var foliage := MultiMeshInstance3D.new()
	foliage.multimesh = multi
	foliage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(foliage)
	var petal_materials := [_lit(Color("e6aa85"), 0.19), _lit(Color("bbb3f0"), 0.24), _lit(Color("e3ca95"), 0.18)]
	for i in 54:
		var side := -1.0 if i % 2 == 0 else 1.0
		var point := Vector3(side * _rng.randf_range(1.65, 2.55), 0.15, _rng.randf_range(-10.0, 36.0))
		_limb(self, point - Vector3.UP * 0.15, point, 0.012, 0.012, _leaf_material, 5)
		_gem(self, point + Vector3.UP * 0.018, Vector3(0.06, 0.046, 0.06), petal_materials[2])
		for petal in 5:
			var a := petal * TAU / 5.0
			_gem(self, point + Vector3(sin(a) * 0.047, 0.009, cos(a) * 0.047),
				Vector3(0.067, 0.036, 0.067), petal_materials[i % petal_materials.size()])


func _build_fireflies() -> void:
	var emitter := GPUParticles3D.new()
	emitter.amount = 55
	emitter.lifetime = 9.0
	emitter.preprocess = 8.9
	emitter.position = Vector3(0, 0.64, 10.7)
	emitter.visibility_aabb = AABB(Vector3(-9, -0.5, -25), Vector3(18, 6, 50))
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = Vector3(7.8, 0.40, 24.2)
	motion.gravity = Vector3(0, 0.018, 0)
	motion.initial_velocity_min = 0.06
	motion.initial_velocity_max = 0.29
	motion.scale_min = 0.45
	motion.scale_max = 1.1
	motion.color_ramp = _firefly_gradient()
	emitter.process_material = motion
	var dot := QuadMesh.new()
	dot.size = Vector2(0.049, 0.049)
	var material := _lit(Color("ffd58c"), 0.37)
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dot.material = material
	emitter.draw_pass_1 = dot
	add_child(emitter)


func _firefly_gradient() -> GradientTexture1D:
	var curve := Gradient.new()
	curve.offsets = PackedFloat32Array([0.0, 0.24, 0.73, 1.0])
	curve.colors = PackedColorArray([Color(1, 0.82, 0.55, 0), Color(1, 0.90, 0.62, 1),
		Color(0.92, 0.72, 0.54, 0.5), Color(0.92, 0.74, 0.60, 0)])
	var texture := GradientTexture1D.new()
	texture.gradient = curve
	return texture


func _ribbon(p: Vector3, width: float, height: float, variation: float) -> MeshInstance3D:
	var plane := QuadMesh.new()
	plane.size = Vector2(width, height)
	plane.subdivide_depth = 10
	var material := ShaderMaterial.new()
	material.shader = SHADOW
	material.set_shader_parameter("variation", variation)
	var ribbon := _mesh(self, plane, p, material)
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ribbon.extra_cull_margin = 9.0
	return ribbon


func model(parent: Node3D, scene: PackedScene, at: Vector3, size := 1.0) -> Node3D:
	var view := scene.instantiate() as Node3D
	view.position = at
	view.scale = Vector3.ONE * size
	parent.add_child(view)
	return view


func _surface(base: Color, detail: Color, scale_at: Vector3) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SURFACE
	material.set_shader_parameter("base_color", base)
	material.set_shader_parameter("detail_color", detail)
	material.set_shader_parameter("grain_scale", scale_at)
	return material


func _mat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material


func _lit(color: Color, strength: float) -> StandardMaterial3D:
	var material := _mat(color)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = strength
	return material


func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.mesh = mesh
	model.material_override = material
	model.position = at
	parent.add_child(model)
	return model


func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material, solid := false, visible_mesh := true) -> void:
	if visible_mesh:
		var mesh := BoxMesh.new()
		mesh.size = size
		_mesh(parent, mesh, at, material)
	if solid:
		var body := StaticBody3D.new()
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		body.add_child(collision)
		body.position = at
		parent.add_child(body)


func _gem(parent: Node3D, at: Vector3, size: Vector3, material: Material, sides := 7, rings := 3) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = sides
	sphere.rings = rings
	var model := _mesh(parent, sphere, at, material)
	model.scale = size
	return model


func _limb(parent: Node3D, start: Vector3, end: Vector3, tip: float, base: float, material: Material, sides := 7) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = tip
	cylinder.bottom_radius = base
	cylinder.height = start.distance_to(end)
	cylinder.radial_segments = sides
	cylinder.rings = 0
	var mesh := _mesh(parent, cylinder, (start + end) * 0.5, material)
	mesh.quaternion = Quaternion(Vector3.UP, (end - start).normalized())

func _build_path() -> void:
	var stones := [
		_surface(Color("635c58"), Color("aa9984"), Vector3(4.2, 5.2, 4.2)),
		_surface(Color("6e625a"), Color("b8a18a"), Vector3(4.0, 5.2, 4.0)),
		_surface(Color("59595a"), Color("a3998e"), Vector3(4.2, 5.2, 4.1)),
	]
	var gravel := _surface(Color("4b463c"), Color("7b7161"), Vector3(5.1, 10, 4.4))
	for row in 44:
		var z := 36.5 - row * 1.12
		var center := 0.47 * sin(z * 0.25)
		_box(self, Vector3(center, 0.006, z), Vector3(3.38, 0.018, 1.13), gravel)
		for col in 4:
			var size := Vector3(_rng.randf_range(0.70, 0.79), 0.094, _rng.randf_range(0.86, 1.03))
			var p := Vector3(center + (col - 1.5) * 0.80 + _rng.randf_range(-0.05, 0.05), -0.014, z)
			var slab := _slab(p, size, stones[_rng.randi_range(0, stones.size() - 1)])
			slab.rotation.y = _rng.randf_range(-0.075, 0.075)
		for side in [-1.0, 1.0]:
			var p := Vector3(center + side * _rng.randf_range(1.72, 1.94), 0.025, z + _rng.randf_range(-0.28, 0.28))
			_gem(self, p, Vector3(0.26, 0.17, 0.50), stones[row % stones.size()]).rotation.y = float(row)


func _slab(at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var outline := [Vector2(-0.48, -0.36), Vector2(-0.32, -0.50), Vector2(0.39, -0.46),
		Vector2(0.50, -0.25), Vector2(0.47, 0.37), Vector2(0.32, 0.50),
		Vector2(-0.40, 0.46), Vector2(-0.50, 0.27)]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in outline.size():
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % outline.size()]
		var top_a := Vector3(a.x * size.x * 0.88, size.y * 0.5, a.y * size.z * 0.88)
		var top_b := Vector3(b.x * size.x * 0.88, size.y * 0.5, b.y * size.z * 0.88)
		var bottom_a := Vector3(a.x * size.x, -size.y * 0.5, a.y * size.z)
		var bottom_b := Vector3(b.x * size.x, -size.y * 0.5, b.y * size.z)
		for vertex: Vector3 in [Vector3.UP * size.y * 0.5, top_a, top_b,
				top_a, bottom_a, top_b, top_b, bottom_a, bottom_b]:
			surface.add_vertex(vertex)
	surface.generate_normals()
	return _mesh(self, surface.commit(), at, material)


func _branch_top(at: Vector3, material: Material) -> void:
	_slab(at + Vector3.DOWN * 0.027, Vector3(1.66, 0.076, 1.54), material)
	var base := _gem(self, at + Vector3.DOWN * 0.22, Vector3(1.71, 0.40, 1.55), _bough_material, 13, 6)
	base.rotation.y = 0.28
	for i in 5:
		var angle := i * 2.39996
		var point := at + Vector3(cos(angle) * 0.63, -0.062, sin(angle) * 0.58)
		_gem(self, point, Vector3(0.30, 0.12, 0.19), _leaf_colors[i % _leaf_colors.size()])


func _grass_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var a := TAU * i / 5.0
		var bend := Vector3(sin(a), 0, cos(a))
		var side := bend.cross(Vector3.UP) * 0.038
		var root := bend * 0.02
		var center := bend * 0.088 + Vector3.UP * (0.17 + i * 0.012)
		var tip := bend * 0.15 + Vector3.UP * (0.23 + i * 0.019)
		for point: Vector3 in [root - side, root + side, center + side * 0.68,
				root - side, center + side * 0.68, center - side * 0.68,
				center - side * 0.68, center + side * 0.68, tip]:
			surface.add_vertex(point)
	surface.generate_normals()
	return surface.commit()


func _build_small_props() -> void:
	var brass := _mat(Color("c99354"))
	brass.metallic = 0.53
	brass.roughness = 0.35
	var face := _mat(Color("efe2b8"))
	var ink := _mat(Color("5c435b"))
	clock = Node3D.new()
	add_child(clock)
	_limb(clock, Vector3(0, 0, -0.047), Vector3(0, 0, 0.021), 0.183, 0.183, brass, 32)
	_limb(clock, Vector3(0, 0, 0.021), Vector3(0, 0, 0.027), 0.154, 0.154, face, 32)
	_gem(clock, Vector3(0, 0.192, 0.003), Vector3(0.080, 0.069, 0.062), brass, 14, 8)
	for i in 12:
		var angle := TAU * i / 12.0
		var tick := Vector3(sin(angle), cos(angle), 0.0) * 0.132 + Vector3.FORWARD * -0.030
		_limb(clock, tick * Vector3(0.92, 0.92, 1), tick, 0.004, 0.004, ink, 5)
	for i in 3:
		_gem(clock, Vector3((i - 1) * 0.069, -0.03 + 0.060 * (1 - i % 2), 0.034),
			Vector3(0.049, 0.059, 0.022), _lit(Color("b6e6ff"), 0.75), 11, 6)
	clock.hide()
	apple = Node3D.new()
	add_child(apple)
	_gem(apple, Vector3(-0.025, 0.104, 0), Vector3(0.20, 0.24, 0.22), _fruit, 18, 10)
	_gem(apple, Vector3(0.039, 0.105, 0), Vector3(0.18, 0.225, 0.21), _fruit, 18, 10)
	_limb(apple, Vector3(0.008, 0.194, 0), Vector3(0.030, 0.283, 0), 0.011, 0.017, _bough_material)
	var leaf := _gem(apple, Vector3(0.083, 0.246, 0.009), Vector3(0.13, 0.035, 0.063), _leaf_material, 12, 6)
	leaf.rotation.z = 0.43
	apple.hide()
