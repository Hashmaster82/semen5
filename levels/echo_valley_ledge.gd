extends AnimatableBody2D

const EDGE := Color("d6b49d")
const LIP := Color("86708a")
const LIT := Color("ffd997")
const STEP_ART = preload("res://assets/echo_valley/slate_step.png")
const STEP_REGION := Rect2(20, 107, 728, 175)
const RAISED_SLAB = preload("res://assets/echo_valley/ornate/raised_slab.png")

enum State { HIDDEN, APPROACHING, RAISED, SINKING }

var wave: StringName
var lag: float
var slab: Rect2

var _collision: CollisionShape2D
var _elapsed := 0.0
var _hold := 0.0
var _armed := false


func configure(rect: Rect2, group: StringName, delay: float) -> void:
	slab = rect
	wave = group
	lag = delay
	sync_to_physics = false
	position = rect.position + Vector2(0, 24)
	_collision = CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	_collision.shape = shape
	_collision.position = rect.size * 0.5
	_collision.disabled = true
	add_child(_collision)


func arm(hold: float) -> void:
	_elapsed = -lag
	_hold = hold
	_armed = true


func advance(delta: float) -> void:
	if not _armed:
		return
	_elapsed += delta
	var lift := 0.0
	if _elapsed >= 0.0:
		lift = clampf(_elapsed / 0.17, 0.0, 1.0)
	if _elapsed >= _hold:
		lift = 1.0 - clampf((_elapsed - _hold) / 0.32, 0.0, 1.0)
	position.y = roundf(slab.position.y + (1.0 - lift) * 24.0)
	var solid := lift > 0.64
	if _collision.disabled == solid:
		_collision.set_deferred("disabled", not solid)
	_armed = _elapsed < _hold + 0.32
	queue_redraw()


func current_state() -> State:
	if not _armed:
		return State.HIDDEN
	if _elapsed < 0.12:
		return State.APPROACHING
	if _elapsed >= _hold - 0.55:
		return State.SINKING
	return State.RAISED


func lifetime_fraction() -> float:
	return clampf(1.0 - _elapsed / maxf(_hold, 0.01), 0.0, 1.0)


func _draw() -> void:
	var width := slab.size.x
	var height := slab.size.y
	var raised := _armed and _elapsed >= 0.0 and _elapsed < _hold + 0.32
	if not raised:
		var fade := 0.46
		var warning := _armed and _elapsed >= -0.5
		if warning:
			fade = 0.63 + sin(_elapsed * 33.0) * 0.17
		var mark_y := slab.position.y - position.y
		draw_dashed_line(Vector2(1, mark_y), Vector2(width - 1, mark_y), Color(LIT if warning else LIP, fade), 2.0, 5.0)
		if warning:
			for bit in range(7):
				var offset := fposmod((_elapsed + 0.5) * 30.0 + bit * 3.5, 13.0)
				var x := width * (bit + 1.0) / 8.0
				draw_rect(Rect2(x, mark_y - offset, 2.0, 2.0), Color(LIT, 0.84 - offset / 19.0))
		return
	var face := Rect2(0, -4, width, height + 7.0)
	draw_texture_rect(RAISED_SLAB, face, false)
	draw_rect(Rect2(5, 5, width - 10, 2), Color("352840c9"))
	draw_rect(Rect2(5, 5, (width - 10) * lifetime_fraction(), 2), LIT)
	if _elapsed > _hold - 0.72:
		for bit in range(5):
			var drop := fposmod(_elapsed * 35.0 + bit * 8.0, 18.0)
			draw_rect(Rect2(bit * width * 0.21 + 2.0, 4.0 + drop, 2, 2), Color(EDGE, 1.0 - drop / 20.0))
