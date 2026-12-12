extends Node3D

const JAY := preload("res://assets/garden/models/jay.glb")
const SWALLOW := preload("res://assets/garden/models/swallow.glb")

enum Species { JAY, SWALLOW }

# Start-distance, species and side of approach for each flock.
const PASSES := [
	Vector3(38, Species.SWALLOW, -1), Vector3(318, Species.JAY, 1),
	Vector3(604, Species.SWALLOW, -1), Vector3(860, Species.JAY, -1),
	Vector3(1145, Species.SWALLOW, 1), Vector3(1439, Species.SWALLOW, -1),
	Vector3(1652, Species.JAY, 1), Vector3(1952, Species.SWALLOW, -1),
	Vector3(2269, Species.SWALLOW, 1),
]
const PASS_TIME := 2.6

class Bird:
	var body: Node3D
	var left_wing: Node3D
	var right_wing: Node3D
	var formation: Vector3
	var phase: float


var _jays: Array[Bird] = []
var _swallows: Array[Bird] = []
var _active: Array[Bird] = []
var _next_pass := 0
var _flight_time := 0.0
var _origin := Vector3.ZERO
var _side := 1.0
var _species := Species.JAY


func _ready() -> void:
	_jays = _make_flock(JAY, 5, 1.14)
	_swallows = _make_flock(SWALLOW, 8, 0.94)


func advance(distance: float, position_on_course: Vector2, speed: float, delta: float) -> void:
	if _next_pass < PASSES.size() and distance >= PASSES[_next_pass].x:
		_start(PASSES[_next_pass], position_on_course, speed)
		_next_pass += 1
	if _active.is_empty():
		return
	_flight_time += delta
	if _flight_time >= PASS_TIME:
		_hide_flock()
		return
	var time := _flight_time
	var frequency := 5.8 if _species == Species.JAY else 9.5
	var banking := sin(time * 2.15)
	for bird: Bird in _active:
		var beat := (frequency * time + bird.phase) * TAU
		var offset := Vector3(
			_side * (18.0 - time * 13.0 + bird.formation.x),
			sin(time * 2.15 + bird.phase) * 0.55 + bird.formation.y + sin(beat) * 0.043,
			time * 12.0 + bird.formation.z)
		var direction := Vector3(-_side * 13.0, cos(time * 2.15 + bird.phase) * 1.15, 12.0)
		var point := _origin + offset
		bird.body.look_at_from_position(point, point + direction, Vector3.UP, true)
		bird.body.rotate_object_local(Vector3.BACK, _side * banking * 0.19)
		var glide := lerpf(0.16, 0.94, smoothstep(-0.3, 0.5, sin(time * 5.2 + bird.phase * TAU)))
		bird.left_wing.rotation.z = -sin(beat) * glide
		bird.right_wing.rotation.z = -bird.left_wing.rotation.z
		bird.body.show()


func reset(distance: float) -> void:
	_hide_flock()
	_next_pass = 0
	while _next_pass < PASSES.size() and PASSES[_next_pass].x < distance:
		_next_pass += 1


func _start(flight: Vector3, position_on_course: Vector2, speed: float) -> void:
	_hide_flock()
	_species = int(flight.y) as Species
	_side = flight.z
	_flight_time = 0.0
	_origin = Vector3(position_on_course.x, maxf(10.8, position_on_course.y + 4.25),
		-flight.x - 1.49 * (speed + 12.0))
	_active = _jays if _species == Species.JAY else _swallows


func _hide_flock() -> void:
	for bird: Bird in _active:
		bird.body.hide()
	_active = []


func _make_flock(scene: PackedScene, count: int, size: float) -> Array[Bird]:
	var birds: Array[Bird] = []
	for index in count:
		var bird := Bird.new()
		bird.body = scene.instantiate() as Node3D
		bird.body.scale = Vector3.ONE * size * (0.88 + 0.14 * fposmod(index * 0.77, 1.0))
		add_child(bird.body)
		bird.left_wing = bird.body.get_node("Body/WingL")
		bird.right_wing = bird.body.get_node("Body/WingR")
		var row := ceili(index * 0.5)
		var side := -1.0 if index % 2 else 1.0
		bird.formation = Vector3(row * 1.34 + side * row * 0.62,
			fposmod(index * 0.87, 1.4) - 0.41, side * row * 1.42 - row * 0.67)
		bird.phase = fposmod(index * 0.217, 1.0)
		bird.body.hide()
		birds.append(bird)
	return birds
