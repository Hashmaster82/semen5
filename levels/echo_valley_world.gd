extends Node2D

signal guard_reacted(group: StringName)

const Ledge = preload("res://levels/echo_valley_ledge.gd")
const Surface = preload("res://levels/echo_valley_surface.gd")
const PORTAL = preload("res://assets/echo_valley/ornate/portal.png")
const FISSURE = preload("res://assets/echo_valley/fissure.png")
const ROCK = preload("res://assets/echo_valley/resonant_rock.png")
const STRIKING_STONE = preload("res://assets/echo_valley/ornate/striking_stone.png")
const CHUTE = preload("res://assets/echo_valley/pebble_chute.png")
const SHADOW = preload("res://assets/echo_valley/gray_shadow.png")
const HINT_PANEL = preload("res://levels/echo_valley_hint_panel.tres")
const HINT_FONT = preload("res://levels/echo_valley_hint_font.tres")
const STONE := Color("372e47")
const EDGE := Color("ab8999")
const OCHRE := Color("e5bd8c")
const SILVER := Color("c8f1f2")
const ZERO_POINT := Vector2(-1000, -1000)

const CHROMA := """
shader_type canvas_item;

void fragment() {
	vec4 pixel = COLOR;
	float green = pixel.g - max(pixel.r, pixel.b);
	pixel.a *= 1.0 - smoothstep(0.07, 0.19, green);
	pixel.g = min(pixel.g, max(pixel.r, pixel.b) + 0.025);
	COLOR = pixel;
}
"""

var room: Dictionary
var egg := ZERO_POINT
var light := ZERO_POINT
var orb := ZERO_POINT
var checkpoint := ZERO_POINT
var revealed_note := false
var listening := false
var listen_from := ZERO_POINT
var listen_target := ZERO_POINT
var trace_seen := false
var near_source := ZERO_POINT:
	set(value):
		if near_source == value:
			return
		near_source = value
		_signs.queue_redraw()
var secret_found := false
var cloud_pressure := 1.0
var binds := 0
var katya_facing := 1.0

var _art_material: ShaderMaterial
var _signs: Node2D
var _cloud_art: Sprite2D
var _front_effects: Node2D
var _reply_left := 0.0
var _ledges: Array[Ledge] = []
var _waves: Array[Dictionary] = []
var _age := 0.0
var _guard := ZERO_POINT
var _guard_sprite: Sprite2D
var _guard_shape: CollisionShape2D
var _guard_home := ZERO_POINT
var _guard_target := ZERO_POINT
var _puff_time := 0.0
var _puff_total := 0.0
var _inflation := 0.0


func configure(data: Dictionary, rustle: Texture2D) -> void:
	room = data
	egg = room.get("egg", ZERO_POINT)
	var shader := Shader.new()
	shader.code = CHROMA
	_art_material = ShaderMaterial.new()
	_art_material.shader = shader
	_signs = Node2D.new()
	# Keep wayfinding legible above the cave's trail lighting overlay.
	_signs.z_index = 11
	_signs.scale = Vector2(0.5, 0.5)
	_signs.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_signs.draw.connect(_draw_signs)
	add_child(_signs)
	var detailed := room.has("art")
	_build_ground()
	for entry: Array in room.get("ledges", []):
		var ledge := Ledge.new()
		ledge.configure(entry[0], entry[1], entry[2])
		add_child(ledge)
		_ledges.append(ledge)
	if detailed:
		_place_details()
	if room.has("cloud"):
		_cloud_art = _add_art(SHADOW, Rect2(87, 31, 637, 454), Vector2.ZERO, Vector2(174, 124))
		_cloud_art.centered = true
		_cloud_art.z_index = 1
		_update_cloud()
	if room.has("motor"):
		_front_effects = Node2D.new()
		_front_effects.z_index = 5
		_front_effects.draw.connect(_draw_bindings)
		add_child(_front_effects)
	_guard_home = room.get("guard", ZERO_POINT)
	_guard = _guard_home
	_guard_target = _guard_home
	if _guard_home != ZERO_POINT:
		_build_guard(rustle)
		_advance_guard(0.0)


func advance(delta: float) -> void:
	_age += delta
	for ledge in _ledges:
		ledge.advance(delta)
	for n in range(_waves.size() - 1, -1, -1):
		var pulse := _waves[n]
		pulse["age"] += delta
		if pulse["reaction"] > 0.0 and pulse["age"] >= pulse["impact"]:
			puff(pulse["cut"], pulse["reaction"])
			pulse["reaction"] = 0.0
			guard_reacted.emit(pulse["group"])
		if pulse["age"] > pulse["end"]:
			_waves.remove_at(n)
	if _guard_home != ZERO_POINT:
		_advance_guard(delta)
	if _cloud_art != null:
		_update_cloud()
	if _front_effects != null:
		_reply_left = maxf(0.0, _reply_left - delta)
		_front_effects.queue_redraw()
	queue_redraw()


func wave_active(group: StringName) -> bool:
	for pulse in _waves:
		if pulse["group"] == group:
			return true
	return false


func wave_reaches_ledge(group: StringName) -> bool:
	for pulse in _waves:
		if pulse["group"] == group and pulse["cut"] == ZERO_POINT:
			return true
	return false


func lure_in_flight() -> bool:
	for pulse in _waves:
		if pulse["group"] == &"side" and pulse["age"] < pulse["impact"]:
			return true
	return false


func launch(source: Vector2, group: StringName, hold: float, cut: Vector2 = ZERO_POINT, reaction := 0.0) -> void:
	if group == &"side" and room.has("chute"):
		var chute := PackedVector2Array(room["chute"])
		_waves.append({"group": group, "points": chute, "source": source, "age": 0.0, "impact": 0.72,
			"end": 1.24, "cut": cut, "reaction": reaction, "pebble": true})
		return
	var visited: Array[Ledge] = []
	for ledge in _ledges:
		if ledge.wave == group and (cut == ZERO_POINT or ledge.slab.get_center().x < cut.x):
			ledge.arm(hold)
			visited.append(ledge)
	visited.sort_custom(func(first: Ledge, second: Ledge) -> bool: return first.lag < second.lag)
	var points := PackedVector2Array([source - Vector2(0, 8)])
	var times := PackedFloat32Array([0.0])
	for ledge in visited:
		points.append(Vector2(ledge.slab.get_center().x, ledge.slab.position.y - 5))
		times.append(ledge.lag)
	if cut != ZERO_POINT:
		points.append(cut - Vector2(0, 20))
		times.append(times[-1] + 0.42)
	elif points.size() == 1:
		points.append(source + Vector2(111, -11))
		times.append(0.46)
	var arrival := times[-1]
	var end_time := arrival + (0.56 if visited.is_empty() else hold + 0.32)
	_waves.append({"group": group, "points": points, "times": times, "age": 0.0, "end": end_time,
		"cut": cut, "reaction": reaction, "impact": arrival})


func puff(target: Vector2, seconds: float) -> void:
	_guard_target = target
	_puff_time = seconds
	_puff_total = seconds


func is_distracted() -> bool:
	return _puff_time > 0.0 and _guard_target != _guard_home


func distraction_left() -> float:
	return _puff_time / _puff_total if is_distracted() else 0.0


func target_for_listening(position_on_floor: Vector2) -> Vector2:
	var trail: Array = room.get("trail", [])
	for point: Vector2 in trail:
		if point.x > position_on_floor.x + 34.0:
			return point
	if not trail.is_empty():
		return ZERO_POINT
	return room.get("listen", ZERO_POINT)


func next_ledge(position_on_floor: Vector2) -> Ledge:
	var closest: Ledge
	var distance := 177.0
	for ledge in _ledges:
		var offset := ledge.slab.get_center() - position_on_floor
		if offset.x > 20.0 and offset.x < distance and absf(offset.y) < 82.0:
			closest = ledge
			distance = offset.x
	return closest


func _place_details() -> void:
	if room.has("listen"):
		_add_art(FISSURE, Rect2(155, 24, 185, 659), room["listen"] + Vector2(0, 22), Vector2(38, 101))
	if room.has("motor"):
		_add_art(ROCK, Rect2(93, 93, 327, 196), room["motor"], Vector2(84, 17))
	if room.has("chute"):
		var rail: Array = room["chute"]
		var start: Vector2 = rail[0]
		var finish: Vector2 = rail[-1]
		var support := _add_art(Ledge.STEP_ART, Ledge.STEP_REGION, Vector2.ZERO, Vector2(start.distance_to(finish) + 18.0, 29.0))
		support.centered = true
		support.position = (start + finish) * 0.5 + Vector2(0, 12)
		support.rotation = start.angle_to_point(finish)
	for row: Array in room.get("sources", []):
		if row.size() > 2:
			_add_art(CHUTE, Rect2(71, 39, 368, 306), row[0], Vector2(53, 37))


func _add_art(texture: Texture2D, crop: Rect2, foot: Vector2, span: Vector2) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.region_enabled = true
	sprite.region_rect = crop
	sprite.centered = false
	sprite.material = _art_material
	sprite.scale = span / crop.size
	sprite.position = foot - Vector2(span.x * 0.5, span.y)
	sprite.z_index = -1
	add_child(sprite)
	return sprite


func flash_reply() -> void:
	_reply_left = 0.70


func _update_cloud() -> void:
	var origin: Vector2 = room["cloud"]
	_cloud_art.position = origin + Vector2(0, sin(_age * 2.1) * 8.0) + Vector2(80, -42) * (1.0 - cloud_pressure)
	_cloud_art.modulate.a = clampf(cloud_pressure * 0.83, 0.0, 1.0)
	_cloud_art.visible = cloud_pressure > 0.02


func _build_ground() -> void:
	var vertical: bool = room.get("vertical", false)
	var base: Vector3i = room["ground"][0]
	for interval: Vector3i in room["ground"]:
		var shelf := vertical and interval != base
		add_child(_solid(interval, 18.0 if shelf else room.get("ground_depth", 88.0), shelf))
	for interval: Vector3i in room.get("catch_floor", []):
		add_child(_solid(interval, 21))
	var right: int = room["width"]
	var wall_top := -64 if vertical else 55
	var wall_depth := base.z + 160 - wall_top if vertical else 370
	add_child(_solid(Vector3i(-38, 0, wall_top), wall_depth))
	add_child(_solid(Vector3i(right, right + 38, wall_top), wall_depth))


func _solid(interval: Vector3i, depth: float, one_way := false) -> StaticBody2D:
	var body := StaticBody2D.new()
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(interval.y - interval.x, depth)
	collision.shape = shape
	collision.one_way_collision = one_way
	collision.position = shape.size * 0.5
	body.position = Vector2(interval.x, interval.z)
	body.add_child(collision)
	return body


func _build_guard(texture: Texture2D) -> void:
	if not room.get("decorative_guard", false) and not room.has("intercept"):
		var gate := _solid(Vector3i(int(_guard_home.x) - 23, int(_guard_home.x) + 23, int(_guard_home.y) - 78), 78)
		_guard_shape = gate.get_child(0)
		_guard_shape.disabled = true
		add_child(gate)
	if texture != null:
		_guard_sprite = Sprite2D.new()
		_guard_sprite.texture = texture
		_guard_sprite.material = _art_material
		_guard_sprite.z_index = 2
		add_child(_guard_sprite)


func hide_story_guard() -> void:
	# The arrival director owns the visible thief, including after it leaves.
	_guard_home = ZERO_POINT
	if is_instance_valid(_guard_sprite):
		_guard_sprite.hide()


func _advance_guard(delta: float) -> void:
	_puff_time = maxf(0.0, _puff_time - delta)
	if _puff_time == 0.0:
		_guard_target = _guard_home
	_guard = _guard.move_toward(_guard_target, 560.0 * delta)
	_inflation = move_toward(_inflation, 1.0 if _puff_time > 0.0 else 0.0, delta * 5.0)
	if is_instance_valid(_guard_shape):
		var block := _inflation > 0.56
		if _guard_shape.disabled == block:
			_guard_shape.set_deferred("disabled", not block)
	if is_instance_valid(_guard_sprite):
		var span := lerpf(50, 122, _inflation)
		_guard_sprite.scale = Vector2.ONE * span / _guard_sprite.texture.get_width()
		_guard_sprite.position = (_guard - Vector2(0, span * 0.38)).round()


func _draw() -> void:
	if room.is_empty():
		return
	for interval: Vector3i in room.get("catch_floor", []):
		_draw_rock(interval, 21)
	for interval: Vector3i in room["ground"]:
		_draw_rock(interval, room.get("ground_depth", 88.0))
	if checkpoint != ZERO_POINT:
		draw_rect(Rect2(checkpoint.x - 10.0, checkpoint.y - 2.0, 20.0, 3.0), OCHRE.darkened(0.20))
		draw_circle(checkpoint - Vector2(0, 3), 8.0, Color(OCHRE, 0.16))
	for patch: Vector3i in room.get("scree", []):
		for x in range(patch.x, patch.y, 6):
			var y := patch.z - 2 - posmod(x, 4)
			draw_rect(Rect2(x, y, 4, 3), OCHRE.darkened(float(x % 7) * 0.045))
	if room.has("chute"):
		_draw_chute(PackedVector2Array(room["chute"]))
	for line: Array in room.get("sources", []):
		_draw_source(line[0], line.size() > 2, line[1])
	if room.has("branch"):
		_draw_arch(room["branch"][0], false)
	if not room.get("vertical", false):
		var last: Vector3i = room["ground"][-1]
		_draw_arch(Vector2(last.y - 39, last.z), true)
	for pulse in _waves:
		_draw_wave(pulse)
	if _guard_home != ZERO_POINT and not is_instance_valid(_guard_sprite):
		_draw_guard()
	if egg != ZERO_POINT:
		var step := Vector2(0, -5)
		draw_circle(egg + step, 6.0, Color("fff2d3"))
		draw_rect(Rect2(egg.x - 4, egg.y - 3, 7, 2), Color("c99e80"))
	if room.has("motor"):
		_draw_plate(room["motor"])
	if room.has("listen"):
		_draw_crack(room["listen"])
		_draw_listening_route()
	if room.has("secret") and not secret_found:
		_draw_drop(room["secret"], OCHRE, 6.0)
	if light != ZERO_POINT:
		_draw_drop(light, SILVER, 5.0)
	if orb != ZERO_POINT:
		draw_circle(orb, 12.0, Color(OCHRE, 0.18))
		draw_circle(orb, 6.0, OCHRE)
		draw_circle(orb - Vector2(1, 1), 2.0, Color.WHITE)


func _draw_bindings() -> void:
	var hand: Vector2 = room["katya"] + Vector2(7 * katya_facing, -50)
	for i in range(binds):
		var center := hand + Vector2(0, (i - 1) * 5)
		var strand := PackedVector2Array()
		for bit in range(19):
			var angle := bit / 18.0 * TAU
			strand.append(center + Vector2(cos(angle) * (12 + i), sin(angle) * 4 + sin(_age * 5 + bit) * 0.8))
		_front_effects.draw_polyline(strand, Color("352942"), 3.3)
		_front_effects.draw_polyline(strand, Color("b2a1c5"), 1.3)
	if _reply_left <= 0.0:
		return
	var origin: Vector2 = room["motor"] + Vector2(18, -6)
	var travel := 1.0 - _reply_left / 0.70
	var light_point := origin.lerp(hand, travel)
	light_point.y += 20 * sin(travel * PI)
	_front_effects.draw_circle(light_point.round(), 7.0, Color(SILVER, _reply_left * 0.74))
	_front_effects.draw_rect(Rect2(light_point.round() - Vector2(2, 2), Vector2(4, 4)), SILVER)


func _draw_rock(interval: Vector3i, depth: float) -> void:
	var rect := Rect2(interval.x, interval.z, interval.y - interval.x, depth)
	if room.get("stone_undersides", false) or (room.get("vertical", false) and interval != room["ground"][0]):
		Surface.paint_shelf(self, rect)
	else:
		Surface.paint(self, rect)


func _draw_source(point: Vector2, pebble: bool, group: StringName) -> void:
	if not pebble:
		var size := Vector2(47, 38)
		var active := wave_active(group)
		var tint := Color(1.15, 1.08, 0.96) if near_source == point else Color.WHITE
		draw_texture_rect(STRIKING_STONE, Rect2(point - Vector2(size.x * 0.5, size.y), size), false, tint)
		if active or near_source == point:
			for i in range(4):
				var rise := fposmod(_age * (24.0 if active else 13.0) + i * 5.0, 20.0)
				var spark := point + Vector2(-13.0 + 8.0 * i + sin(_age * 4.0 + i) * 2.0, -16.0 - rise)
				draw_circle(spark.round(), 1.0, Color(OCHRE, sin(rise * PI / 20.0) * 0.72))

func _draw_signs() -> void:
	for label: Array in room.get("fork_labels", []):
		_draw_sign(label[0], label[1], SILVER if label[1] == "К ноте" else Color("ffe4b5"))
	for source: Array in room.get("sources", []):
		var point: Vector2 = source[0]
		var group: StringName = source[1]
		if near_source != point and group != &"side" and group != &"main":
			continue
		var pebble := source.size() > 2
		var message := "Жёлоб" if pebble else "Раскат"
		if near_source == point:
			message = "X  ·  " + message
		_draw_sign(point - Vector2(0, 41 if pebble else 48), message, Color("ffe4b5"))
	if room.has("chute"):
		_draw_sign(room["chute"][2] - Vector2(0, 13), "Боковой жёлоб", Color("ffe4b5"))


func _draw_sign(anchor: Vector2, message: String, tint: Color) -> void:
	const FONT_SIZE := 22
	var width := ceilf(HINT_FONT.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x)
	var baseline := (anchor * 2.0).round() - Vector2(ceilf(width * 0.5), 0)
	var inset := HINT_PANEL.get_margin(SIDE_LEFT)
	var height := 38.0
	var text_center := (HINT_FONT.get_descent(FONT_SIZE) - HINT_FONT.get_ascent(FONT_SIZE)) * 0.5
	var top_left := baseline + Vector2(-inset, roundf(text_center - height * 0.5))
	_signs.draw_style_box(HINT_PANEL, Rect2(top_left, Vector2(width + inset * 2.0, height)))
	_signs.draw_string(HINT_FONT, baseline, message, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, tint)


func _draw_arch(point: Vector2, exit: bool) -> void:
	var height := 86.0 if exit else 70.0
	var size := Vector2(height * PORTAL.get_width() / PORTAL.get_height(), height)
	var tint := Color.WHITE if exit else Color(0.80, 0.94, 1.0)
	draw_texture_rect(PORTAL, Rect2(point - Vector2(size.x * 0.5, size.y), size), false, tint)
	# Quiet motes identify transitions against both sunset and cavern backdrops.
	for bit in range(5):
		var rise := fposmod(_age * 9.0 + bit * 17.0, height - 10.0)
		var side := -1.0 if bit % 2 == 0 else 1.0
		var mote := point + Vector2(side * (size.x * 0.47 + sin(_age + bit) * 3.0), -rise - 5.0)
		var alpha := sin(rise / (height - 10.0) * PI) * 0.8
		draw_circle(mote, 0.75, Color(OCHRE if exit else SILVER, alpha))


func _draw_plate(point: Vector2) -> void:
	draw_rect(Rect2(point.x - 38, point.y - 5, 76, 8), STONE.lightened(0.30))
	draw_line(point + Vector2(-33, -5), point + Vector2(33, -5), OCHRE, 2.0)


func _draw_crack(point: Vector2) -> void:
	var trace := PackedVector2Array([point + Vector2(16, -48), point + Vector2(2, -27), point + Vector2(8, -19),
		point + Vector2(-8, -6), point + Vector2(-15, 11)])
	draw_polyline(trace, Color("1a192c"), 5.0)
	var intensity := 0.28 + 0.17 * sin(_age * 4.0)
	if listening or revealed_note:
		intensity = 0.78 + 0.20 * sin(_age * 7.0)
		draw_arc(point, 11.0 + fposmod(_age * 18, 22.0), 2.42, 4.72, 12, Color(SILVER, intensity * 0.68), 2.0)
	draw_polyline(trace, Color(SILVER, intensity), 1.5)


func _draw_listening_route() -> void:
	var points: Array = room.get("trail", [])
	var strength := 1.0 if listening else (0.72 if trace_seen else 0.23)
	for segment in range(points.size() - 1):
		var a: Vector2 = points[segment]
		var b: Vector2 = points[segment + 1]
		if trace_seen or listening:
			draw_line(a, b, Color(SILVER, 0.16 * strength), 3.0)
		var length := a.distance_to(b)
		for bit in range(0, int(length), 12):
			var center := a.lerp(b, bit / length).round()
			var sparkle := 0.65 + sin(_age * 5.2 - center.x * 0.065) * 0.34
			var opacity := strength * sparkle
			draw_polygon(PackedVector2Array([center + Vector2(-3, 0), center + Vector2(0, -3),
				center + Vector2(3, 0), center + Vector2(0, 3)]), PackedColorArray([Color(SILVER, opacity)]))
	if not listening or listen_target == ZERO_POINT or listen_from.distance_to(listen_target) < 11.0:
		return
	var direction := listen_from.direction_to(listen_target)
	var normal := direction.orthogonal()
	var start := listen_from + direction * 16.0
	var tip := listen_from + direction * minf(90.0, listen_from.distance_to(listen_target))
	draw_line(start, tip, Color("142137df"), 6.0)
	draw_dashed_line(start, tip, SILVER, 2.0, 5.0)
	draw_line(tip, tip - direction * 10 + normal * 5, SILVER, 2.0)
	draw_line(tip, tip - direction * 10 - normal * 5, SILVER, 2.0)
	var radius := 8.0 + fposmod(_age * 27.0, 15.0)
	draw_arc(listen_from, radius, direction.angle() - 0.70, direction.angle() + 0.70, 12,
		Color(SILVER, 1.0 - radius / 27.0), 2.0)


func _draw_chute(path: PackedVector2Array) -> void:
	draw_polyline(path, Color("251d34"), 8.0)
	draw_polyline(path, Color("685069"), 5.0)
	var lip := PackedVector2Array()
	for point in path:
		lip.append(point + Vector2(0, 4))
	draw_polyline(lip, Color("98778a"), 2.0)


func _draw_pebble_roll(pulse: Dictionary) -> void:
	var path: PackedVector2Array = pulse["points"]
	var age: float = pulse["age"]
	var impact: float = pulse["impact"]
	if age < 0.18:
		var base: Vector2 = pulse["source"] - Vector2(0, 16)
		var point := base.lerp(path[0], clampf(age / 0.18, 0.0, 1.0))
		draw_dashed_line(base, point, OCHRE, 2.0, 5.0)
		return
	if age < impact:
		var at := inverse_lerp(0.18, impact, age) * (path.size() - 1)
		var section := mini(int(at), path.size() - 2)
		var pebble := path[section].lerp(path[section + 1], at - section).round()
		draw_circle(pebble, 7.0, Color(OCHRE, 0.24))
		draw_circle(pebble, 4, OCHRE)
		draw_rect(Rect2(pebble - Vector2(2, 2), Vector2(2, 2)), Color("fff0c1"))
		return
	var decay := clampf((age - impact) / 0.52, 0.0, 1.0)
	for i in range(3):
		draw_arc(path[-1], 6.0 + decay * 34.0 + i * 6.0, 0, TAU, 18, Color(OCHRE, (1.0 - decay) * 0.82), 2.0)


func _draw_wave(pulse: Dictionary) -> void:
	if pulse.get("pebble", false):
		_draw_pebble_roll(pulse)
		return
	var points: PackedVector2Array = pulse["points"]
	var times: PackedFloat32Array = pulse["times"]
	var age: float = pulse["age"]
	if age < 0.48:
		draw_arc(points[0], 9.0 + age * 47.0, 3.0, TAU + 0.17, 18, Color(OCHRE, 1.0 - age * 1.7), 2.0)
	for index in range(times.size() - 1):
		var front := points[index + 1]
		if age < times[index]:
			break
		var phase := clampf(inverse_lerp(times[index], times[index + 1], age), 0.0, 1.0)
		var fade := clampf(1.0 - (age - times[index + 1]) / 0.58, 0.0, 1.0)
		if fade <= 0.0:
			continue
		front = points[index].lerp(front, phase)
		var trace := PackedVector2Array()
		for mark in range(8):
			var sliver := points[index].lerp(front, float(mark) / 7.0)
			sliver.y += (5.0 if mark % 2 else -5.0) * phase
			trace.append(sliver)
		if room.has("art"):
			draw_polyline(trace, Color("342536") * Color(1.0, 1.0, 1.0, fade), 7.0)
			draw_polyline(trace, Color(OCHRE, fade * 0.33), 4.0)
			draw_circle(front, 7.0, Color(OCHRE, 0.23 * fade))
			draw_rect(Rect2(front.round() - Vector2(2, 2), Vector2(4, 4)), Color("fff0cb") * Color(1, 1, 1, fade))
			if index == 0 and pulse["group"] in [&"gully", &"view"] and phase < 1.0:
				draw_circle(front.round(), 4, OCHRE)
		draw_polyline(trace, Color(OCHRE, fade * 0.89), 2.0)


func _draw_guard() -> void:
	var radius := lerpf(12, 32, _inflation)
	var center := _guard - Vector2(0, radius * 0.74)
	var ash := Color("7c7290")
	for side: float in [-1.0, 1.0]:
		var ear := center + Vector2(side * radius * 0.65, -radius * (0.69 + _inflation * 0.27))
		draw_circle(ear, radius * 0.51, ash.darkened(0.3))
		draw_circle(ear, radius * 0.31, ash.lightened(0.13))
	draw_circle(center, radius, ash)
	draw_circle(center + Vector2(-4, 0), 2.0, Color("231e31"))
	draw_circle(center + Vector2(5, 0), 2.0, Color("231e31"))


func _draw_drop(point: Vector2, tint: Color, radius: float) -> void:
	draw_circle(point, radius + 7.0 + sin(_age * 6.0) * 2.0, Color(tint, 0.20))
	draw_colored_polygon(PackedVector2Array([point - Vector2(0, radius + 3), point + Vector2(radius, 0),
		point + Vector2(0, radius), point - Vector2(radius, 0)]), tint)
	draw_circle(point - Vector2(1, 2), 1.0, Color.WHITE)
