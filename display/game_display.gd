extends SubViewportContainer

const DISPLAY_SCENE := "res://display/game_display.tscn"
const MENU_SCENE := "res://ui/main_menu.tscn"
const CONFIG_PATH := "user://display.cfg"
const PROGRESS_PATH := "user://progress.cfg"
const GARDEN_SCENE := "res://levels/falling_shadows.tscn"
const RACE_SCENE := "res://levels/walnut_race.tscn"
const TOWER_FINALE_SCENE := "res://levels/tower_finale.tscn"
const SCENES_3D := [GARDEN_SCENE, RACE_SCENE]
const CONTINUABLE_SCENES := [
	"res://levels/gallery.tscn",
	"res://levels/echo_valley.tscn",
	"res://levels/quiet_flame.tscn",
	GARDEN_SCENE,
	RACE_SCENE,
	TOWER_FINALE_SCENE,
]
const RESOLUTIONS := [
	Vector2i(640, 360),
	Vector2i(960, 540),
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
	Vector2i(3840, 2160),
]

var selected_resolution := Vector2i.ZERO
var completed := false
var checkpoint := {}
var _pause: CanvasLayer
var _previous_focus: Control
var resume_scene := ""
var chapters_unlocked := false
var _active_scene: Node
var _replaying_chapter := false

@onready var _game_view: SubViewport = $GameView


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	_game_view.process_mode = PROCESS_MODE_PAUSABLE
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) == OK:
		var saved: Variant = config.get_value("display", "resolution", Vector2i.ZERO)
		if saved in RESOLUTIONS:
			selected_resolution = saved
	var progress := ConfigFile.new()
	if progress.load(PROGRESS_PATH) == OK:
		var saved: Variant = progress.get_value("progress", "scene", "")
		if saved in CONTINUABLE_SCENES and ResourceLoader.exists(saved, "PackedScene"):
			resume_scene = saved
			var point: Variant = progress.get_value("progress", "checkpoint", {})
			if point is Dictionary:
				checkpoint = point
		completed = progress.get_value("progress", "completed", false) == true
		chapters_unlocked = (
			resume_scene == TOWER_FINALE_SCENE
			or progress.get_value("progress", "chapters_unlocked", false) == true
		)
	get_window().size_changed.connect(_update_display)
	_update_display()
	_replace_scene(load(MENU_SCENE))


func set_resolution(resolution: Vector2i) -> void:
	selected_resolution = resolution
	_update_display()
	var config := ConfigFile.new()
	config.set_value("display", "resolution", resolution)
	var error := config.save(CONFIG_PATH)
	if error != OK:
		push_warning("Could not save the display settings: %s" % error_string(error))


func _update_display() -> void:
	var window_size := Vector2(get_window().size)
	var base_size := Vector2(_game_view.size_2d_override)
	var fit := minf(window_size.x / base_size.x, window_size.y / base_size.y)
	var screen_size := (base_size * fit).round().max(Vector2.ONE)
	var render_size := screen_size if selected_resolution == Vector2i.ZERO else Vector2(selected_resolution)
	set_size(render_size)
	scale = base_size / render_size


static func change_scene(from: Node, path: String, replay_chapter := false) -> Error:
	var display := from.get_viewport().get_parent()
	if display == null or display.scene_file_path != DISPLAY_SCENE:
		return from.get_tree().change_scene_to_file(path)
	var packed_scene := load(path) as PackedScene
	if packed_scene == null:
		return ERR_CANT_OPEN
	display.call_deferred("_replace_scene", packed_scene, from.get_instance_id(), replay_chapter)
	return OK


static func remember_scene(from: Node, path: String) -> void:
	var display := from.get_viewport().get_parent()
	if display != null and display.scene_file_path == DISPLAY_SCENE:
		display._save_progress(path)


func _replace_scene(next_scene: PackedScene, from_id := 0, replay_chapter := false) -> void:
	if from_id != 0 and _active_scene.get_instance_id() != from_id:
		return
	if is_instance_valid(_active_scene):
		if _active_scene.scene_file_path == "res://ui/prologue.tscn" and next_scene.resource_path == CONTINUABLE_SCENES[0]:
			checkpoint = {}
		_game_view.remove_child(_active_scene)
		_active_scene.queue_free()
	var path := next_scene.resource_path
	if is_instance_valid(_active_scene) and path == _active_scene.scene_file_path and path in CONTINUABLE_SCENES:
		replay_chapter = true
	_replaying_chapter = path != MENU_SCENE and (_replaying_chapter or replay_chapter)
	var is_3d := path in SCENES_3D
	texture_filter = TEXTURE_FILTER_LINEAR if is_3d or path == MENU_SCENE else TEXTURE_FILTER_NEAREST
	_game_view.msaa_3d = Viewport.MSAA_2X if is_3d else Viewport.MSAA_DISABLED
	_game_view.disable_3d = not is_3d
	_game_view.audio_listener_enable_3d = is_3d
	_active_scene = next_scene.instantiate()
	_game_view.add_child(_active_scene)
	if path in CONTINUABLE_SCENES:
		_save_progress(path)


func _save_progress(path: String) -> void:
	if _replaying_chapter:
		return
	if path != resume_scene:
		checkpoint = {}
	resume_scene = path
	chapters_unlocked = chapters_unlocked or path == TOWER_FINALE_SCENE
	var progress := ConfigFile.new()
	progress.set_value("progress", "completed", completed)
	progress.set_value("progress", "scene", path)
	progress.set_value("progress", "checkpoint", checkpoint)
	progress.set_value("progress", "chapters_unlocked", chapters_unlocked)
	var temporary_path := "%s.%d.tmp" % [PROGRESS_PATH, OS.get_process_id()]
	var error := progress.save(temporary_path)
	if error == OK:
		error = DirAccess.rename_absolute(temporary_path, PROGRESS_PATH)
	if error != OK:
		DirAccess.remove_absolute(temporary_path)
		push_warning("Could not save game progress: %s" % error_string(error))


static func mark_completed(level: Node) -> void:
	var display := level.get_viewport().get_parent()
	if display != null and display.scene_file_path == DISPLAY_SCENE and not display._replaying_chapter:
		display.completed = true
		display._save_progress(TOWER_FINALE_SCENE)


static func restore_point(level: Node) -> Dictionary:
	var display := level.get_viewport().get_parent()
	if display != null and display.scene_file_path == DISPLAY_SCENE and not display._replaying_chapter and display.resume_scene == level.scene_file_path:
		return display.checkpoint
	return {}


static func save_point(level: Node, point: Dictionary) -> void:
	var display := level.get_viewport().get_parent()
	if display == null or display.scene_file_path != DISPLAY_SCENE or display._replaying_chapter:
		return
	if display.resume_scene == level.scene_file_path and display.checkpoint != point:
		display.checkpoint = point.duplicate(true)
		display._save_progress(level.scene_file_path)


func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel") or not is_instance_valid(_active_scene):
		return
	if _active_scene.scene_file_path not in CONTINUABLE_SCENES:
		return
	if _active_scene.scene_file_path == TOWER_FINALE_SCENE and _active_scene._book.visible:
		return
	get_viewport().set_input_as_handled()
	if _pause:
		_resume()
	else:
		_show_pause()


func _show_pause() -> void:
	_previous_focus = _game_view.gui_get_focus_owner()
	get_tree().paused = true
	_pause = CanvasLayer.new()
	_pause.layer = 100
	add_child(_pause)
	var shade := ColorRect.new()
	shade.color = Color("100d24ce")
	_pause.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var rows := VBoxContainer.new()
	center.add_child(rows)
	var title := Label.new()
	title.text = "Пауза"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(title)
	var play := Button.new()
	play.text = "Продолжить"
	rows.add_child(play)
	play.pressed.connect(_resume)
	play.grab_focus()
	var retry := Button.new()
	retry.text = "Вернуться на опору"
	rows.add_child(retry)
	retry.pressed.connect(func():
		_resume()
		var action := InputEventAction.new()
		action.action = "restart"
		action.pressed = true
		_active_scene._unhandled_input(action)
	)
	if _active_scene.has_method("toggle_assist"):
		var help := CheckButton.new()
		help.text = "Помощь с ритмом (T)"
		help.button_pressed = _active_scene._assist
		help.pressed.connect(_active_scene.toggle_assist)
		rows.add_child(help)
	var resolution := OptionButton.new()
	rows.add_child(resolution)
	resolution.add_item("Разрешение · Авто")
	for size_px: Vector2i in RESOLUTIONS:
		resolution.add_item("Разрешение · %d × %d" % [size_px.x, size_px.y])
	resolution.select(RESOLUTIONS.find(selected_resolution) + 1)
	resolution.item_selected.connect(func(i: int): set_resolution(Vector2i.ZERO if i == 0 else RESOLUTIONS[i - 1]))
	var leave := Button.new()
	leave.text = "В главное меню"
	rows.add_child(leave)
	leave.pressed.connect(func():
		_resume()
		change_scene(_active_scene, MENU_SCENE)
	)


func _resume() -> void:
	_pause.queue_free()
	_pause = null
	get_tree().paused = false
	if is_instance_valid(_previous_focus):
		_previous_focus.grab_focus()
