extends Node2D

const GameDisplay = preload("res://display/game_display.gd")
const World = preload("res://levels/quiet_flame_world.gd")
const SCENE := "res://levels/quiet_flame.tscn"
const NOWHERE := Vector2i(-99, -99)
const CAMP := Vector2(8.0, -0.45)
const CAMP_REACH := 30.0
const FOX_CAMP := Vector2(8.75, -0.15)
const PARTNER_OFFSET := Vector2(0.14, -0.43)
const BRIDGE_KEYS := "ЛКМ по опоре · Стрелки / WASD + E"
const WALK_SPEED := 84.0
const MUSIC_LEVEL := -27.0

enum Phase { SHORE, OUTBOUND, ISLAND, RETURN, DEPART, FINISHED }

const LINES := {
	"spot_fox": "Семён: Смотри, у костра лисёнок!",
	"try_walnut": "Катя: Вижу! Давай сядем на орех и попробуем до него долететь.",
	"fog_courage": "Семён: По-моему, этот туман ест смелость.",
	"take_paw": "Катя: Я пойду первая. Давай лапу.",
	"your_turn": "Катя: Семён, скажи, куда шагать.",
	"riddle": "Лисёнок: Что можно подарить, но не потерять?",
	"remember": "Семён: Ты закрыла глаза и шагнула туда, куда я сказал.",
	"trust": "Лисёнок: Вы друг другу доверились.",
	"follow": "Лисёнок: Давайте лапу. Я знаю дорогу.",
}

var _phase := Phase.SHORE
var _cell := Vector2(-2.25, -0.2)
var _katya := Vector2(-0.3, 0.27)
var _fox := FOX_CAMP
var _direction := Vector2.RIGHT
var _katya_dir := Vector2.LEFT
var _fox_dir := Vector2.LEFT
var _last_ground := _cell
var _moving := false
var _katya_moving := false
var _fox_moving := false
var _height := 0.0
var _jump_speed := 0.0
var _time := 0.0
var _busy := false
var _failed_flight := false
var _heard_fog_line := false
var _note := false
var _riddle_step := 0
var _route_index := 0
var _selected := NOWHERE
var _queued_step := NOWHERE
var _notice := ""
var _notice_time := 0.0
var _retreat := 0.0
var _boarding := false
var _intro_dialogue := false
var _flight_status := ""
var _path := PackedVector2Array()
var _use_on_arrival := false
var _steering := false
var _pointer_position := Vector2.ZERO
var _steer_point := Vector2.INF

@onready var _world: World = $World
@onready var _camera: Camera2D = $Camera2D
@onready var _prompt: Label = $Overlay/Prompt/Text
@onready var _voice: AudioStreamPlayer = $Voice
@onready var _music: AudioStreamPlayer = $Music
@onready var _effects: AudioStreamPlayer = $Effects


func _ready() -> void:
	$Backdrop/Fog.texture = _world.texture("fog")
	get_window().focus_exited.connect(_release_steering)
	$Overlay/Finish/Card/Stack/Menu.pressed.connect(_open.bind(GameDisplay.MENU_SCENE))
	$Overlay/Finish/Card/Stack/Garden.pressed.connect(_open.bind(GameDisplay.GARDEN_SCENE))
	$Overlay/Finish/Card/Stack/Replay.pressed.connect(_open.bind(SCENE))
	for panel: PanelContainer in [$Overlay/Header, $Overlay/Prompt, $Overlay/Finish/Card]:
		var ink := StyleBoxFlat.new()
		ink.bg_color = Color(0.055, 0.081, 0.149, 0.94)
		ink.border_color = Color("71708d")
		ink.set_border_width_all(1)
		ink.set_corner_radius_all(5)
		ink.content_margin_left = 10
		ink.content_margin_right = 10
		ink.content_margin_top = 5
		ink.content_margin_bottom = 5
		panel.add_theme_stylebox_override("panel", ink)
	_camera.position = Vector2(78, 24)
	_camera.reset_smoothing()
	_update_visuals()
	var point := GameDisplay.restore_point(self)
	if point.is_empty():
		_arrive.call_deferred()
	else:
		_phase = point.phase
		_failed_flight = point.failed
		_note = point.note
		_katya = point.katya
		_fox = point.fox
		if _note:
			_world.damaged = true
			_riddle_step = 4
			$Overlay/Header/Stack/Status.text = "Свет и Доверие · 2 из 3"
		_reset_checkpoint()
		_update_visuals()
		_camera.reset_smoothing()


func _process(delta: float) -> void:
	if not _busy and _phase != Phase.FINISHED and (_failed_flight or _phase != Phase.SHORE):
		GameDisplay.save_point(self, {"phase": _phase, "failed": _failed_flight, "note": _note,
			"katya": _katya if _phase not in [Phase.OUTBOUND, Phase.RETURN] else Vector2.ZERO,
			"fox": _fox if _phase != Phase.RETURN else FOX_CAMP})
	_time += delta
	_notice_time = maxf(0.0, _notice_time - delta)
	_retreat = maxf(0.0, _retreat - delta)
	_music.volume_db = move_toward(_music.volume_db, MUSIC_LEVEL - 6.0 if _voice.playing else MUSIC_LEVEL, delta * 32.0)
	if _phase in [Phase.SHORE, Phase.ISLAND, Phase.DEPART] and not _busy:
		_walk(delta)
		if (_phase == Phase.SHORE and _failed_flight and not _heard_fog_line
			and not _use_on_arrival and _height <= 0.0 and _jump_speed <= 0.0
			and _near(Vector2(World.START))):
			_approach_katya(false)
	elif _queued_step != NOWHERE and not _voice.playing and not _busy:
		_selected = _queued_step
		_queued_step = NOWHERE
		_step_bridge()
	_update_visuals()


func _release_steering() -> void:
	_steering = false


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_release_steering()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_open(GameDisplay.MENU_SCENE)
		return
	if _busy or _phase == Phase.FINISHED or event.is_echo():
		return
	if event is InputEventMouse:
		_pointer_input(event)
	elif event.is_action_pressed("restart"):
		_reset_checkpoint()
	elif event.is_action_pressed("purr"):
		_cancel_walk()
		_interact()
	elif event.is_action_pressed("jump") and _phase in [Phase.SHORE, Phase.ISLAND, Phase.DEPART] and _height <= 0.0:
		_cancel_walk()
		_jump_speed = 76.0
	elif _phase in [Phase.OUTBOUND, Phase.RETURN] and event is InputEventKey and event.pressed:
		_select_with_key(event)


func _pointer_input(event: InputEventMouse) -> void:
	_pointer_position = event.position
	var point := _world.get_global_transform_with_canvas().affine_inverse() * event.position
	var on_bridge := _phase in [Phase.OUTBOUND, Phase.RETURN]
	if event is InputEventMouseMotion:
		if on_bridge:
			_point_at_plank(point)
		elif _steering and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_steer_to(point)
		else:
			_steering = false
		return
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	get_viewport().set_input_as_handled()
	_steering = false
	if not event.pressed:
		return
	if on_bridge:
		if _point_at_plank(point):
			_step_bridge()
		elif not _voice.playing:
			_show_notice("Шагай по одной опоре. Нажми на соседнюю доску.", 1.8)
		return
	if _height > 0.0 or _jump_speed > 0.0:
		return
	var action := _action_at(point)
	if action.is_finite():
		_walk_to(action, true)
	else:
		_steer_point = point
		_steering = _walk_to(World.unproject(point), false)
		if not _steering and not _voice.playing:
			_show_notice("Здесь нет прохода. Выбери место на своём берегу.", 1.8)


func _steer_to(point: Vector2) -> void:
	if point.distance_to(_steer_point) >= 3.0:
		_steer_point = point
		_walk_to(World.unproject(point), false)


func _point_at_plank(point: Vector2) -> bool:
	var tile := Vector2i(World.unproject(point).round())
	if tile == _route()[_route_index + 1] or (tile != NOWHERE and tile == _wrong_option()):
		_selected = tile
		_direction = (World.project(Vector2(tile)) - World.project(_cell)).normalized()
		return true
	return false


func _sprite_hit(point: Vector2, foot: Vector2, key: String, height: float) -> bool:
	var tex := _world.texture(key)
	if tex == null:
		return false
	var size := tex.get_size() * (height / tex.get_height())
	var rect := Rect2(World.project(foot) - Vector2(size.x * 0.5, height), size)
	return rect.has_point(point)


func _action_at(point: Vector2) -> Vector2:
	if _world.beacon.is_finite() and point.distance_to(_world.beacon) <= 11.0:
		match _phase:
			Phase.SHORE: return Vector2(World.START) if _failed_flight else World.DOCK
			Phase.ISLAND: return Vector2(World.ARRIVAL) if _note else CAMP
			Phase.DEPART: return World.DOCK
	var tile := Vector2i(World.unproject(point).round())
	match _phase:
		Phase.SHORE, Phase.DEPART:
			if _phase == Phase.DEPART or not _failed_flight:
				if _sprite_hit(point, World.DOCK, "shore_0", 39.0) or point.distance_to(World.project(World.DOCK)) < 8.0:
					return World.DOCK
			elif tile in [World.START, World.OUTBOUND[1]] or _sprite_hit(point, _katya, "katya_0", 53.0):
				return Vector2(World.START)
		Phase.ISLAND:
			if _note:
				if tile in [World.ARRIVAL, World.RETURN[1]] or _sprite_hit(point, _fox, "fox_0", 29.0):
					return Vector2(World.ARRIVAL)
			elif (_sprite_hit(point, _fox, "fox_0", 29.0)
				or _sprite_hit(point, World.FIRE, "props_2", 32.0)
				or point.distance_to(World.project(CAMP)) < 7.0):
				return CAMP
	return Vector2.INF


func _walk_to(goal: Vector2, interact: bool) -> bool:
	if interact and _near(goal, CAMP_REACH if goal == CAMP else 32.0):
		_cancel_walk()
		_interact()
		return true
	var route := _world.walking_path(_cell, goal)
	if route.is_empty():
		return false
	_path = route
	_use_on_arrival = interact
	_world.destination = route[-1]
	return true


func _cancel_walk() -> void:
	_path.clear()
	_use_on_arrival = false
	_steering = false
	_world.destination = Vector2.INF


func _follow_path(delta: float) -> void:
	var point := World.project(_cell)
	var distance := WALK_SPEED * delta
	while distance > 0.0 and not _path.is_empty():
		var next := point.move_toward(_path[0], distance)
		if next != point:
			_direction = point.direction_to(next)
			_moving = true
		distance -= point.distance_to(next)
		point = next
		if point != _path[0]:
			break
		_path.remove_at(0)
	_cell = World.unproject(point)
	_last_ground = _cell
	if _path.is_empty():
		_world.destination = Vector2.INF
		if _use_on_arrival:
			_use_on_arrival = false
			_interact()


func _walk(delta: float) -> void:
	var screen := Vector2(float(_down(KEY_D, KEY_RIGHT)) - float(_down(KEY_A, KEY_LEFT)),
		float(_down(KEY_S, KEY_DOWN)) - float(_down(KEY_W, KEY_UP)))
	_moving = false
	if _height > 0.0 or _jump_speed > 0.0:
		_jump_speed -= 243.0 * delta
		_height = maxf(0.0, _height + _jump_speed * delta)
		if _height == 0.0 and not _world.can_walk(_cell, 0.0):
			_cell = _last_ground
	if screen == Vector2.ZERO:
		if _steering:
			_steer_to(_world.get_global_transform_with_canvas().affine_inverse() * _pointer_position)
		if not _path.is_empty():
			_follow_path(delta)
		return
	_cancel_walk()
	_direction = screen.normalized()
	var step := World.unproject(_direction * (WALK_SPEED * delta))
	var candidate := _cell + step
	if not _world.can_walk(candidate, _height):
		candidate = _cell + Vector2(step.x, 0)
		if not _world.can_walk(candidate, _height):
			candidate = _cell + Vector2(0, step.y)
	if _world.can_walk(candidate, _height):
		_moving = _cell.distance_squared_to(candidate) > 0.000001
		_cell = candidate
		if _world.can_walk(_cell, 0.0):
			_last_ground = _cell


func _down(first: Key, second: Key) -> bool:
	return Input.is_physical_key_pressed(first) or Input.is_physical_key_pressed(second)


func _interact() -> void:
	if _height > 0.0:
		return
	match _phase:
		Phase.SHORE:
			if not _failed_flight and _near(World.DOCK):
				_flight(false)
			elif _failed_flight and _near(Vector2(World.START)):
				_approach_katya(true)
		Phase.OUTBOUND, Phase.RETURN:
			_step_bridge()
		Phase.ISLAND:
			if _near(CAMP, CAMP_REACH) and not _note:
				_campfire()
			elif _note and _near(Vector2(World.ARRIVAL)):
				_start_bridge(Phase.RETURN)
		Phase.DEPART:
			if _near(World.DOCK):
				_flight(true)


func _arrive() -> void:
	_busy = true
	_boarding = true
	_flight_status = "Орех идёт на посадку…"
	var start := _cell
	var meeting := _katya
	_cell = World.DOCK + Vector2(-0.10, -0.12)
	_katya = World.DOCK + Vector2(0.13, -0.10)
	_world.boarding_shift = Vector2(-104, -76)
	var landing := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	landing.tween_property(_world, "boarding_shift", Vector2.ZERO, 1.35)
	await landing.finished
	_boarding = false
	_cell = start
	_katya = meeting
	_intro_dialogue = true
	$Overlay/Header.hide()
	_direction = World.project(_cell).direction_to(World.project(FOX_CAMP))
	_katya_dir = World.project(_katya).direction_to(World.project(FOX_CAMP))
	for cue in ["spot_fox", "try_walnut"]:
		_speak(cue)
		await get_tree().create_timer(_notice_time, false).timeout
	_notice_time = 0.0
	_intro_dialogue = false
	$Overlay/Header.show()
	_busy = false


func _flight(departure: bool) -> void:
	_busy = true
	_boarding = true
	_moving = false
	_notice_time = 0.0
	_cell = World.DOCK + Vector2(-0.1, -0.12)
	_katya = World.DOCK + Vector2(0.13, -0.1)
	var flight := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if departure:
		_flight_status = "Полёт к Саду Падающих Теней…"
		flight.tween_property(_world, "boarding_shift", Vector2(328, -210), 1.65)
	else:
		_flight_status = "Летим к костру на острове…"
		var toward_fire := World.project(World.FIRE) - World.project(World.DOCK)
		flight.tween_property(_world, "boarding_shift", toward_fire * 0.26 + Vector2(0, -24), 0.65)
		flight.tween_property(_world, "boarding_shift", toward_fire * 0.74 + Vector2(0, -24), 1.0)
		flight.tween_callback(func() -> void:
			_flight_status = "Орех разворачивается к свёртку…"
			_world.walnut_returning = true
		)
		flight.tween_property(_world, "boarding_shift", toward_fire * 0.14 + Vector2(0, -17), 0.95)
		flight.tween_property(_world, "boarding_shift", Vector2.ZERO, 0.40)
	await flight.finished
	_world.walnut_returning = false
	_boarding = false
	_busy = false
	if departure:
		_phase = Phase.FINISHED
		_cell = Vector2(-100, -100)
		_katya = _cell
		$Overlay/Prompt.hide()
		GameDisplay.remember_scene(self, GameDisplay.GARDEN_SCENE)
		$Overlay/Finish.show()
		$Overlay/Finish/Card/Stack/Garden.grab_focus()
		return
	_failed_flight = true
	_cell = World.DOCK + Vector2(0.15, -0.37)
	_last_ground = _cell
	_katya = Vector2(-0.17, 0.30)
	_show_notice("Орех вернулся к свёртку. Катя ждёт у дымного моста.", 4.2)


func _route() -> Array[Vector2i]:
	return World.RETURN if _phase == Phase.RETURN else World.OUTBOUND


func _approach_katya(start_crossing: bool) -> void:
	if not _heard_fog_line:
		_heard_fog_line = true
		_busy = true
		_cancel_walk()
		_moving = false
		_direction = World.project(_cell).direction_to(World.project(_katya))
		_speak("fog_courage")
		await get_tree().create_timer(_notice_time, false).timeout
		_notice_time = 0.0
		_busy = false
	if start_crossing:
		_start_bridge(Phase.OUTBOUND)


func _start_bridge(phase: Phase) -> void:
	_phase = phase
	_route_index = 0
	_cell = Vector2(_route()[0])
	_selected = _route()[1]
	_moving = false
	_katya = _cell + PARTNER_OFFSET
	if phase == Phase.RETURN:
		_fox = Vector2(_selected) + Vector2(0.17, -0.16)
		_speak("follow")
	else:
		_speak("take_paw")


func _wrong_option() -> Vector2i:
	if _phase == Phase.OUTBOUND and _route()[_route_index] == Vector2i(3, 0):
		return World.SHORTCUT
	if _phase == Phase.RETURN and _route()[_route_index] == Vector2i(6, -1):
		return World.COLLAPSED
	return NOWHERE


func _select_with_key(event: InputEventKey) -> void:
	var key := event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	var direction := Vector2.ZERO
	match key:
		KEY_A, KEY_LEFT: direction = Vector2.LEFT
		KEY_D, KEY_RIGHT: direction = Vector2.RIGHT
		KEY_W, KEY_UP: direction = Vector2.UP
		KEY_S, KEY_DOWN: direction = Vector2.DOWN
	if direction == Vector2.ZERO:
		return
	var route := _route()
	var best_score := 0.05
	for option: Vector2i in [route[_route_index + 1], _wrong_option()]:
		if option == NOWHERE:
			continue
		var delta := World.project(Vector2(option - route[_route_index]))
		var score := delta.normalized().dot(direction)
		if score > best_score:
			_selected = option
			best_score = score
			_direction = delta.normalized()


func _step_bridge() -> void:
	if _selected == NOWHERE:
		return
	if _voice.playing:
		_queued_step = _selected
		return
	if _selected == _wrong_option():
		_retreat = 0.24
		_show_notice("Дым рассыпается. Выбери опору с целым краем.", 1.8)
		return
	var route := _route()
	var target := Vector2(_selected)
	_direction = World.project(target - _cell).normalized()
	_katya_dir = _direction
	_fox_dir = _direction
	_busy = true
	_moving = true
	_katya_moving = true
	var fox_leads := _phase == Phase.RETURN
	_fox_moving = fox_leads
	var together := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var cat_leads := _phase == Phase.OUTBOUND and _route_index >= 3
	together.tween_property(self, "_cell", target, 0.39).set_delay(0.10 if not cat_leads else 0.0)
	together.tween_property(self, "_katya", target + PARTNER_OFFSET, 0.39).set_delay(0.12 if cat_leads or fox_leads else 0.0)
	if fox_leads:
		var ahead := Vector2(route[mini(_route_index + 2, route.size() - 1)]) + Vector2(0.17, -0.16)
		# On the final step the fox stops beside Katya instead of covering the dock approach.
		together.tween_property(self, "_fox", ahead, 0.35)
	await together.finished
	_effects.pitch_scale = 0.95 if _route_index % 2 == 0 else 1.05
	_play(_effects, "step.wav")
	_busy = false
	_moving = false
	_katya_moving = false
	_fox_moving = false
	_route_index += 1
	if _route_index == route.size() - 1:
		_bridge_exit()
		return
	_selected = route[_route_index + 1] if _wrong_option() == NOWHERE else NOWHERE
	if _phase == Phase.OUTBOUND and _route_index == 3:
		_speak("your_turn")


func _bridge_exit() -> void:
	_selected = NOWHERE
	_last_ground = _cell
	if _phase == Phase.OUTBOUND:
		_phase = Phase.ISLAND
		_katya = Vector2(7.75, 0.26)
		_katya_dir = Vector2.RIGHT
		_show_notice("Подойди к лисёнку у костра.", 2.3)
		return
	_phase = Phase.DEPART
	_busy = true
	_katya = World.DOCK + Vector2(0.23, -0.17)
	_world.apple_origin = World.project(_fox) - Vector2(0, 16)
	_world.apple_target = World.project(_katya) - Vector2(1, 22)
	_world.apple_progress = 0.0
	var toss := create_tween()
	toss.tween_property(_world, "apple_progress", 1.0, 0.75)
	await toss.finished
	_world.apple_progress = -1.0
	_busy = false
	_show_notice("Катя поймала яблоко. Возвращайся к ореху.", 3.0)


func _campfire() -> void:
	if _voice.playing:
		return
	match _riddle_step:
		0: _speak("riddle")
		1: _speak("remember")
		2: _speak("trust")
		3: _take_note()
	_riddle_step += 1


func _take_note() -> void:
	_busy = true
	_katya = Vector2(7.8, 0.09)
	_world.spark_progress = 0.0
	_world.spark_target = World.project(_katya) - Vector2(0, 23)
	_effects.pitch_scale = 1.0
	_play(_effects, "chime.wav")
	var glow := create_tween().set_trans(Tween.TRANS_SINE)
	glow.tween_property(_world, "spark_progress", 1.0, 1.65)
	await glow.finished
	_world.spark_progress = -1.0
	_note = true
	_world.damaged = true
	_busy = false
	$Overlay/Header/Stack/Status.text = "Свет и Доверие · 2 из 3"
	_show_notice("Доверие в часах. Серая тень добралась до моста.", 3.2)
	var settings := ConfigFile.new()
	settings.load("user://echo_valley.cfg")
	settings.set_value("campaign", "trust", true)
	settings.save("user://echo_valley.cfg")


func _reset_checkpoint() -> void:
	_queued_step = NOWHERE
	_cancel_walk()
	_voice.stop()
	_notice_time = 0.0
	_height = 0.0
	_jump_speed = 0.0
	match _phase:
		Phase.SHORE:
			_cell = Vector2(-1.0, 0.0) if _failed_flight else Vector2(-2.25, -0.2)
		Phase.OUTBOUND, Phase.RETURN:
			_start_bridge(_phase)
		Phase.ISLAND:
			_cell = Vector2(World.ARRIVAL)
		Phase.DEPART:
			_cell = World.DOCK + Vector2(0.15, -0.40)
	_last_ground = _cell


func _near(target: Vector2, radius := 32.0) -> bool:
	return World.project(_cell).distance_to(World.project(target)) <= radius


func _update_visuals() -> void:
	var on_bridge := _phase in [Phase.OUTBOUND, Phase.RETURN]
	var overboard := _world.boarding_shift if _boarding else Vector2.ZERO
	var cat_point := World.project(_cell) + overboard
	var katya_point := World.project(_katya) + overboard
	var cat_pose := _pose(_direction, _moving)
	if _height > 0.0:
		cat_pose = 6
	elif on_bridge and (_selected != NOWHERE or _retreat > 0.0) and not _moving and _route_index >= 3:
		cat_pose = 7
	var katya_pose := _pose(_katya_dir, _katya_moving)
	if on_bridge and not _katya_moving and _phase == Phase.OUTBOUND and _route_index < 3:
		katya_pose = 6
	elif _world.spark_progress >= 0.0:
		katya_pose = 7
	_world.actors = [
		_actor("semyon", cat_pose, cat_point, 30.0, _direction, _height + (12.0 if _boarding else 0.0)),
		_actor("katya", katya_pose, katya_point, 53.0, _katya_dir, 13.0 if _boarding else 0.0),
		_actor("fox", _fox_pose(), World.project(_fox), 29.0, _fox_dir, 0.0),
	]
	if _note and not _boarding and _phase == Phase.ISLAND:
		_world.actors.append({"key": "props_6", "point": katya_point + Vector2(10, 1), "height": 15.0, "lift": 17.0})
	_world.elapsed = _time
	_world.selection = _selected
	_world.occupied = _route()[_route_index] if on_bridge else NOWHERE
	_world.guide = _route()[_route_index + 1] if on_bridge and (_phase == Phase.RETURN or _route_index < 3) else NOWHERE
	if _phase == Phase.ISLAND and _note:
		_world.guide = World.ARRIVAL
	elif _phase == Phase.SHORE and _failed_flight:
		_world.guide = World.START
	_update_objective(on_bridge)
	_world.queue_redraw()
	var camera_point := World.project(_cell)
	if _boarding and _phase == Phase.SHORE:
		camera_point += overboard * 0.65
	if _phase == Phase.FINISHED:
		camera_point = World.project(World.DOCK)
	_camera.position = Vector2(clampf(camera_point.x + 35.0, 78.0, 286.0), clampf(camera_point.y + 10.0, 17.0, 78.0))
	if _intro_dialogue:
		_camera.position = Vector2(105.0, 55.0)
	_prompt.text = _hud_text()


func _update_objective(on_bridge: bool) -> void:
	var title: Label = $Overlay/Header/Stack/Title
	_world.beacon = Vector2.INF
	_world.fork_option = NOWHERE
	if _phase == Phase.FINISHED:
		$Overlay/Header.hide()
		return
	if on_bridge:
		var fork := _wrong_option()
		title.text = "Переправа · %d из %d" % [_route_index, _route().size() - 1]
		if fork != NOWHERE and not _busy:
			_world.fork_option = fork
			_world.guide = _route()[_route_index + 1]
		return
	var target := World.project(World.DOCK) - Vector2(0, 46)
	match _phase:
		Phase.SHORE:
			title.text = "Сядь на крылатый орех"
			if _intro_dialogue:
				title.text = "Остров Тихого Пламени"
			elif _failed_flight:
				title.text = "Возьми Катю за руку"
				target = World.project(_katya) - Vector2(0, 61)
		Phase.ISLAND:
			if _note:
				title.text = "Вернись к мосту"
				target = World.project(Vector2(World.ARRIVAL)) - Vector2(0, 15)
			else:
				title.text = "Прими искру Доверия" if _riddle_step >= 3 else "Поговори с лисёнком"
				target = World.project(_fox) - Vector2(0, 36)
		Phase.DEPART:
			title.text = "Взлети на орехе"
	if not _busy and not _voice.playing:
		_world.beacon = target + Vector2(0, roundf(sin(_time * 3.5) * 1.5))


func _actor(kind: String, pose: int, point: Vector2, height: float, direction: Vector2, lift: float) -> Dictionary:
	return {"key": "%s_%d" % [kind, pose], "point": point, "height": height,
		"flip": direction.x < -0.1 and not (kind == "fox" and pose == 3), "lift": lift,
		"shadow": 9.0 if kind == "katya" else 11.0}


func _pose(direction: Vector2, moving: bool) -> int:
	var north := 1 if direction.y < -0.2 else 0
	return north + (2 if moving and int(_time * 10.0) % 2 == 0 else 0)


func _fox_pose() -> int:
	if _world.apple_progress >= 0.0:
		return 4
	if _phase == Phase.RETURN:
		return (2 if int(_time * 9.0) % 2 == 0 else 1) if _fox_moving else 4
	return 3 if _phase >= Phase.DEPART else 0


func _hud_text() -> String:
	if _notice_time > 0.0 or _voice.playing:
		return _notice
	if _boarding:
		return _flight_status
	match _phase:
		Phase.SHORE:
			if _failed_flight:
				return "ЛКМ по Кате или E — взять за руку" if _near(Vector2(World.START)) else "Нажми на Катю у моста."
			if _near(World.DOCK):
				return "ЛКМ по ореху или E — подлететь к острову"
			return "ЛКМ — идти · Удерживай, чтобы вести Семёна\nНажми на крылатый орех у причала."
		Phase.OUTBOUND:
			if _wrong_option() != NOWHERE:
				return "Выбери опору с целым краем.\nЩёлкни по ней или выбери стрелкой и нажми E."
			if _route_index < 3:
				return "Катя показывает дорогу.\nНажми на следующую опору или подтверди шаг E."
			return ("Теперь Семён ведёт Катю.\n" if _route_index == 3 else "") + BRIDGE_KEYS
		Phase.ISLAND:
			if _note:
				return "ЛКМ по краю моста или E — начать переправу" if _near(Vector2(World.ARRIVAL)) else "Нажми на площадку у начала моста."
			if _near(CAMP, CAMP_REACH):
				return "ЛКМ по лисёнку или E — " + ["поговорить", "вспомнить переправу", "продолжить", "принять искру"][_riddle_step] if _riddle_step < 4 else "Золотая искра летит к часам."
			return "Нажми на лисёнка у костра."
		Phase.RETURN:
			return "Лисёнок показывает опору.\n" + BRIDGE_KEYS
		Phase.DEPART:
			return "ЛКМ по ореху или E — взлететь" if _near(World.DOCK) else "Нажми на крылатый орех."
	return ""


func _show_notice(message: String, duration: float) -> void:
	_notice = message
	_notice_time = duration


func _speak(cue: String) -> void:
	_play(_voice, cue + ".mp3")
	var duration := _voice.stream.get_length() + 0.25 if _voice.playing else 0.0
	_show_notice(LINES[cue], maxf(3.0, duration))


func _play(player: AudioStreamPlayer, file: String) -> void:
	var path := World.ASSETS + file
	if not ResourceLoader.exists(path):
		return
	player.stream = load(path) as AudioStream
	player.play()


func _open(path: String) -> void:
	var error := GameDisplay.change_scene(self, path)
	if error != OK:
		push_error("Could not open %s: %s" % [path, error_string(error)])
