extends RefCounted

# ComfyUI-painted masonry. Draw end caps separately so short ledges and long
# floors share the same stone scale instead of stretching a whole platform.
const ART = preload("res://assets/echo_valley/ornate/ground.png")
const SOURCE_HEIGHT := 265.0
const CAP := 64.0
const TILE := 640.0
const PIXEL_SCALE := 0.25
const GRASS_ABOVE_FLOOR := 10.0
const WALKING_LIP := GRASS_ABOVE_FLOOR / PIXEL_SCALE


static func paint(canvas: CanvasItem, floor_rect: Rect2) -> void:
	var cap_width := minf(16.0, floor_rect.size.x * 0.25)
	var top := floor_rect.position - Vector2(0, GRASS_ABOVE_FLOOR)
	var height := floor_rect.size.y + GRASS_ABOVE_FLOOR
	# Thin ledges use only the lip and upper stonework, keeping their silhouette
	# close to the collision. Deep foundations keep the complete painted face.
	var source_height := minf(SOURCE_HEIGHT, height / PIXEL_SCALE)
	paint_strip(canvas, top, cap_width, height, 0, CAP, source_height)
	var x := cap_width
	var end := floor_rect.size.x - cap_width
	while x < end:
		var width := minf(TILE * PIXEL_SCALE, end - x)
		paint_strip(canvas, top + Vector2(x, 0), width, height, CAP, width / PIXEL_SCALE, source_height)
		x += width
	paint_strip(canvas, top + Vector2(end, 0), cap_width, height, ART.get_width() - CAP, CAP, source_height)


static func paint_strip(canvas: CanvasItem, top: Vector2, width: float, height: float, source_x: float, source_width: float, source_height: float) -> void:
	# Keep the grass/stone seam on the collision plane for every foundation depth.
	# Stretching the entire image used to move it below the heroes on deep floors.
	canvas.draw_texture_rect_region(ART, Rect2(top, Vector2(width, GRASS_ABOVE_FLOOR)),
		Rect2(source_x, 0, source_width, WALKING_LIP))
	canvas.draw_texture_rect_region(ART, Rect2(top + Vector2(0, GRASS_ABOVE_FLOOR), Vector2(width, height - GRASS_ABOVE_FLOOR)),
		Rect2(source_x, WALKING_LIP, source_width, source_height - WALKING_LIP))
