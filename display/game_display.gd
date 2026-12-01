extends SubViewportContainer

const DISPLAY_SCENE := "res://display/game_display.tscn"
const MENU_SCENE := "res://ui/main_menu.tscn"
const CONFIG_PATH := "user://display.cfg"
const PROGRESS_PATH := "user://progress.cfg"
const CONTINUABLE_SCENES := [
	"res://levels/gallery.tscn",
	"res://levels/echo_valley.tscn",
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
var resume_scene := ""
var _active_scene: Node

@onready var _game_view: SubViewport = $GameView


func _ready() -> void:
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


static func change_scene(from: Node, path: String) -> Error:
	var display := from.get_viewport().get_parent()
	if display == null or display.scene_file_path != DISPLAY_SCENE:
		return from.get_tree().change_scene_to_file(path)
	var packed_scene := load(path) as PackedScene
	if packed_scene == null:
		return ERR_CANT_OPEN
	display.call_deferred("_replace_scene", packed_scene, from.get_instance_id())
	return OK


func _replace_scene(next_scene: PackedScene, from_id := 0) -> void:
	if from_id != 0 and _active_scene.get_instance_id() != from_id:
		return
	if is_instance_valid(_active_scene):
		_game_view.remove_child(_active_scene)
		_active_scene.queue_free()
	var path := next_scene.resource_path
	texture_filter = TEXTURE_FILTER_LINEAR if path == MENU_SCENE else TEXTURE_FILTER_NEAREST
	_active_scene = next_scene.instantiate()
	_game_view.add_child(_active_scene)
	if path in CONTINUABLE_SCENES:
		_save_progress(path)


func _save_progress(path: String) -> void:
	resume_scene = path
	var progress := ConfigFile.new()
	progress.set_value("progress", "scene", path)
	var temporary_path := "%s.%d.tmp" % [PROGRESS_PATH, OS.get_process_id()]
	var error := progress.save(temporary_path)
	if error == OK:
		error = DirAccess.rename_absolute(temporary_path, PROGRESS_PATH)
	if error != OK:
		DirAccess.remove_absolute(temporary_path)
		push_warning("Could not save game progress: %s" % error_string(error))
