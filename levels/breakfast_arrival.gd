extends Node2D
## Room-owned choreography: changing rooms safely removes the entire sequence.

signal egg_released
signal completed

const CLOSED = preload("res://assets/echo_valley/breakfast/bundle_closed.png")
const LOOSE = preload("res://assets/echo_valley/breakfast/bundle_loose.png")
const OPEN = preload("res://assets/echo_valley/breakfast/bundle_open.png")
const EGG = preload("res://assets/echo_valley/breakfast/egg.png")
const CATCH = preload("res://assets/echo_valley/breakfast/catch.png")
const RUN = [preload("res://assets/echo_valley/breakfast/run_0.png"), preload("res://assets/echo_valley/breakfast/run_1.png")]
const DURATION := 9.0

var elapsed := 0.0
var phase := &"closed"
var finished := false
var focus := Vector2(230, 164)
var bundle: Sprite2D
var egg: Sprite2D
var creature: Sprite2D
var _released := false


func _ready() -> void:
	z_index = 4
	bundle = _sprite(CLOSED, 25.0)
	bundle.position = Vector2(204, 217)
	bundle.hide() # The closed bundle is already drawn in Katya's holding pose.
	egg = _sprite(EGG, 11.0)
	egg.hide()
	creature = _sprite(CATCH, 49.0)
	creature.hide()


func _sprite(texture: Texture2D, width: float) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.scale = Vector2.ONE * width / texture.get_width()
	add_child(sprite)
	return sprite


func _texture(sprite: Sprite2D, texture: Texture2D, width: float) -> void:
	sprite.texture = texture
	sprite.scale = Vector2.ONE * width / texture.get_width()


func _hop(start: Vector2, finish: Vector2, progress: float, height: float) -> Vector2:
	return start.lerp(finish, progress) - Vector2(0, sin(progress * PI) * height)


func advance(delta: float) -> void:
	if finished:
		return
	elapsed += delta
	var t := elapsed
	if t < 2.5:
		return
	bundle.show()
	if t < 3.15:
		phase = &"untying"
		_texture(bundle, LOOSE, lerpf(25, 35, (t - 2.5) / 0.65))
		bundle.rotation = sin(t * 25.0) * 0.09
	else:
		_texture(bundle, OPEN, 42.0)
		bundle.rotation = 0.0
		phase = &"open"
	if t >= 3.65:
		if not _released:
			_released = true
			egg_released.emit()
		egg.show()
		phase = &"falling"
		var fall := clampf((t - 3.65) / 0.55, 0.0, 1.0)
		egg.position = Vector2(211, 214).lerp(Vector2(244, 250), fall)
		egg.position.y -= sin(fall * PI) * 9.0
		egg.rotation = fall * 1.7
	if t >= 4.2:
		phase = &"rolling"
		var roll := clampf((t - 4.2) / 1.35, 0.0, 1.0)
		egg.position = Vector2(244, 250).lerp(Vector2(425, 254), roll)
		egg.position.y += sin(roll * PI) * 14.0 - absf(sin(roll * PI * 3.0)) * 5.0
		egg.rotation = 1.7 + roll * TAU * 2.0
		focus.x = lerpf(230, 470, roll)
	if t >= 4.55:
		creature.show()
		creature.flip_h = true
		var approach := clampf((t - 4.55) / 1.0, 0.0, 1.0)
		var feet := _hop(Vector2(662, 251), Vector2(443, 276), approach, 23.0)
		_texture(creature, CATCH, 49.0)
		creature.position = feet - Vector2(0, creature.texture.get_height() * creature.scale.y * 0.5)
	if t >= 5.55:
		phase = &"caught"
		egg.rotation = 0.15
		egg.position = Vector2(425, 254)
	if t >= 6.1:
		phase = &"escaping"
		creature.flip_h = false
		var escape := clampf((t - 6.1) / 2.65, 0.0, 1.0)
		var x := lerpf(443, 1050, escape)
		var floor_y := lerpf(276, 251, clampf((x - 443) / 138, 0.0, 1.0))
		if x > 698:
			floor_y = 256.0
		var bounce := absf(sin((t - 6.1) * 15.0)) * 6.0
		# Short leaps carry the thief over the same gaps the player crosses.
		for gap: Vector2 in [Vector2(490, 565), Vector2(690, 770)]:
			if x > gap.x and x < gap.y:
				bounce += sin((x - gap.x) / (gap.y - gap.x) * PI) * 19.0
		_texture(creature, RUN[floori((t - 6.1) * 10.0) % 2], 49.0)
		creature.position = Vector2(x, floor_y - bounce - creature.texture.get_height() * creature.scale.y * 0.5)
		egg.position = Vector2(x + 13, floor_y - bounce - 22)
		focus.x = x + 32.0
	if t >= DURATION:
		phase = &"escaped"
		finished = true
		bundle.hide()
		creature.hide()
		egg.hide()
		completed.emit()
