extends Node2D

const ASSETS := "res://assets/quiet_flame/"
const HALF_TILE := Vector2(32, 16)
const START := Vector2i(0, 0)
const ARRIVAL := Vector2i(7, 0)
const FIRE := Vector2(8.5, -0.65)
const TREE := Vector2(9.1, -1.35)
const DOCK := Vector2(-1.7, 0.95)
const ROCK := Vector2(-1.65, -1.05)
const TRUNK_RADIUS := 0.32
const FIRE_RADIUS := 0.35
const ROCK_RADIUS := 0.33
const OBSTACLES := {TREE: TRUNK_RADIUS, FIRE: FIRE_RADIUS, ROCK: ROCK_RADIUS}
const FLOWERS: Array[Vector2] = [Vector2(-2.8, -1.6), Vector2(-2.6, 1.9), Vector2(-0.4, -0.9),
	Vector2(7.35, 1.27), Vector2(8.2, -2.35), Vector2(9.52, 1.10), Vector2(10.03, -0.98)]
const GRASSES: Array[Vector2] = [Vector2(-2.1, 2.05), Vector2(-0.28, 1.25), Vector2(7.06, -1.27),
	Vector2(8.54, -2.88), Vector2(9.76, 0.59), Vector2(9.16, 1.95)]

const OUTBOUND: Array[Vector2i] = [START, Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0),
	Vector2i(3, -1), Vector2i(4, -1), Vector2i(5, -1), Vector2i(6, -1), Vector2i(6, 0), ARRIVAL]
const RETURN: Array[Vector2i] = [ARRIVAL, Vector2i(6, 0), Vector2i(6, -1), Vector2i(6, -2),
	Vector2i(5, -2), Vector2i(4, -2), Vector2i(4, -1), Vector2i(3, -1), Vector2i(3, 0),
	Vector2i(2, 0), Vector2i(1, 0), START]
const SHORTCUT := Vector2i(4, 0)
const COLLAPSED := Vector2i(5, -1)

var land: Dictionary[Vector2i, bool] = {}
var bridge: Array[Vector2i] = []
var actors: Array[Dictionary] = []
var occupied := Vector2i(-99, -99)
var selection := Vector2i(-99, -99)
var guide := Vector2i(-99, -99)
var destination := Vector2.INF
var beacon := Vector2.INF
var fork_option := Vector2i(-99, -99)
var damaged := false
var boarding_shift := Vector2.ZERO
var walnut_returning := false
var elapsed := 0.0
var spark_progress := -1.0
var spark_target := Vector2.ZERO
var apple_progress := -1.0
var apple_origin := Vector2.ZERO
var apple_target := Vector2.ZERO
var _textures: Dictionary[String, Texture2D] = {}
var _floor: Array[Vector2i] = []
var _paths := AStar2D.new()


func _ready() -> void:
	for x in range(-3, 1):
		for y in range(-2, 3):
			if x != 0 or absi(y) <= 1:
				land[Vector2i(x, y)] = true
	for x in range(7, 11):
		for y in range(-3, 3):
			if (x != 7 or absi(y) <= 1) and (x != 10 or y not in [-3, 2]):
				land[Vector2i(x, y)] = true
	_floor.assign(land.keys())
	_floor.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x + a.y < b.x + b.y)
	for tile in _floor:
		_add_waypoint(Vector2(tile))
	for center: Vector2 in OBSTACLES:
		for i in 8:
			_add_waypoint(center + Vector2.from_angle(TAU * i / 8.0) * (OBSTACLES[center] + 0.09))
	for tile: Vector2i in OUTBOUND + RETURN + [SHORTCUT]:
		if not land.has(tile) and not bridge.has(tile):
			bridge.append(tile)


static func project(cell: Vector2) -> Vector2:
	return Vector2((cell.x - cell.y) * HALF_TILE.x, (cell.x + cell.y) * HALF_TILE.y)


static func unproject(point: Vector2) -> Vector2:
	return Vector2(point.x / HALF_TILE.x + point.y / HALF_TILE.y,
		point.y / HALF_TILE.y - point.x / HALF_TILE.x) * 0.5


func can_walk(cell: Vector2, height: float) -> bool:
	if not land.has(Vector2i(cell.round())):
		return false
	return (cell.distance_to(TREE) >= TRUNK_RADIUS and cell.distance_to(FIRE) >= FIRE_RADIUS
		and (height >= 7.0 or cell.distance_to(ROCK) >= ROCK_RADIUS))


func _clear_segment(a: Vector2, b: Vector2) -> bool:
	# Require solid ground throughout the span, including inside bends in the shore.
	var low := Vector2i(a.min(b).round())
	var high := Vector2i(a.max(b).round())
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			if not land.has(Vector2i(x, y)):
				return false
	for center: Vector2 in OBSTACLES:
		var closest := a if a.is_equal_approx(b) else Geometry2D.get_closest_point_to_segment(center, a, b)
		if closest.distance_to(center) < OBSTACLES[center]:
			return false
	return true


func _add_waypoint(cell: Vector2) -> int:
	if not can_walk(cell, 0.0):
		return -1
	var id := _paths.get_available_point_id()
	_paths.add_point(id, project(cell))
	for other in _paths.get_point_ids():
		if other != id and _clear_segment(cell, unproject(_paths.get_point_position(other))):
			_paths.connect_points(id, other)
	return id


func walking_path(start: Vector2, goal: Vector2) -> PackedVector2Array:
	if not can_walk(start, 0.0) or not can_walk(goal, 0.0):
		return PackedVector2Array()
	if _clear_segment(start, goal):
		return PackedVector2Array([project(goal)])
	var first := _add_waypoint(start)
	var last := _add_waypoint(goal)
	var path := _paths.get_point_path(first, last)
	_paths.remove_point(last)
	_paths.remove_point(first)
	if not path.is_empty():
		path.remove_at(0)
	return path


func texture(key: String) -> Texture2D:
	if not _textures.has(key):
		var path := ASSETS + key + ".png"
		_textures[key] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _textures[key]


func _draw() -> void:
	for cell: Vector2i in _floor:
		_draw_land_tile(cell)
	_draw_footpath([DOCK, Vector2(-1.35, 0.68), Vector2(-1.05, 0.32), Vector2(-0.55, 0.18), Vector2(START)])
	_draw_footpath([Vector2(ARRIVAL), Vector2(7.35, -0.18), Vector2(7.65, -0.32), Vector2(8.10, -0.37)])
	_draw_firelight()
	_draw_bridge_mist()
	for cell: Vector2i in bridge:
		if OUTBOUND.has(cell) or damaged:
			_draw_bridge_tile(cell)
	_draw_bridge_tile(SHORTCUT)
	if damaged:
		_sprite("bridge_1", project(Vector2(5.5, 0.35)) - Vector2(0, 6 + sin(elapsed * 1.2) * 4), 38.0, Color(0.85, 0.86, 1.0, 0.9))
	_draw_diamond_marker(selection, Color("fff2aa"), 0.95)
	if guide != selection:
		_draw_diamond_marker(guide, Color(0.7, 0.92, 1.0, 0.90), 0.95)
	if fork_option != selection:
		_draw_diamond_marker(fork_option, Color("f8b49c"), 0.95)
	if destination.is_finite():
		var p := destination.round()
		var ring := PackedVector2Array([p + Vector2(0, -4), p + Vector2(8, 0),
			p + Vector2(0, 4), p + Vector2(-8, 0), p + Vector2(0, -4)])
		draw_polyline(ring, Color("312e49"), 3.0)
		draw_polyline(ring, Color("ffe7a1"), 1.0)

	var dock_point := project(DOCK) + boarding_shift
	var sprites: Array[Dictionary] = [
		_sprite_data("props_0", project(TREE), 108.0, 0.45 if _cat_behind_tree() else 1.0),
		_sprite_data("extras_0", project(ROCK), 15.0),
		_sprite_data("props_2", project(FIRE), 32.0),
		{"key": "shore_0", "point": dock_point, "height": 39.0, "flip": walnut_returning},
		_sprite_data("shore_1", project(DOCK + Vector2(-0.28, -0.87)), 14.0),
		_sprite_data("shore_3", project(FIRE) + Vector2(5, 3), 37.0),
		{"key": "extras_1", "point": project(FIRE) + Vector2(4, 4), "height": 9.0, "lift": 32.0},
		_sprite_data("props_7", project(FIRE + Vector2(0.56, 0.25)), 16.0),
		_sprite_data("shore_4", project(Vector2(9.6, -2.0)), 13.0),
		_sprite_data("shore_4", project(Vector2(-2.6, 0.6)), 12.0),
	]
	for cell: Vector2 in FLOWERS:
		sprites.append(_sprite_data("shore_2", project(cell), 9.0))
		sprites.append(_sprite_data("shore_2", project(cell) + Vector2(-7, 2), 5.0))
		sprites.append(_sprite_data("shore_5", project(cell) + Vector2(5, -2), 7.0))
	for cell: Vector2 in GRASSES:
		sprites.append(_sprite_data("shore_5", project(cell), 12.0))
	for actor: Dictionary in actors:
		sprites.append(actor)
	sprites.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["point"].y < b["point"].y)
	for sprite: Dictionary in sprites:
		var point: Vector2 = sprite["point"]
		var lift: float = sprite.get("lift", 0.0)
		if sprite.has("shadow"):
			draw_set_transform(point + Vector2(0, -1), 0.0, Vector2(1, 0.28))
			draw_circle(Vector2.ZERO, sprite["shadow"], Color(0.05, 0.05, 0.14, 0.36))
			draw_set_transform(Vector2.ZERO)
		_sprite(sprite["key"], point - Vector2(0, lift), sprite["height"],
			Color(1, 1, 1, sprite.get("alpha", 1.0)), sprite.get("flip", false))
	for i in 9:
		var age := fposmod(elapsed * 0.34 + i * 0.381, 1.0)
		var ember := project(FIRE) + Vector2(sin(age * 5.0 + i) * 5.0 + age * 7.0, -20.0 - age * 30.0)
		draw_rect(Rect2(ember.round(), Vector2.ONE), Color(1.0, 0.76, 0.38, sin(age * PI)))
	if beacon.is_finite():
		var b := beacon.round()
		var badge := PackedVector2Array([b + Vector2.UP * 7, b + Vector2.RIGHT * 7, b + Vector2.DOWN * 7, b + Vector2.LEFT * 7])
		draw_colored_polygon(badge, Color("342d45"))
		badge.append(badge[0])
		draw_polyline(badge, Color("ffe398"), 1.5)
		draw_line(b + Vector2.UP * 3, b, Color("fff5c2"), 2)
		draw_rect(Rect2(b + Vector2(-1, 2), Vector2(2, 2)), Color("fff5c2"))
	if spark_progress >= 0.0:
		var point := (project(FIRE) - Vector2(0, 19)).lerp(spark_target, spark_progress)
		point.y -= sin(spark_progress * PI) * 24.0
		draw_circle(point, 8.0, Color(1, 0.63, 0.18, 0.19))
		_sprite("extras_2", point + Vector2(0, 7), 14.0)
	if apple_progress >= 0.0:
		var point := apple_origin.lerp(apple_target, apple_progress)
		point.y -= sin(apple_progress * PI) * 18.0
		_sprite("extras_1", point, 9.0)


func _draw_footpath(cells: Array[Vector2]) -> void:
	var path := PackedVector2Array()
	for cell in cells:
		path.append(project(cell))
	draw_polyline(path, Color(0.44, 0.38, 0.36, 0.19), 11.0, true)
	draw_polyline(path, Color(0.74, 0.62, 0.48, 0.13), 7.0, true)
	for i in range(1, path.size()):
		var stone := path[i - 1].lerp(path[i], 0.55) + Vector2(0, 2 if i % 2 == 0 else -2)
		draw_line(stone, stone + Vector2(3, -1), Color(0.85, 0.79, 0.68, 0.48), 1.0)


func _draw_bridge_mist() -> void:
	var path := RETURN if damaged else OUTBOUND
	for i in range(1, path.size()):
		var a := project(Vector2(path[i - 1]))
		var b := project(Vector2(path[i]))
		for strand in 2:
			var points := PackedVector2Array()
			for j in 7:
				var t := j / 6.0
				var sag := sin(t * PI) * (3.0 + strand + sin(elapsed * 1.4 + i + t * TAU))
				points.append(a.lerp(b, t) + Vector2(strand * 3, 7 + strand * 3 + sag))
			draw_polyline(points, Color(0.66, 0.78, 0.96, 0.23 - strand * 0.08), 1.0)


func _draw_firelight() -> void:
	var center := project(FIRE) + Vector2(1, -1)
	var glow := Color(1.0, 0.66, 0.23, 0.26 + sin(elapsed * 7.0) * 0.035)
	var edge := Color(1.0, 0.66, 0.23, 0.0)
	var radius := Vector2(75, 32)
	for index in 18:
		var start := Vector2.from_angle(TAU * index / 18.0) * radius
		var end := Vector2.from_angle(TAU * (index + 1) / 18.0) * radius
		draw_polygon(PackedVector2Array([center, center + start, center + end]), PackedColorArray([glow, edge, edge]))


func _draw_land_tile(cell: Vector2i) -> void:
	var center := project(Vector2(cell))
	var top := center - Vector2(0, HALF_TILE.y)
	var right := center + Vector2(HALF_TILE.x, 0)
	var bottom := center + Vector2(0, HALF_TILE.y)
	var left := center - Vector2(HALF_TILE.x, 0)
	var depth := Vector2(0, 30 + posmod(cell.x * 13 + cell.y * 19, 13))
	var stone := texture("stone")
	var uv := PackedVector2Array([Vector2(0.1, 0.1), Vector2(0.86, 0.1), Vector2(0.86, 0.86), Vector2(0.1, 0.86)])
	if not land.has(cell + Vector2i.RIGHT):
		draw_polygon(PackedVector2Array([right, bottom, bottom + depth, right + depth]),
			PackedColorArray([Color("61759a"), Color("56678a"), Color("2f3c64"), Color("2d3b62")]), uv, stone)
	if not land.has(cell + Vector2i.DOWN):
		draw_polygon(PackedVector2Array([bottom, left, left + depth, bottom + depth]),
			PackedColorArray([Color("8b87ad"), Color("8d91bc"), Color("454772"), Color("414973")]), uv, stone)
	var meadow := Color("b7b6e1") if cell.x <= 0 else Color("d4c7cf")
	var warmth := clampf(1.0 - Vector2(cell).distance_to(FIRE) * 0.37, 0.0, 1.0)
	meadow = meadow.lerp(Color("ffe5b1"), warmth * 0.65)
	meadow = meadow.darkened(float(posmod(cell.x * 31 + cell.y * 17, 7)) * 0.013)
	draw_polygon(PackedVector2Array([top, right, bottom, left]), PackedColorArray([meadow]), uv, stone)
	for direction in [Vector2i.RIGHT, Vector2i.DOWN]:
		if land.has(cell + direction):
			continue
		var side := right if direction == Vector2i.RIGHT else left
		draw_line(side, bottom, Color(0.76, 0.82, 0.90, 0.28), 1.0)
		var seam := side.lerp(bottom, 0.28) + depth * 0.34
		draw_line(seam, seam + (bottom - side) * 0.42, Color(0.62, 0.62, 0.76, 0.25), 1.0)


func _draw_bridge_tile(cell: Vector2i) -> void:
	var point := project(Vector2(cell))
	var broken := cell == SHORTCUT or (damaged and cell == COLLAPSED)
	var opacity := 1.0 if cell == occupied or cell == selection else 0.77
	if broken:
		for side: float in [-1.0, 1.0]:
			_sprite("extras_4", point + Vector2(side * 12, side * 3 + 4), 10.0, Color(0.65, 0.68, 0.85, opacity * 0.75))
		return
	var sway := _bridge_sway(cell)
	var key := "bridge_0" if cell == occupied or cell == selection else "extras_3"
	_sprite(key, point + Vector2(0, 9 + sway), 27.0, Color(0.86, 0.91, 1.0, opacity))


func _bridge_sway(cell: Vector2i) -> float:
	return sin(elapsed * 2.7 + cell.x * 2.1 + cell.y * 1.3) * 2.0


func _draw_diamond_marker(cell: Vector2i, color: Color, size: float) -> void:
	if not land.has(cell) and not bridge.has(cell):
		return
	var p := project(Vector2(cell)) + Vector2(0, 1)
	if bridge.has(cell) and cell != SHORTCUT and not (damaged and cell == COLLAPSED):
		p = project(Vector2(cell)) + Vector2(0, -4.5 + _bridge_sway(cell))
	var x := Vector2(HALF_TILE.x * 0.61 * size, 0)
	var y := Vector2(0, HALF_TILE.y * 0.56 * size)
	var outline := PackedVector2Array([p - y, p + x, p + y, p - x, p - y])
	if cell == SHORTCUT or (damaged and cell == COLLAPSED):
		for index in 4:
			draw_dashed_line(outline[index], outline[index + 1], Color("f8b49c"), 1.35, 3.0, true, true)
	else:
		draw_polyline(outline, color, 1.35, true)


func _cat_behind_tree() -> bool:
	if actors.is_empty():
		return false
	var p: Vector2 = actors[0]["point"]
	var tree := project(TREE)
	return absf(p.x - tree.x) < 34 and p.y < tree.y and p.y > tree.y - 82


func _sprite_data(key: String, point: Vector2, height: float, alpha := 1.0) -> Dictionary:
	return {"key": key, "point": point, "height": height, "alpha": alpha}


func _sprite(key: String, point: Vector2, height: float, tint := Color.WHITE, flip := false) -> void:
	var image := texture(key)
	if image == null:
		return
	var width := height * float(image.get_width()) / float(image.get_height())
	var size := Vector2(width, height)
	draw_set_transform(point.round(), 0.0, Vector2(-1 if flip else 1, 1))
	draw_texture_rect(image, Rect2(-Vector2(width * 0.5, height), size), false, tint)
	draw_set_transform(Vector2.ZERO)
