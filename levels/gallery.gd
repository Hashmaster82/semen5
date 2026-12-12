extends Node2D

const KatyaMotion = preload("res://actors/katya_motion.gd")
const Cat = preload("res://actors/semen.gd")
const GameDisplay = preload("res://display/game_display.gd")
const RhythmCue = preload("res://levels/gallery_rhythm.gd")
const IDLE = preload("res://assets/characters/hd/katya_idle.png")
const SIGNAL = preload("res://assets/characters/hd/katya_signal.png")
const BRACE = preload("res://assets/characters/hd/katya_brace.png")
const BUNDLE = preload("res://assets/characters/hd/katya_bundle.png")
const MENU := "res://ui/main_menu.tscn"
const ECHO_VALLEY := "res://levels/echo_valley.tscn"

const WORLD_WIDTH := 1776.0
const HALF_VIEW := 288.0
const PERIOD := 1.15
const IMPACT := 0.76
const HIT_WINDOW := 0.20
const REQUIRED_HITS := 3
const BRIDGE_RISE := 24.0
const KATYA_SEAT := Vector2(26, 12)

const LINES := {
	&"katya_echo": [
		"Катя", "Алмаз молчит. На рассвете летим в Долину Эха за первой нотой.",
		preload("res://assets/gallery/voice/katya_echo.ogg"),
	],
	&"katya_warm": [
		"Катя", "Тёплая плита. Сядь на неё и начинай мурлыкать.",
		preload("res://assets/gallery/voice/katya_warm.ogg"),
	],
	&"katya_bridge": [
		"Катя", "Перила дрожат. Повтори у мостика.",
		preload("res://assets/gallery/voice/katya_bridge.ogg"),
	],
	&"katya_hold": [
		"Катя", "Держу! Теперь дорожка ровная.",
		preload("res://assets/gallery/voice/katya_hold.ogg"),
	],
	&"katya_board": [
		"Катя", "Завтрак взяла. Прыгай на орех!",
		preload("res://assets/gallery/voice/katya_board.ogg"),
	],
	&"semen_saucer": [
		"Семён", "Блюдце звенит. А сверху ни звука.",
		preload("res://assets/gallery/voice/semen_saucer.mp3"),
	],
	&"semen_checkpoint": [
		"Семён", "Снова на тёплом подоконнике.",
		preload("res://assets/gallery/voice/semen_checkpoint.mp3"),
	],
}

var _assist := false
var _help_time := 0.0
var _checkpoint: Vector2
var _camera_x := HALF_VIEW
var _plate: RhythmCue
var _elapsed := 0.0
var _last_hit_beat := -1
var _current_line: StringName
var _queued_lines: Array[StringName] = []
var _caption_elapsed := 0.0
var _caption_duration := 0.0
var _mistake_left := 0.0
var _checkpoint_found := false
var _bridge_locked := false
var _katya_boarding := false
var _departing := false
var _katya_at_walnut := false

@onready var _cat: Cat = $Semen
@onready var _camera: Camera2D = $Camera
@onready var _backdrop: Sprite2D = $Backdrop/Panorama
@onready var _practice: RhythmCue = $PracticePlate/Cue
@onready var _mechanism: RhythmCue = $BridgePlate/Cue
@onready var _saucer: RhythmCue = $Saucer/Cue
@onready var _bridge: AnimatableBody2D = $Bridge
@onready var _bridge_home: float = _bridge.position.y
@onready var _katya: Sprite2D = $Katya
@onready var _walnut: Sprite2D = $Walnut
@onready var _purr: AudioStreamPlayer = $PurrSound
@onready var _chime: AudioStreamPlayer = $Chime
@onready var _latch: AudioStreamPlayer = $Latch
@onready var _departure_sound: AudioStreamPlayer = $DepartureSound
@onready var _music: AudioStreamPlayer = $Music
@onready var _voice: AudioStreamPlayer = $Voice
@onready var _hud: Control = $Overlay/HUD
@onready var _objective: Label = $Overlay/HUD/Header/Content/Objective
@onready var _hint: Label = $Overlay/HUD/Hint/Text
@onready var _dialogue: PanelContainer = $Overlay/HUD/Dialogue
@onready var _speaker: Label = $Overlay/HUD/Dialogue/Line/Speaker
@onready var _caption: Label = $Overlay/HUD/Dialogue/Line/Caption
@onready var _fade: ColorRect = $Overlay/Fade
@onready var _arrival: Control = $Overlay/Arrival
@onready var _arrival_video: VideoStreamPlayer = $Overlay/Arrival/Film/Video
@onready var _arrival_poster: TextureRect = $Overlay/Arrival/Film/Poster
@onready var _arrival_playback: Button = $Overlay/Arrival/Film/Playback


func toggle_assist() -> void:
	_assist = not _assist
	var settings := ConfigFile.new()
	settings.load("user://echo_valley.cfg")
	settings.set_value("play", "wide_windows", _assist)
	settings.save("user://echo_valley.cfg")
	_help_time = 2.0


func _ready() -> void:
	var settings := ConfigFile.new()
	if settings.load("user://echo_valley.cfg") == OK:
		_assist = settings.get_value("play", "wide_windows", false)
	_checkpoint = _cat.position
	_cat.swiped.connect(_tap_saucer)
	_purr.finished.connect(_repeat_purr)
	$Overlay/Arrival/Actions/Continue.pressed.connect(_change_scene.bind(ECHO_VALLEY))
	$Overlay/Arrival/Actions/Replay.pressed.connect(_replay)
	$Overlay/Arrival/Actions/Menu.pressed.connect(_menu)
	_arrival_video.finished.connect(_finish_arrival_film)
	_arrival_playback.pressed.connect(_toggle_arrival_film)
	_set_katya(IDLE)
	var point := GameDisplay.restore_point(self)
	if not point.is_empty():
		_checkpoint_found = true
		_checkpoint = _practice.global_position - Vector2(0, 1)
		_cat.respawn(_checkpoint)
		_practice.hits = point.practice
		_practice.completed = _practice.hits == REQUIRED_HITS
		_mechanism.hits = point.bridge
		_mechanism.completed = _mechanism.hits == REQUIRED_HITS
		_bridge.position.y = _bridge_home - _mechanism.hits * BRIDGE_RISE
		_take_stairs()
		if _mechanism.completed:
			_lock_bridge()
		elif _practice.completed:
			_objective.text = "Подними мостик к восточному парапету"
		_camera_x = clampf(_checkpoint.x + 64.0, HALF_VIEW, WORLD_WIDTH - HALF_VIEW)
		_fade.hide()
		return
	var stairs := create_tween()
	stairs.tween_interval(1.1)
	stairs.tween_callback(_run_to_stairs)
	_fade.show()
	var enter := create_tween()
	enter.tween_property(_fade, "modulate:a", 0.0, 0.65)
	enter.tween_callback(_fade.hide)
	enter.tween_callback(_speak.bind(&"katya_echo"))


func _physics_process(delta: float) -> void:
	_update_camera(delta)
	if _departing:
		return
	if _checkpoint_found:
		GameDisplay.save_point(self, {"practice": _practice.hits, "bridge": _mechanism.hits})
	_update_dialogue(delta)
	if _cat.position.y > 376.0:
		_return_to_checkpoint()
	if not _checkpoint_found and _at_plate(_practice):
		_checkpoint_found = true
		_checkpoint = _practice.global_position - Vector2(0, 1)
		_objective.text = "Попробуй замурлыкать на тёплой плите"
		_speak(&"katya_warm")
	if _bridge_locked and _cat.position.x > 1406.0 and not _katya_boarding:
		_katya_boarding = true
		var approach := KatyaMotion.run_to(self, _katya, _walnut.position + Vector2(-72, 14), 0.85)
		approach.tween_callback(func() -> void:
			_set_katya(BUNDLE)
			_katya_at_walnut = true
		)
		_speak(&"katya_board")
	if _bridge_locked and _katya_at_walnut and not _dialogue.visible and _cat.is_on_floor() and _cat.position.distance_to($BoardingPoint.position) < 25.0:
		_take_off()
		return
	_mistake_left = maxf(0.0, _mistake_left - delta)
	if is_instance_valid(_plate):
		_elapsed += delta
		_update_rhythm()
	_help_time -= delta
	if _help_time > 0:
		_hint.text = "Помощь включена" if _assist else "Помощь выключена"
	else:
		_update_hint()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_menu()
	elif event.is_action_pressed(&"echo_assist"):
		toggle_assist()
	elif event.is_action_pressed(&"restart"):
		get_viewport().set_input_as_handled()
		if _arrival.visible:
			_replay()
		elif not _departing:
			_return_to_checkpoint()
	elif event.is_action_pressed(&"purr") and not _departing:
		get_viewport().set_input_as_handled()
		_purr_pressed()


func _purr_pressed() -> void:
	if is_instance_valid(_plate):
		var beat := floori(_elapsed / PERIOD)
		if _last_hit_beat == beat:
			return
		if _inside_beat():
			_last_hit_beat = beat
			_score_hit()
		else:
			_mistake_left = 0.45
		return
	if _at_plate(_practice) and not _practice.completed:
		_start_motor(_practice)
	elif _practice.completed and _at_plate(_mechanism) and not _mechanism.completed:
		_start_motor(_mechanism)


func _at_plate(plate: RhythmCue) -> bool:
	var offset := _cat.position - plate.global_position
	return _cat.is_on_floor() and absf(offset.x) < 37.0 and absf(offset.y) < 5.0


func _start_motor(plate: RhythmCue) -> void:
	_plate = plate
	_plate.active = true
	_plate.beat_at = IMPACT / PERIOD
	_elapsed = 0.0
	_last_hit_beat = -1
	_mistake_left = 0.0
	_cat.accepts_input = false
	_cat.is_purring = true
	_cat.velocity.x = 0.0
	_update_rhythm()
	_purr.play()


func _update_rhythm() -> void:
	_plate.phase = fposmod(_elapsed, PERIOD) / PERIOD
	_plate.in_window = _inside_beat() and floori(_elapsed / PERIOD) != _last_hit_beat


func _inside_beat() -> bool:
	return absf(fposmod(_elapsed, PERIOD) - IMPACT) <= (0.36 if _assist else HIT_WINDOW)


func _score_hit() -> void:
	var plate := _plate
	plate.hits += 1
	plate.strike()
	_chime.pitch_scale = 0.84 + plate.hits * 0.11
	_chime.play()
	if plate == _mechanism:
		var lift := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		lift.tween_property(_bridge, "position:y", _bridge_home - plate.hits * BRIDGE_RISE, 0.28)
		if plate.hits == REQUIRED_HITS:
			_set_katya(BRACE)
			lift.tween_callback(_lock_bridge).set_delay(0.24)
	if plate.hits != REQUIRED_HITS:
		return
	plate.completed = true
	_release_motor()
	if plate == _practice:
		_set_katya(SIGNAL)
		_speak(&"katya_bridge")
		_objective.text = "Подними мостик к восточному парапету"
	else:
		_cat.accepts_input = false


func _release_motor() -> void:
	if is_instance_valid(_plate):
		_plate.active = false
		_plate = null
	_purr.stop()
	_cat.is_purring = false
	_cat.accepts_input = true


func _repeat_purr() -> void:
	if is_instance_valid(_plate):
		_purr.play()


func _lock_bridge() -> void:
	_bridge_locked = true
	$Bridge/Collision.set_deferred("disabled", false)
	_set_katya(IDLE)
	_latch.play()
	_cat.accepts_input = true
	_speak(&"katya_hold")
	_objective.text = "Перейди к Кате и запрыгни на орех"


func _run_to_stairs() -> void:
	# Run beyond the initial camera before taking the side stairway.
	var stairs := KatyaMotion.run_to(self, _katya, Vector2(690, 302), 1.85)
	stairs.tween_callback(_take_stairs)


func _take_stairs() -> void:
	_katya.position = $EastParapet.position
	_set_katya(SIGNAL if _practice.completed else IDLE)


func _set_katya(pose: Texture2D) -> void:
	_katya.texture = pose
	_katya.scale = Vector2.ONE * 0.25
	_katya.offset = Vector2(-pose.get_width() * 0.5, -pose.get_height())


func _tap_saucer(origin: Vector2, direction: int) -> void:
	var offset := _saucer.global_position - origin
	if absf(offset.x) > 32.0 or absf(offset.y) > 27.0 or offset.x * direction < -9.0:
		return
	_saucer.strike()
	_chime.pitch_scale = 1.3
	_chime.play()
	_speak(&"semen_saucer")


func _speak(line: StringName) -> void:
	if _dialogue.visible:
		if line != _current_line and not _queued_lines.has(line):
			_queued_lines.append(line)
		return
	var entry: Array = LINES[line]
	_current_line = line
	_voice.stream = entry[2]
	_caption_duration = _voice.stream.get_length()
	_caption_elapsed = 0.0
	_speaker.text = entry[0]
	_caption.text = entry[1]
	_caption.visible_ratio = 1.0
	_dialogue.show()
	_voice.play()


func _update_dialogue(delta: float) -> void:
	if not _dialogue.visible:
		return
	_caption_elapsed += delta
	if _caption_elapsed < _caption_duration + 0.45 or _voice.playing:
		return
	_dialogue.hide()
	if not _queued_lines.is_empty():
		_speak(_queued_lines.pop_front())


func _update_hint() -> void:
	if is_instance_valid(_plate):
		var timing := "Жди, пока кольца совпадут"
		if _plate.in_window:
			timing = "Сейчас!"
		elif _mistake_left > 0.0:
			timing = "Поймай следующий такт"
		_hint.text = "E  ·  %s      %d / %d" % [timing, _plate.hits, REQUIRED_HITS]
	elif _bridge_locked:
		_hint.text = "Пробел  ·  Запрыгнуть на орех" if _cat.position.x > 1440.0 else "→   К парапету"
	elif _mechanism.completed:
		_hint.text = "Катя закрепляет мостик…"
	elif _at_plate(_practice) and not _practice.completed:
		_hint.text = "E  ·  Замурлыкать     /     R  ·  Вернуться сюда"
	elif _at_plate(_mechanism):
		_hint.text = "E  ·  Замурлыкать у мостика" if _practice.completed else "Сначала попробуй у тёплого подоконника"
	elif _practice.completed:
		_hint.text = "→   По уступам к мосту     /     R  ·  К подоконнику"
	elif absf(_cat.position.x - _saucer.global_position.x) < 65.0 and _cat.position.y < 225.0:
		_hint.text = "X  ·  Тронуть блюдце     /     →  К подоконнику"
	else:
		_hint.text = "A D / ← →  ·  Движение     /     Пробел  ·  Прыжок"


func _return_to_checkpoint() -> void:
	_release_motor()
	_cat.respawn(_checkpoint)
	_camera_x = clampf(_checkpoint.x + 64.0, HALF_VIEW, WORLD_WIDTH - HALF_VIEW)
	_update_camera(0.0)
	if _checkpoint_found:
		_speak(&"semen_checkpoint")


func _update_camera(delta: float) -> void:
	var target := clampf(_cat.position.x + 64.0, HALF_VIEW, WORLD_WIDTH - HALF_VIEW)
	_camera_x = lerpf(_camera_x, target, 1.0 - exp(-7.0 * delta))
	_camera.position.x = roundf(_camera_x)
	_backdrop.position.x = -roundf((_camera_x - HALF_VIEW) * 0.34)


func _take_off() -> void:
	_departing = true
	_cat.accepts_input = false
	_cat.set_physics_process(false)
	_hud.hide()
	var cockpit := KatyaMotion.prepare_cockpit(_walnut, _katya, _cat)
	var boarding := KatyaMotion.board(self, _katya, _cat, cockpit + KATYA_SEAT, cockpit + Vector2(-22, -8))
	boarding.tween_callback(_launch_walnut)


func _launch_walnut() -> void:
	_departure_sound.play()
	_fade.show()
	var movement := Vector2(222, -116)
	var flight := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	flight.tween_property(_walnut, "position", _walnut.position + movement, 1.55)
	flight.tween_property(_cat, "position", _cat.position + movement, 1.55)
	flight.tween_property(_katya, "position", _katya.position + movement, 1.55)
	flight.tween_property(_fade, "modulate:a", 1.0, 0.72).set_delay(0.8)
	flight.chain().tween_callback(_show_arrival)
	flight.chain().tween_property(_fade, "modulate:a", 0.0, 0.65)
	flight.chain().tween_callback(_fade.hide)


func _show_arrival() -> void:
	_music.stop()
	_voice.stop()
	GameDisplay.remember_scene(self, ECHO_VALLEY)
	_arrival.show()
	if _arrival_video.stream != null:
		_play_arrival_film()
	else:
		_arrival_playback.hide()
	$Overlay/Arrival/Actions/Continue.grab_focus()


func _play_arrival_film() -> void:
	_arrival_poster.hide()
	_arrival_video.paused = false
	_arrival_video.play()
	_arrival_playback.text = "Пауза"


func _toggle_arrival_film() -> void:
	if _arrival_video.is_playing():
		_arrival_video.paused = not _arrival_video.paused
		_arrival_playback.text = "Продолжить" if _arrival_video.paused else "Пауза"
	else:
		_play_arrival_film()


func _finish_arrival_film() -> void:
	_arrival_poster.show()
	_arrival_playback.text = "Смотреть снова"


func _replay() -> void:
	_change_scene(scene_file_path)


func _menu() -> void:
	_change_scene(MENU)


func _change_scene(path: String) -> void:
	var error := GameDisplay.change_scene(self, path)
	if error == OK:
		if is_instance_valid(_arrival_video):
			_arrival_video.stop()
	else:
		push_error("Could not open %s: %s" % [path, error_string(error)])
