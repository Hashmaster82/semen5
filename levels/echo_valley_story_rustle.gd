extends Node2D

const HOLD = preload("res://assets/echo_valley/shout_rustle/hold.png")
const BITE = preload("res://assets/echo_valley/shout_rustle/bite.png")
const THANKS = preload("res://assets/echo_valley/shout_rustle/thanks.png")
const UNFURL = preload("res://assets/echo_valley/shout_rustle/unfurl.png")
const FLY = preload("res://assets/echo_valley/shout_rustle/fly.png")
const CRUNCH = preload("res://assets/echo_valley/shout_rustle/crunch.ogg")
const LAUGH = preload("res://assets/echo_valley/shout_rustle/laugh.ogg")
const CHEW_PERIOD := 1.65
const OPEN_TIME := 0.72
const FLIGHT_TIME := 1.70
const SPRITE_SCALE := 0.25

enum Phase { EATING, LISTENING, THANKING, OPENING, FLYING, GONE }

var stays_for_breakfast := false
var approach_handled := false

var _phase := Phase.EATING
var _age := 0.0
var _sprite := Sprite2D.new()
var _sound := AudioStreamPlayer2D.new()
var _launch_point: Vector2


func _ready() -> void:
	z_index = 2
	_launch_point = position
	_sprite.centered = false
	_sprite.scale = Vector2.ONE * SPRITE_SCALE
	add_child(_sprite)
	_pose(HOLD)
	_sound.max_distance = 480.0
	_sound.attenuation = 0.65
	add_child(_sound)


func advance(delta: float, hero: Vector2) -> bool:
	_age += delta
	match _phase:
		Phase.EATING:
			var reach := 125.0 if stays_for_breakfast else 65.0
			if not approach_handled and hero.distance_to(_launch_point) < reach:
				approach_handled = true
				_age = 0.0
				if stays_for_breakfast:
					_phase = Phase.LISTENING
					_sound.stop()
					_pose(HOLD)
				else:
					_phase = Phase.OPENING
					_pose(UNFURL)
				return true
			var chew := fposmod(_age, CHEW_PERIOD)
			var biting := chew >= 0.28 and chew < 0.70
			if biting and _sprite.texture != BITE:
				_play(CRUNCH, -17.0)
			_pose(BITE if biting else HOLD)
		Phase.THANKING:
			_pose(THANKS if fposmod(_age, 0.22) < 0.12 else HOLD)
		Phase.OPENING:
			if _age >= OPEN_TIME:
				_phase = Phase.FLYING
				_age = 0.0
				_pose(FLY)
				_play(LAUGH, -7.0)
		Phase.FLYING:
			var progress := clampf(_age / FLIGHT_TIME, 0.0, 1.0)
			position = _launch_point + Vector2(sin(progress * 4.4) * 15.0 + progress * 27.0,
				-390.0 * pow(progress, 1.35))
			rotation = sin(progress * 9.0) * 0.09
			if progress >= 1.0:
				_phase = Phase.GONE
				_sprite.hide()
	return false


func on_dialogue_finished() -> bool:
	if _phase == Phase.LISTENING:
		_phase = Phase.THANKING
		_age = 0.0
		return true
	if _phase == Phase.THANKING:
		_phase = Phase.EATING
		_age = 0.0
		_pose(HOLD)
	return false


func _pose(texture: Texture2D) -> void:
	if _sprite.texture == texture:
		return
	_sprite.texture = texture
	_sprite.offset = Vector2(-texture.get_width() * 0.5, -texture.get_height())


func _play(stream: AudioStream, volume: float) -> void:
	_sound.stream = stream
	_sound.volume_db = volume
	_sound.play()
