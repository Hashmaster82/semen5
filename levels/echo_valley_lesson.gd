extends PanelContainer

const AMBER := Color("ffd498")
const SILVER := Color("cef4ff")
const INACTIVE := Color("494058")

enum Phase { NONE, ROLL, NOTE, WAIT }

var _phase := Phase.NONE
var _cursor := 0.0
var _note := 0.0
var _opening := Vector2.ZERO
var _fill := -1.0
var _tint := SILVER
var _placement := 0

@onready var _key: Label = $Row/Key
@onready var _title: Label = $Row/Body/Title
@onready var _detail: Label = $Row/Body/Detail
@onready var _scale: Control = $Row/Body/Scale


func _ready() -> void:
	_scale.draw.connect(_draw_scale)


func place_above_route(above: bool, has_caption: bool) -> void:
	var placement := (2 if has_caption else 1) if above else 0
	if _placement == placement:
		return
	_placement = placement
	anchor_top = 0.0 if above else 1.0
	anchor_bottom = anchor_top
	offset_top = (108.0 if has_caption else 62.0) if above else -60.0
	offset_bottom = offset_top + 51.0


func show_step(key: String, title: String, detail: String, tint := SILVER, fill := -1.0) -> void:
	_set_labels(key, title, detail, tint)
	_fill = fill
	_phase = Phase.NONE
	_scale.visible = fill >= 0.0
	_scale.queue_redraw()


func _set_labels(key: String, title: String, detail: String, tint: Color) -> void:
	_key.visible = not key.is_empty()
	_key.text = key
	_key.modulate = tint
	_title.text = title
	_title.modulate = tint
	_detail.text = detail
	_tint = tint
	show()


func show_cycle(fraction: float, note: float, opening: Vector2, hits: int, can_answer: bool, answered: bool) -> void:
	var title := "Раскат идёт по скале"
	var detail := "Жди серебряного отклика. В раскате «Мотор» не слышен."
	var phase := Phase.ROLL
	if fraction >= note:
		title = "Из разрыва слышно «и»"
		detail = "После отклика будет пауза. Следи за светлым участком шкалы."
		phase = Phase.NOTE
	if fraction >= opening.x:
		title = "Пауза. Нажми E" if can_answer else "Следующая пауза — после нового раската"
		detail = "Распущено %d из 3 витков. Один ответ в каждую паузу." % hits
		phase = Phase.WAIT
	if answered:
		title = "Ответ дошёл до Кати"
		detail = "Распущено %d из 3 витков. Дождись нового отклика." % hits
	_set_labels("E" if can_answer else "", title, detail, AMBER if phase == Phase.ROLL else SILVER)
	_phase = phase
	_cursor = fraction
	_note = note
	_opening = opening
	_scale.show()
	_scale.queue_redraw()


func _draw_scale() -> void:
	var width := _scale.size.x
	_scale.draw_rect(Rect2(0, 2, width, 5), INACTIVE)
	if _phase == Phase.NONE:
		_scale.draw_rect(Rect2(0, 2, width * clampf(_fill, 0.0, 1.0), 5), _tint)
		return
	_scale.draw_rect(Rect2(0, 2, width * _note, 5), AMBER.darkened(0.42))
	_scale.draw_rect(Rect2(width * _note + 1.0, 2, width * (_opening.x - _note) - 1.0, 5), SILVER.darkened(0.49))
	_scale.draw_rect(Rect2(width * _opening.x, 1, width * (_opening.y - _opening.x), 7), SILVER)
	var marker := roundf(width * _cursor)
	_scale.draw_rect(Rect2(marker - 1, 0, 3, 9), Color.WHITE)
