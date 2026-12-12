extends Node3D

const GameDisplay := preload("res://display/game_display.gd")
const World := preload("res://levels/falling_shadows_world.gd")
const VOICES := "res://assets/garden/"
const SEEDS_TAP := preload("res://assets/quiet_flame/step.wav")
const CAMERA_OFFSET := Vector3(3.7, 4.5, 7.5)
const NEXT_BRANCH_TEXT := "Пробел — прыжок   ·   R — вернуться на опору"

enum Phase { BENCH, FENCE, TREE, CLIMB, DESCENT, EXIT, DEPARTURE, FLIGHT, FINISH }

const CUES := {
	"landing": ["Катя", "Семён! Видишь скамейку? Идём туда."],
	"bench": ["Катя", "Смотри! Я прошла сквозь забор. Иди за мной."],
	"tree": ["Катя", "Смотри вверх. Нота на ветке."],
	"climb": ["Катя", "Твой путь наверх. Я жду внизу."],
	"star": ["Семён", "Холодная звезда! Катя, держи."],
	"tower": ["Катя", "В часах три ноты. Пора лететь к башне."],
}

var _phase := Phase.BENCH
var _branch := 0
var _checkpoint := World.START
var _busy := false
var _time := 0.0
var _fx_time := 0.0
var _walk_time := 0.0
var _cat: Node3D
var _cat_body: Node3D
var _cat_legs: Array[Node3D] = []
var _katya_legs: Array[Node3D] = []
var _katya_arms: Array[Node3D] = []
var _katya_walk := 0.0
var _fence_walk: Tween
var _jump_side := Vector3.ZERO
var _orbit_yaw := 0.0
var _target := Vector3.ZERO
var _voice_time := 0.0
var _voice_queue: Array[String] = []
var _voices: Dictionary[String, AudioStream] = {}
var _katya_previous := Vector3.ZERO
var _camera_look := Vector3.ZERO
var _show_tower := 0.0

@onready var _world: World = $World
@onready var _player: CharacterBody3D = $Semen
@onready var _camera: Camera3D = _world.camera
@onready var _header: Label = $HUD/Margins/Stack/Header/Title
@onready var _goal: Label = $HUD/Margins/Stack/Goal/Text
@onready var _speaker: Label = $HUD/Margins/Stack/Dialogue/Rows/Speaker
@onready var _subtitle: Label = $HUD/Margins/Stack/Dialogue/Rows/Text
@onready var _dialogue: PanelContainer = $HUD/Margins/Stack/Dialogue
@onready var _tip: Label = $HUD/Margins/Stack/Tip
@onready var _finish: Control = $HUD/Finish
@onready var _continue: Button = $HUD/Finish/Card/Stack/Continue
@onready var _music: AudioStreamPlayer = $Music
@onready var _voice: AudioStreamPlayer = $Voice
@onready var _effects: AudioStreamPlayer = $Effects


func _ready() -> void:
	for cue: String in CUES:
		var path := VOICES + cue + ".mp3"
		if ResourceLoader.exists(path):
			_voices[cue] = load(path)
	_cat = _world.model(_player, World.CAT, Vector3.ZERO, 1.06)
	_cat_body = _cat.get_node("Body")
	for limb in ["FrontL", "FrontR", "BackL", "BackR"]:
		_cat_legs.append(_cat_body.get_node(limb))
	for side in ["L", "R"]:
		_katya_legs.append(_world.katya.get_node("Body/Leg" + side))
		_katya_arms.append(_world.katya.get_node("Body/Arm" + side))
	_cat.rotation.y = PI
	_world.katya.rotation.y = PI
	_continue.pressed.connect(_continue_to_race)
	$HUD/Finish/Card/Stack/Replay.pressed.connect(_replay)
	$Semen/Ears.make_current()
	_player.position = World.START
	_world.katya.position = World.START + Vector3(-0.9, -0.1, -2.7)
	_katya_previous = _world.katya.position
	_set_goal("Подойди к белой скамейке", World.BENCH + Vector3(1.5, 0.0, 0.20))
	_tip.text = "WASD / стрелки — движение   ·   Пробел — прыжок"
	_update_camera(0.0, true)
	var point := GameDisplay.restore_point(self)
	if point.is_empty():
		_say(["landing"])
		return
	_phase = point.phase
	_branch = point.branch
	_checkpoint = point.spawn
	_world.lift_fence()
	_world.katya.position = World.KATYA
	_katya_previous = World.KATYA
	_tip.text = NEXT_BRANCH_TEXT
	if _phase in [Phase.DESCENT, Phase.EXIT]:
		_world.note.stop()
		_apply_star()
		_phase = point.phase
	_set_goal(point.goal, point.target)
	_return_to_checkpoint()


func _process(delta: float) -> void:
	if not _busy and _phase in [Phase.TREE, Phase.CLIMB, Phase.DESCENT, Phase.EXIT]:
		GameDisplay.save_point(self, {"phase": _phase, "branch": _branch, "spawn": _checkpoint,
			"target": _target, "goal": _goal.text})
	_time += delta
	_fx_time -= delta
	_show_tower = maxf(0.0, _show_tower - delta)
	if _voice_time > 0.0:
		_voice_time -= delta
		if _voice_time <= 0.0:
			_next_line()
	var music_target := -30.0 if _voice.playing else -22.0
	if _phase in [Phase.EXIT, Phase.DEPARTURE]:
		music_target -= 13.0
	elif _phase in [Phase.FLIGHT, Phase.FINISH]:
		music_target = -22.0
	var music_fade_rate := 60.0 if _phase == Phase.FLIGHT else 24.0
	_music.volume_db = move_toward(_music.volume_db, music_target, delta * music_fade_rate)
	if _world.katya.get_parent() == _world:
		_update_katya(delta)
	_world.birds.advance(_player.position, _phase in [Phase.BENCH, Phase.FENCE, Phase.TREE], delta)
	if not _busy and _phase < Phase.FINISH:
		_world.marker(_target, _time)
	_update_camera(delta)
	_world.fade_canopy(_player.global_position, _target, _phase != Phase.FINISH
		and _show_tower <= 0.0, delta)


func _physics_process(delta: float) -> void:
	if _busy or _phase == Phase.FINISH:
		return
	var direction := _direction()
	var speed := 3.75 if _phase == Phase.CLIMB else 4.5
	_player.velocity.x = direction.x * speed
	_player.velocity.z = direction.z * speed
	if _player.is_on_floor():
		_jump_side = Vector3.ZERO
		if Input.is_action_just_pressed("jump"):
			_player.velocity.y = 6.8
			if _orbits_tree():
				_jump_side = _movement_side()
		else:
			_player.velocity.y = -0.4
	else:
		_player.velocity.y -= 14.0 * delta
	_player.move_and_slide()
	_update_pose(direction, delta)
	if _player.position.y < -0.83:
		_return_to_checkpoint()
		return
	_update_story()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_open_menu()
	elif not _busy and _phase != Phase.FINISH and event.is_action_pressed("restart"):
		_return_to_checkpoint()
	elif not _busy and event.is_action_pressed("purr"):
		_interact()


func _direction() -> Vector3:
	var x := Input.get_axis("move_left", "move_right")
	var z := maxf(float(Input.is_physical_key_pressed(KEY_S)), Input.get_action_strength("ui_down"))
	z -= maxf(float(Input.is_physical_key_pressed(KEY_W)), Input.get_action_strength("ui_up"))
	var side := _movement_side()
	return (side * x + side.cross(Vector3.UP) * z).limit_length()


func _movement_side() -> Vector3:
	if not _player.is_on_floor() and _jump_side != Vector3.ZERO:
		return _jump_side
	var side := _camera.global_basis.x
	side.y = 0.0
	return side.normalized()


func _update_pose(direction: Vector3, delta: float) -> void:
	var moving := direction.length_squared() > 0.05
	var grounded := _player.is_on_floor()
	var swing := 0.0
	var crouch := 0.0
	if moving:
		_cat.rotation.y = lerp_angle(_cat.rotation.y, atan2(direction.x, direction.z), 1.0 - exp(-15.0 * delta))
		_walk_time += delta * (13.0 if _phase == Phase.CLIMB else 16.0)
		swing = sin(_walk_time) * 0.52
		crouch = absf(cos(_walk_time)) * 0.030
	if not grounded:
		swing = 0.0
		crouch = 0.025
	for i in _cat_legs.size():
		var angle := swing if i in [0, 3] else -swing
		if not grounded:
			angle = -0.58 if i < 2 else 0.74
		_cat_legs[i].rotation.x = lerpf(_cat_legs[i].rotation.x, angle, 1.0 - exp(-20.0 * delta))
	_cat_body.position.y = lerpf(_cat_body.position.y, crouch, 1.0 - exp(-14.0 * delta))
	_cat_body.rotation.x = clampf(-_player.velocity.y * 0.035, -0.24, 0.19) if not grounded else 0.0
	_cat_body.get_node("Tail").rotation.y = sin(_time * (6.0 if moving else 2.7)) * (0.27 if grounded else 0.14)


func _update_katya(delta: float) -> void:
	if _phase in [Phase.BENCH, Phase.TREE, Phase.CLIMB]:
		var final := World.BENCH + Vector3(1.75, 0.0, 0.20) if _phase == Phase.BENCH else World.KATYA
		var z := maxf(final.z, _player.position.z - 3.0)
		var x := final.x + 0.27 * sin((z - final.z) * 0.35)
		_world.katya.position = _world.katya.position.move_toward(Vector3(x, 0.0, z), delta * 4.87)
	var movement := _world.katya.position - _katya_previous
	_katya_previous = _world.katya.position
	var moving := Vector2(movement.x, movement.z).length_squared() > 0.000002
	var swing := 0.0
	if moving:
		_world.katya.rotation.y = lerp_angle(_world.katya.rotation.y, atan2(movement.x, movement.z), 1.0 - exp(-10.0 * delta))
		_katya_walk += delta * 12.0
		swing = sin(_katya_walk) * 0.54
	_katya_legs[1].rotation.x = swing
	_katya_arms[1].rotation.x = -swing * 0.50
	_katya_legs[0].rotation.x = -swing
	_katya_arms[0].rotation.x = swing * 0.50
	_world.katya.get_node("Body").position.y = 0.024 * absf(swing) / 0.54


func _update_story() -> void:
	match _phase:
		Phase.BENCH:
			if _near(_target, 1.3):
				_phase = Phase.FENCE
				_set_goal("Пройди сквозь тень вслед за Катей", World.FENCE)
				_fence_walk = create_tween()
				_fence_walk.tween_property(_world.katya, "position", World.FENCE + Vector3.FORWARD * 0.42, 0.95)
				_say(["bench"])
		Phase.FENCE:
			if _near(_target, 0.83):
				_phase = Phase.TREE
				_world.lift_fence()
				_fence_walk.kill()
				_checkpoint = World.FENCE + Vector3(0, 0.07, -0.35)
				_set_goal("Доберись до яблони и прыгни к ветке", World.BRANCHES[0])
				_tip.text = NEXT_BRANCH_TEXT
				_say(["tree"])
		Phase.TREE:
			if _player.is_on_floor() and _player.position.y < 0.20 and _player.position.z < -5.45:
				_checkpoint = Vector3(1.72, 0.05, -6.0)
			_track_branch()
		Phase.CLIMB:
			_track_branch()
		Phase.DESCENT:
			if _player.is_on_floor() and _player.position.y < 0.20:
				_show_exit()
		Phase.EXIT:
			if not _near(_target, 1.24):
				_tip.text = "Подойди ближе"
			else:
				_tip.text = "Посмотри на башню" if _dialogue.visible else "E — сесть на орех"


func _interact() -> void:
	if _phase == Phase.EXIT and _near(_target, 1.24) and not _dialogue.visible:
		_depart()


func _track_branch() -> void:
	if _phase == Phase.CLIMB and _player.position.y < 0.45:
		_return_to_checkpoint()
		return
	if _fx_time <= 0.0 and _player.position.z < -3.2:
		_world.note.play()
		_fx_time = 4.6
	var destination := World.BRANCHES[_branch]
	if not _player.is_on_floor() or not _near(destination, 0.73) or absf(_player.position.y - destination.y) > 0.20:
		return
	_checkpoint = destination + Vector3.UP * 0.05
	_branch += 1
	if _branch == World.BRANCHES.size():
		_collect_star()
	elif _phase == Phase.TREE:
		_phase = Phase.CLIMB
		_set_goal("Поднимись по светлым ветвям к звезде", World.BRANCHES[_branch])
		_say(["climb"], false)
	else:
		_target = World.BRANCHES[_branch]


func _collect_star() -> void:
	_busy = true
	_world.objective.hide()
	_world.note.stop()
	_say(["star"], false)
	_play("courage_found.wav")
	var star_flight := create_tween()
	star_flight.tween_property(_world.star, "position", _world.katya.position + Vector3.UP * 1.0, 1.03).set_trans(Tween.TRANS_SINE)
	await star_flight.finished
	_apply_star()


func _apply_star() -> void:
	_world.star.hide()
	_world.clock.position = _world.katya.position + Vector3(0.32, 0.87, 0.20)
	_world.clock.show()
	_header.text = "Сад Падающих Теней   ·   Ноты 3 / 3"
	_world.cloud.show()
	_world.exit_walnut.show()
	_phase = Phase.DESCENT
	_set_goal("Спустись с яблони к ореху", World.EXIT)
	_busy = false


func _show_exit() -> void:
	_busy = true
	_phase = Phase.EXIT
	_checkpoint = _player.position + Vector3.UP * 0.05
	_player.velocity = Vector3.ZERO
	_show_tower = 3.3
	_update_camera(0.0, true)
	_set_goal("Вернись к ореху. Следующая остановка — башня", World.EXIT)
	_say(["tower"], false)
	await get_tree().create_timer(2.8, false).timeout
	_show_tower = 0.0
	_update_camera(0.0, true)
	_apple_cue()
	_busy = false


func _depart() -> void:
	_busy = true
	_phase = Phase.DEPARTURE
	_world.objective.hide()
	_world.clock.hide()
	_goal.get_parent().hide()
	_tip.hide()
	_player.velocity = Vector3.ZERO
	var walnut := _world.exit_walnut
	var katya_seat := walnut.to_global(Vector3(0, 0.36, 0.34))
	var semen_seat := walnut.to_global(Vector3(0, 0.38, -0.36))
	var approach := create_tween()
	approach.tween_property(_world.katya, "global_position", World.EXIT + Vector3(-0.98, 0, 0.45), 0.85)
	await approach.finished
	var boarding := create_tween().set_trans(Tween.TRANS_SINE)
	boarding.tween_method(_boarding_hop.bind(_world.katya, _world.katya.global_position, katya_seat, 0.46), 0.0, 1.0, 0.52)
	await boarding.finished
	_world.katya.reparent(walnut)
	var sit := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	sit.tween_property(_world.katya, "rotation:y", PI, 0.25)
	sit.tween_property(_world.katya.get_node("Body"), "position:y", -0.43, 0.26)
	for leg in _katya_legs:
		sit.tween_property(leg, "rotation:x", -1.29, 0.26)
	for arm in _katya_arms:
		sit.tween_property(arm, "rotation:x", -0.44, 0.26)
	await sit.finished

	var leap := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	leap.tween_method(_boarding_hop.bind(_player, _player.global_position, semen_seat, 0.82), 0.0, 1.0, 0.57)
	leap.tween_property(_cat, "rotation:y", _cat.rotation.y + angle_difference(_cat.rotation.y, PI), 0.57)
	leap.tween_property(_cat_body, "position:y", -0.19, 0.57)
	leap.tween_property(_cat_body, "rotation:x", -0.32, 0.57)
	for i in _cat_legs.size():
		leap.tween_property(_cat_legs[i], "rotation:x", -0.25 if i < 2 else -1.12, 0.50)
	await leap.finished
	_player.reparent(walnut)
	await get_tree().create_timer(0.44, false).timeout

	_phase = Phase.FLIGHT
	var flight := create_tween().set_trans(Tween.TRANS_SINE)
	flight.tween_property(walnut, "position", World.EXIT + Vector3(0.65, 3.4, -1.5), 0.90).set_ease(Tween.EASE_IN)
	flight.parallel().tween_property(walnut, "rotation:z", -0.12, 0.90)
	flight.tween_property(walnut, "position", World.EXIT + Vector3(-4.0, 9.4, -11.8), 1.40).set_ease(Tween.EASE_OUT)
	flight.parallel().tween_property(walnut, "rotation:y", 0.46, 1.40)
	flight.parallel().tween_property(walnut, "rotation:z", 0.12, 1.40)
	await flight.finished
	_phase = Phase.FINISH
	GameDisplay.remember_scene(self, GameDisplay.RACE_SCENE)
	_finish.show()
	_continue.grab_focus()
	_busy = false


func _boarding_hop(progress: float, actor: Node3D, start: Vector3, seat: Vector3, height: float) -> void:
	actor.global_position = start.lerp(seat, progress) + Vector3.UP * sin(progress * PI) * height


func _return_to_checkpoint() -> void:
	_player.position = _checkpoint
	_player.velocity = Vector3.ZERO
	_jump_side = Vector3.ZERO
	_update_camera(0.0, true)


func _near(at: Vector3, distance: float) -> bool:
	return Vector2(_player.position.x - at.x, _player.position.z - at.z).length_squared() < distance * distance


func _orbits_tree() -> bool:
	return _phase in [Phase.TREE, Phase.CLIMB, Phase.DESCENT] and _player.position.z < -3.0


func _update_camera(delta: float, snap := false) -> void:
	var offset := CAMERA_OFFSET
	var look := _player.global_position + Vector3(0, 0.72, -0.88)
	if _phase == Phase.CLIMB:
		look = (_player.position + Vector3.UP * 0.65).lerp(_target + Vector3.UP * 0.18, 0.38)
	elif _phase in [Phase.DEPARTURE, Phase.FLIGHT, Phase.FINISH]:
		look = _world.exit_walnut.global_position + Vector3(-0.24, 0.82, 0.24)
		offset = Vector3(4.55, 2.3, 2.45)
	elif _phase == Phase.EXIT:
		if _show_tower > 0.0:
			look = Vector3(-7.7, 7.6, -30.0)
			offset = Vector3(8.1, 5.2, 16.0)
		else:
			look.z -= 1.0
			offset = Vector3(1.1, 3.8, 7.4)
	_camera_look = look if snap else _camera_look.lerp(look, 1.0 - exp(-7.0 * delta))
	if _orbits_tree():
		_place_tree_camera(delta, snap)
	else:
		var goal := _camera_look + offset
		_camera.position = goal if snap else _camera.position.lerp(goal, 1.0 - exp(-6.0 * delta))
		_orbit_yaw = atan2(_camera.position.x - _player.position.x, _camera.position.z - _player.position.z)
	_camera.look_at(_camera_look)


func _place_tree_camera(delta: float, snap: bool) -> void:
	var outward := _player.position - World.TREE
	outward.y = 0.0
	var radial_yaw := atan2(outward.x, outward.z)
	var climbing := _phase == Phase.CLIMB
	var bias := -0.57 if climbing else 0.46
	if climbing and _branch == World.BRANCHES.size() - 1:
		bias = 0.44
	var goal_yaw := radial_yaw + bias
	_orbit_yaw = goal_yaw if snap else lerp_angle(_orbit_yaw, goal_yaw, 1.0 - exp(-3.8 * delta))
	# Keep the camera inside an outward-facing cone so its path cannot cross the trunk.
	_orbit_yaw = radial_yaw + clampf(angle_difference(radial_yaw, _orbit_yaw), -1.14, 1.14)
	var distance := 6.2 if climbing else 7.6
	var height := (2.65 if climbing else 3.7) + _player.position.y
	if not snap:
		height = lerpf(_camera.position.y, height, 1.0 - exp(-6.0 * delta))
		distance = lerpf(Vector2(_camera.position.x - _player.position.x,
			_camera.position.z - _player.position.z).length(), distance, 1.0 - exp(-6.0 * delta))
	_camera.position = Vector3(_player.position.x + sin(_orbit_yaw) * distance, height,
		_player.position.z + cos(_orbit_yaw) * distance)


func _set_goal(text: String, target: Vector3) -> void:
	_goal.text = text
	_target = target


func _say(lines: Array[String], interrupt := true) -> void:
	if interrupt:
		_voice_queue.clear()
		_voice.stop()
		_voice_time = 0.0
	_voice_queue.append_array(lines)
	if _voice_time <= 0.0:
		_next_line()


func _next_line() -> void:
	if _voice_queue.is_empty():
		_dialogue.hide()
		return
	var cue: String = _voice_queue.pop_front()
	_speaker.text = CUES[cue][0]
	_subtitle.text = CUES[cue][1]
	_voice.stream = _voices.get(cue)
	_voice_time = maxf(2.7, 0.75 + float(_subtitle.text.length()) / 15.0)
	if _voice.stream:
		_voice.play()
		_voice_time = maxf(_voice_time, _voice.stream.get_length() + 0.22)
	_dialogue.show()


func _play(sound: String) -> void:
	_effects.stream = load(VOICES + sound)
	_effects.play()


func _apple_cue() -> void:
	_world.apple.position = _world.katya.position + Vector3(-0.30, 0.49, 0.29)
	_world.apple.show()
	var tap := AudioStreamPlayer3D.new()
	tap.stream = SEEDS_TAP
	tap.position = _world.apple.position
	tap.pitch_scale = 2.1
	tap.volume_db = -14.0
	_world.add_child(tap)
	tap.finished.connect(tap.queue_free)
	tap.play()
	var apple := create_tween()
	apple.tween_property(_world.apple, "rotation:z", -0.24, 0.13)
	apple.tween_property(_world.apple, "rotation:z", 0.16, 0.16)
	apple.tween_property(_world.apple, "rotation:z", 0.0, 0.18)
	apple.tween_callback(_world.apple.hide)


func _open_menu() -> void:
	GameDisplay.change_scene(self, GameDisplay.MENU_SCENE)


func _continue_to_race() -> void:
	var error := GameDisplay.change_scene(self, GameDisplay.RACE_SCENE)
	if error != OK:
		push_error("Could not open the walnut race: %s" % error_string(error))


func _replay() -> void:
	GameDisplay.change_scene(self, scene_file_path)
