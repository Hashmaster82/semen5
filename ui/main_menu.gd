extends Control

const GameDisplay = preload("res://display/game_display.gd")
const INTRO_SCENE := "res://ui/prologue.tscn"
const CHAPTER_TITLES := {
	"res://levels/gallery.tscn": "Галерея королевской башни",
	"res://levels/echo_valley.tscn": "Долина Эха",
	"res://levels/quiet_flame.tscn": "Остров Тихого Пламени",
	GameDisplay.GARDEN_SCENE: "Сад Падающих Теней",
	GameDisplay.RACE_SCENE: "Гонка на орехе",
	GameDisplay.TOWER_FINALE_SCENE: "Песня звёзд",
}

@onready var _display := get_viewport().get_parent() as GameDisplay
@onready var _buttons: Control = $Buttons
@onready var _start: Button = $Buttons/Start
@onready var _continue_button: Button = $Buttons/Continue
@onready var _settings: Button = $Buttons/Settings
@onready var _exit: Button = $Buttons/Exit
@onready var _chapters_button: Button = $Buttons/Chapters
@onready var _chapters: Control = $ChapterSelect
@onready var _chapter_rows: VBoxContainer = $ChapterSelect/Panel/Rows
@onready var _chapter_back: Button = $ChapterSelect/Panel/Rows/Back
@onready var _display_settings: Control = $DisplaySettings
@onready var _resolution: OptionButton = $DisplaySettings/Panel/Fields/Resolution
@onready var _back: Button = $DisplaySettings/Panel/Fields/Back


func _ready() -> void:
	if _display == null:
		get_tree().change_scene_to_file.call_deferred(GameDisplay.DISPLAY_SCENE)
		return
	_start.pressed.connect(_start_game)
	$Restart/Panel/Rows/Confirm.pressed.connect(_open_scene.bind(INTRO_SCENE))
	$Restart/Panel/Rows/Cancel.pressed.connect(_cancel_restart)
	_continue_button.disabled = _display.resume_scene.is_empty()
	if _continue_button.disabled:
		_continue_button.tooltip_text = "Нет сохранённой игры"
		_continue_button.mouse_default_cursor_shape = Control.CURSOR_ARROW
		_start.focus_neighbor_bottom = ^"../Settings"
		_settings.focus_neighbor_top = ^"../Start"
	else:
		_continue_button.pressed.connect(_open_scene.bind(_display.resume_scene))
	_settings.pressed.connect(_show_settings)
	_exit.pressed.connect(get_tree().quit)
	if _display.chapters_unlocked:
		_setup_chapters()
	if _display.completed:
		var read := Button.new()
		read.name = "ReadBook"
		read.theme = _display_settings.theme
		read.text = "Читать книгу"
		read.position = Vector2(439, 285)
		read.size = Vector2(123, 30)
		_buttons.add_child(read)
		read.pressed.connect(_read_book.bind(read))
	_back.pressed.connect(_hide_settings)
	_resolution.add_item("Авто")
	_resolution.set_item_metadata(0, Vector2i.ZERO)
	for resolution: Vector2i in GameDisplay.RESOLUTIONS:
		_resolution.add_item("%d × %d" % [resolution.x, resolution.y])
		_resolution.set_item_metadata(_resolution.item_count - 1, resolution)
	_resolution.item_selected.connect(_apply_resolution)
	if _continue_button.disabled:
		_start.grab_focus()
	else:
		_continue_button.tooltip_text = CHAPTER_TITLES[_display.resume_scene]
		_continue_button.grab_focus()


func _read_book(button: Button) -> void:
	var book = load("res://ui/storybook.tscn").instantiate()
	add_child(book)
	_buttons.hide()
	$Music.stream_paused = true
	book.closed.connect(func():
		book.queue_free()
		$Music.stream_paused = false
		_buttons.show()
		button.grab_focus()
	)
	book.open()


func _start_game() -> void:
	if _display.resume_scene.is_empty():
		_open_scene(INTRO_SCENE)
		return
	_buttons.hide()
	$Restart.show()
	$Restart/Panel/Rows/Cancel.grab_focus()


func _cancel_restart() -> void:
	$Restart.hide()
	_buttons.show()
	_start.grab_focus()


func _setup_chapters() -> void:
	_chapters_button.show()
	_start.focus_neighbor_top = ^"../Chapters"
	_exit.focus_neighbor_bottom = ^"../Chapters"
	_chapters_button.pressed.connect(_show_chapters)
	_chapter_back.pressed.connect(_hide_chapters)
	for path: String in GameDisplay.CONTINUABLE_SCENES:
		var chapter := Button.new()
		chapter.text = CHAPTER_TITLES[path]
		chapter.custom_minimum_size.y = 23.0
		chapter.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		chapter.pressed.connect(_open_scene.bind(path, true))
		_chapter_rows.add_child(chapter)
		_chapter_rows.move_child(chapter, _chapter_back.get_index())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		if $Restart.visible:
			get_viewport().set_input_as_handled()
			_cancel_restart()
		elif _display_settings.visible:
			get_viewport().set_input_as_handled()
			_hide_settings()
		elif _chapters.visible:
			get_viewport().set_input_as_handled()
			_hide_chapters()


func _open_scene(path: String, replay_chapter := false) -> void:
	var error := GameDisplay.change_scene(self, path, replay_chapter)
	if error != OK:
		push_error("Could not open %s: %s" % [path, error_string(error)])


func _show_chapters() -> void:
	_buttons.hide()
	_chapters.show()
	var index := maxi(0, GameDisplay.CONTINUABLE_SCENES.find(_display.resume_scene))
	_chapter_rows.get_child(index + 1).grab_focus()


func _hide_chapters() -> void:
	_chapters.hide()
	_buttons.show()
	_chapters_button.grab_focus()


func _show_settings() -> void:
	for index in _resolution.item_count:
		if _resolution.get_item_metadata(index) == _display.selected_resolution:
			_resolution.select(index)
			break
	_buttons.hide()
	_display_settings.show()
	_resolution.grab_focus()


func _hide_settings() -> void:
	_display_settings.hide()
	_buttons.show()
	_settings.grab_focus()


func _apply_resolution(index: int) -> void:
	_display.set_resolution(_resolution.get_item_metadata(index))
