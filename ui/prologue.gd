extends Control

const GameDisplay = preload("res://display/game_display.gd")
const FIRST_LEVEL := "res://levels/gallery.tscn"
var _showing_title := false
var _leaving := false

@onready var _video: VideoStreamPlayer = $Video
@onready var _skip: Button = $Skip
@onready var _title: Control = $GalleryTitle


func _ready() -> void:
	_video.finished.connect(_show_gallery_title)
	_skip.pressed.connect(_show_gallery_title)
	_video.play()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if _showing_title:
			_enter_level()
		else:
			_show_gallery_title()
	elif _showing_title and event.is_action_pressed(&"ui_accept"):
		get_viewport().set_input_as_handled()
		_enter_level()


func _show_gallery_title() -> void:
	if _showing_title:
		return
	_showing_title = true
	_video.stop()
	_video.hide()
	_skip.hide()
	_title.modulate.a = 0.0
	_title.show()
	var transition := create_tween()
	transition.tween_property(_title, "modulate:a", 1.0, 0.45)
	transition.tween_interval(1.85)
	transition.tween_property(_title, "modulate:a", 0.0, 0.35)
	transition.tween_callback(_enter_level)


func _enter_level() -> void:
	if _leaving:
		return
	_leaving = true
	var error := GameDisplay.change_scene(self, FIRST_LEVEL)
	if error != OK:
		_leaving = false
		_title.modulate.a = 1.0
		push_error("Could not open the first level: %s" % error_string(error))
