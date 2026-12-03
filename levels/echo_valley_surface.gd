extends RefCounted

const ART = preload("res://assets/echo_valley/ornate/ground.png")
const SHELF = preload("res://assets/echo_valley/ornate/cave_shelf.png")
const SHELF_WALKING_LIP := 33.0
const WALKING_LIP := 40.0
const PREFERRED_SCALE := 0.25
# Crop at matching positions on the wooden posts to keep complete arches and both ends.
const GROUND_COLUMNS := [
	[Vector2i(0, 137), Vector2i(893, 1272)],
	[Vector2i(0, 137), Vector2i(381, 893), Vector2i(1130, 1272)],
	[Vector2i(0, 893), Vector2i(1130, 1272)],
	[Vector2i(0, 1272)],
]


static func paint_shelf(canvas: CanvasItem, floor_rect: Rect2) -> void:
	var width := floor_rect.size.x
	var height := clampf(width * SHELF.get_height() / SHELF.get_width(), 30.0, 65.0)
	var lip := height * SHELF_WALKING_LIP / SHELF.get_height()
	var origin := floor_rect.position - Vector2(0, lip)
	canvas.draw_texture_rect(SHELF, Rect2(origin, Vector2(width, height)), false)


static func paint(canvas: CanvasItem, floor_rect: Rect2) -> void:
	var columns: Array
	var source_width := 0
	var closest := INF
	for candidate: Array in GROUND_COLUMNS:
		var width := 0
		for span: Vector2i in candidate:
			width += span.y - span.x
		var distance := absf(floor_rect.size.x - width * PREFERRED_SCALE)
		if distance < closest:
			columns = candidate
			source_width = width
			closest = distance

	var scale := floor_rect.size.x / source_width
	var origin := floor_rect.position - Vector2(0, WALKING_LIP * scale)
	# Crop thin ledges at the bottom while keeping the grass at the collision plane.
	var source_height := minf(ART.get_height(), WALKING_LIP + floor_rect.size.y / scale)
	var offset := 0.0
	for span: Vector2i in columns:
		var size := Vector2(span.y - span.x, source_height)
		var target := Rect2(origin + Vector2(offset * scale, 0), size * scale)
		canvas.draw_texture_rect_region(ART, target, Rect2(Vector2(span.x, 0), size))
		offset += size.x
