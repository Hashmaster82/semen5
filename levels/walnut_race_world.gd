extends Node3D

const SPRUCE := preload("res://assets/walnut_race/spruce.glb")
const PINE := preload("res://assets/walnut_race/pine.glb")
const PEAK := preload("res://assets/walnut_race/peak.glb")
const EMBER := preload("res://assets/walnut_race/balloon_ember.glb")
const JADE := preload("res://assets/walnut_race/balloon_jade.glb")
const TOWER := preload("res://assets/walnut_race/tower.glb")
const TEA_TABLE := preload("res://assets/gallery/table.png")
const TEA_CHAIR := preload("res://assets/gallery/chair.png")
const SAUCER := preload("res://assets/gallery/saucer.png")
const SKY := preload("res://levels/walnut_race_sky.gdshader")
const SURFACE := preload("res://levels/walnut_race_surface.gdshader")
const RING_ENERGY := preload("res://levels/walnut_race_ring.gdshader")

const DISTANCE := 2440.0
const CHECKPOINTS := [0.0, 800.0, 1570.0]
const SECTIONS := ["Хвойная долина", "Снежный перевал", "Воздушная ярмарка"]
const GATE_RADIUS := 3.65
const FINISH := Vector2(0, 12)
const LANDING := Vector3(12, 26.67, -DISTANCE - 61)
const GATE_COLOR := Color("#78eadb")
const NEXT_COLOR := Color("#ffbd58")
const FINISH_COLOR := Color("#ffe899")
# Ring coordinates are distance down the course, horizontal offset and altitude.
const ROUTE := [
	Vector3(72, 0, 8), Vector3(147, -7, 8), Vector3(223, 6, 10),
	Vector3(301, 10, 12), Vector3(388, -7, 8), Vector3(468, -11, 10),
	Vector3(554, 4, 13), Vector3(631, 10, 8), Vector3(722, -4, 11),
	Vector3(858, 0, 9), Vector3(941, -10, 10), Vector3(1033, 8, 13),
	Vector3(1114, 10, 8), Vector3(1200, -5, 6), Vector3(1290, -12, 10),
	Vector3(1368, 1, 14), Vector3(1440, 11, 12), Vector3(1514, 2, 9),
	Vector3(1629, 0, 9), Vector3(1711, 8, 7), Vector3(1798, -8, 12),
	Vector3(1880, -10, 7), Vector3(1955, 7, 13), Vector3(2029, 12, 8),
	Vector3(2101, -5, 6), Vector3(2180, -10, 13), Vector3(2255, 5, 10),
	Vector3(2333, 1, 12),
]

enum Kind { TREE, PEAK, BALLOON }

class Obstacle:
	var model: Node3D
	var origin: Vector3
	var size: float
	var kind: int
	var variant: int
	var phase: float

	func blocks(point: Vector3) -> bool:
		var local := model.transform.affine_inverse() * point
		var padding := 0.62 / size
		var lateral := Vector2(local.x, local.z).length()
		match kind:
			Kind.TREE:
				var width: float
				if variant == 0:
					width = lerpf(3.2, 0.22, clampf((local.y - 3.6) / 12.3, 0.0, 1.0)) if local.y > 3.0 else 0.58
				else:
					width = 3.55 if local.y > 11.4 else 0.61
				var height := 15.9 if variant == 0 else 18.7
				return local.y >= 0.0 and local.y < height + padding and lateral < width + padding
			Kind.PEAK:
				var width := lerpf(13.7, 0.4, clampf(local.y / 39.5, 0.0, 1.0))
				var center := lerpf(-1.0, 2.8, clampf(local.y / 39.5, 0.0, 1.0))
				return local.y >= 0.0 and local.y < 39.5 + padding \
					and Vector2(local.x - center, local.z).length() < width + padding
			_:
				var envelope := local - Vector3(0, 0.65, 0)
				var fabric := (envelope / (Vector3(4.15, 4.08, 4.15) + Vector3.ONE * padding)).length_squared()
				return fabric < 1.0 or (local.y > -6.55 - padding and local.y < -3.0 and lateral < 1.10 + padding)


class FlightRing extends Node3D:
	var hoop: MeshInstance3D
	var energy: ShaderMaterial


var obstacles: Array[Obstacle] = []
var gates: Array[FlightRing] = []
var finish_gate: FlightRing
var _focused_gate := -1
var _gate_material: StandardMaterial3D
var _next_material: StandardMaterial3D
var _finish_material: StandardMaterial3D


func _ready() -> void:
	_create_environment()
	_create_landscape()
	_gate_material = _glow(GATE_COLOR)
	_next_material = _glow(NEXT_COLOR)
	_finish_material = _glow(FINISH_COLOR)
	for index in ROUTE.size():
		var point: Vector3 = ROUTE[index]
		gates.append(_make_ring(Vector3(point.y, point.z, -point.x), GATE_RADIUS, index * 0.31))
	finish_gate = _make_ring(Vector3(FINISH.x, FINISH.y, -DISTANCE), 6.0, 0.24, true)
	_make_obstacles()
	place(self, TOWER, Vector3(13, -16, -DISTANCE - 78), 1.27)
	_create_gallery()


func _create_gallery() -> void:
	var terrace := Node3D.new()
	add_child(terrace)
	terrace.position = Vector3(LANDING.x, 26.0, LANDING.z)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("#916f78")
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color("#b8907a")
	_gallery_box(terrace, Vector3(1, -1.1, -3.9), Vector3(16.8, 1.7, 15.8), stone)
	_gallery_box(terrace, Vector3(1, -0.34, -3.9), Vector3(17.2, 0.58, 16), trim)
	var paving: Array[StandardMaterial3D] = []
	for color: String in ["#a58183", "#ad8b85", "#a58a90"]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(color)
		paving.append(material)
	for row in 8:
		for column in 7:
			var point := Vector3(-6.2 + column * 2.4, -0.035, -10.9 + row * 2.0)
			_gallery_box(terrace, point, Vector3(2.36, 0.07, 1.96),
				paving[(column * 7 + row * 11) % paving.size()])
	# Leave the middle of the parapet clear for approaching aircraft.
	for side: float in [-1.0, 1.0]:
		var edge := 1.0 + side * 8.15
		_gallery_box(terrace, Vector3(edge, 0.48, -3.9), Vector3(0.55, 0.96, 16), stone)
		_gallery_box(terrace, Vector3(edge, 1.0, -3.9), Vector3(0.8, 0.16, 16), trim)
		_gallery_box(terrace, Vector3(1.0 + side * 6.35, 0.48, 3.83),
			Vector3(4.2, 0.96, 0.55), stone)
	_gallery_prop(terrace, TEA_TABLE, Vector3(4.05, 0.95, -0.92), 0.025)
	_gallery_prop(terrace, SAUCER, Vector3(4.48, 1.78, -0.85), 0.009)
	_gallery_prop(terrace, TEA_CHAIR, Vector3(6.05, 0.92, -1.24), 0.018)


func _gallery_box(parent: Node3D, point: Vector3, dimensions: Vector3,
		material: StandardMaterial3D) -> void:
	var slab := BoxMesh.new()
	slab.size = dimensions
	var piece := MeshInstance3D.new()
	piece.mesh = slab
	piece.material_override = material
	piece.position = point
	parent.add_child(piece)


func _gallery_prop(parent: Node3D, texture: Texture2D, point: Vector3, pixel_size: float) -> void:
	var prop := Sprite3D.new()
	prop.texture = texture
	prop.position = point
	prop.pixel_size = pixel_size
	prop.shaded = true
	prop.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	prop.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	parent.add_child(prop)


func update_course(distance: float, time: float) -> void:
	for obstacle: Obstacle in obstacles:
		var ahead := -obstacle.origin.z - distance
		obstacle.model.visible = ahead > -25.0 and ahead < 490.0
		if obstacle.model.visible and obstacle.kind == Kind.BALLOON:
			var phase := time * 0.81 + obstacle.phase
			obstacle.model.position = obstacle.origin + Vector3(sin(phase) * 1.12, cos(phase * 1.43) * 0.60, 0)
			obstacle.model.rotation.z = cos(phase) * 0.06
	for index in gates.size():
		var ahead: float = ROUTE[index].x - distance
		gates[index].visible = ahead > 0.0 and ahead < 280.0
	finish_gate.visible = DISTANCE - distance < 330.0


func focus_gate(index: int) -> void:
	if index == _focused_gate:
		return
	if _focused_gate >= 0 and _focused_gate < gates.size():
		var previous := gates[_focused_gate]
		previous.hoop.material_override = _gate_material
		previous.energy.set_shader_parameter(&"tint", GATE_COLOR)
		previous.energy.set_shader_parameter(&"strength", 0.78)
	_focused_gate = index
	if index >= 0 and index < gates.size():
		var upcoming := gates[index]
		upcoming.hoop.material_override = _next_material
		upcoming.energy.set_shader_parameter(&"tint", NEXT_COLOR)
		upcoming.energy.set_shader_parameter(&"strength", 1.20)


static func place(parent: Node3D, asset: PackedScene, point: Vector3, size: float) -> Node3D:
	var model := asset.instantiate() as Node3D
	model.position = point
	model.scale = Vector3.ONE * size
	parent.add_child(model)
	return model


func _make_obstacles() -> void:
	# These landmarks frame the recommended line while leaving room to fly wide.
	for i in range(9):
		var gate: Vector3 = ROUTE[i]
		for offset in [-8.0, 8.0]:
			var tree := (i + int(offset > 0)) % 2
			_add_obstacle(Kind.TREE, tree, Vector3(gate.y + offset, -15.0, -gate.x - offset * 0.35), 1.45 + i * 0.045)
		var exit := _line_at(i, 28.0)
		var side := -1.0 if exit.x < 0 else 1.0
		_add_obstacle(Kind.TREE, i % 2, Vector3(exit.x + side * 7.0, -15, -gate.x - 28), 1.68)
	for i in range(9, 18):
		var gate: Vector3 = ROUTE[i]
		var side := 1.0 if gate.y <= 0 else -1.0
		_add_obstacle(Kind.PEAK, 0, Vector3(gate.y + side * 18, -15, -gate.x + 3), 1.35)
		var exit := _line_at(i, 16.0)
		_add_obstacle(Kind.PEAK, 0, Vector3(exit.x - side * 21, -15, -gate.x - 16), 1.25)
		if i >= 14:
			exit = _line_at(i, 39.0)
			_add_obstacle(Kind.BALLOON, i % 2, Vector3(exit.x + side * 7.0, exit.y + 4.0, -gate.x - 39), 0.91)
	for i in range(18, ROUTE.size()):
		var gate: Vector3 = ROUTE[i]
		var side := 1.0 if i % 2 == 0 else -1.0
		_add_obstacle(Kind.BALLOON, i % 2, Vector3(gate.y + side * 8.2, gate.z + 1.8, -gate.x + 3), 1.12)
		_add_obstacle(Kind.BALLOON, (i + 1) % 2, Vector3(gate.y - side * 8.8, gate.z - 2.8, -gate.x - 9), 1.04)
		var exit := _line_at(i, 39.0)
		_add_obstacle(Kind.BALLOON, i % 2, Vector3(exit.x + side * 7.3, exit.y - 2.0, -gate.x - 39), 1.06)


func _line_at(after_gate: int, ahead: float) -> Vector2:
	var current: Vector3 = ROUTE[after_gate]
	var next := Vector3(DISTANCE, FINISH.x, FINISH.y)
	if after_gate + 1 < ROUTE.size():
		next = ROUTE[after_gate + 1]
	var amount := smoothstep(0.0, next.x - current.x, ahead)
	return Vector2(current.y, current.z).lerp(Vector2(next.y, next.z), amount)


func _add_obstacle(kind: Kind, variant: int, point: Vector3, size: float) -> void:
	var obstacle := Obstacle.new()
	var asset: PackedScene
	match kind:
		Kind.TREE: asset = SPRUCE if variant == 0 else PINE
		Kind.PEAK: asset = PEAK
		Kind.BALLOON: asset = EMBER if variant == 0 else JADE
	obstacle.model = place(self, asset, point, size)
	obstacle.model.rotation.y = fposmod(-point.z * 0.737, TAU)
	obstacle.origin = point
	obstacle.kind = kind
	obstacle.variant = variant
	obstacle.size = size
	obstacle.phase = -point.z * 0.239
	obstacles.append(obstacle)


func _create_environment() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	var sky := Sky.new()
	var shader := ShaderMaterial.new()
	shader.shader = SKY
	sky.sky_material = shader
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#a2b9ec")
	environment.ambient_light_energy = 0.52
	environment.fog_enabled = true
	environment.fog_light_color = Color("#9297bd")
	environment.fog_density = 0.0021
	environment.fog_sky_affect = 0.025
	environment.adjustment_enabled = true
	environment.adjustment_brightness = 1.07
	environment.adjustment_contrast = 1.12
	environment.adjustment_saturation = 1.26
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-28, 145, 0)
	sun.light_energy = 1.45
	sun.light_color = Color("#ffd091")
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-37, -27, 0)
	fill.light_energy = 0.43
	fill.light_color = Color("#9ec8ff")
	add_child(fill)


func _create_landscape() -> void:
	var ground := PlaneMesh.new()
	ground.size = Vector2(1450, DISTANCE + 1600)
	var ground_material := ShaderMaterial.new()
	ground_material.shader = SURFACE
	var meadow := MeshInstance3D.new()
	meadow.mesh = ground
	meadow.material_override = ground_material
	meadow.position = Vector3(0, -15, -DISTANCE * 0.5)
	add_child(meadow)
	var rng := RandomNumberGenerator.new()
	rng.seed = 573024
	var spruce_transforms: Array[Transform3D] = []
	var pine_transforms: Array[Transform3D] = []
	var peak_transforms: Array[Transform3D] = []
	for i in range(610):
		var side := -1 if i % 2 == 0 else 1
		var distance := rng.randf_range(-35.0, DISTANCE + 155)
		var altitude := rng.randf_range(0.72, 1.48)
		var x := side * rng.randf_range(27, 93)
		var pose := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * altitude),
			Vector3(x, -15.0, -distance))
		if i % 3 == 0:
			pine_transforms.append(pose)
		else:
			spruce_transforms.append(pose)
	for i in range(161):
		var side := -1 if i % 2 == 0 else 1
		var width := rng.randf_range(1.6, 3.45)
		var distance := i * 20.0 + rng.randf_range(-23, 23)
		var pass_offset := 0.0 if distance > 700.0 and distance < 1570.0 else 40.0
		var x := side * (28 + width * 19.0 + pass_offset + rng.randf_range(0.0, 115.0))
		var pose := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * width),
			Vector3(x, -16, -distance))
		peak_transforms.append(pose)
	_scatter(SPRUCE, spruce_transforms)
	_scatter(PINE, pine_transforms)
	_scatter(PEAK, peak_transforms)


func _scatter(scene: PackedScene, transforms: Array[Transform3D]) -> void:
	var source := scene.instantiate() as Node3D
	for node: Node in source.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var local := mesh.transform
		var parent := mesh.get_parent() as Node3D
		while parent != source:
			local = parent.transform * local
			parent = parent.get_parent() as Node3D
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh.mesh
		batch.instance_count = transforms.size()
		for index in transforms.size():
			batch.set_instance_transform(index, transforms[index] * local)
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = batch
		add_child(instance)
	source.free()


func _make_ring(point: Vector3, radius: float, phase: float, finish := false) -> FlightRing:
	var gate := FlightRing.new()
	gate.position = point
	add_child(gate)
	var ring := TorusMesh.new()
	ring.inner_radius = radius - (0.12 if finish else 0.085)
	ring.outer_radius = radius + (0.12 if finish else 0.085)
	ring.ring_segments = 10
	ring.rings = 48
	gate.hoop = MeshInstance3D.new()
	gate.hoop.mesh = ring
	gate.hoop.material_override = _finish_material if finish else _gate_material
	gate.hoop.rotation.x = PI * 0.5
	gate.add_child(gate.hoop)
	var margin := 1.55 if finish else 1.20
	gate.energy = ShaderMaterial.new()
	gate.energy.shader = RING_ENERGY
	gate.energy.set_shader_parameter(&"tint", FINISH_COLOR if finish else GATE_COLOR)
	gate.energy.set_shader_parameter(&"radius", radius)
	gate.energy.set_shader_parameter(&"margin", margin)
	gate.energy.set_shader_parameter(&"strength", 1.33 if finish else 0.78)
	gate.energy.set_shader_parameter(&"phase", phase)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * (radius + margin) * 2.0
	var halo := MeshInstance3D.new()
	halo.mesh = quad
	halo.material_override = gate.energy
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gate.add_child(halo)
	var glint := BoxMesh.new()
	glint.size = Vector3(0.34, 0.34, 0.19) if finish else Vector3(0.22, 0.22, 0.11)
	for i in range(8):
		var angle := TAU * i / 8.0
		var star := MeshInstance3D.new()
		star.mesh = glint
		star.material_override = _finish_material if finish else _next_material
		star.position = Vector3(cos(angle), sin(angle), 0) * radius
		star.rotation.z = PI * 0.25
		gate.add_child(star)
	return gate


func _glow(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 0.65
	return material
