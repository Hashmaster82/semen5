extends RefCounted
## Shared generated poses and boarding choreography for both walnut departures.

const RUN := [
	preload("res://assets/characters/hd/katya_run_0.png"),
	preload("res://assets/characters/hd/katya_run_1.png"),
	preload("res://assets/characters/hd/katya_run_2.png"),
	preload("res://assets/characters/hd/katya_run_3.png"),
]
const CROUCH = preload("res://assets/characters/hd/katya_crouch.png")
const SIT = preload("res://assets/characters/hd/katya_sit.png")
const RIM = preload("res://assets/characters/hd/walnut_front.png")


static func prepare_cockpit(walnut: Sprite2D, girl: Sprite2D, cat: CharacterBody2D) -> Vector2:
	walnut.z_index = 1
	girl.z_index = 2
	cat.z_index = 2
	if not walnut.has_node("FrontRim"):
		var rim := Sprite2D.new()
		rim.name = "FrontRim"
		rim.texture = RIM
		rim.offset = walnut.offset
		rim.z_index = 2
		walnut.add_child(rim)
	return walnut.position + walnut.offset * walnut.scale


static func pose(sprite: Sprite2D, texture: Texture2D) -> void:
	sprite.texture = texture
	sprite.scale = Vector2.ONE * 0.25
	sprite.offset = Vector2(-160, -320)


static func stride(progress: float, sprite: Sprite2D, start: Vector2, finish: Vector2, duration: float) -> void:
	sprite.flip_h = finish.x < start.x
	pose(sprite, RUN[floori(progress * duration * 10.0) % RUN.size()])
	sprite.position = start.lerp(finish, progress)


static func run_to(host: Node, sprite: Sprite2D, finish: Vector2, duration: float) -> Tween:
	var tween := host.create_tween()
	tween.tween_method(stride.bind(sprite, sprite.position, finish, duration), 0.0, 1.0, duration)
	return tween


static func arc(progress: float, passenger: Node2D, start: Vector2, finish: Vector2, height: float) -> void:
	passenger.position = start.lerp(finish, progress) + Vector2(0, -sin(progress * PI) * height)


static func sit_cat(cat: CharacterBody2D) -> void:
	cat.sprite.play(&"purr")
	cat.sprite.pause()
	cat.sprite.frame = 0


static func board(host: Node, girl: Sprite2D, cat: CharacterBody2D, girl_seat: Vector2, cat_seat: Vector2) -> Tween:
	cat.accepts_input = false
	cat.velocity = Vector2.ZERO
	cat.set_physics_process(false)
	cat.sprite.flip_h = false
	cat.sprite.play(&"idle")
	girl.flip_h = false
	pose(girl, CROUCH)
	var tween := host.create_tween()
	tween.tween_interval(0.18)
	tween.tween_callback(pose.bind(girl, RUN[3]))
	tween.tween_method(arc.bind(girl, girl.position, girl_seat, 27.0), 0.0, 1.0, 0.58)
	tween.tween_callback(pose.bind(girl, CROUCH))
	tween.tween_interval(0.12)
	tween.tween_callback(pose.bind(girl, SIT))
	tween.tween_callback(cat.sprite.play.bind(&"jump"))
	tween.tween_method(arc.bind(cat, cat.position, cat_seat, 17.0), 0.0, 1.0, 0.36)
	tween.tween_callback(sit_cat.bind(cat))
	tween.tween_interval(0.55)
	return tween
