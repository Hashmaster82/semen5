extends Node3D

const EMBER := preload("res://assets/walnut_race/balloon_ember.glb")
const JADE := preload("res://assets/walnut_race/balloon_jade.glb")
const FLYBY_SECONDS := 3.85
const BASKET_FLOOR := Vector3(0, -5.87, 0.17)

const VISITORS := [
	{ "distance": 448.0, "side": 1.0, "balloon": EMBER, "actor": preload("res://assets/walnut_race/guest_fox.glb"),
		"laugh": preload("res://assets/walnut_race/guest_fox_laugh.ogg") }, # Серый лисёнок
	{ "distance": 1090.0, "side": -1.0, "balloon": JADE, "actor": preload("res://assets/walnut_race/guest_viktozar.glb"),
		"laugh": preload("res://assets/walnut_race/guest_viktozar_laugh.ogg") }, # Виктозар
	{ "distance": 1812.0, "side": 1.0, "balloon": JADE, "actor": preload("res://assets/walnut_race/guest_rustle.glb"),
		"laugh": preload("res://assets/echo_valley/shout_rustle/laugh.ogg") }, # Маленький шорох
	{ "distance": 2230.0, "side": -1.0, "balloon": EMBER, "actor": preload("res://assets/walnut_race/guest_sonya.glb"),
		"laugh": preload("res://assets/walnut_race/guest_sonya_laugh.ogg") }, # Соня
]

class Visitor:
	var balloon: Node3D
	var actor: Node3D
	var body: Node3D
	var arm: Node3D
	var head: Node3D
	var jaw: Node3D
	var voice: AudioStreamPlayer3D
	var side: float


var _visitors: Array[Visitor] = []
var _active: Visitor
var _next := 0
var _time := 0.0
var _origin := Vector3.ZERO
var _anchor_x := 0.0
var _laughed := false


func _ready() -> void:
	for data: Dictionary in VISITORS:
		var guest := Visitor.new()
		var balloon_scene: PackedScene = data.balloon
		var actor_scene: PackedScene = data.actor
		guest.side = data.side
		guest.balloon = balloon_scene.instantiate() as Node3D
		guest.balloon.scale = Vector3.ONE * 0.80
		add_child(guest.balloon)
		guest.actor = actor_scene.instantiate() as Node3D
		guest.actor.position = BASKET_FLOOR
		guest.actor.scale = Vector3.ONE * 1.52
		guest.balloon.add_child(guest.actor)
		guest.body = guest.actor.get_node("Body")
		guest.arm = guest.body.get_node("Wave")
		guest.head = guest.body.get_node("Head")
		guest.jaw = guest.head.get_node("Jaw")
		guest.voice = AudioStreamPlayer3D.new()
		guest.voice.stream = data.laugh
		guest.voice.position.y = 1.12
		guest.voice.unit_size = 9.0
		guest.voice.max_distance = 46.0
		guest.voice.volume_db = -1.0
		guest.actor.add_child(guest.voice)
		guest.balloon.hide()
		_visitors.append(guest)


func advance(distance: float, flight: Vector2, speed: float, delta: float) -> void:
	if _next < VISITORS.size() and distance >= VISITORS[_next].distance:
		_start(distance, flight, speed)
	if _active == null:
		return
	_time += delta
	if _time >= FLYBY_SECONDS:
		_stop()
		return
	var guest := _active
	var balloon_z := _origin.z + _time * 4.2
	var ahead := -distance - balloon_z
	var approach := 1.0 - smoothstep(14.0, 53.0, ahead)
	var outward := 1.0 - smoothstep(-20.0, 8.0, ahead)
	if ahead > 19.0:
		_anchor_x = lerpf(_anchor_x, flight.x, 1.0 - exp(-2.25 * delta))
	var lateral := lerpf(30.0, 7.6, approach) + 10.0 * outward
	guest.balloon.position = Vector3(_anchor_x + guest.side * lateral,
		_origin.y + sin(_time * 2.0) * 0.45 + outward * 0.70, balloon_z)
	guest.balloon.rotation.z = guest.side * sin(_time * 2.9) * 0.084
	var to_ship := Vector3(flight.x, flight.y, -distance) - guest.actor.global_position
	guest.actor.rotation.y = clampf(atan2(to_ship.x, to_ship.z), -1.29, 1.29)
	if not _laughed and to_ship.length() < 31.0:
		_laughed = true
		guest.voice.play()
	var wave := smoothstep(0.22, 0.83, _time) * (1.0 - smoothstep(2.48, 3.12, _time))
	var beat := sin(_time * 10.8)
	guest.arm.rotation.z = wave * (2.07 + beat * 0.43)
	guest.arm.rotation.x = -0.21 - wave * 0.38
	var chuckle := 0.0
	if guest.voice.playing:
		var audio_time := guest.voice.get_playback_position()
		chuckle = smoothstep(0.0, 0.18, audio_time) * (1.0 - smoothstep(1.24, 1.90, audio_time))
		chuckle *= 0.35 + 0.65 * absf(sin(audio_time * 12.0))
	guest.head.rotation.x = -0.045 - chuckle * 0.23
	guest.head.rotation.z = -guest.side * wave * (0.15 + beat * 0.042)
	guest.jaw.rotation.x = -chuckle * 0.38
	guest.body.position.y = chuckle * 0.045
	guest.balloon.show()


func is_laughing() -> bool:
	return _active != null and _active.voice.playing


func reset(distance: float) -> void:
	_stop()
	_next = 0
	while _next < VISITORS.size() and VISITORS[_next].distance < distance:
		_next += 1


func _start(distance: float, flight: Vector2, speed: float) -> void:
	_stop()
	_active = _visitors[_next]
	_next += 1
	_time = 0.0
	_laughed = false
	_anchor_x = flight.x
	_origin = Vector3(0.0, flight.y + 4.4, -distance - maxf(49.0, speed * 1.91))


func _stop() -> void:
	if _active != null:
		_active.voice.stop()
		_active.balloon.hide()
		_active = null
