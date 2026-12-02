extends Control
## Панель выбора подсказки: буква, слово или все клетки одной буквы.

signal selected(kind: String)
signal letter_selected(letter: String)
signal closed
signal shop_requested

const HINTS := preload("res://hint_costs.gd")
const ORDER := ["letter", "word", "letter_all"]

const ACCENT := Color("396fd0")

var hints_count := 0
var letters: Array = []
var letter_counts := {}

var title_label: Label
var note_label: Label
var options_box: VBoxContainer
var letters_box: VBoxContainer
var letters_grid: GridContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()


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
	margin.add_theme_constant_override("margin_left", 34)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_right", 34)
	margin.add_theme_constant_override("margin_bottom", 30)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(410.0, 0.0)
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)

	title_label = Label.new()
	title_label.text = "Подсказки"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 42)
	title_label.add_theme_color_override("font_color", Color("eef2ff"))
	box.add_child(title_label)

	var stock := Label.new()
	stock.text = "В запасе: %d" % hints_count
	stock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stock.add_theme_font_size_override("font_size", 24)
	stock.add_theme_color_override("font_color", Color("ffd166"))
	box.add_child(stock)

	note_label = Label.new()
	note_label.text = "Буква — 1, слово — 2, одна буква во всей сетке — 3"
	note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_label.add_theme_font_size_override("font_size", 18)
	note_label.add_theme_color_override("font_color", Color("8c98b5"))
	box.add_child(note_label)

	options_box = VBoxContainer.new()
	options_box.add_theme_constant_override("separation", 12)
	box.add_child(options_box)

	for kind in ORDER:
		var cost: int = HINTS.COSTS[kind]
		var button := _make_option("%s · %d" % [HINTS.TITLES[kind], cost])
		var affordable := hints_count >= cost
		if not affordable:
			button.disabled = true
			button.tooltip_text = "Не хватает подсказок: нужно %d" % cost
		if kind == "letter_all":
			button.pressed.connect(_open_letters_page)
		else:
			button.pressed.connect(_on_option.bind(kind))
		options_box.add_child(button)

	letters_box = VBoxContainer.new()
	letters_box.add_theme_constant_override("separation", 12)
	letters_box.visible = false
	box.add_child(letters_box)

	var letters_caption := Label.new()
	letters_caption.text = "Откроются все клетки этой буквы · %d" % HINTS.COSTS["letter_all"]
	letters_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letters_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	letters_caption.add_theme_font_size_override("font_size", 20)
	letters_caption.add_theme_color_override("font_color", Color("8c98b5"))
	letters_box.add_child(letters_caption)

	letters_grid = GridContainer.new()
	letters_grid.columns = 4
	letters_grid.add_theme_constant_override("h_separation", 10)
	letters_grid.add_theme_constant_override("v_separation", 10)
	letters_box.add_child(letters_grid)

	for letter in letters:
		var count := int(letter_counts.get(letter, 0))
		var letter_button := _make_letter_button("%s · %d" % [String(letter), count])
		letter_button.disabled = count <= 0
		letter_button.pressed.connect(_on_letter.bind(String(letter)))
		letters_grid.add_child(letter_button)

	var back := _make_button("Назад", Color(0.05, 0.07, 0.12, 0.85), 56.0, 24)
	back.add_theme_stylebox_override(
		"normal", _flat_box_border(Color(0.05, 0.07, 0.12, 0.85), Color(0.45, 0.6, 0.85, 0.9))
	)
	back.pressed.connect(_open_options_page)
	letters_box.add_child(back)

	var shop := _make_button("Купить подсказки", Color(0.05, 0.07, 0.12, 0.85), 60.0, 24)
	shop.add_theme_color_override("font_color", Color("e8eeff"))
	shop.add_theme_stylebox_override(
		"normal", _flat_box_border(Color(0.05, 0.07, 0.12, 0.85), Color(0.45, 0.6, 0.85, 0.9))
	)
	shop.add_theme_stylebox_override(
		"hover", _flat_box_border(Color(0.1, 0.14, 0.22, 0.95), Color(0.6, 0.75, 0.95, 1.0))
	)
	shop.add_theme_stylebox_override(
		"pressed", _flat_box_border(Color(0.08, 0.11, 0.18, 0.95), Color(0.6, 0.75, 0.95, 1.0))
	)
	shop.pressed.connect(_on_shop)
	box.add_child(shop)

	var close := _make_button("Закрыть", ACCENT, 64.0, 28)
	close.pressed.connect(_close)
	box.add_child(close)
	close.grab_focus()


func _make_panel() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.078, 0.098, 0.157, 0.98)
	style.border_color = Color(0.231, 0.302, 0.443, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(26)
	return style


func _make_option(text_value: String) -> Button:
	var button := _make_button(text_value, Color("22345a"), 62.0, 24)
	button.add_theme_color_override("font_disabled_color", Color("5e6a85"))
	var disabled := StyleBoxFlat.new()
	disabled.bg_color = Color(0.08, 0.1, 0.15, 0.9)
	disabled.set_corner_radius_all(16)
	button.add_theme_stylebox_override("disabled", disabled)
	return button


func _make_letter_button(text_value: String) -> Button:
	var button := _make_button(text_value, Color("22345a"), 56.0, 24)
	button.custom_minimum_size = Vector2(92.0, 56.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_color_override("font_disabled_color", Color("5e6a85"))
	var disabled := StyleBoxFlat.new()
	disabled.bg_color = Color(0.08, 0.1, 0.15, 0.9)
	disabled.set_corner_radius_all(14)
	button.add_theme_stylebox_override("disabled", disabled)
	return button


func _make_button(text_value: String, bg: Color, height: float, font_size: int) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(410.0, height)
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", Color("ffffff"))
	button.add_theme_color_override("font_hover_color", Color("ffffff"))
	button.add_theme_color_override("font_pressed_color", Color("e8eeff"))
	button.add_theme_stylebox_override("normal", _flat_box(bg, 16))
	button.add_theme_stylebox_override("hover", _flat_box(bg.lightened(0.12), 16))
	button.add_theme_stylebox_override("pressed", _flat_box(bg.darkened(0.12), 16))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button


func _flat_box(bg: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.set_corner_radius_all(radius)
	return box


func _flat_box_border(bg: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(16)
	return box


func _open_letters_page() -> void:
	title_label.text = "Какую букву?"
	note_label.visible = false
	options_box.visible = false
	letters_box.visible = true


func _open_options_page() -> void:
	title_label.text = "Подсказки"
	note_label.visible = true
	options_box.visible = true
	letters_box.visible = false


func _on_option(kind: String) -> void:
	selected.emit(kind)


func _on_letter(letter: String) -> void:
	letter_selected.emit(letter)


func _on_shop() -> void:
	shop_requested.emit()


func _close() -> void:
	closed.emit()
	queue_free()
