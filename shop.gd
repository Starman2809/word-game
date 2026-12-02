extends Control
## Магазин с отдельными окнами-вкладками. Покупки валюты демонстрационные:
## валюта начисляется сразу, а сюда позже можно подключить биллинг.

signal closed
signal purchased(kind: String, amount: int)

const SAVE_PATH := "user://progress.cfg"
const CURRENCY_ICON := preload("res://currency_icon.gd")

const ACCENT := Color("396fd0")
const ACCENT_HOVER := Color("4a82ea")
const ACCENT_PRESSED := Color("2d5cb0")
const COIN_COLOR := Color("8a5f14")
const COIN_HOVER := Color("a3741d")
const DIAMOND_COLOR := Color("5b2b9e")
const DIAMOND_HOVER := Color("7138bd")
const ENERGY_COLOR := Color("1f6f8b")
const ENERGY_HOVER := Color("2b8aa8")
const HINT_COLOR := Color("7d5a12")
const HINT_HOVER := Color("9a7218")

const PACKS := {
	"coins": [100, 500, 1500],
	"diamonds": [10, 50, 150],
}

const ENERGY_PACKS := [[1, 3], [5, 12]]
const HINT_PACKS := [[1, 5], [5, 20], [10, 35]]

const SECTIONS := [
	["coins", "Монеты"],
	["diamonds", "Алмазы"],
	["energy", "Энергия"],
	["hints", "Подсказки"],
]

var initial_section := "coins"
var current_section := "coins"

var balance_label: Label
var status_label: Label
var pages := {}
var tab_buttons := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	_show_section(initial_section if pages.has(initial_section) else "coins")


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
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_bottom", 28)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(430.0, 0.0)
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)

	var title := Label.new()
	title.text = "Магазин"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", Color("eef2ff"))
	box.add_child(title)

	var note := Label.new()
	note.text = "Демо-режим: валюта начисляется сразу, деньги не списываются"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 18)
	note.add_theme_color_override("font_color", Color("8c98b5"))
	box.add_child(note)

	balance_label = Label.new()
	balance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	balance_label.add_theme_font_size_override("font_size", 22)
	balance_label.add_theme_color_override("font_color", Color("ffd166"))
	box.add_child(balance_label)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	box.add_child(tabs)
	for entry in SECTIONS:
		var section: String = entry[0]
		var tab := _make_tab(entry[1])
		tab.pressed.connect(_show_section.bind(section))
		tabs.add_child(tab)
		tab_buttons[section] = tab

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	box.add_child(content)

	pages["coins"] = _build_packs_page(PACKS["coins"], "coins", COIN_COLOR, COIN_HOVER, 62)
	pages["diamonds"] = _build_packs_page(
		PACKS["diamonds"], "diamonds", DIAMOND_COLOR, DIAMOND_HOVER, 62
	)
	pages["energy"] = _build_offer_page(
		"Энергия", "diamond", ENERGY_PACKS, ENERGY_COLOR, ENERGY_HOVER, "_buy_energy"
	)
	pages["hints"] = _build_offer_page(
		"Подсказки", "diamond", HINT_PACKS, HINT_COLOR, HINT_HOVER, "_buy_hints"
	)
	for key in pages:
		content.add_child(pages[key])

	status_label = Label.new()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 20)
	status_label.add_theme_color_override("font_color", Color("9fd7a0"))
	status_label.custom_minimum_size = Vector2(0.0, 24.0)
	box.add_child(status_label)

	var close := _make_button("Готово", ACCENT, ACCENT_HOVER, ACCENT_PRESSED, 400.0, 72.0)
	close.pressed.connect(_close)
	box.add_child(close)
	close.grab_focus()

	_update_balance_text()


func _build_packs_page(
	amounts: Array, kind: String, color: Color, hover: Color, height: float
) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	page.add_child(row)

	for amount in amounts:
		var button := _make_button(
			"+%d" % amount, color, hover, color.darkened(0.15), 120.0, height
		)
		button.add_theme_font_size_override("font_size", 26)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_purchase.bind(kind, int(amount)))
		row.add_child(button)

	return page


func _build_offer_page(
	caption: String,
	price_icon: String,
	packs: Array,
	color: Color,
	hover: Color,
	method: String
) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	page.add_child(header)

	var caption_label := Label.new()
	caption_label.text = caption
	caption_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption_label.add_theme_font_size_override("font_size", 26)
	caption_label.add_theme_color_override("font_color", Color("e8eeff"))

	var icon := CURRENCY_ICON.new()
	icon.kind = price_icon
	icon.texture = _load_icon(price_icon)
	header.add_child(icon)
	icon.custom_minimum_size = Vector2(36.0, 36.0)
	header.add_child(caption_label)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	page.add_child(row)

	for pack in packs:
		var amount: int = pack[0]
		var cost: int = pack[1]
		var button := _make_button(
			"", color, hover, color.darkened(0.15), 120.0, 60.0
		)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_decorate_pack_button(button, amount, cost, price_icon)
		button.pressed.connect(Callable(self, method).bind(amount, cost))
		row.add_child(button)

	return page


func _decorate_pack_button(button: Button, amount: int, cost: int, price_icon: String) -> void:
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	center.add_child(row)

	var amount_label := Label.new()
	amount_label.text = "+%d ·" % amount
	amount_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	amount_label.add_theme_font_size_override("font_size", 22)
	amount_label.add_theme_color_override("font_color", Color("ffffff"))
	row.add_child(amount_label)

	var icon := TextureRect.new()
	icon.texture = _small_icon(price_icon, 28)
	icon.custom_minimum_size = Vector2(28.0, 28.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)

	var cost_label := Label.new()
	cost_label.text = str(cost)
	cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_label.add_theme_font_size_override("font_size", 24)
	cost_label.add_theme_color_override("font_color", Color("ffffff"))
	row.add_child(cost_label)


func _show_section(section: String) -> void:
	if not pages.has(section):
		return
	current_section = section
	for key in pages:
		pages[key].visible = key == section
	for key in tab_buttons:
		_style_tab(tab_buttons[key], key == section)
	if status_label != null:
		status_label.text = ""
		status_label.add_theme_color_override("font_color", Color("9fd7a0"))


func set_status(text_value: String) -> void:
	if status_label != null:
		status_label.text = text_value
		status_label.add_theme_color_override("font_color", Color("ffb3ba"))


func _style_tab(tab: Button, active: bool) -> void:
	if active:
		tab.add_theme_stylebox_override("normal", _flat_box(ACCENT, 14))
		tab.add_theme_stylebox_override("hover", _flat_box(ACCENT_HOVER, 14))
		tab.add_theme_stylebox_override("pressed", _flat_box(ACCENT_PRESSED, 14))
		tab.add_theme_color_override("font_color", Color("ffffff"))
	else:
		tab.add_theme_stylebox_override(
			"normal", _flat_box_border(Color(0.05, 0.07, 0.12, 0.85), Color(0.35, 0.45, 0.65, 0.9))
		)
		tab.add_theme_stylebox_override(
			"hover", _flat_box_border(Color(0.1, 0.14, 0.22, 0.95), Color(0.5, 0.65, 0.9, 1.0))
		)
		tab.add_theme_stylebox_override(
			"pressed", _flat_box_border(Color(0.08, 0.11, 0.18, 0.95), Color(0.5, 0.65, 0.9, 1.0))
		)
		tab.add_theme_color_override("font_color", Color("c8d3ea"))


func _make_tab(text_value: String) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(100.0, 46.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 19)
	button.add_theme_color_override("font_hover_color", Color("ffffff"))
	button.add_theme_color_override("font_pressed_color", Color("e8eeff"))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_style_tab(button, false)
	return button


func _make_panel() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.078, 0.098, 0.157, 0.98)
	style.border_color = Color(0.231, 0.302, 0.443, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(26)
	return style


func _make_button(
	text_value: String,
	bg: Color,
	hover: Color,
	pressed: Color,
	width: float,
	height: float
) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(width, height)
	button.add_theme_font_size_override("font_size", 24)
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


func _flat_box_border(bg: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(14)
	return box


func _load_icon(icon_name: String) -> Texture2D:
	for ext in ["png", "webp", "jpg"]:
		var path := "res://assets/%s.%s" % [icon_name, ext]
		if ResourceLoader.exists(path):
			return load(path)
	return null


func _small_icon(icon_name: String, size: int) -> Texture2D:
	var texture := _load_icon(icon_name)
	if texture == null:
		return null
	var image := texture.get_image()
	if image == null:
		return texture
	image = image.duplicate()
	image.resize(size, size, Image.INTERPOLATE_BILINEAR)
	return ImageTexture.create_from_image(image)


func _purchase(kind: String, amount: int) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	var key := "coins" if kind == "coins" else "diamonds"
	var current := int(cfg.get_value("game", key, 0))
	cfg.set_value("game", key, current + amount)
	cfg.save(SAVE_PATH)

	status_label.text = "Начислено +%d" % amount
	_update_balance_text()
	Audio.play_sfx("coin" if kind == "coins" else "hint")
	purchased.emit(kind, amount)


func _buy_energy(amount: int, cost: int) -> void:
	if Energy.is_full():
		status_label.text = "Энергия уже полная"
		return

	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	var diamonds := int(cfg.get_value("game", "diamonds", 0))
	if diamonds < cost:
		status_label.text = "Не хватает алмазов: нужно %d" % cost
		return

	cfg.set_value("game", "diamonds", diamonds - cost)
	cfg.save(SAVE_PATH)
	Energy.add(amount)

	status_label.text = "Энергия +%d за %d %s" % [amount, cost, _diamonds_word(cost)]
	_update_balance_text()
	Audio.play_sfx("coin")
	purchased.emit("energy", amount)


func _buy_hints(amount: int, cost: int) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	var diamonds := int(cfg.get_value("game", "diamonds", 0))
	if diamonds < cost:
		status_label.text = "Не хватает алмазов: нужно %d" % cost
		return

	cfg.set_value("game", "diamonds", diamonds - cost)
	cfg.set_value("game", "hints", int(cfg.get_value("game", "hints", 0)) + amount)
	cfg.save(SAVE_PATH)

	status_label.text = "Подсказки +%d за %d %s" % [amount, cost, _diamonds_word(cost)]
	_update_balance_text()
	Audio.play_sfx("hint")
	purchased.emit("hints", amount)


func _diamonds_word(amount: int) -> String:
	var last_two := amount % 100
	var last := amount % 10
	if last_two >= 11 and last_two <= 14:
		return "алмазов"
	if last == 1:
		return "алмаз"
	if last >= 2 and last <= 4:
		return "алмаза"
	return "алмазов"


func _update_balance_text() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	var coins := int(cfg.get_value("game", "coins", 0))
	var diamonds := int(cfg.get_value("game", "diamonds", 0))
	var hints := int(cfg.get_value("game", "hints", 0))
	if balance_label != null:
		balance_label.text = (
			"Монеты: %d · Алмазы: %d · ⚡ %d/%d · 💡 %d"
			% [coins, diamonds, Energy.energy, Energy.MAX_ENERGY, hints]
		)


func _close() -> void:
	closed.emit()
	queue_free()
