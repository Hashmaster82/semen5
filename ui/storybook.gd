extends Control

signal closed

const SOURCE := "res://assets/book/semen_5.txt"
const BODY_WIDTH := 216.0
const BODY_HEIGHT := 197.0
const ILLUSTRATIONS: Array[Texture2D] = [
	preload("res://assets/book/tower_tea.png"),
	preload("res://assets/book/echo_valley.png"),
	preload("res://assets/book/quiet_flame.png"),
	preload("res://assets/book/garden_of_falling_shadows.png"),
	preload("res://assets/book/storm_tower.png"),
	preload("res://assets/book/home_balcony.png"),
]
const FRONTISPIECE := preload("res://assets/book/frontispiece.png")
const SCENE_ART := {
	"![diamond_crack]": preload("res://assets/book/diamond_crack.png"),
	"![echo_note]": preload("res://assets/book/echo_note.png"),
	"![fox_campfire]": preload("res://assets/book/fox_campfire.png"),
	"![apple_tree_note]": preload("res://assets/book/apple_tree_note.png"),
	"![star_rain]": preload("res://assets/book/star_rain.png"),
	"![walnut_reply]": preload("res://assets/book/walnut_reply.png"),
}

var _pages: Array[Dictionary] = []
var _spread := 0
var _chapters: Array[Dictionary] = []

@onready var _left: Control = $Binding/Pages/Left
@onready var _right: Control = $Binding/Pages/Right
@onready var _previous: Button = $Navigation/Previous
@onready var _next: Button = $Navigation/Next
@onready var _contents: Button = $Navigation/Index
@onready var _close_button: Button = $Navigation/Close
@onready var _music: AudioStreamPlayer = $Music


func _ready() -> void:
	_previous.pressed.connect(_turn.bind(-1))
	_next.pressed.connect(_turn.bind(1))
	_contents.pressed.connect(_show_spread.bind(0))
	_close_button.pressed.connect(_close)
	_build_book(FileAccess.get_file_as_string(SOURCE))


func open() -> void:
	show()
	if not _music.playing:
		_music.play()
	_show_spread(_spread)
	if _next.disabled:
		_close_button.grab_focus()
	else:
		_next.grab_focus()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
	elif event.is_action_pressed(&"ui_page_up") or event.is_action_pressed(&"ui_left"):
		get_viewport().set_input_as_handled()
		_turn(-1)
	elif event.is_action_pressed(&"ui_page_down") or event.is_action_pressed(&"ui_right"):
		get_viewport().set_input_as_handled()
		_turn(1)


func _build_book(markdown: String) -> void:
	var blocks := markdown.replace("\r\n", "\n").strip_edges().split("\n\n", false)
	if blocks.is_empty():
		_pages = [{"title": "Семён 5"}, {"body": "Текст книги недоступен."}]
		return
	var title := blocks[0].trim_prefix("# ")
	_pages.append({"title": title.replace(". ", "\n"), "art": FRONTISPIECE})
	_pages.append({"title": "Оглавление", "index": true})
	var heading := ""
	var paragraphs := PackedStringArray()
	for index in range(1, blocks.size()):
		var block := blocks[index]
		if block.begins_with("## "):
			if not heading.is_empty():
				_add_chapter(heading, paragraphs)
			heading = block.trim_prefix("## ")
			paragraphs.clear()
		else:
			paragraphs.append(block)
	if not heading.is_empty():
		_add_chapter(heading, paragraphs)
	var rows: VBoxContainer = _right.get_node("Contents")
	for chapter in _chapters:
		var button := Button.new()
		button.theme_type_variation = &"ChapterLink"
		button.text = chapter["heading"]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 22
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.pressed.connect(_show_spread.bind(chapter["spread"]))
		rows.add_child(button)


func _add_chapter(heading: String, paragraphs: PackedStringArray) -> void:
	if _pages.size() % 2 == 1:
		_pages.append({})
	var cut := heading.find(". ")
	var title := heading.substr(cut + 2) if cut >= 0 else heading
	var number := heading.left(cut) if cut >= 0 else ""
	var chapter_index := _chapters.size()
	_chapters.append({"heading": heading, "spread": int(_pages.size() / 2.0)})
	_pages.append({
		"title": title,
		"header": number,
		"art": ILLUSTRATIONS[chapter_index] if chapter_index < ILLUSTRATIONS.size() else FRONTISPIECE,
	})
	var body: RichTextLabel = _left.get_node("Prose")
	var font := body.get_theme_font("normal_font")
	var size := body.get_theme_font_size("normal_font_size")
	var line_spacing := font.get_height(size) + body.get_theme_constant("line_separation")
	var lines_per_page := maxi(1, floori(BODY_HEIGHT / line_spacing))
	var lines := PackedStringArray()
	for paragraph in paragraphs:
		if SCENE_ART.has(paragraph):
			if not lines.is_empty():
				_pages.append({"header": title, "body": "\n".join(lines)})
				lines.clear()
			_pages.append({"header": title, "art": SCENE_ART[paragraph]})
			continue
		var wrapped := _wrap(paragraph, font, size)
		if not lines.is_empty() and lines.size() + mini(wrapped.size(), 2) + 1 > lines_per_page:
			_pages.append({"header": title, "body": "\n".join(lines)})
			lines.clear()
		if not lines.is_empty():
			lines.append("")
		for index in wrapped.size():
			var one_line_would_spill := lines_per_page > 2 and lines.size() == lines_per_page - 1 \
				and wrapped.size() - index == 2
			if lines.size() == lines_per_page or one_line_would_spill:
				_pages.append({"header": title, "body": "\n".join(lines)})
				lines.clear()
			lines.append(wrapped[index])
	if not lines.is_empty():
		_pages.append({"header": title, "body": "\n".join(lines)})


func _wrap(paragraph: String, font: Font, size: int) -> PackedStringArray:
	var lines := PackedStringArray()
	var line := ""
	for word in paragraph.replace("\n", " ").split(" ", false):
		var candidate := line + " " + word if not line.is_empty() else word
		if not line.is_empty() and font.get_string_size(candidate.replace("*", ""),
				HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > BODY_WIDTH:
			lines.append(line)
			line = word
		else:
			line = candidate
	if not line.is_empty():
		lines.append(line)
	return lines


func _turn(direction: int) -> void:
	_show_spread(_spread + direction)


func _show_spread(index: int) -> void:
	var last := int((_pages.size() - 1) / 2.0)
	_spread = clampi(index, 0, last)
	_fill_page(_left, _spread * 2)
	_fill_page(_right, _spread * 2 + 1)
	_previous.disabled = _spread == 0
	_contents.disabled = _spread == 0
	_next.disabled = _spread == last
	var focus := get_viewport().gui_get_focus_owner()
	if focus == null or not focus.is_visible_in_tree() or (focus is Button and focus.disabled):
		if not _next.disabled:
			_next.grab_focus()
		else:
			_close_button.grab_focus()


func _fill_page(panel: Control, index: int) -> void:
	var page: Dictionary = _pages[index] if index < _pages.size() else {}
	var heading: Label = panel.get_node("Header")
	var title: Label = panel.get_node("Title")
	var art: TextureRect = panel.get_node("Illustration")
	var body: RichTextLabel = panel.get_node("Prose")
	var folio: Label = panel.get_node("Folio")
	heading.text = page.get("header", "✦" if page.has("title") else "")
	title.text = page.get("title", "")
	title.visible = not title.text.is_empty()
	title.add_theme_font_size_override("font_size", 24 if index == 0 else 20)
	title.position.y = 31.0 if page.has("index") else 40.0
	art.texture = page.get("art")
	art.offset_top = 104.0 if title.visible else 39.0
	art.visible = art.texture != null
	panel.get_node("Contents").visible = page.has("index")
	panel.get_node("Rule").visible = not page.is_empty()
	body.clear()
	var text: String = page.get("body", "")
	var parts := text.split("*")
	for part in parts.size():
		if part % 2 == 1:
			body.push_italics()
			body.add_text(parts[part])
			body.pop()
		else:
			body.add_text(parts[part])
	folio.text = str(index - 1) if index >= 2 and not page.is_empty() else ""


func _close() -> void:
	_music.stop()
	hide()
	closed.emit()
