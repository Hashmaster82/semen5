extends Node2D

const Cat := preload("res://actors/semen.gd")
const GameDisplay := preload("res://display/game_display.gd")
const KatyaMotion := preload("res://actors/katya_motion.gd")
const Storybook := preload("res://ui/storybook.gd")
const KATYA_IDLE := preload("res://assets/characters/hd/katya_idle.png")
const HALF_VIEW := 288.0
const WORLD_WIDTH := 1776.0
const START := Vector2(309, 301)
const CHECKPOINTS := [Vector2(598, 164), Vector2(1065, 199), Vector2(1440, 199)]
const NOTE_COLORS: Array[Color] = [Color("#adebff"), Color("#ffc47f"), Color("#e5ceff")]
const NOTE_EDGES: Array[Color] = [Color("#416ab5"), Color("#b34757"), Color("#9965bb")]
const NOTE_CUES: Array[StringName] = [&"silver", &"ember", &"star"]
const NOTE_IMPACTS := [0.88, 0.29, 0.90]
const VOICE_DIR := "res://assets/tower_finale/voice/"
const CAPTIONS := {
	&"arrival": "Ложечка так и лежала на блюдце.",
	&"climb": "По короткой лестнице мы поднялись к подножию алмаза.",
	&"song": "Я сняла часы. Три ноты выскользнули из-под стекла. Семён прижался к камню и завёл свой мотор. Я поймала его ритм и запела.",
	&"silver": "Серебряная капля исчезла в разрыве.",
	&"ember": "В камень вошла искра. Воздух на миг наполнился запахом яблок.",
	&"star": "Осталась холодная звёздочка. Я подставила ладонь. С моих пальцев звёздочка взлетела к разрыву.",
	&"rain": "Три звука сошлись. Разрыв сомкнулся. Серая туча рассыпалась снежинками. Над башней шёл звёздный дождь.",
	&"ending": "Семён, тебя опять героем назовут. Ты как?",
}

var _checkpoint := START
var _camera_target := Vector2(HALF_VIEW, 162.0)
var _song_time := -1.0
var _notes_joined := 0
var _flying_note := -1
var _note_start := 0.0
var _note_duration := 1.0
var _last_impact := -1.0
var _rain_start := -1.0
var _cue: StringName
var _climb_narrated := false
var _music_fade: Tween
var _star_positions := PackedVector2Array()
var _star_speeds := PackedFloat32Array()

@onready var _cat: Cat = $Semen
@onready var _katya: Sprite2D = $Katya
@onready var _camera: Camera2D = $Camera
@onready var _panorama: Sprite2D = $Backdrop/Panorama
@onready var _diamond: Sprite2D = $Architecture/Diamond
@onready var _diamond_impact := _diamond.to_global(_diamond.texture.get_size() * Vector2(0.55, 0.31))
@onready var _magic: Node2D = $Magic
@onready var _objective: Label = $Overlay/HUD/Header/Content/Objective
@onready var _hint: Label = $Overlay/HUD/Hint/Text
@onready var _fade: ColorRect = $Overlay/Fade
@onready var _finish: PanelContainer = $Overlay/Finale
@onready var _menu_button: Button = $Overlay/Finale/Rows/Menu
@onready var _book_button: Button = $Overlay/Finale/Rows/Book
@onready var _book: Storybook = $Overlay/Storybook
@onready var _dialogue: PanelContainer = $Overlay/HUD/Dialogue
@onready var _caption: Label = $Overlay/HUD/Dialogue/Line/Caption
@onready var _voice: AudioStreamPlayer = $Voice
@onready var _music: AudioStreamPlayer = $Music
@onready var _music_volume := _music.volume_db
@onready var _purr: AudioStreamPlayer = $PurrSound
@onready var _chime: AudioStreamPlayer = $Chime


func _ready() -> void:
	_checkpoint = GameDisplay.restore_point(self).get("spawn", START)
	_cat.respawn(_checkpoint)
	_update_camera(0.0)
	KatyaMotion.pose(_katya, KATYA_IDLE)
	_magic.draw.connect(_draw_magic)
	_menu_button.pressed.connect(_open_menu)
	_book_button.pressed.connect(_open_book)
	$Overlay/Finale/Rows/Exit.pressed.connect(get_tree().quit)
	_book.closed.connect(_close_book)
	_voice.finished.connect(_on_voice_finished)
	_purr.finished.connect(_purr.play)
	var track := _music.stream.duplicate() as AudioStreamMP3
	track.loop = true
	_music.stream = track
	_music.play()
	var random := RandomNumberGenerator.new()
	random.seed = 1129
	for index in 72:
		_star_positions.append(Vector2(random.randf_range(-315.0, 325.0), random.randf_range(-166.0, 164.0)))
		_star_speeds.append(random.randf_range(24.0, 79.0))
	_fade.show()
	var reveal := create_tween()
	reveal.tween_property(_fade, "modulate:a", 0.0, 0.55)
	reveal.tween_callback(_fade.hide)
	reveal.tween_callback(func():
		if _checkpoint == START and _song_time < 0.0 and not _climb_narrated:
			_speak(&"arrival")
	)


func _physics_process(delta: float) -> void:
	_update_camera(delta)
	if _song_time >= 0.0:
		_advance_song(delta)
		return
	if _cat.position.y > 388.0:
		_cat.respawn(_checkpoint)
	if _cat.is_on_floor():
		for point: Vector2 in CHECKPOINTS:
			if point.x > _checkpoint.x and absf(_cat.position.x - point.x) <= 39.0 \
					and absf(_cat.position.y - point.y) < 7.0:
				_checkpoint = point
				GameDisplay.save_point(self, {"spawn": point})
	_hint.text = "E   Мурлыкать у алмаза" if _at_diamond() else "A D / ← →   Движение    ·    Пробел   Прыжок"
	if _at_diamond() and not _climb_narrated:
		_climb_narrated = true
		_speak(&"climb")
	_magic.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if _book.visible:
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_open_menu()
	elif _song_time < 0.0:
		if event.is_action_pressed(&"restart"):
			_cat.respawn(_checkpoint)
		elif event.is_action_pressed(&"purr") and _at_diamond():
			_begin_song()


func _at_diamond() -> bool:
	return _cat.is_on_floor() and _cat.position.y < 92.0 and _cat.position.x >= 1721.0


func _update_camera(delta: float) -> void:
	var target := Vector2(
		clampf(_cat.position.x + 58.0, HALF_VIEW, WORLD_WIDTH - HALF_VIEW),
		clampf(_cat.position.y + 29.0, 115.0, 162.0))
	_camera_target = _camera_target.lerp(target, 1.0 - exp(-7.0 * delta)) if delta > 0.0 else target
	_camera.position = _camera_target.round()
	_panorama.position.x = -roundf((_camera.position.x - HALF_VIEW) * 0.34)


func _begin_song() -> void:
	_song_time = 0.0
	_cat.accepts_input = false
	_cat.is_purring = true
	_katya.flip_h = _cat.position.x < _katya.position.x
	_purr.play()
	_objective.text = "Три ноты возвращаются к алмазу"
	$Overlay/HUD/Hint.hide()
	if _cue != &"climb":
		_speak(&"song")


func _advance_song(delta: float) -> void:
	_song_time += delta
	if _flying_note >= 0 and _song_time >= _note_start + _note_duration:
		_land_note()
	_magic.queue_redraw()


func _speak(cue: StringName) -> void:
	_cue = cue
	_caption.text = CAPTIONS[cue]
	_dialogue.position.y = 78.0 if cue == &"arrival" else 253.0
	_dialogue.show()
	var path := VOICE_DIR + String(cue) + ".mp3"
	_voice.stream = load(path) as AudioStream if ResourceLoader.exists(path) else null
	if _voice.stream:
		_voice.play()
	if not _voice.playing:
		var delay := clampf(_caption.text.length() / 13.0, 2.0, 9.0)
		get_tree().create_timer(delay, false).timeout.connect(_finish_silent_line.bind(cue))
	_set_music_volume(_music_volume - 9.0)


func _finish_silent_line(cue: StringName) -> void:
	if _cue == cue:
		_on_voice_finished()


func _on_voice_finished() -> void:
	var finished := _cue
	_cue = &""
	_dialogue.hide()
	match finished:
		&"climb":
			if _song_time >= 0.0:
				_speak(&"song")
		&"song":
			_fly_note(0)
		&"silver", &"ember":
			_land_note()
			_fly_note(_notes_joined)
		&"star":
			_land_note()
			_speak(&"rain")
		&"rain":
			_speak(&"ending")
		&"ending":
			$Overlay/HUD.hide()
			GameDisplay.mark_completed(self)
			if _music_fade:
				_music_fade.kill()
			_music.stream = preload("res://assets/tower_finale/level_music_5.mp3")
			_music.volume_db = -10.0
			_music.play()
			_finish.show()
			_book_button.grab_focus()
			return
	if _cue.is_empty():
		_set_music_volume(_music_volume)


func _fly_note(index: int) -> void:
	_katya.flip_h = _diamond_impact.x < _katya.position.x
	_flying_note = index
	_note_start = _song_time
	_speak(NOTE_CUES[index])
	_note_duration = maxf(0.5, (_voice.stream.get_length() if _voice.stream else 2.0) * NOTE_IMPACTS[index])


func _land_note() -> void:
	if _flying_note < 0:
		return
	_flying_note = -1
	_notes_joined += 1
	_last_impact = _song_time
	var restoration := create_tween().set_trans(Tween.TRANS_SINE)
	restoration.tween_property(_diamond.material, "shader_parameter/restored",
		float(_notes_joined) / NOTE_COLORS.size(), 0.64)
	_chime.pitch_scale = [0.8, 1.0, 1.2][_notes_joined - 1]
	_chime.play()
	if _notes_joined == NOTE_COLORS.size():
		_purr.stop()
		_cat.is_purring = false
		_rain_start = _song_time
		_objective.text = "Над башней идёт звёздный дождь"


func _set_music_volume(volume: float) -> void:
	if _music_fade:
		_music_fade.kill()
	_music_fade = create_tween()
	_music_fade.tween_property(_music, "volume_db", volume, 0.27)


func _draw_magic() -> void:
	var center := _diamond_impact
	if _song_time < 0.0:
		var opacity := 0.58 + 0.22 * sin(Time.get_ticks_msec() * 0.004)
		_draw_star(center, 3.0, Color(1.0, 0.79, 0.43, opacity))
		return
	for index in range(_notes_joined, NOTE_COLORS.size()):
		if index == _flying_note:
			var progress := clampf((_song_time - _note_start) / _note_duration, 0.0, 1.0)
			_draw_note_trail(index, progress)
			_draw_note(index, _note_path(index, progress), 1.0)
		else:
			_draw_note(index, _note_origin(index), 0.76)
	if _last_impact >= 0.0 and _song_time - _last_impact < 1.0:
		_draw_wave(_song_time - _last_impact, NOTE_COLORS[_notes_joined - 1])
	if _rain_start >= 0.0:
		var rain := _song_time - _rain_start
		for index in _star_positions.size():
			var start := _star_positions[index]
			var travel := _star_speeds[index] * rain
			var y := fposmod(start.y + travel + 168.0, 336.0) - 168.0
			var x := fposmod(start.x + travel * 0.24 + 325.0, 650.0) - 325.0
			var color := NOTE_COLORS[index % NOTE_COLORS.size()]
			color.a = minf(rain, 1.0) * (0.48 + 0.24 * sin(index + rain * 3.0))
			var point := _camera.position + Vector2(x, y)
			_magic.draw_line(point - Vector2(2, 8), point, Color(color, color.a * 0.5))
			_draw_star(point, 1.5 + float(index % 3), color)


func _draw_wave(age: float, color: Color) -> void:
	var fade := 1.0 - age
	var radius := 8.0 + 164.0 * (1.0 - fade * fade)
	for width in [16.0, 8.0, 4.0]:
		_magic.draw_arc(_diamond_impact, radius, 0.0, TAU, 128,
			Color(color, fade / width), width, true)
	_magic.draw_arc(_diamond_impact, radius, 0.0, TAU, 128, Color(Color.WHITE, fade), 1.4, true)
	_draw_glint(_diamond_impact, 38.0 * fade * fade, Color(Color.WHITE, fade))
	for i in 24:
		var ray := Vector2.RIGHT.rotated(i * TAU / 24.0)
		var point := _diamond_impact + ray * radius * (0.82 + 0.23 * sin(i * 4.0))
		_draw_glint(point, (4.0 + i % 5) * fade, Color(color, fade))


func _note_origin(index: int) -> Vector2:
	var hover := sin(_song_time * 3.0 + index * 1.25) * 2.0
	return _katya.position + Vector2(-9.0 - index * 17.0, -39.0 - index * 8.0 + hover)


func _note_path(index: int, progress: float) -> Vector2:
	var travel := smoothstep(0.0, 1.0, progress)
	var arc := sin(travel * PI)
	return _note_origin(index).lerp(_diamond_impact, travel) + Vector2(
		-arc * (12.0 + index * 8.0), -arc * (24.0 + index * 7.0))


func _draw_note_trail(index: int, progress: float) -> void:
	var color := NOTE_COLORS[index]
	for segment in range(12, 0, -1):
		var from := progress - segment * 0.022
		var to := from + 0.022
		if to <= 0.0:
			continue
		var fade := 1.0 - (segment - 1) / 12.0
		_magic.draw_line(_note_path(index, maxf(0.0, from)), _note_path(index, to),
			Color(color, fade * 0.55), 0.7 + fade * 2.3, true)
		if segment % 3 == 0:
			var offset := Vector2(sin(segment * 2.3), cos(segment * 2.3)) * (3.0 + segment * 0.55)
			_draw_glint(_note_path(index, to) + offset, 1.5 + fade, Color(color, fade))


func _draw_note(index: int, point: Vector2, size: float) -> void:
	var color := NOTE_COLORS[index]
	_magic.draw_circle(point, 13.0 * size, Color(color, 0.09), true, -1.0, true)
	_magic.draw_circle(point, 10.0 * size, Color(color, 0.18), true, -1.0, true)
	_magic.draw_set_transform(point, sin(_song_time * 3.5 + index) * 0.24, Vector2.ONE * size)
	var outline := PackedVector2Array()
	match index:
		0: # Серебряная капля
			outline = PackedVector2Array([Vector2(0, -9), Vector2(5, -3), Vector2(7, 2),
				Vector2(5, 6), Vector2(0, 8), Vector2(-5, 6), Vector2(-7, 2), Vector2(-5, -3)])
		1: # Искра
			outline = PackedVector2Array([Vector2(1, -10), Vector2(6, -3), Vector2(7, 3),
				Vector2(3, 8), Vector2(-3, 8), Vector2(-7, 4), Vector2(-6, -2),
				Vector2(-3, 0), Vector2(-2, -5)])
		2: # Холодная звёздочка
			for ray in 10:
				var radius := 10.0 if ray % 2 == 0 else 4.8
				outline.append(Vector2.UP.rotated(ray * TAU / 10.0) * radius)
	_magic.draw_colored_polygon(outline, color)
	outline.append(outline[0])
	_magic.draw_polyline(outline, NOTE_EDGES[index], 1.4, true)
	_draw_glint(Vector2(-1.6, -1.6), 3.5, Color("#fff9e9"))
	_magic.draw_set_transform(Vector2.ZERO)
	_draw_glint(point + Vector2(8, -7) * size, 2.8 * size, Color(color, 0.85))


func _draw_glint(point: Vector2, radius: float, color: Color) -> void:
	if radius < 0.5:
		return
	var shape := PackedVector2Array()
	for ray in 8:
		var length := radius if ray % 2 == 0 else radius * 0.27
		var offset := Vector2.UP.rotated(ray * TAU / 8.0) * length
		shape.append(point + offset * Vector2(0.75, 1.0))
	_magic.draw_colored_polygon(shape, color)


func _draw_star(point: Vector2, radius: float, color: Color) -> void:
	_magic.draw_line(point - Vector2(radius, 0), point + Vector2(radius, 0), color)
	_magic.draw_line(point - Vector2(0, radius + 1.0), point + Vector2(0, radius + 1.0), color)


func _open_menu() -> void:
	GameDisplay.change_scene(self, GameDisplay.MENU_SCENE)


func _open_book() -> void:
	_finish.hide()
	_music.stream_paused = true
	_book.open()


func _close_book() -> void:
	_music.stream_paused = false
	_finish.show()
	_book_button.grab_focus()
