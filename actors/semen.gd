extends CharacterBody2D

signal swiped(origin: Vector2, direction: int)

const SPEED := 166.0
const ACCELERATION := 1450.0
const AIR_ACCELERATION := 850.0
const GRAVITY := 760.0
const JUMP_SPEED := 307.0
const COYOTE_WINDOW := 0.10
const JUMP_BUFFER := 0.12

var facing := 1
var accepts_input := true
var is_purring := false
var _coyote := 0.0
var _buffer := 0.0
var _air_time := 0.0
var _landing := 0.0
var _swiping := false

@onready var sprite: AnimatedSprite2D = $Sprite


func _ready() -> void:
	sprite.frame_changed.connect(_on_frame_changed)
	sprite.animation_finished.connect(_on_animation_finished)


func _physics_process(delta: float) -> void:
	var grounded := is_on_floor()
	var axis := Input.get_axis(&"move_left", &"move_right") if accepts_input else 0.0
	_coyote = COYOTE_WINDOW if grounded else maxf(0.0, _coyote - delta)
	_buffer = maxf(0.0, _buffer - delta)
	_landing = maxf(0.0, _landing - delta)

	if accepts_input and Input.is_action_just_pressed(&"jump"):
		_buffer = JUMP_BUFFER

	if not _swiping:
		if axis != 0.0:
			facing = 1 if axis > 0.0 else -1
			sprite.flip_h = facing < 0
		if accepts_input and Input.is_action_just_pressed(&"swipe"):
			_swiping = true
			sprite.play(&"swipe")

	var acceleration := ACCELERATION if grounded else AIR_ACCELERATION
	var target_speed := axis * SPEED
	if _swiping and grounded:
		target_speed *= 0.38
	velocity.x = move_toward(velocity.x, target_speed, acceleration * delta)

	if not grounded:
		velocity.y = minf(velocity.y + GRAVITY * delta, 430.0)
		_air_time += delta
	if accepts_input and _buffer > 0.0 and _coyote > 0.0:
		velocity.y = -JUMP_SPEED
		_buffer = 0.0
		_coyote = 0.0
		_air_time = 0.0
		_landing = 0.0

	move_and_slide()
	if is_on_floor() and not grounded and _air_time > 0.12:
		_landing = 0.09

	_update_sprite()


func respawn(at: Vector2) -> void:
	global_position = at
	velocity = Vector2.ZERO
	_coyote = 0.0
	_buffer = 0.0
	_air_time = 0.0
	_landing = 0.0
	_swiping = false
	is_purring = false
	facing = 1
	sprite.flip_h = false
	sprite.play(&"idle")
	reset_physics_interpolation()


func _update_sprite() -> void:
	if _swiping:
		return
	if is_purring and is_on_floor():
		sprite.play(&"purr")
		return
	if not is_on_floor():
		var pose := 2
		if velocity.y < -80.0:
			pose = 0 if _air_time < 0.06 else 1
		_show_jump_pose(pose)
	elif _landing > 0.0:
		_show_jump_pose(3)
	else:
		sprite.play(&"walk" if absf(velocity.x) > 16.0 else &"idle")


func _show_jump_pose(pose: int) -> void:
	if sprite.animation != &"jump":
		sprite.animation = &"jump"
		sprite.pause()
	sprite.frame = pose


func _on_frame_changed() -> void:
	if _swiping and sprite.animation == &"swipe" and sprite.frame == 2:
		swiped.emit(global_position + Vector2(facing * 24.0, -16.0), facing)


func _on_animation_finished() -> void:
	if sprite.animation == &"swipe":
		_swiping = false
