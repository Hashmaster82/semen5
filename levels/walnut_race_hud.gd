extends Control

var speed_effect := 0.0
var animation_time := 0.0


func _draw() -> void:
	var center := size * Vector2(0.5, 0.43)
	for i in range(32):
		var angle := i * TAU / 32.0 + sin(i * 21.41) * 0.085
		var direction := Vector2(cos(angle), sin(angle))
		var progress := fposmod(animation_time * (0.48 + speed_effect * 1.1) + sin(i * 17.3) * 6.0, 1.0)
		var radius := lerpf(0.55, 1.15, progress)
		var start := center + direction * size * 0.5 * radius
		var length := (7.0 + 16.0 * speed_effect) * progress
		var opacity := sin(progress * PI) * speed_effect * 0.31
		draw_line(start, start + direction * length, Color(1.0, 0.93, 0.75, opacity), 1.0, true)
