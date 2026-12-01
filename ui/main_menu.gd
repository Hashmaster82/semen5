extends Control

const GameDisplay = preload("res://display/game_display.gd")
const INTRO_SCENE := "res://ui/prologue.tscn"

@onready var _display := get_viewport().get_parent() as GameDisplay
@onready var _buttons: Control = $Buttons
@onready var _start: Button = $Buttons/Start
@onready var _continue_button: Button = $Buttons/Continue
@onready var _settings: Button = $Buttons/Settings
@onready var _exit: Button = $Buttons/Exit
@onready var _display_settings: Control = $DisplaySettings
@onready var _resolution: OptionButton = $DisplaySettings/Panel/Fields/Resolution
@onready var _back: Button = $DisplaySettings/Panel/Fields/Back


func _ready() -> void:
	if _display == null:
		get_tree().change_scene_to_file.call_deferred(GameDisplay.DISPLAY_SCENE)
		return
	_start.pressed.connect(_open_scene.bind(INTRO_SCENE))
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
	_back.pressed.connect(_hide_settings)
	_resolution.add_item("Авто")
	_resolution.set_item_metadata(0, Vector2i.ZERO)
	for resolution: Vector2i in GameDisplay.RESOLUTIONS:
		_resolution.add_item("%d × %d" % [resolution.x, resolution.y])
		_resolution.set_item_metadata(_resolution.item_count - 1, resolution)
	_resolution.item_selected.connect(_apply_resolution)
	# The illustration already highlights Play on opening.
	_start.grab_focus(true)


func _unhandled_input(event: InputEvent) -> void:
	if _display_settings.visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_hide_settings()


func _open_scene(path: String) -> void:
	var error := GameDisplay.change_scene(self, path)
	if error != OK:
		push_error("Could not open %s: %s" % [path, error_string(error)])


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
