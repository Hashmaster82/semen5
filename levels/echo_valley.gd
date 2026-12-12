extends Node2D

const BreakfastArrival = preload("res://levels/breakfast_arrival.gd")
const KatyaMotion = preload("res://actors/katya_motion.gd")

const Cat = preload("res://actors/semen.gd")
const GameDisplay = preload("res://display/game_display.gd")
const Layout = preload("res://levels/echo_valley_layout.gd")
const ValleyWorld = preload("res://levels/echo_valley_world.gd")
const Wildlife = preload("res://levels/echo_valley_wildlife.gd")
const StoryRustle = preload("res://levels/echo_valley_story_rustle.gd")
const Rhythm = preload("res://levels/gallery_rhythm.gd")
const Lesson = preload("res://levels/echo_valley_lesson.gd")

const MENU := "res://ui/main_menu.tscn"
const NEXT_LEVEL := "res://levels/quiet_flame.tscn"
const SETTINGS := "user://echo_valley.cfg"
const BACKDROPS := [
	preload("res://assets/gallery/echo_valley.png"),
	preload("res://assets/echo_valley/canyon_lower.png"),
	preload("res://assets/echo_valley/canyon_pass.png"),
]
const ZONES := [0, 1, 1, 1, 1, 2]
const DETAIL_BACKDROPS := {
	&"quiet": preload("res://assets/echo_valley/quiet_alcove.png"),
	&"chambers": preload("res://assets/echo_valley/echo_chambers.png"),
}
const RUSTLE = preload("res://assets/echo_valley/rustle.png")
const IDLE = preload("res://assets/characters/hd/katya_idle.png")
const SIGNAL = preload("res://assets/characters/hd/katya_signal.png")
const BRACE = preload("res://assets/characters/hd/katya_brace.png")
const BUNDLE = preload("res://assets/characters/hd/katya_bundle.png")
const WALNUT = preload("res://assets/gallery/walnut.png")
const PURR = preload("res://assets/gallery/purr.wav")
const STONE_ROLL = preload("res://assets/echo_valley/stone_roll.mp3")
const CANYON_ROLL = preload("res://assets/echo_valley/canyon_roll.mp3")
const TICK_NOTE = preload("res://assets/echo_valley/tick_note.mp3")
const PUFF = preload("res://assets/echo_valley/puff.mp3")
const TIVIT = preload("res://assets/echo_valley/tivit.mp3")

const LINES := {
	&"katya_arrival": ["Катя", "Привет! Слышишь, Семён? Скалы отвечают.", preload("res://assets/echo_valley/katya_arrival.mp3")],
	&"semen_egg": ["Семён", "Ой, яйцо покатилось!", preload("res://assets/echo_valley/semen_egg.mp3")],
	&"katya_strike": ["Катя", "Тронь плиту. Ступеньки поднимутся за раскатом.", preload("res://assets/echo_valley/katya_strike.mp3")],
	&"katya_wave": ["Катя", "Прыгай за волной. Отдохни на опоре.", preload("res://assets/echo_valley/katya_wave.mp3")],
	&"katya_rustles": ["Катя", "Шорохи едят гул. Подожди, пока уши опустятся.", preload("res://assets/echo_valley/katya_rustles.mp3")],
	&"katya_listen": ["Катя", "Стой. Послушай. Звук идёт снизу.", preload("res://assets/echo_valley/katya_listen.mp3")],
	&"katya_puzzle": ["Катя", "Сбрось камешек в боковой жёлоб. Шорох побежит на звук.", preload("res://assets/echo_valley/katya_puzzle.mp3")],
	&"katya_anchor": ["Катя", "Видишь широкий уступ? Встретимся у арки.", preload("res://assets/echo_valley/katya_anchor.mp3")],
	&"semen_give": ["Семён", "Отдай!", preload("res://assets/echo_valley/semen_give.mp3")],
	&"katya_caught": ["Катя", "Семён, мои руки! Спустись к серебряному разрыву.", preload("res://assets/echo_valley/katya_caught.mp3")],
	&"katya_motor": ["Катя", "Слышишь тонкое «и»? В паузе начинай мурлыкать.", preload("res://assets/echo_valley/katya_motor.mp3")],
	&"semen_nose": ["Семён", "Кать, быстрее. Нос щекочет.", preload("res://assets/echo_valley/semen_nose.mp3")],
	&"semen_breakfast": ["Семён", "Ладно, так и быть, завтрак твой.", preload("res://assets/echo_valley/semen_breakfast.mp3")],
	&"rustle_thanks": ["Шорох", "Спасибо!", preload("res://assets/echo_valley/rustle_thanks.mp3")],
	&"katya_apples": ["Катя", "Печёными яблоками пахнет. Вон с того перевала!", preload("res://assets/echo_valley/katya_apples.mp3")],
}

const CHAPTERS := ["Прибытие", "Каменные ступени", "Тихая тропа", "Встречные раскаты", "Нота Света", "Перевал"]
const START := 0
const HALF_VIEW := 288.0
const TRAIL_LIGHT_POINTS := 12 # Matches the route uniform in the trail shader.
const MOTOR_PERIOD := 6.0
const MOTOR_NOTE := 2.8
const MOTOR_BEAT := 4.35
const MOTOR_HITS := 3

enum Light { HIDDEN, RELEASING, FREE, CARRIED, STORED }

var _world: ValleyWorld
var _wildlife := Wildlife.new()
var _story_rustle: StoryRustle
var _room: Dictionary
var _room_index := START
var _branch := -1
var _visited_branches: Array[int] = []
var _heard_trails: Array[int] = []
var _speaking: StringName
var _spoken: Array[StringName] = []
var _checkpoint: Vector2
var _return_point := ValleyWorld.ZERO_POINT
var _room_width := 0.0
var _room_age := 0.0
var _caption_left := 0.0
var _cue_left := 0.0
var _cue := ""
var _auto_left := 0.0
var _last_scree := -1
var _transitioning := false
var _finished := false
var _assist := false
var _secret := false
var _arrival_part := 0
var _breakfast: BreakfastArrival
var _meter: Rhythm
var _motor_active := false
var _motor_time := 0.0
var _motor_beat := -1
var _motor_hits := 0
var _light := Light.HIDDEN
var _trail_wave_age := -1.0

@onready var _cat: Cat = $Semen
@onready var _katya: Sprite2D = $Katya
@onready var _walnut: Sprite2D = $Walnut
@onready var _camera: Camera2D = $Camera
@onready var _trail_light: ColorRect = $TrailLight
@onready var _trail_material: ShaderMaterial = _trail_light.material
@onready var _panorama: TextureRect = $Backdrop/Panorama
@onready var _holder: Node2D = $World
@onready var _voice: AudioStreamPlayer = $Voice
@onready var _music: AudioStreamPlayer = $Music
@onready var _echo: AudioStreamPlayer = $Echo
@onready var _accent: AudioStreamPlayer = $Accent
@onready var _distant_note: AudioStreamPlayer2D = $DistantNote
@onready var _purr: AudioStreamPlayer = $Purr
@onready var _hud: Control = $Overlay/HUD
@onready var _chapter: Label = $Overlay/HUD/Header/Stack/Chapter
@onready var _title: Label = $Overlay/HUD/Header/Stack/Room
@onready var _objective: Label = $Overlay/HUD/Status/Objective
@onready var _hint: Label = $Overlay/HUD/Hint/Text
@onready var _lesson: Lesson = $Overlay/HUD/Lesson
@onready var _caption: PanelContainer = $Overlay/HUD/Caption
@onready var _speaker: Label = $Overlay/HUD/Caption/Stack/Speaker
@onready var _line: Label = $Overlay/HUD/Caption/Stack/Line
@onready var _finish: Control = $Overlay/Finish
@onready var _fade: ColorRect = $Overlay/Fade


func _ready() -> void:
	add_child(_wildlife)
	var settings := ConfigFile.new()
	if settings.load(SETTINGS) == OK:
		_assist = settings.get_value("play", "wide_windows", false)
	_voice.finished.connect(func():
		if _speaking != &"" and not _spoken.has(_speaking):
			_spoken.append(_speaking)
		_speaking = &""
	)
	_cat.swiped.connect(_strike)
	_purr.stream = PURR
	_purr.finished.connect(_repeat_purr)
	_distant_note.stream = TICK_NOTE
	_walnut.texture = WALNUT
	_walnut.offset.y = -WALNUT.get_height() * 0.5
	$Overlay/Finish/Card/Stack/Menu.pressed.connect(_go_to_menu)
	$Overlay/Finish/Card/Stack/Next.pressed.connect(_go_to.bind(NEXT_LEVEL))
	$Overlay/Finish/Card/Stack/Replay.pressed.connect(_go_to.bind(scene_file_path))
	var point := GameDisplay.restore_point(self)
	var room := int(point.get("room", START))
	var branch := int(point.get("branch", -1))
	if room < 0 or room >= Layout.ROOMS.size() or branch < -1 or branch >= Layout.BRANCHES.size():
		point = {}
		room = START
		branch = -1
	_return_point = point.get("return", ValleyWorld.ZERO_POINT)
	_light = point.get("light", Light.HIDDEN)
	_motor_hits = point.get("hits", 0)
	_secret = point.get("secret", false)
	_visited_branches.assign(point.get("visited", []))
	_heard_trails.assign(point.get("trails", []))
	_open_room(room, branch, point.get("spawn", ValleyWorld.ZERO_POINT))
	_reveal(0.52)


func _physics_process(delta: float) -> void:
	if _transitioning or _finished:
		return
	_room_age += delta
	_caption_left = maxf(0.0, _caption_left - delta)
	_caption.visible = _caption_left > 0.0
	_cue_left = maxf(0.0, _cue_left - delta)
	_world.advance(delta)
	_update_room_events(delta)
	_update_katya()
	# The bottom-anchored sprite breathes without lifting its soles.
	_katya.scale.y = 0.25 * (1.0 + sin(_room_age * 2.4) * 0.003)
	_update_listening()
	_update_trail_light(delta)
	_update_scree()
	_remember_perch()
	_update_light(delta)
	if not _transitioning and not _finished and _light != Light.RELEASING:
		GameDisplay.save_point(self, {
			"room": _room_index, "branch": _branch, "spawn": _checkpoint,
			"return": _return_point, "light": _light, "hits": _motor_hits, "secret": _secret,
			"visited": _visited_branches, "trails": _heard_trails,
		})
	_update_hint()
	_update_camera(delta)
	_wildlife.advance(delta, _cat.position, _trail_light.visible)
	var vertical: bool = _room.get("vertical", false)
	var base: Vector3i = _room["ground"][0]
	if _cat.position.y > (base.z + 146.0 if vertical else 402.0):
		_retry()
		return
	if vertical:
		_update_summit()
		return
	var last: Vector3i = _room["ground"][-1]
	if _cat.position.x >= _room_width - 35.0 and absf(_cat.position.y - last.z) < 32.0:
		_exit_room()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		_go_to_menu()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"echo_assist"):
		toggle_assist()
		get_viewport().set_input_as_handled()
	elif not _transitioning and not _finished and not _breakfast_active():
		if event.is_action_pressed(&"restart"):
			_retry()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed(&"purr") and _room.has("motor"):
			_purr_pressed()
			get_viewport().set_input_as_handled()


func _open_room(index: int, branch: int, respawn := ValleyWorld.ZERO_POINT) -> void:
	if is_instance_valid(_breakfast):
		_breakfast.queue_free()
		_breakfast = null
	_room_index = index
	_branch = branch
	_room = Layout.ROOMS[index] if branch == -1 else Layout.BRANCHES[branch]
	_wildlife.configure(_room.get("wildlife", &""), _room.get("wildlife_kind", &"") == &"bat", _room.get("flocks", []))
	var story: StringName = _room.get("story", &"")
	var arriving := story == &"arrival"
	if arriving and _arrival_part < 2:
		_arrival_part = 0
	_room_width = float(_room["width"])
	if is_instance_valid(_world):
		_holder.remove_child(_world)
		_world.queue_free()
	_world = ValleyWorld.new()
	_holder.add_child(_world)
	_world.configure(_room, RUSTLE)
	_story_rustle = null
	if _room.has("story_rustle"):
		_story_rustle = StoryRustle.new()
		_story_rustle.position = _room["story_rustle"]
		_story_rustle.stays_for_breakfast = story == &"breakfast"
		_story_rustle.approach_handled = story == &"breakfast" and _spoken.has(&"rustle_thanks")
		_world.add_child(_story_rustle)
	_world.guard_reacted.connect(_on_guard_reacted)
	_world.trace_seen = branch == -1 and _heard_trails.has(index)
	_world.secret_found = _secret
	var floor: Vector3i = _room["ground"][0]
	_checkpoint = _room.get("spawn", Vector2(67, floor.z)) if respawn == ValleyWorld.ZERO_POINT else respawn
	_world.checkpoint = _checkpoint
	_cat.respawn(_checkpoint - Vector2(0, 1))
	_cat.accepts_input = not _transitioning
	_room_age = 0.0
	_cue_left = 0.0
	_last_scree = -1
	_auto_left = 0.9
	_caps_reset()
	_echo.stop()
	_echo.volume_db = -10.0
	_accent.stop()
	_distant_note.stop()
	_katya.visible = _room.has("katya")
	if _katya.visible:
		_katya.position = _room["katya"]
		_set_pose((BUNDLE if _arrival_part == 0 else BRACE) if arriving and _arrival_part < 2 else IDLE)
	_walnut.visible = _room.has("walnut")
	if _walnut.visible:
		_walnut.position = _room["walnut"]
		_walnut.scale = Vector2.ONE * (0.70 if arriving else 0.90)
	var chapter: int = _room["chapter"]
	_panorama.texture = DETAIL_BACKDROPS.get(_room.get("art", &""), BACKDROPS[ZONES[chapter]])
	_chapter.text = "%s  /  %d · %s" % ["Долина Эха", chapter + 1, CHAPTERS[chapter]]
	_title.text = _room["title"]
	_objective.text = "Свет под стеклом" if _light == Light.STORED else "Отыщи ноту Света"
	if _room.get("vertical", false):
		_objective.text = "Поднимись к Кате"
	_hint.text = _room["hint"]
	_lesson.hide()
	_hint.get_parent().show()
	_update_camera(0.0)
	if arriving:
		_world.egg = ValleyWorld.ZERO_POINT
		_world.hide_story_guard()
		if _arrival_part < 2:
			_arrival_part = 0
			_auto_left = 3.8
			_breakfast = BreakfastArrival.new()
			add_child(_breakfast)
			_breakfast.egg_released.connect(func() -> void: _speak(&"semen_egg"))
			_breakfast.completed.connect(_breakfast_finished)
			_cat.accepts_input = false
			_speak(&"katya_arrival")
		else:
			_set_pose(IDLE)
	elif story == &"shout":
		_auto_left = 999.0
		_world.cloud_pressure = 0.42
	if _room.has("motor"):
		_setup_plate()
	elif _room.has("line"):
		_set_pose(BRACE if _room["line"] == &"katya_caught" else SIGNAL)
		_speak(_room["line"])
	_update_katya()
	_trail_light.visible = _room.has("trail")
	_trail_wave_age = -1.0
	if _trail_light.visible:
		# Leave room around the camera view during jumps and falls.
		_trail_light.position = Vector2(-64, -64)
		_trail_light.size = Vector2(_room_width + 128.0, 524.0)
		_trail_material.set_shader_parameter("katya", _katya.position - Vector2(0, 32))
		var route := PackedVector2Array(_room.get("light_route", _room["trail"]))
		_trail_material.set_shader_parameter("route_size", mini(route.size(), TRAIL_LIGHT_POINTS))
		route.resize(TRAIL_LIGHT_POINTS)
		_trail_material.set_shader_parameter("route", route)
		_update_trail_light(0.0)


func _update_room_events(delta: float) -> void:
	var story: StringName = _room.get("story", &"")
	if story == &"arrival" and _arrival_part < 2:
		_update_arrival(delta)
	elif story == &"arrival" and _room_age >= 5.5 and _katya.texture == SIGNAL:
		_set_pose(IDLE)
	if is_instance_valid(_story_rustle):
		if _story_rustle.advance(delta, _cat.position):
			if story == &"breakfast":
				_speak(&"semen_breakfast")
			else:
				_speak(&"semen_give")
				_auto_left = 0.16
				_world.cloud_pressure = 1.0
		if story == &"breakfast" and not _voice.playing and _story_rustle.on_dialogue_finished():
			_speak(&"rustle_thanks")
	if _room.has("auto"):
		_auto_left -= delta
		var automatic: Array = _room["auto"]
		if _auto_left <= 0.0 and not _world.wave_active(automatic[1]):
			_launch(automatic[0], automatic[1], &"auto")
			_auto_left = automatic[2]
	var secret: Vector2 = _room.get("secret", ValleyWorld.ZERO_POINT)
	if not _secret and _cat.position.distance_to(secret) < 52.0:
		_secret = true
		_world.secret_found = true
		_sound(_accent, TIVIT)
		_show_cue("«Тивит». Семён запомнил тихий отклик.", 3.5)


func _update_arrival(delta: float) -> void:
	if not is_instance_valid(_breakfast):
		return
	_breakfast.advance(delta)
	if _breakfast.finished:
		return
	_cat.accepts_input = false
	if _arrival_part == 0 and _breakfast.elapsed >= 2.5:
		_arrival_part = 1
		_set_pose(BRACE)
		_sound(_accent, TIVIT)
		_show_cue("[За ближним камнем: «тивит»]", 2.2)


func _breakfast_finished() -> void:
	_arrival_part = 2
	_set_pose(SIGNAL)
	_cat.accepts_input = not _transitioning
	_objective.text = "Догони ушастого шороха с завтраком"
	_show_cue("Шорох поймал яйцо и убежал в ущелье.", 3.0)


func _strike(origin: Vector2, direction: int) -> void:
	if _transitioning or _breakfast_active() or not _cat.is_on_floor():
		return
	var branch: Array = _room.get("branch", [])
	if not branch.is_empty() and origin.distance_to(branch[0]) < 68.0 and not _visited_branches.has(branch[1]):
		var point: Vector2 = branch[0]
		_return_point = point
		_travel(_room_index, branch[1])
		return
	var nearest := _source_at(direction)
	if not nearest.is_empty():
		_launch(nearest[0], nearest[1], nearest[2] if nearest.size() > 2 else &"strike")


func _source_at(direction := 0) -> Array:
	var nearest: Array = []
	var reach := 67.0
	for source: Array in _room.get("sources", []):
		var point: Vector2 = source[0]
		var offset := point - _cat.position
		if absf(offset.x) < reach and absf(offset.y) <= 23.0 and offset.x * direction >= -25.0:
			nearest = source
			reach = absf(offset.x)
	return nearest


func _launch(point: Vector2, track: StringName, mode: StringName) -> void:
	if _world.wave_active(track):
		return
	if track == &"main" and _world.lure_in_flight():
		return
	var guard: Vector2 = _room.get("guard", ValleyWorld.ZERO_POINT)
	var cut := ValleyWorld.ZERO_POINT
	var reaction := 0.0
	if mode == &"lure":
		cut = _room["lure"]
		reaction = 6.2 if _assist else 5.7
	elif track == _room.get("intercept", &"") and not _world.is_distracted():
		cut = guard
		reaction = 2.8
	_world.launch(point, track, 4.15 if _assist else 3.0, cut, reaction)
	_sound(_echo, CANYON_ROLL if mode == &"auto" else STONE_ROLL)


func _on_guard_reacted(group: StringName) -> void:
	_sound(_accent, PUFF)
	if group != &"side":
		_show_cue("Шорох поглотил раскат. Дальние уступы остались в скале.", 2.6)


func _update_scree() -> void:
	var patches: Array = _room.get("scree", [])
	for index in range(patches.size()):
		var patch: Vector3i = patches[index]
		if _cat.is_on_floor() and absf(_cat.position.y - patch.z) < 7.0 and _cat.position.x >= patch.x and _cat.position.x < patch.y:
			if index != _last_scree:
				_last_scree = index
				var guard: Vector2 = _room["guard"]
				_world.puff(guard, 3.5)
				_world.launch(Vector2(_cat.position.x, patch.z), &"scree", 0.0, guard)
				_sound(_accent, PUFF)
				_show_cue("[Камни зашуршали]", 1.8)
			return
	_last_scree = -1


func _update_listening() -> void:
	var listening := _cat.is_on_floor() and not _motor_active and not _breakfast_active() and Input.is_action_pressed(&"listen_echo")
	_cat.accepts_input = not listening and not _motor_active and not _breakfast_active()
	var target := _world.target_for_listening(_cat.position)
	if listening and not _world.listening and _trail_light.visible:
		_trail_wave_age = 0.0
		_trail_material.set_shader_parameter("wave_start", _cat.position.x)
	if listening and target != ValleyWorld.ZERO_POINT:
		if not _world.listening:
			_distant_note.position = target
			_distant_note.play()
		if _room.has("trail") and not _world.trace_seen:
			_world.trace_seen = true
			_heard_trails.append(_room_index)
		_cat.facing = 1 if target.x >= _cat.position.x else -1
		_cat.sprite.flip_h = _cat.facing < 0
	_world.listening = listening
	_world.listen_from = _cat.position - Vector2(0, 30)
	_world.listen_target = target
	if listening:
		_cat.velocity.x = 0.0


func _update_trail_light(delta: float) -> void:
	if not _trail_light.visible:
		return
	if _trail_wave_age >= 0.0:
		_trail_wave_age += delta
		if _trail_wave_age > 6.2 + _room_width / 560.0:
			_trail_wave_age = -1.0
	_trail_material.set_shader_parameter("wave_age", _trail_wave_age)
	_trail_material.set_shader_parameter("semen", _cat.position - Vector2(0, 21))


func _remember_perch() -> void:
	if not _cat.is_on_floor():
		return
	var vertical: bool = _room.get("vertical", false)
	var perches: Array = _room.get("perches", [_room["safe_perch"]] if _room.has("safe_perch") else [])
	for perch: Vector2 in perches:
		if perch == _checkpoint or (vertical and perch.y >= _checkpoint.y):
			continue
		if absf(_cat.position.y - perch.y) >= 7.0 or (not vertical and absf(_cat.position.x - perch.x) >= 38.0):
			continue
		_checkpoint = perch
		_world.checkpoint = perch
		_show_cue("Широкая опора. Отсюда можно повторить следующий подъём.", 2.5)
		break


func _setup_plate() -> void:
	_meter = Rhythm.new()
	_meter.position = _room["motor"]
	_meter.hits = _motor_hits
	_meter.completed = _motor_hits >= MOTOR_HITS
	_world.add_child(_meter)
	_world.binds = MOTOR_HITS - _motor_hits
	_world.cloud_pressure = 1.0 if _light == Light.HIDDEN else 0.0
	_set_pose(BRACE if _light == Light.HIDDEN else SIGNAL)
	if _light == Light.RELEASING:
		_light = Light.FREE
	if _light == Light.FREE:
		_world.light = _room["listen"]


func toggle_assist() -> void:
	_assist = not _assist
	var settings := ConfigFile.new()
	settings.load(SETTINGS)
	settings.set_value("play", "wide_windows", _assist)
	settings.save(SETTINGS)
	_show_cue("Помощь включена" if _assist else "Помощь выключена", 2.0)


func _at_motor() -> bool:
	return _cat.is_on_floor() and _cat.position.distance_to(_room["motor"]) <= 48.0


func _purr_pressed() -> void:
	if _light != Light.HIDDEN:
		return
	var plate: Vector2 = _room["motor"]
	if not _motor_active:
		if not _at_motor():
			return
		_checkpoint = plate
		_motor_active = true
		_motor_time = 0.0
		_motor_beat = -1
		_cat.velocity.x = 0.0
		_cat.is_purring = true
		_cat.accepts_input = false
		_meter.active = true
		_meter.beat_at = MOTOR_BEAT / MOTOR_PERIOD
		_purr.play()
		_sound(_echo, CANYON_ROLL)
		return
	var beat := floori(_motor_time / MOTOR_PERIOD)
	if _motor_beat == beat:
		return
	if not _in_purr_window():
		_show_cue("Дождись, пока кольцо сойдётся с меткой.", 1.8)
		return
	_motor_beat = beat
	_motor_hits += 1
	_meter.hits = _motor_hits
	_meter.strike()
	_world.binds = MOTOR_HITS - _motor_hits
	_world.flash_reply()
	if _motor_hits >= MOTOR_HITS:
		_release_light()


func _in_purr_window() -> bool:
	return absf(fposmod(_motor_time, MOTOR_PERIOD) - MOTOR_BEAT) <= _purr_tolerance()


func _purr_tolerance() -> float:
	return 0.90 if _assist else 0.53


func _update_light(delta: float) -> void:
	if not _room.has("motor"):
		return
	var plate: Vector2 = _room["motor"]
	if _light == Light.HIDDEN and _at_motor():
		_checkpoint = plate
		_world.checkpoint = plate
		_speak(&"katya_motor")
	if _motor_active:
		var previous := fposmod(_motor_time, MOTOR_PERIOD)
		_motor_time += delta
		var phase := fposmod(_motor_time, MOTOR_PERIOD)
		_echo.volume_db = lerpf(-10.0, -60.0, smoothstep(1.45, MOTOR_NOTE, phase))
		if phase < previous:
			_sound(_echo, CANYON_ROLL)
		elif previous < MOTOR_NOTE and phase >= MOTOR_NOTE:
			_sound(_accent, TICK_NOTE)
			_show_cue("[Из разрыва тянется тонкое «и»]", 0.95)
		_meter.phase = phase / MOTOR_PERIOD
		_meter.in_window = _in_purr_window() and _motor_beat != floori(_motor_time / MOTOR_PERIOD)
		_world.revealed_note = phase >= MOTOR_NOTE
	if _light == Light.FREE and absf(_cat.position.x - _world.light.x) < 30.0 and absf(_cat.position.y - _world.light.y) < 65.0:
		_light = Light.CARRIED
		_speak(&"semen_nose")
	if _light == Light.CARRIED:
		_world.light = _cat.position + Vector2(_cat.facing * 17.0, -30.0)
		if _cat.is_on_floor() and _cat.position.distance_to(_katya.position) < 48.0:
			_light = Light.STORED
			_objective.text = "Свет под стеклом"
			_show_cue("Серебряная капля скользнула под стекло часов.", 3.8)
			_sound(_accent, TICK_NOTE)
	if _light == Light.STORED:
		_update_katya()
		_world.light = _katya_point(Vector2(16, -61))


func _release_light() -> void:
	_stop_motor()
	_meter.completed = true
	_light = Light.RELEASING
	_world.revealed_note = true
	_set_pose(SIGNAL)
	var crack: Vector2 = _room["listen"]
	_world.orb = _katya_point(Vector2(23, -61))
	var release := _world.create_tween()
	release.set_parallel(true)
	release.tween_property(_world, "cloud_pressure", 0.0, 1.5)
	release.tween_property(_world, "orb", crack + Vector2(8, 0), 0.58).set_trans(Tween.TRANS_SINE)
	var emergence := _world.create_tween()
	emergence.tween_callback(_expose_light.bind(crack)).set_delay(0.58)
	emergence.tween_property(_world, "light", crack, 0.36).set_trans(Tween.TRANS_SINE)
	emergence.tween_callback(_mark_light_free)


func _expose_light(crack: Vector2) -> void:
	_world.light = crack + Vector2(13, 9)
	_world.orb = ValleyWorld.ZERO_POINT
	_sound(_accent, TICK_NOTE)


func _mark_light_free() -> void:
	_light = Light.FREE


func _stop_motor() -> void:
	_motor_active = false
	_cat.is_purring = false
	if is_instance_valid(_meter):
		_meter.active = false
	_purr.stop()


func _repeat_purr() -> void:
	if _motor_active:
		_purr.play()


func _update_summit() -> void:
	if not _cat.is_on_floor() or absf(_cat.position.y - _katya.position.y) > 7.0:
		return
	_objective.text = "Садись в орех"
	var close_to_walnut := _cat.position.distance_to(_walnut.position) < 49.0
	var cue: StringName = _room["summit_line"]
	if not _spoken.has(cue) and not _voice.playing:
		if close_to_walnut or absf(_cat.position.x - _katya.position.x) < 92.0:
			_set_pose(SIGNAL)
			_speak(cue)
	if close_to_walnut and _spoken.has(cue) and not _caption.visible:
		_exit_room()


func _exit_room() -> void:
	if _room.has("motor") and _light != Light.STORED:
		_show_cue("Вернись к плите у разрыва." if _light == Light.HIDDEN else "Сначала поднеси каплю к Кате.", 1.4)
		return
	if _branch >= 0:
		_visited_branches.append(_branch)
		_travel(_room_index, -1, _return_point)
		_return_point = ValleyWorld.ZERO_POINT
	elif _room_index + 1 < Layout.ROOMS.size():
		_travel(_room_index + 1, -1)
	else:
		_finish_level()


func _retry() -> void:
	if _transitioning or _finished:
		return
	_travel(_room_index, _branch, _checkpoint)


func _travel(index: int, branch: int, respawn := ValleyWorld.ZERO_POINT) -> void:
	_transitioning = true
	_cat.accepts_input = false
	_stop_motor()
	_fade.show()
	var change := create_tween()
	change.tween_property(_fade, "color:a", 1.0, 0.16)
	change.tween_callback(_open_room.bind(index, branch, respawn))
	change.tween_property(_fade, "color:a", 0.0, 0.26)
	change.tween_callback(_stop_transition)


func _reveal(duration: float) -> void:
	_transitioning = true
	_cat.accepts_input = false
	var enter := create_tween()
	enter.tween_property(_fade, "color:a", 0.0, duration)
	enter.tween_callback(_stop_transition)


func _stop_transition() -> void:
	_transitioning = false
	_cat.accepts_input = not _breakfast_active()
	_fade.hide()


func _finish_level() -> void:
	_finished = true
	_cat.accepts_input = false
	var settings := ConfigFile.new()
	settings.load(SETTINGS)
	settings.set_value("campaign", "light", true)
	if _secret:
		settings.set_value("campaign", "tivit", true)
	settings.save(SETTINGS)
	_hud.hide()
	_cat.set_physics_process(false)
	var approach := KatyaMotion.run_to(self, _katya, _walnut.position + Vector2(-52, 0), 0.65)
	approach.tween_callback(func() -> void:
		var cockpit := KatyaMotion.prepare_cockpit(_walnut, _katya, _cat)
		var boarding := KatyaMotion.board(self, _katya, _cat, cockpit + Vector2(17, 12), cockpit + Vector2(-18, -8))
		boarding.tween_callback(_lift_walnut)
	)


func _lift_walnut() -> void:
	var lift := create_tween()
	lift.set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	var ascent := Vector2(89, -101)
	for passenger: Node2D in [_walnut, _cat, _katya]:
		lift.tween_property(passenger, "position", passenger.position + ascent, 1.06)
	lift.chain().tween_callback(_show_finish)


func _show_finish() -> void:
	$Overlay/Finish/Card/Stack/Secret.visible = _secret
	GameDisplay.remember_scene(self, NEXT_LEVEL)
	_finish.show()
	$Overlay/Finish/Card/Stack/Next.grab_focus()


func _set_pose(texture: Texture2D) -> void:
	_katya.texture = texture
	_katya.scale = Vector2.ONE * 0.25
	_katya.offset = Vector2(-texture.get_width() * 0.5, -texture.get_height())
	_update_katya()


func _update_katya() -> void:
	if not _katya.visible:
		return
	if _breakfast_active():
		_katya.flip_h = false
		_world.katya_facing = 1.0
		return
	var target := _cat.position
	# A guiding gesture points along the route; conversation and the watch
	# handover follow Semyon, including when he walks behind Katya.
	var handover := _room.has("motor") and _light in [Light.CARRIED, Light.STORED]
	if _katya.texture == SIGNAL and not handover:
		target = _room.get("listen", Vector2(_room_width, _katya.position.y))
	var distance := target.x - _katya.position.x
	if absf(distance) > 18.0:
		_katya.flip_h = distance < 0.0
	_world.katya_facing = -1.0 if _katya.flip_h else 1.0


func _katya_point(local_point: Vector2) -> Vector2:
	return _katya.position + Vector2(-local_point.x if _katya.flip_h else local_point.x, local_point.y)


func _caps_reset() -> void:
	_voice.stop()
	_speaking = &""
	_caption.hide()
	_caption_left = 0.0


func _speak(cue: StringName) -> void:
	if _spoken.has(cue) or cue == _speaking:
		return
	_speaking = cue
	if cue not in [&"katya_strike", &"katya_motor"]:
		_spoken.append(cue)
	var entry: Array = LINES[cue]
	_speaker.text = entry[0]
	_line.text = entry[1]
	_sound(_voice, entry[2])
	_caption_left = _voice.stream.get_length() + 0.55
	_caption.show()


func _sound(player: AudioStreamPlayer, stream: AudioStream) -> void:
	player.stream = stream
	player.play()


func _show_cue(text: String, duration: float) -> void:
	_cue = text
	_cue_left = duration


func _update_hint() -> void:
	var source: Array = _source_at() if _cat.is_on_floor() else []
	_world.near_source = ValleyWorld.ZERO_POINT if source.is_empty() else source[0]
	var branch: Array = _room.get("branch", [])
	var branch_near := not branch.is_empty() and _cat.position.distance_to(branch[0]) < 72.0 and not _visited_branches.has(branch[1])
	if _show_lesson(source, branch_near):
		var look_below := _room.has("trail") or (_room.has("chute") and _cat.position.y > 295.0)
		_lesson.place_above_route(look_below, _caption.visible)
		_hint.get_parent().hide()
		return
	_lesson.hide()
	_hint.get_parent().show()
	if _cue_left > 0.0:
		_hint.text = _cue
	elif _world.listening:
		_hint.text = "Поблизости нет тихого отклика. Отпусти Q, чтобы идти."
	elif _room.has("summit_line") and _spoken.has(_room["summit_line"]) and _cat.position.y <= _katya.position.y + 7.0:
		_hint.text = "Подойди к волшебному ореху."
	else:
		_hint.text = _room["hint"]


func _show_lesson(source: Array, branch_near: bool) -> bool:
	if _cue_left > 0 and _cue.begins_with("Помощь") and not _motor_active:
		return false
	if _room.has("motor") and _show_light_lesson():
		return true
	if _room.has("chute") and _cat.position.x < 518.0:
		_show_hall_lesson()
		return true
	if _world.listening and _room.has("listen"):
		_show_listening_lesson()
		return true
	if _cue_left > 0.0:
		return false
	if branch_near:
		if _room.has("fork_labels"):
			_lesson.show_step("X", "Балкон «Тивит»", "Загляни на балкон или спустись к нижней тропе за нотой.")
		else:
			_lesson.show_step("X", "Сухой жёлоб", "Здесь можно спокойно проверить, как раскат возвращается от стены.")
		return true
	if _trail_light.visible:
		_show_trail_lesson()
		return true
	return _room.has("art") and _show_ledge_lesson(source)


func _show_light_lesson() -> bool:
	if _motor_active:
		var cycle := fposmod(_motor_time, MOTOR_PERIOD) / MOTOR_PERIOD
		var window := Vector2(MOTOR_BEAT - _purr_tolerance(), MOTOR_BEAT + _purr_tolerance()) / MOTOR_PERIOD
		_lesson.show_cycle(cycle, MOTOR_NOTE / MOTOR_PERIOD, window, _motor_hits, _meter.in_window,
			_motor_beat == floori(_motor_time / MOTOR_PERIOD))
		return true
	match _light:
		Light.HIDDEN:
			if not _at_motor():
				var dx: float = _room["motor"].x - _cat.position.x
				_lesson.show_step("↓" if absf(dx) <= 48 else ("→" if dx > 0 else "←"), "К плите у разрыва", "Встань на середину плиты.")
				return true
			_lesson.show_step("E", "Сядь на плиту у разрыва", "Начинай мурлыкать. Ответ в паузе распустит один виток на руках Кати.")
		Light.RELEASING:
			_lesson.show_step("", "Катя направляет шарик к разрыву", "Серебряная капля потянется к свету.")
		Light.FREE:
			_lesson.show_step("", "Свет вышел из разрыва", "Подойди под серебряную каплю. Семён подхватит её носом.")
		Light.CARRIED:
			_lesson.show_step("", "Поднеси Свет к Кате", "Подойди к часам. Катя подставит их под каплю.")
		Light.STORED:
			_lesson.show_step("", "Свет под стеклом", "Иди к арке справа.")
	return true


func _show_hall_lesson() -> void:
	var amber := Lesson.AMBER
	if _cat.position.y > 295.0 and _cat.is_on_floor():
		_lesson.show_step("R", "Нижняя полка", "Вернись к началу зала и попробуй ещё раз.", amber)
	elif _world.wave_reaches_ledge(&"main"):
		if not _show_ledge_lesson([]):
			_lesson.show_step("", "Раскат ушёл под уступы", "Двигайся к краю и прыгай на поднявшиеся ступени.", amber)
	elif _world.lure_in_flight():
		_lesson.show_step("", "Камешек катится по жёлобу", "Дождись удара о дальнюю стенку. Шорох повернётся на звук.", amber)
	elif _world.is_distracted():
		var detail := "Подойди к правому камню и нажми X, пока шорох занят."
		if _world.wave_active(&"main"):
			detail = "Дождись, пока стихнет первый раскат, затем нажми X у правого камня."
		_lesson.show_step("X", "Шорох ушёл в сторону", detail, amber, _world.distraction_left())
	elif _world.wave_active(&"main") or _cue_left > 0.0:
		_lesson.show_step("X", "Шорох перекрыл путь раскату", "Сначала сбрось камешек с левого жёлоба. Только потом тронь правый камень.", amber)
	else:
		_lesson.show_step("X", "Отвлеки шороха", "Нажми X у левого жёлоба. Звук камешка уведёт шороха от уступов.", amber)


func _show_listening_lesson() -> void:
	if _trail_light.visible:
		if _trail_wave_age < 0.0:
			_lesson.show_step("Q", "Волна погасла", "Отпусти и снова нажми Q, чтобы осветить путь.")
		else:
			_lesson.show_step("Q", "Свет указывает путь", "Отпусти Q и двигайся по освещённым уступам.")
		return
	if _world.listen_target == ValleyWorld.ZERO_POINT:
		_lesson.show_step("Q", "Отклик уже рядом", "Отпусти Q, чтобы идти дальше.")
		return
	var offset := _world.listen_target - _world.listen_from
	var direction := "слева" if offset.x < 0.0 else "справа"
	if offset.y > 15.0:
		direction += " и ниже"
	elif offset.y < -20.0:
		direction += " и выше"
	_lesson.show_step("Q", "Серебряный отклик %s" % direction, "Отпусти Q и иди по светящемуся следу.")


func _show_trail_lesson() -> void:
	if _trail_light.visible:
		if _trail_wave_age < 0.0:
			_lesson.show_step("Q", "Прислушайся на твёрдой земле", "Нажми Q, чтобы осветить путь.")
		elif _room.has("fork_labels") and _cat.position.x < 273.0:
			_lesson.show_step("Q", "За нотой — вниз", "Сойди с края на нижнюю полку. Верхняя тропа ведёт на балкон.")
		elif _room.has("light_route"):
			_lesson.show_step("Q", "Спуск к разрыву", _room["hint"])
		else:
			_lesson.show_step("Q", "Иди к арке", "Когда свет угаснет, остановись на уступе и снова нажми Q.")


func _show_ledge_lesson(source: Array) -> bool:
	var ledge := _world.next_ledge(_cat.position)
	var amber := Lesson.AMBER
	if ledge != null:
		match ledge.current_state():
			ValleyWorld.Ledge.State.APPROACHING:
				_lesson.show_step("", "Уступ поднимается", "Подожди, пока камень дойдёт до светлой кромки.", amber)
				return true
			ValleyWorld.Ledge.State.RAISED:
				_lesson.show_step("Пробел", "Прыгай на поднятый уступ", "Полоса показывает, сколько ещё продержится камень.", amber, ledge.lifetime_fraction())
				return true
			ValleyWorld.Ledge.State.SINKING:
				_lesson.show_step("", "Уступ скоро осядет", "С него сыплется пыль. С твёрдой опоры дождись нового раската.", amber)
				return true
	if not source.is_empty():
		var uses_pebble := source.size() > 2
		if _world.wave_active(source[1]):
			_lesson.show_step("", "Раскат в пути", "Смотри на кромки впереди. Уступы поднимутся по очереди.", amber)
		else:
			var title := "Сбрось камешек в жёлоб" if uses_pebble else "Тронь звенящий камень"
			var detail := "Удар о стенку вернёт раскат и поднимет уступы." if uses_pebble else "Нажми X. Раскат выдвинет камни из скалы."
			_lesson.show_step("X", title, detail, amber)
		return true
	if ledge != null and _room.has("auto"):
		_lesson.show_step("", "Дождись раската на твёрдой опоре", "Пыль отметит край камня перед подъёмом.", amber)
		return true
	return false


func _breakfast_active() -> bool:
	return is_instance_valid(_breakfast) and not _breakfast.finished


func _camera_target() -> Vector2:
	if _breakfast_active():
		return Vector2(clampf(_breakfast.focus.x, HALF_VIEW, _room_width - HALF_VIEW), 164)
	if _room.get("vertical", false):
		var base: Vector3i = _room["ground"][0]
		var summit: Vector3i = _room["ground"][-1]
		return Vector2(_room_width * 0.5, clampf(_cat.position.y - 92.0, summit.z - 92.0, base.z - 92.0))
	return Vector2(clampf(_cat.position.x + 62.0, HALF_VIEW, _room_width - HALF_VIEW),
		clampf(_cat.position.y - 92.0, 148.0, 211.0))


func _update_camera(delta: float) -> void:
	_camera.position = _camera_target() if delta == 0.0 else _camera.position.lerp(_camera_target(), 1.0 - exp(-7.0 * delta))
	if _room.get("vertical", false):
		var base: Vector3i = _room["ground"][0]
		var summit: Vector3i = _room["ground"][-1]
		var height := inverse_lerp(base.z - 92.0, summit.z - 92.0, _camera.position.y)
		_panorama.position = Vector2(-22.0, lerpf(-26.0, -14.0, height))
		_panorama.modulate = Color(0.70, 0.74, 0.85).lerp(Color.WHITE, height)
		return
	_panorama.modulate = Color.WHITE
	_panorama.position = Vector2(-16.0 - 17.0 * (_camera.position.x - HALF_VIEW) / maxf(1.0, _room_width - 2 * HALF_VIEW), -14.0)


func _go_to_menu() -> void:
	_go_to(MENU)


func _go_to(path: String) -> void:
	_caps_reset()
	_music.stop()
	_echo.stop()
	_accent.stop()
	_distant_note.stop()
	_stop_motor()
	var error := GameDisplay.change_scene(self, path)
	if error != OK:
		push_error("Could not open %s: %s" % [path, error_string(error)])
