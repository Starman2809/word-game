extends Control
## Коллекция скинов: фоны и шрифты букв.

signal changed
signal closed

const SKINS := preload("res://skins.gd")

const ACCENT := Color("396fd0")
const ACCENT_HOVER := Color("4a82ea")
const ACCENT_PRESSED := Color("2d5cb0")

var current_bg := "sakura"
var current_letters := "classic"

var bg_buttons := {}
var letter_buttons := {}
var pages := {}
var tab_buttons := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var selection := SKINS.load_selection()
	current_bg = selection["bg"]
	current_letters = selection["letters"]
	_build()
	_show_page("bg")


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.9)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_panel())
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_bottom", 26)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(440.0, 0.0)
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)

	var title := Label.new()
	title.text = "Коллекция"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color("eef2ff"))
	box.add_child(title)

	var note := Label.new()
	note.text = "Скин применяется и сохраняется сразу"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 18)
	note.add_theme_color_override("font_color", Color("8c98b5"))
	box.add_child(note)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	box.add_child(tabs)
	for entry in [["bg", "Фоны"], ["letters", "Буквы"]]:
		var tab := _make_tab(entry[1])
		tab.pressed.connect(_show_page.bind(entry[0]))
		tabs.add_child(tab)
		tab_buttons[entry[0]] = tab

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	box.add_child(content)

	var bg_page := GridContainer.new()
	bg_page.columns = 2
	bg_page.add_theme_constant_override("h_separation", 12)
	bg_page.add_theme_constant_override("v_separation", 12)
	for data in SKINS.BACKGROUNDS:
		bg_page.add_child(_make_bg_card(data))
	content.add_child(bg_page)
	pages["bg"] = bg_page

	var letters_page := VBoxContainer.new()
	letters_page.add_theme_constant_override("separation", 10)
	for data in SKINS.LETTER_SKINS:
		letters_page.add_child(_make_letter_button(data))
	content.add_child(letters_page)
	pages["letters"] = letters_page

	var close := _make_button("Готово", ACCENT, ACCENT_HOVER, ACCENT_PRESSED, 64.0)
	close.pressed.connect(_close)
	box.add_child(close)
	close.grab_focus()

	_restyle()


func _make_bg_card(data: Dictionary) -> Button:
	var bg_id: String = data["id"]
	var button := Button.new()
	button.custom_minimum_size = Vector2(209.0, 150.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(_select_bg.bind(bg_id))
	bg_buttons[bg_id] = button

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	button.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)

	var preview := Control.new()
	preview.custom_minimum_size = Vector2(0.0, 88.0)
	preview.clip_contents = true
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(preview)

	var texture_rect := TextureRect.new()
	texture_rect.texture = SKINS.make_background(bg_id)
	texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_rect.stretch_mode = (
		TextureRect.STRETCH_SCALE
		if SKINS.is_gradient(bg_id)
		else TextureRect.STRETCH_KEEP_ASPECT_COVERED
	)
	texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.add_child(texture_rect)
	texture_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var name_label := Label.new()
	name_label.text = data["name"]
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 20)
	name_label.add_theme_color_override("font_color", Color("e8eeff"))
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(name_label)

	return button


func _make_letter_button(data: Dictionary) -> Button:
	var letter_id: String = data["id"]
	var button := Button.new()
	button.text = "Аа Бб Вв · %s" % data["name"]
	button.custom_minimum_size = Vector2(0.0, 62.0)
	button.add_theme_font_size_override("font_size", 24)
	button.add_theme_color_override("font_color", data["circle_text"])
	button.add_theme_color_override("font_hover_color", data["circle_text"])
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(_select_letter.bind(letter_id))
	letter_buttons[letter_id] = button
	return button


func _make_panel() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.078, 0.098, 0.157, 0.98)
	style.border_color = Color(0.231, 0.302, 0.443, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(26)
	return style


func _make_tab(text_value: String) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(150.0, 46.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 22)
	button.add_theme_color_override("font_hover_color", Color("ffffff"))
	button.add_theme_color_override("font_pressed_color", Color("e8eeff"))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button


func _make_button(
	text_value: String, bg: Color, hover: Color, pressed: Color, height: float
) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(410.0, height)
	button.add_theme_font_size_override("font_size", 28)
	button.add_theme_color_override("font_color", Color("ffffff"))
	button.add_theme_color_override("font_hover_color", Color("ffffff"))
	button.add_theme_color_override("font_pressed_color", Color("e8eeff"))
	button.add_theme_stylebox_override("normal", _flat_box(bg, 16))
	button.add_theme_stylebox_override("hover", _flat_box(hover, 16))
	button.add_theme_stylebox_override("pressed", _flat_box(pressed, 16))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button


func _flat_box(bg: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.set_corner_radius_all(radius)
	return box


func _card_style(selected: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.08, 0.1, 0.15, 0.9)
	box.set_corner_radius_all(16)
	if selected:
		box.border_color = Color("ffd166")
		box.set_border_width_all(3)
	else:
		box.border_color = Color(0.25, 0.32, 0.45, 0.9)
		box.set_border_width_all(2)
	return box


func _show_page(page: String) -> void:
	for key in pages:
		pages[key].visible = key == page
	for key in tab_buttons:
		_style_tab(tab_buttons[key], key == page)


func _style_tab(tab: Button, active: bool) -> void:
	if active:
		tab.add_theme_stylebox_override("normal", _flat_box(ACCENT, 14))
		tab.add_theme_stylebox_override("hover", _flat_box(ACCENT_HOVER, 14))
		tab.add_theme_stylebox_override("pressed", _flat_box(ACCENT_PRESSED, 14))
		tab.add_theme_color_override("font_color", Color("ffffff"))
	else:
		tab.add_theme_stylebox_override("normal", _card_style(false))
		tab.add_theme_stylebox_override("hover", _card_style(false))
		tab.add_theme_stylebox_override("pressed", _card_style(false))
		tab.add_theme_color_override("font_color", Color("c8d3ea"))


func _select_bg(bg_id: String) -> void:
	current_bg = bg_id
	SKINS.save_selection(current_bg, current_letters)
	_restyle()
	changed.emit()


func _select_letter(letter_id: String) -> void:
	current_letters = letter_id
	SKINS.save_selection(current_bg, current_letters)
	_restyle()
	changed.emit()


func _letter_style(data: Dictionary, selected: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = data["circle_bg"]
	box.set_corner_radius_all(16)
	if selected:
		box.border_color = Color("ffd166")
		box.set_border_width_all(3)
	else:
		box.border_color = data["circle_edge"]
		box.set_border_width_all(2)
	return box


func _restyle() -> void:
	for id in bg_buttons:
		var style := _card_style(id == current_bg)
		var button: Button = bg_buttons[id]
		button.add_theme_stylebox_override("normal", style)
		button.add_theme_stylebox_override("hover", style)
		button.add_theme_stylebox_override("pressed", style)
	for id in letter_buttons:
		var data := SKINS.letter_skin(id)
		var style := _letter_style(data, id == current_letters)
		var button: Button = letter_buttons[id]
		button.add_theme_stylebox_override("normal", style)
		button.add_theme_stylebox_override("hover", style)
		button.add_theme_stylebox_override("pressed", style)
		button.add_theme_color_override("font_color", data["circle_text"])


func _close() -> void:
	closed.emit()
	queue_free()
