extends Node2D

const GOLD := Color("ffe1a5")
const WARM := Color("e9a66d")

@export var show_progress := true
@export var center_height := 31.0

var hits := 0
var active := false
var phase := 0.0
var beat_at := 0.0
var in_window := false
var flash := 0.0
var completed := false


func strike() -> void:
	flash = 1.0


func _process(delta: float) -> void:
	flash = move_toward(flash, 0.0, delta * 3.0)
	queue_redraw()


func _draw() -> void:
	var center := Vector2(0, -center_height)
	if active:
		center += Vector2(29, -7)
		draw_circle(center, 37, Color(0.1, 0.055, 0.15, 0.45))
		draw_arc(center, 16, 0.0, TAU, 24, GOLD, 2.0)
		var radius := lerpf(36, 16, minf(1.0, phase / beat_at))
		if phase > beat_at:
			radius = lerpf(16, 8, (phase - beat_at) / (1.0 - beat_at))
		draw_arc(center, radius, 0.0, TAU, 28, GOLD if in_window else WARM, 3.0)
		if in_window:
			draw_circle(center, 4, GOLD)
	if flash > 0.0:
		var spread := lerpf(60, 13, flash)
		draw_arc(center, spread, 0.0, TAU, 28, Color(GOLD, flash), 2.0)
	if not show_progress:
		return
	for index in range(3):
		var x := float(index - 1) * 12.0
		var color := GOLD if hits > index else Color("67516b")
		draw_rect(Rect2(x - 4, -5, 8, 4), color)
	if completed:
		draw_line(Vector2(-13, -8), Vector2(13, -8), WARM)
