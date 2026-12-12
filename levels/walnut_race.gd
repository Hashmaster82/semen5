extends Node3D

const GameDisplay := preload("res://display/game_display.gd")
const Course := preload("res://levels/walnut_race_world.gd")
const RaceHUD := preload("res://levels/walnut_race_hud.gd")
const Flocks := preload("res://levels/walnut_race_flocks.gd")
const Guests := preload("res://levels/walnut_race_guests.gd")
const WALNUT := preload("res://assets/garden/models/walnut.glb")
const SEMEN := preload("res://assets/garden/models/semen.glb")
const KATYA := preload("res://assets/garden/models/katya.glb")
const WING := preload("res://assets/walnut_race/wing.glb")
const RING_SOUND := preload("res://assets/garden/star_chime.wav")
const HIT_SOUND := preload("res://assets/garden/window_release.wav")
const FINISH_SOUND := preload("res://assets/garden/courage_found.wav")
const MIN_ALTITUDE := 3.0
const MAX_ALTITUDE := 17.0
const COURSE_WIDTH := 21.0
const START_ALTITUDE := 8.0
const LANDING_TIME := 4.5

var _distance := 0.0
var _elapsed := 0.0
var _clock := 0.0
var _countdown := 3.0
var _speed := 0.0
var _charge := 0.38
var _integrity := 3
var _hits := 0
var _invulnerable := 0.0
var _slowdown := 0.0
var _streak := 0
var _rings := 0
var _next_gate := 0
var _section := 0
var _saved_rings := 0
var _steering := Vector2.ZERO
var _flight_position := Vector2(0, START_ALTITUDE)
var _camera_track := Vector2(0, START_ALTITUDE)
var _message_time := 0.0
var _wing_phase := 0.0
var _boost_lock := false
var _finished := false
var _landing_time := 0.0
var _landing_start := Vector3.ZERO
var _landing_rotation := Vector3.ZERO
var _landing_camera := Vector3.ZERO
var _landing_fov := 66.0
var _landing_speed := 0.0
var _wing_left: Node3D
var _wing_right: Node3D

@onready var _course: Course = $Course
@onready var _flocks: Flocks = $Flocks
@onready var _guests: Guests = $Guests
@onready var _ship: Node3D = $Ship
@onready var _camera: Camera3D = $Camera
@onready var _music: AudioStreamPlayer = $Music
@onready var _music_level := _music.volume_db
@onready var _sounds: AudioStreamPlayer = $Sounds
@onready var _hud: RaceHUD = $HUD/View
@onready var _snow: ColorRect = $HUD/View/Snow
@onready var _snow_material := _snow.material as ShaderMaterial
@onready var _section_text: Label = $HUD/View/Route/Section
@onready var _route_bar: ProgressBar = $HUD/View/Route/Progress
@onready var _stats: Label = $HUD/View/Status
@onready var _speed_text: Label = $HUD/View/Bottom/Speed
@onready var _charge_bar: ProgressBar = $HUD/View/Bottom/Boost
@onready var _message: Label = $HUD/View/Message
@onready var _controls: Label = $HUD/View/Controls
@onready var _count_text: Label = $HUD/View/Countdown
@onready var _impact: ColorRect = $HUD/View/Impact
@onready var _finish: Control = $HUD/Finish
@onready var _results: Label = $HUD/Finish/Card/Rows/Results


func _ready() -> void:
	_build_ship()
	$HUD/Finish/Card/Rows/Continue.pressed.connect(_continue_story)
	$HUD/Finish/Card/Rows/Menu.pressed.connect(_open_menu)
	var track := _music.stream.duplicate() as AudioStreamMP3
	track.loop = true
	_music.stream = track
	_music.play()
	var point := GameDisplay.restore_point(self)
	if not point.is_empty():
		_section = clampi(point.section, 0, Course.CHECKPOINTS.size() - 1)
		_saved_rings = point.rings
		_elapsed = point.elapsed
		_hits = point.hits
		_restore_checkpoint()
		return
	_course.focus_gate(0)
	_course.update_course(0, 0)
	_snap_view()
	_update_hud(0.0)


func _physics_process(delta: float) -> void:
	_clock += delta
	if _finished:
		if _landing_time < LANDING_TIME:
			_update_landing(delta)
		return
	if _countdown > 0.0:
		_countdown = maxf(0.0, _countdown - delta)
		_count_text.text = str(ceili(_countdown))
		if _countdown == 0.0:
			_count_text.hide()
			_announce("Вперёд!", 1.15)
		_animate_flight(delta, false)
		return

	_elapsed += delta
	_invulnerable = maxf(0.0, _invulnerable - delta)
	_slowdown = maxf(0.0, _slowdown - delta)
	_message_time = maxf(0.0, _message_time - delta)
	var boosting := _update_boost(delta)
	var pace := 34.0 + _section * 4.0
	var target_speed := 19.0 if _slowdown > 0.0 else pace + (17.0 if boosting else 0.0)
	_speed = move_toward(_speed, target_speed, delta * (43.0 if _slowdown > 0.0 else 23.0))
	var previous_distance := _distance
	var previous_position := _flight_position
	_steer(delta)
	_distance = minf(Course.DISTANCE, _distance + _speed * delta)
	_course.update_course(_distance, _clock)
	_flocks.advance(_distance, _flight_position, _speed, delta)
	_guests.advance(_distance, _flight_position, _speed, delta)
	var music_target := _music_level - 3.5 if _guests.is_laughing() else _music_level
	_music.volume_db = move_toward(_music.volume_db, music_target, delta * 17.0)
	_check_gates(previous_distance, previous_position)
	_check_checkpoint()
	_check_collision()
	if _distance >= Course.DISTANCE:
		_end_race()
		return
	_animate_flight(delta, boosting)
	_update_hud(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		_open_menu()
	elif event.is_action_pressed(&"restart") and not _finished:
		_restore_checkpoint()


func _update_boost(delta: float) -> bool:
	var held := Input.is_action_pressed(&"jump")
	if not held:
		_boost_lock = false
	var boosting := held and not _boost_lock and _slowdown == 0.0
	if boosting:
		_charge = maxf(0.0, _charge - delta * 0.32)
		_boost_lock = _charge <= 0.0
	else:
		_charge = minf(1.0, _charge + delta * 0.038)
	return boosting and not _boost_lock


func _steer(delta: float) -> void:
	var horizontal := Input.get_axis(&"move_left", &"move_right")
	var up := Input.is_physical_key_pressed(KEY_W) or Input.is_action_pressed(&"ui_up")
	var down := Input.is_physical_key_pressed(KEY_S) or Input.is_action_pressed(&"ui_down")
	var direction := Vector2(horizontal, float(up) - float(down)).limit_length()
	_steering = _steering.lerp(direction, 1.0 - exp(-8.9 * delta))
	_flight_position += _steering * Vector2(20.0, 11.4) * delta
	_flight_position = _flight_position.clamp(Vector2(-COURSE_WIDTH, MIN_ALTITUDE),
		Vector2(COURSE_WIDTH, MAX_ALTITUDE))


func _check_gates(previous_distance: float, previous_position: Vector2) -> void:
	while _next_gate < Course.ROUTE.size() and Course.ROUTE[_next_gate].x <= _distance:
		var gate: Vector3 = Course.ROUTE[_next_gate]
		var crossing := inverse_lerp(previous_distance, _distance, gate.x)
		var offset := previous_position.lerp(_flight_position, crossing) - Vector2(gate.y, gate.z)
		if offset.length_squared() <= Course.GATE_RADIUS * Course.GATE_RADIUS:
			_rings += 1
			_streak += 1
			_charge = minf(1.0, _charge + 0.27)
			_play(RING_SOUND, -9.0, 1.0 + minf(_streak - 1, 6) * 0.08)
			_announce("Серия ×%d" % _streak if _streak > 1 else "Кольцо  ·  + ускорение", 1.12)
		else:
			_streak = 0
		_next_gate += 1
		_course.focus_gate(_next_gate)


func _check_checkpoint() -> void:
	if _section + 1 < Course.CHECKPOINTS.size() and _distance >= Course.CHECKPOINTS[_section + 1]:
		_section += 1
		_saved_rings = _rings
		GameDisplay.save_point(self, {"section": _section, "rings": _saved_rings, "elapsed": _elapsed, "hits": _hits})
		_integrity = 3
		_announce("%s  ·  контрольная точка" % Course.SECTIONS[_section], 2.35)


func _check_collision() -> void:
	if _invulnerable > 0.0:
		return
	var point := Vector3(_flight_position.x, _flight_position.y, -_distance)
	for obstacle: Course.Obstacle in _course.obstacles:
		if absf(obstacle.origin.z - point.z) > 27.0 or not obstacle.blocks(point):
			continue
		_integrity -= 1
		_hits += 1
		_streak = 0
		_play(HIT_SOUND, -8.0, 0.72)
		_impact.color.a = 0.48
		if _integrity == 0:
			_restore_checkpoint()
		else:
			_invulnerable = 1.3
			_slowdown = 0.92
			_announce("Орех сбавил скорость", 1.2)
		break


func _restore_checkpoint() -> void:
	_distance = Course.CHECKPOINTS[_section]
	_flight_position = Vector2(0, START_ALTITUDE)
	_steering = Vector2.ZERO
	_speed = 0.0
	_countdown = 2.0
	_charge = 0.38
	_integrity = 3
	_invulnerable = 0.8
	_slowdown = 0.0
	_streak = 0
	_rings = _saved_rings
	_next_gate = 0
	while _next_gate < Course.ROUTE.size() and Course.ROUTE[_next_gate].x < _distance:
		_next_gate += 1
	_course.update_course(_distance, _clock)
	_flocks.reset(_distance)
	_guests.reset(_distance)
	_course.focus_gate(_next_gate)
	_message_time = 0.0
	_count_text.text = "2"
	_count_text.show()
	_snap_view()
	_update_hud(0.0)


func _build_ship() -> void:
	Course.place(_ship, WALNUT, Vector3(0, -0.56, 0), 1.29)
	var katya := Course.place(_ship, KATYA, Vector3(-0.21, -0.02, -0.23), 1.0)
	katya.rotation.y = PI
	katya.get_node("Body").position.y = -0.43
	for side in ["L", "R"]:
		katya.get_node("Body/Leg" + side).rotation.x = -1.29
		katya.get_node("Body/Arm" + side).rotation.x = -0.44
	var semen := Course.place(_ship, SEMEN, Vector3(0.25, 0.12, 0.51), 1.15)
	semen.rotation.y = PI + 0.29
	semen.get_node("Body").position.y = -0.14
	semen.get_node("Body").rotation.x = -0.32
	for limb in ["FrontL", "FrontR", "BackL", "BackR"]:
		semen.get_node("Body/" + limb).rotation.x = -0.25 if limb.begins_with("Front") else -1.12
	_wing_left = Course.place(_ship, WING, Vector3(-0.57, -0.19, 0.05), 1.0)
	_wing_left.rotation.y = PI
	_wing_left.scale.z = -1.0
	_wing_right = Course.place(_ship, WING, Vector3(0.57, -0.19, 0.05), 1.0)


func _snap_view() -> void:
	_camera_track = _flight_position
	_ship.rotation = Vector3.ZERO
	_animate_flight(0.0, false)


func _animate_flight(delta: float, boosting: bool) -> void:
	_wing_phase += delta * (9.0 + _speed * 0.21)
	var flap := sin(_wing_phase) * (0.34 if boosting else 0.26)
	_wing_left.rotation.z = -flap
	_wing_right.rotation.z = flap
	_ship.position = Vector3(_flight_position.x, _flight_position.y + sin(_clock * 4.0) * 0.11, -_distance)
	var sway := cos(_clock * 146.0) * _impact.color.a * 0.08
	var pull := 1.0 - exp(-6.8 * delta)
	var bank := _steering.x * -0.54 + sway
	_ship.rotation = _ship.rotation.lerp(Vector3(_steering.y * 0.22, -_steering.x * 0.29, bank), pull)
	_camera_track = _camera_track.lerp(_flight_position, 1.0 - exp(-7.8 * delta))
	_camera.position = Vector3(_camera_track.x + sway, _camera_track.y + 2.80, 7.5 - _distance)
	var ahead := _flight_position + _steering * Vector2(2.0, 1.15)
	_camera.look_at(Vector3(ahead.x, ahead.y + 1.27, -_distance - 24.0))
	_camera.fov = lerpf(_camera.fov, 66.0 + (_speed - 34.0) * 0.36, pull)
	_hud.speed_effect = clampf((_speed - 16.0) / 43.0, 0.0, 1.0)
	_hud.animation_time = _clock
	_hud.queue_redraw()


func _update_hud(delta: float) -> void:
	var snow := smoothstep(Course.CHECKPOINTS[1], Course.CHECKPOINTS[1] + 48.0, _distance)
	snow *= 1.0 - smoothstep(Course.CHECKPOINTS[2] - 48.0, Course.CHECKPOINTS[2], _distance)
	_snow.visible = snow > 0.0
	_snow_material.set_shader_parameter(&"strength", snow)
	_snow_material.set_shader_parameter(&"wind", _steering.x * -0.10)
	_section_text.text = Course.SECTIONS[_section]
	_route_bar.value = _distance / Course.DISTANCE
	_stats.text = "%s   /   КОЛЬЦА %02d\n%s" % [_format_time(), _rings,
		"◆ ".repeat(_integrity) + "◇ ".repeat(3 - _integrity)]
	_speed_text.text = "%03d  км/ч" % roundi(_speed * 3.6)
	_charge_bar.value = _charge
	_controls.visible = _distance < 115.0 or _countdown > 0.0
	_message.modulate.a = clampf(_message_time * 3.0, 0.0, 1.0)
	_impact.color.a = move_toward(_impact.color.a, 0.0, delta * 1.3)


func _announce(message: String, duration: float) -> void:
	_message.text = message
	_message_time = duration


func _format_time() -> String:
	var seconds := floori(_elapsed)
	return "%02d:%02d.%01d" % [floori(seconds / 60.0), seconds % 60, floori(_elapsed * 10.0) % 10]


func _play(stream: AudioStream, level: float, pitch: float) -> void:
	_sounds.stream = stream
	_sounds.volume_db = level
	_sounds.pitch_scale = pitch
	_sounds.play()


func _exit_tree() -> void:
	_music.stop()
	_sounds.stop()


func _end_race() -> void:
	_finished = true
	_landing_start = _ship.position
	_landing_rotation = _ship.rotation
	_landing_camera = _camera.position
	_landing_fov = _camera.fov
	_landing_speed = _speed
	_guests.reset(Course.DISTANCE)
	create_tween().tween_property(_music, "volume_db", -22.0, LANDING_TIME)
	_hud.hide()


func _update_landing(delta: float) -> void:
	_landing_time = minf(_landing_time + delta, LANDING_TIME)
	var time := _landing_time / LANDING_TIME
	var distance := _landing_start.z - Course.LANDING.z
	var brake := maxf(_landing_speed * LANDING_TIME / distance, 2.0)
	var progress := 1.0 - pow(1.0 - time, brake)
	_speed = distance * brake / LANDING_TIME * pow(1.0 - time, brake - 1.0)
	var approach := smoothstep(0.0, 0.58, time)
	var descent := smoothstep(0.58, 1.0, time)
	_ship.position = _landing_start.lerp(Course.LANDING, progress)
	_ship.position.x = lerpf(_landing_start.x, Course.LANDING.x, smoothstep(0.0, 0.73, time))
	_ship.position.y = lerpf(lerpf(_landing_start.y, 33.0, approach), Course.LANDING.y, descent)
	_ship.rotation = _landing_rotation.lerp(Vector3.ZERO, approach)
	_ship.rotation.x += sin(approach * PI) * 0.18 - sin(descent * PI) * 0.16
	_wing_phase += delta * (9.0 + _speed * 0.21)
	var fold := smoothstep(0.52, 0.99, time)
	var flap := sin(_wing_phase) * 0.26
	_wing_left.rotation.z = lerpf(-flap, 0.95, fold)
	_wing_right.rotation.z = lerpf(flap, 0.95, fold)
	_wing_left.rotation.y = PI - fold * 1.17
	_wing_right.rotation.y = fold * 1.17
	var trailing_camera := _ship.position + _landing_camera - _landing_start
	var gallery_camera := Course.LANDING + Vector3(-4.8, 3.4, 9.8)
	var framing := smoothstep(0.20, 1.0, time)
	_camera.position = trailing_camera.lerp(gallery_camera, framing)
	var target := _ship.position + Vector3(0, 1.27, -24)
	_camera.look_at(target.lerp(Course.LANDING + Vector3(1.3, -0.65, 0), framing))
	_camera.fov = lerpf(_landing_fov, 56.0, framing)
	_course.update_course(-_ship.position.z, _clock)
	_course.finish_gate.visible = time < 0.18
	if _landing_time >= LANDING_TIME:
		_touch_down()


func _touch_down() -> void:
	_play(FINISH_SOUND, -12, 1.0)
	GameDisplay.remember_scene(self, GameDisplay.TOWER_FINALE_SCENE)
	_results.text = "%s   ·   Кольца %d/%d   ·   Столкновения %d" % [
		_format_time(), _rings, Course.ROUTE.size(), _hits]
	_finish.show()
	$HUD/Finish/Card/Rows/Continue.grab_focus()


func _continue_story() -> void:
	GameDisplay.change_scene(self, GameDisplay.TOWER_FINALE_SCENE)


func _open_menu() -> void:
	GameDisplay.change_scene(self, GameDisplay.MENU_SCENE)
