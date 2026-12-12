extends Node3D
## One group flies across the clearing at each stage of the approach.

const SCENES := [
	preload("res://assets/garden/models/robin.glb"),
	preload("res://assets/garden/models/jay.glb"),
	preload("res://assets/garden/models/swallow.glb"),
]
const TRIGGERS := [31.7, 17.5, 5.0]
const GROUP_SIZES := [1, 2, 3]
const FREQUENCIES := [9.0, 5.6, 11.5]

class Bird:
	var model: Node3D
	var left: Node3D
	var right: Node3D
	var flight_time := 0.0
	var origin: Vector3
	var kind: int
	var index: int

var _birds: Array[Bird] = []
var _next_group := 0


func _ready() -> void:
	for kind in SCENES.size():
		for index in GROUP_SIZES[kind]:
			var bird := Bird.new()
			bird.kind = kind
			bird.index = index
			bird.model = SCENES[kind].instantiate()
			add_child(bird.model)
			bird.left = bird.model.get_node("Body/WingL")
			bird.right = bird.model.get_node("Body/WingR")
			bird.model.scale = Vector3.ONE * [1.23, 1.45, 1.18][kind]
			bird.model.hide()
			_birds.append(bird)


func advance(player: Vector3, approaching: bool, delta: float) -> void:
	if approaching and _next_group < TRIGGERS.size() and player.z < TRIGGERS[_next_group]:
		for bird in _birds:
			if bird.kind == _next_group:
				bird.origin = Vector3(0, 1.63 + bird.kind * 0.29, player.z - 4.0)
				bird.flight_time = -0.31 * bird.index
				bird.model.show()
		_next_group += 1
	for bird in _birds:
		if not bird.model.visible:
			continue
		bird.flight_time += delta
		var t := bird.flight_time / 3.35
		if t >= 1.0:
			bird.model.hide()
			continue
		var side := -1.0 if bird.kind == 1 else 1.0
		var phase: float = TAU * (FREQUENCIES[bird.kind] * bird.flight_time + bird.index * 0.23)
		var wave := sin(t * PI)
		var glide := 0.19 if bird.kind == 1 and t > 0.30 and t < 0.66 else 0.88
		bird.model.position = bird.origin + Vector3(
			side * (lerpf(-9.8, 9.8, t) - bird.index * 0.37),
			wave * (0.70 + 0.12 * bird.kind) + 0.24 * bird.index + sin(phase) * 0.039,
			-6.2 * t - bird.index * 0.88)
		bird.model.rotation = Vector3(-0.17 * cos(t * PI), side * 1.89, side * wave * 0.23)
		bird.left.rotation.z = -sin(phase) * glide
		bird.right.rotation.z = -bird.left.rotation.z
