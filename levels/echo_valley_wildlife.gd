extends Node2D

const ASSETS := "res://assets/echo_valley/wildlife/"
const EDGE_MARGIN := 42.0
const FLOCK_FOLLOWERS := 6
const BIRD_FLAP_HZ := {
	&"kingfisher": 8.0,
	&"swift": 8.5,
	&"chough": 5.0,
	&"kestrel": 5.5,
	&"rock_sparrow": 8.0,
	&"raven": 3.8,
	&"magpie": 5.2,
	&"hobby": 5.8,
	&"goldfinch": 8.2,
	&"swallow": 7.5,
}

var _sprite := Sprite2D.new()
var _call := AudioStreamPlayer2D.new()
var _bat := false
var _flap_hz := 9.0
var _delay := 0.0
var _elapsed := 0.0
var _direction := 1.0
var _speed := 1.0
var _origin := Vector2.ZERO
var _size := 1.0
var _called := false
var _flock_species: Array = []
var _next_species := 0
var _followers: Array[Sprite2D] = []
var _flock_count := 0
var _spread := 0.0
var _altitude_drift := 0.0


func _ready() -> void:
	z_index = -2
	add_child(_sprite)
	_sprite.hide()
	for index in range(FLOCK_FOLLOWERS):
		var follower := Sprite2D.new()
		follower.hide()
		add_child(follower)
		_followers.append(follower)
	_call.max_distance = 510.0
	_call.attenuation = 0.75
	_call.panning_strength = 0.85
	add_child(_call)


func configure(species: StringName, bat: bool, flock_species: Array = []) -> void:
	_bat = bat
	_flock_species = flock_species.duplicate()
	_flock_species.shuffle()
	_next_species = 0
	_hide_pass()
	_call.stop()
	if _flock_species.is_empty():
		_set_species(species)
		_delay = randf_range(1.4, 2.6)
	else:
		_delay = randf_range(0.35, 0.75)


func _set_species(species: StringName) -> void:
	_sprite.texture = load("%s%s.png" % [ASSETS, species]) as Texture2D
	_sprite.hframes = 1 if _bat else 2
	_flap_hz = 9.0 if _bat else BIRD_FLAP_HZ[species]
	_call.stream = load("%s%s.ogg" % [ASSETS, species]) as AudioStream
	_call.volume_db = -18.0 if _bat else -16.0


func advance(delta: float, player: Vector2, dark: bool) -> void:
	var view := get_canvas_transform().affine_inverse() * get_viewport_rect()
	if not _sprite.visible:
		_delay -= delta
		if _delay <= 0.0 and (_sprite.texture or not _flock_species.is_empty()):
			_begin_pass(view, player, dark)
		return
	_elapsed += delta
	var distance := _elapsed * _speed
	var beat := fposmod(_elapsed * _flap_hz, 1.0)
	var lift := sin(_elapsed * 2.0) * (13.0 if _bat else 8.0)
	position = _origin + Vector2(distance * _direction, lift)
	position.y += _elapsed * _altitude_drift
	if _bat:
		_sprite.scale.y = _size * (0.83 + sin(beat * TAU) * 0.17)
	else:
		_sprite.frame = 0 if beat < 0.50 else 1
	_sprite.rotation = cos(_elapsed * 2.0) * 0.09 * _direction
	for index in range(_flock_count):
		var follower := _followers[index]
		var rank := floori(index * 0.5) + 1
		var side := -1.0 if index % 2 == 0 else 1.0
		follower.position = Vector2(-_direction * (rank * _spread + side * 7.0),
			side * rank * 11.0 + sin(_elapsed * 3.6 + index) * 4.0)
		follower.frame = int(fposmod(beat + index * 0.31, 1.0) >= 0.5)
		follower.rotation = _sprite.rotation
	var listener_x := player.x if dark else view.get_center().x
	var call_distance := 95.0 if dark else 150.0
	if not _called and absf(position.x - listener_x) < call_distance:
		_called = true
		_call.play()
	if not _is_past_exit(_sprite, view):
		return
	for index in range(_flock_count):
		if not _is_past_exit(_followers[index], view):
			return
	_hide_pass()
	_delay = randf_range(4.5, 8.0) if _flock_species.is_empty() else randf_range(0.25, 0.9)


func _is_past_exit(bird: Sprite2D, view: Rect2) -> bool:
	var bounds := bird.global_transform * bird.get_rect()
	if _direction > 0.0:
		return bounds.position.x > view.end.x + EDGE_MARGIN
	return bounds.end.x < view.position.x - EDGE_MARGIN


func _begin_pass(view: Rect2, player: Vector2, dark: bool) -> void:
	var flock := not _flock_species.is_empty()
	if flock:
		_set_species(_flock_species[_next_species])
		_next_species = (_next_species + 1) % _flock_species.size()
	_direction = 1.0 if randf() > 0.5 else -1.0
	_speed = randf_range(138.0, 176.0) if _bat else randf_range(120.0, 160.0)
	var camera_center := view.get_center()
	var altitude := minf(camera_center.y + 4.0, player.y - randf_range(88.0, 123.0))
	if not _bat:
		altitude = camera_center.y - randf_range(72.0, 103.0)
	elif dark:
		altitude = player.y - randf_range(46.0, 66.0)
	_altitude_drift = 0.0
	if flock:
		_speed = randf_range(181.0, 221.0)
		altitude = camera_center.y - randf_range(39.0, 95.0)
		_altitude_drift = randf_range(-19.0, 4.0)
	var entry_x := view.position.x - EDGE_MARGIN if _direction > 0.0 else view.end.x + EDGE_MARGIN
	_origin = Vector2(entry_x, altitude)
	var span := randf_range(22.0, 34.0) if flock else randf_range(35.0, 46.0)
	_size = span / _sprite.get_rect().size.x
	_elapsed = 0.0
	_called = false
	position = _origin
	_sprite.flip_h = _direction < 0.0
	_sprite.frame = 0
	_sprite.scale = Vector2(_size, _size * (0.83 if _bat else 1.0))
	_sprite.rotation = 0.09 * _direction
	_sprite.show()
	if flock:
		_call.volume_db = -20.0
		_spread = randf_range(23.0, 33.0)
		_flock_count = randi_range(3, FLOCK_FOLLOWERS)
		for index in range(_flock_count):
			var follower := _followers[index]
			follower.texture = _sprite.texture
			follower.hframes = _sprite.hframes
			follower.flip_h = _sprite.flip_h
			follower.scale = Vector2.ONE * _size * randf_range(0.75, 0.98)
			follower.position = Vector2.ZERO
			follower.show()


func _hide_pass() -> void:
	_sprite.hide()
	for index in range(_flock_count):
		_followers[index].hide()
	_flock_count = 0
	_spread = 0.0
