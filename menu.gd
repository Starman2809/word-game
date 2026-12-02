extends Control
## Главное меню: запуск последнего уровня, карта уровней и валюта.

const LEVELS := preload("res://levels.gd")
const GAME_SCRIPT := preload("res://game.gd")
const CURRENCY_ICON := preload("res://currency_icon.gd")
const SKINS := preload("res://skins.gd")
const PRIZE_ICON := preload("res://prize_icon.gd")

const GAME_SCENE := "res://game.tscn"
const SAVE_PATH := "user://progress.cfg"

const BG_COLOR := Color("0a0e18")
const ACCENT := Color("396fd0")
const ACCENT_HOVER := Color("4a82ea")
const ACCENT_PRESSED := Color("2d5cb0")

var level_index := 0
var unlocked := 1
var coins := 0
var diamonds := 0

var level_caption: Label
var progress_label: Label
var diamonds_label: Label
var coins_label: Label
var energy_label: Label
var energy_timer_label: Label
var bg_rect: TextureRect
var wheel_button_icon: Control
var notification_panel: PanelContainer
var notification_label: Label
var notification_icon: Control
var notification_tween: Tween
var prev_energy := -1
var wheel_available_prev := false
var shop_open := false
var energy_tick := 0.0

var font: Font


func _ready() -> void:
	font = ThemeDB.fallback_font
	_load_progress()
	_build_background()
	_build_currency_bar()
	_build_ui()
	_build_wheel_button()
	_build_notifications()
	Energy.changed.connect(_refresh_energy)
	_refresh_energy()

	prev_energy = Energy.energy
	wheel_available_prev = _wheel_available()
	var today := Time.get_date_string_from_system()
	if wheel_available_prev and _load_notice_date() != today:
		_save_notice_date(today)
		_notify("Колесо фортуны доступно", "wheel")


func _process(delta: float) -> void:
	energy_tick += delta
	if energy_tick >= 0.5:
		energy_tick = 0.0
		_update_energy_timer()
		_check_notifications()


func _check_notifications() -> void:
	var current := Energy.energy
	if prev_energy >= 0 and prev_energy < Energy.MAX_ENERGY and current >= Energy.MAX_ENERGY:
		_notify("Энергия полностью восстановлена", "energy")
	prev_energy = current

	var available := _wheel_available()
	if available and not wheel_available_prev:
		var today := Time.get_date_string_from_system()
		if _load_notice_date() != today:
			_save_notice_date(today)
			_notify("Колесо фортуны доступно", "wheel")
	wheel_available_prev = available


func _wheel_available() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return true
	return str(cfg.get_value("game", "wheel_date", "")) != Time.get_date_string_from_system()


func _load_notice_date() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return ""
	return str(cfg.get_value("game", "wheel_notice_date", ""))


func _save_notice_date(value: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("game", "wheel_notice_date", value)
	cfg.save(SAVE_PATH)


func _build_notifications() -> void:
	notification_panel = PanelContainer.new()
	notification_panel.visible = false
	notification_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.07, 0.12, 0.95)
	style.border_color = Color("ffd166")
	style.set_border_width_all(2)
	style.set_corner_radius_all(18)
	notification_panel.add_theme_stylebox_override("panel", style)
	add_child(notification_panel)
	notification_panel.anchor_left = 0.5
	notification_panel.anchor_right = 0.5
	notification_panel.offset_left = -235.0
	notification_panel.offset_right = 235.0
	notification_panel.offset_top = 104.0
	notification_panel.offset_bottom = 154.0

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 8)
	notification_panel.add_child(margin)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)

	notification_icon = PRIZE_ICON.new()
	notification_icon.custom_minimum_size = Vector2(26.0, 26.0)
	row.add_child(notification_icon)

	notification_label = Label.new()
	notification_label.add_theme_font_size_override("font_size", 21)
	notification_label.add_theme_color_override("font_color", Color("ffffff"))
	row.add_child(notification_label)


func _notify(text: String, kind: String) -> void:
	if notification_panel == null:
		return
	if notification_tween != null and notification_tween.is_valid():
		notification_tween.kill()
	notification_label.text = text
	notification_icon.set("kind", kind)
	notification_icon.queue_redraw()
	notification_panel.visible = true
	notification_panel.modulate.a = 0.0
	notification_tween = create_tween()
	notification_tween.tween_property(notification_panel, "modulate:a", 1.0, 0.22)
	notification_tween.tween_interval(2.6)
	notification_tween.tween_property(notification_panel, "modulate:a", 0.0, 0.45)
	notification_tween.tween_callback(func() -> void: notification_panel.visible = false)


func _refresh_energy() -> void:
	if energy_label != null:
		energy_label.text = "%d/%d" % [Energy.energy, Energy.MAX_ENERGY]
	_update_energy_timer()


func _update_energy_timer() -> void:
	if energy_timer_label == null:
		return
	var seconds := Energy.seconds_to_next()
	if seconds <= 0:
		energy_timer_label.text = "Энергия полная"
		energy_timer_label.add_theme_color_override("font_color", Color("8c98b5"))
	else:
		energy_timer_label.text = "Следующая энергия через %d:%02d" % [seconds / 60, seconds % 60]
		var color := Color("ff9aa6") if Energy.energy <= 0 else Color("8c98b5")
		energy_timer_label.add_theme_color_override("font_color", color)


func _load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	level_index = clampi(int(cfg.get_value("game", "level", 0)), 0, LEVELS.LEVELS.size() - 1)
	unlocked = clampi(int(cfg.get_value("game", "unlocked", 1)), 1, LEVELS.LEVELS.size())
	coins = int(cfg.get_value("game", "coins", 0))
	diamonds = int(cfg.get_value("game", "diamonds", 0))


func _build_background() -> void:
	var selection := SKINS.load_selection()
	bg_rect = TextureRect.new()
	bg_rect.texture = SKINS.make_background(selection["bg"])
	bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg_rect)
	bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_bg_stretch(selection["bg"])

	# Затемнение, чтобы текст читался на фоне.
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.08, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _apply_bg_stretch(bg_id: String) -> void:
	if bg_rect == null:
		return
	bg_rect.stretch_mode = (
		TextureRect.STRETCH_SCALE
		if SKINS.is_gradient(bg_id)
		else TextureRect.STRETCH_KEEP_ASPECT_COVERED
	)


func _apply_skins() -> void:
	var selection := SKINS.load_selection()
	if bg_rect != null:
		bg_rect.texture = SKINS.make_background(selection["bg"])
		_apply_bg_stretch(selection["bg"])


func _build_ui() -> void:
	var center := CenterContainer.new()
	# Не перехватывать клики: иначе он закрывает кнопки «+» валюты сверху.
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(460.0, 0.0)
	box.add_theme_constant_override("separation", 18)
	center.add_child(box)

	var title := Label.new()
	title.text = "Собери слова"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color("eef2ff"))
	title.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.9))
	title.add_theme_constant_override("outline_size", 8)
	box.add_child(title)

	var subtitle := Label.new()
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 28)
	subtitle.add_theme_color_override("font_color", Color("aeb9d4"))
	subtitle.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.9))
	subtitle.add_theme_constant_override("outline_size", 5)
	box.add_child(subtitle)
	level_caption = subtitle

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 18.0)
	box.add_child(spacer)

	var continue_button := _make_button("Продолжить")
	continue_button.pressed.connect(_play_last_level)
	box.add_child(continue_button)

	var levels_button := _make_secondary_button("Выбрать уровень")
	levels_button.pressed.connect(_open_levels)
	box.add_child(levels_button)

	var collection_button := _make_secondary_button("Коллекция")
	collection_button.pressed.connect(_open_collection)
	box.add_child(collection_button)

	var settings_button := _make_secondary_button("Настройки")
	settings_button.pressed.connect(_open_settings)
	box.add_child(settings_button)

	var progress := Label.new()
	progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	progress.add_theme_font_size_override("font_size", 24)
	progress.add_theme_color_override("font_color", Color("8c98b5"))
	box.add_child(progress)
	progress_label = progress

	_refresh_labels()

	# Фокус для геймпада и клавиатуры.
	continue_button.grab_focus()


func _refresh_labels() -> void:
	if level_caption != null:
		level_caption.text = "Уровень %d из %d" % [level_index + 1, LEVELS.LEVELS.size()]
	if progress_label != null:
		progress_label.text = "Открыто %d из %d" % [unlocked, LEVELS.LEVELS.size()]
	if diamonds_label != null:
		diamonds_label.text = str(diamonds)
	if coins_label != null:
		coins_label.text = str(coins)


func _build_currency_bar() -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 14)
	bar.offset_left = 28.0
	bar.offset_top = 22.0
	bar.offset_right = 560.0
	bar.offset_bottom = 62.0
	add_child(bar)

	var diamond_icon := CURRENCY_ICON.new()
	diamond_icon.kind = "diamond"
	diamond_icon.texture = _load_icon("diamond")
	bar.add_child(diamond_icon)

	diamonds_label = _make_count_label(str(diamonds), Color("e8ddff"))
	bar.add_child(diamonds_label)

	var diamond_plus := _make_plus_button(_open_shop.bind("diamonds"))
	bar.add_child(diamond_plus)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(14.0, 0.0)
	bar.add_child(gap)

	var coin_icon := CURRENCY_ICON.new()
	coin_icon.kind = "coin"
	coin_icon.texture = _load_icon("coin")
	bar.add_child(coin_icon)

	coins_label = _make_count_label(str(coins), Color("ffd166"))
	bar.add_child(coins_label)

	var coin_plus := _make_plus_button(_open_shop.bind("coins"))
	bar.add_child(coin_plus)

	var energy_gap := Control.new()
	energy_gap.custom_minimum_size = Vector2(14.0, 0.0)
	bar.add_child(energy_gap)

	var energy_icon := CURRENCY_ICON.new()
	energy_icon.kind = "energy"
	energy_icon.texture = _load_icon("energy")
	bar.add_child(energy_icon)

	energy_label = _make_count_label("", Color("9fe8ff"))
	bar.add_child(energy_label)

	var energy_plus := _make_plus_button(_open_shop.bind("energy"))
	bar.add_child(energy_plus)

	energy_timer_label = Label.new()
	energy_timer_label.add_theme_font_size_override("font_size", 20)
	energy_timer_label.add_theme_color_override("font_color", Color("8c98b5"))
	energy_timer_label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.9))
	energy_timer_label.add_theme_constant_override("outline_size", 4)
	energy_timer_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	energy_timer_label.offset_left = 28.0
	energy_timer_label.offset_top = 68.0
	energy_timer_label.offset_right = 520.0
	energy_timer_label.offset_bottom = 96.0
	add_child(energy_timer_label)


func _make_plus_button(callback: Callable) -> Button:
	var button := Button.new()
	button.text = "+"
	button.tooltip_text = "Купить валюту"
	button.custom_minimum_size = Vector2(36.0, 36.0)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 26)
	button.add_theme_color_override("font_color", Color("bcd2ff"))
	button.add_theme_color_override("font_hover_color", Color("ffffff"))
	button.add_theme_color_override("font_pressed_color", Color("e8eeff"))
	button.add_theme_stylebox_override(
		"normal", _make_box(Color(0.05, 0.07, 0.12, 0.85), 16, Color(0.35, 0.45, 0.65, 0.9))
	)
	button.add_theme_stylebox_override(
		"hover", _make_box(Color(0.1, 0.14, 0.22, 0.95), 16, Color(0.5, 0.65, 0.9, 1.0))
	)
	button.add_theme_stylebox_override(
		"pressed", _make_box(Color(0.08, 0.11, 0.18, 0.95), 16, Color(0.5, 0.65, 0.9, 1.0))
	)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(callback)
	return button


func _open_shop(section := "coins") -> void:
	if shop_open:
		return
	shop_open = true
	var shop: Control = load("res://shop.tscn").instantiate()
	shop.initial_section = section
	shop.closed.connect(_on_shop_closed)
	shop.purchased.connect(_on_shop_purchased)
	add_child(shop)


func _on_shop_closed() -> void:
	shop_open = false


func _on_shop_purchased(_kind: String, _amount: int) -> void:
	_load_progress()
	_refresh_labels()


func _load_icon(icon_name: String) -> Texture2D:
	for ext in ["png", "webp", "jpg"]:
		var path := "res://assets/%s.%s" % [icon_name, ext]
		if ResourceLoader.exists(path):
			return load(path)
	return null


func _make_count_label(text_value: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", 26)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.9))
	label.add_theme_constant_override("outline_size", 5)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(24.0, 30.0)
	return label


func _open_settings() -> void:
	var settings: Control = load("res://settings.tscn").instantiate()
	settings.closed.connect(_on_settings_closed)
	add_child(settings)


func _build_wheel_button() -> void:
	var button := Button.new()
	button.tooltip_text = "Колесо фортуны"
	button.custom_minimum_size = Vector2(68.0, 68.0)
	button.anchor_left = 1.0
	button.anchor_right = 1.0
	button.offset_left = -92.0
	button.offset_right = -24.0
	button.offset_top = 74.0
	button.offset_bottom = 142.0
	button.add_theme_stylebox_override(
		"normal", _make_box(Color(0.05, 0.07, 0.12, 0.8), 34, Color(0.85, 0.65, 0.2, 0.9))
	)
	button.add_theme_stylebox_override(
		"hover", _make_box(Color(0.1, 0.14, 0.22, 0.95), 34, Color(1.0, 0.82, 0.35, 1.0))
	)
	button.add_theme_stylebox_override(
		"pressed", _make_box(Color(0.08, 0.11, 0.18, 0.95), 34, Color(1.0, 0.82, 0.35, 1.0))
	)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(_open_wheel)
	add_child(button)

	wheel_button_icon = PRIZE_ICON.new()
	wheel_button_icon.set("kind", "wheel")
	button.add_child(wheel_button_icon)
	wheel_button_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_refresh_wheel_badge()


func _refresh_wheel_badge() -> void:
	if wheel_button_icon == null:
		return
	var cfg := ConfigFile.new()
	var used_today := false
	if cfg.load(SAVE_PATH) == OK:
		used_today = str(cfg.get_value("game", "wheel_date", "")) == Time.get_date_string_from_system()
	wheel_button_icon.set("badge", not used_today)
	wheel_button_icon.queue_redraw()


func _open_collection() -> void:
	if has_node("Collection"):
		return
	var collection: Control = load("res://collection.tscn").instantiate()
	collection.changed.connect(_apply_skins)
	add_child(collection)


func _open_wheel() -> void:
	if has_node("Wheel"):
		return
	var wheel: Control = load("res://wheel.tscn").instantiate()
	wheel.prize_won.connect(_on_wheel_prize)
	wheel.closed.connect(_on_wheel_closed)
	add_child(wheel)


func _on_wheel_prize(_text: String) -> void:
	_load_progress()
	_refresh_labels()
	_refresh_energy()
	_refresh_wheel_badge()


func _on_wheel_closed() -> void:
	_load_progress()
	_refresh_labels()
	_refresh_energy()
	_refresh_wheel_badge()


func _on_settings_closed() -> void:
	_load_progress()
	_refresh_labels()
	_apply_skins()
	_refresh_wheel_badge()


func _make_button(text_value: String) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(460.0, 88.0)
	button.add_theme_font_size_override("font_size", 34)
	button.add_theme_color_override("font_color", Color("ffffff"))
	button.add_theme_color_override("font_hover_color", Color("ffffff"))
	button.add_theme_color_override("font_pressed_color", Color("e8eeff"))
	button.add_theme_stylebox_override("normal", _make_box(ACCENT, 20))
	button.add_theme_stylebox_override("hover", _make_box(ACCENT_HOVER, 20))
	button.add_theme_stylebox_override("pressed", _make_box(ACCENT_PRESSED, 20))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button


func _make_secondary_button(text_value: String) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(460.0, 76.0)
	button.add_theme_font_size_override("font_size", 28)
	button.add_theme_color_override("font_color", Color("e8eeff"))
	button.add_theme_color_override("font_hover_color", Color("ffffff"))
	button.add_theme_color_override("font_pressed_color", Color("e8eeff"))
	button.add_theme_stylebox_override(
		"normal", _make_box(Color(0.05, 0.07, 0.12, 0.85), 18, Color(0.35, 0.45, 0.65, 0.9))
	)
	button.add_theme_stylebox_override(
		"hover", _make_box(Color(0.1, 0.14, 0.22, 0.95), 18, Color(0.45, 0.6, 0.85, 1.0))
	)
	button.add_theme_stylebox_override(
		"pressed", _make_box(Color(0.08, 0.11, 0.18, 0.95), 18, Color(0.45, 0.6, 0.85, 1.0))
	)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button


func _make_box(bg: Color, radius: int, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.set_corner_radius_all(radius)
	if border.a > 0.0:
		box.border_color = border
		box.set_border_width_all(2)
	return box


func _play_last_level() -> void:
	if not Energy.can_play():
		_open_shop("energy")
		return
	GAME_SCRIPT.open_map_on_ready = false
	get_tree().change_scene_to_file(GAME_SCENE)


func _open_levels() -> void:
	GAME_SCRIPT.open_map_on_ready = true
	get_tree().change_scene_to_file(GAME_SCENE)
