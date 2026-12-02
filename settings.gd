extends Control
## Экран настроек: громкость музыки и звуков, вибрация, сброс прогресса.

signal closed

const SAVE_PATH := "user://progress.cfg"

const ACCENT := Color("396fd0")
const ACCENT_HOVER := Color("4a82ea")
const ACCENT_PRESSED := Color("2d5cb0")
const DANGER := Color("8f2b36")
const DANGER_HOVER := Color("a83a47")

const DEFAULT_MUSIC_VOLUME := 0.7
const DEFAULT_SFX_VOLUME := 0.85

var vibrate := true
var music_volume := DEFAULT_MUSIC_VOLUME
var sfx_volume := DEFAULT_SFX_VOLUME
var reset_armed := false
var show_reset := true

var vibrate_button: Button
var reset_button: Button
var status_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_load_settings()
	_build()


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	vibrate = bool(cfg.get_value("game", "vibrate", true))
	music_volume = clampf(
		float(cfg.get_value("audio", "music_volume", DEFAULT_MUSIC_VOLUME)), 0.0, 1.0
	)
	sfx_volume = clampf(
		float(cfg.get_value("audio", "sfx_volume", DEFAULT_SFX_VOLUME)), 0.0, 1.0
	)

	# Если автозагрузка звука уже загрузила настройки — берём значения оттуда.
	var audio_node := get_node_or_null("/root/Audio")
	if audio_node != null:
		music_volume = clampf(float(audio_node.music_volume), 0.0, 1.0)
		sfx_volume = clampf(float(audio_node.sfx_volume), 0.0, 1.0)


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.88)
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
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_bottom", 32)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(380.0, 0.0)
	box.add_theme_constant_override("separation", 18)
	margin.add_child(box)

	var title := Label.new()
	title.text = "Настройки"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 44)
	title.add_theme_color_override("font_color", Color("eef2ff"))
	box.add_child(title)

	_build_volume_row(box, "Музыка", music_volume, _on_music_volume_changed)
	_build_volume_row(box, "Звуки", sfx_volume, _on_sfx_volume_changed)

	vibrate_button = _make_button("", Color(0.05, 0.07, 0.12, 0.85), Color(0.35, 0.45, 0.65, 0.9))
	vibrate_button.pressed.connect(_toggle_vibrate)
	box.add_child(vibrate_button)

	reset_button = _make_button("Сбросить прогресс", DANGER, Color(0.85, 0.45, 0.5, 0.9))
	reset_button.add_theme_stylebox_override("hover", _flat_box(DANGER_HOVER, 18))
	reset_button.add_theme_stylebox_override("pressed", _flat_box(DANGER_HOVER, 18))
	reset_button.pressed.connect(_on_reset_pressed)
	if show_reset:
		box.add_child(reset_button)

	status_label = Label.new()
	status_label.text = "Настройки сохраняются автоматически"
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", 20)
	status_label.add_theme_color_override("font_color", Color("8c98b5"))
	box.add_child(status_label)

	var close := _make_button("Готово", ACCENT, Color.TRANSPARENT)
	close.pressed.connect(_close)
	box.add_child(close)
	close.grab_focus()

	_update_vibrate_text()


func _build_volume_row(
	box: VBoxContainer, caption: String, value: float, on_change: Callable
) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	box.add_child(head)

	var name_label := Label.new()
	name_label.text = caption
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override("font_size", 26)
	name_label.add_theme_color_override("font_color", Color("e8eeff"))
	head.add_child(name_label)

	var value_label := Label.new()
	value_label.text = "%d%%" % int(round(value * 100.0))
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.add_theme_font_size_override("font_size", 24)
	value_label.add_theme_color_override("font_color", Color("8c98b5"))
	head.add_child(value_label)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = value
	slider.custom_minimum_size = Vector2(0.0, 40.0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.add_theme_stylebox_override("slider", _make_slider_track(Color("1b2438")))
	slider.add_theme_stylebox_override("grabber_area", _make_slider_track(ACCENT))
	slider.add_theme_stylebox_override("grabber_area_highlight", _make_slider_track(ACCENT_HOVER))
	slider.value_changed.connect(
		func(new_value: float) -> void:
			value_label.text = "%d%%" % int(round(new_value * 100.0))
			on_change.call(new_value)
	)
	box.add_child(slider)


func _make_slider_track(color: Color) -> StyleBoxFlat:
	var track := StyleBoxFlat.new()
	track.bg_color = color
	track.set_corner_radius_all(7)
	track.content_margin_top = 7.0
	track.content_margin_bottom = 7.0
	return track


func _on_music_volume_changed(value: float) -> void:
	music_volume = value
	var audio_node := get_node_or_null("/root/Audio")
	if audio_node != null:
		audio_node.set_music_volume(value)
	else:
		_save_value("music_volume", value, "audio")


func _on_sfx_volume_changed(value: float) -> void:
	sfx_volume = value
	var audio_node := get_node_or_null("/root/Audio")
	if audio_node != null:
		audio_node.set_sfx_volume(value)
	else:
		_save_value("sfx_volume", value, "audio")


func _make_panel() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.078, 0.098, 0.157, 0.98)
	style.border_color = Color(0.231, 0.302, 0.443, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(26)
	return style


func _make_button(text_value: String, bg: Color, border: Color) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(380.0, 76.0)
	button.add_theme_font_size_override("font_size", 28)
	button.add_theme_color_override("font_color", Color("ffffff"))
	button.add_theme_color_override("font_hover_color", Color("ffffff"))
	button.add_theme_color_override("font_pressed_color", Color("e8eeff"))
	button.add_theme_stylebox_override("normal", _flat_box(bg, 18, border))
	button.add_theme_stylebox_override(
		"hover", _flat_box(bg.lightened(0.12), 18, border if border.a > 0.0 else Color.TRANSPARENT)
	)
	button.add_theme_stylebox_override(
		"pressed", _flat_box(bg.darkened(0.12), 18, border if border.a > 0.0 else Color.TRANSPARENT)
	)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button


func _flat_box(bg: Color, radius: int, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.set_corner_radius_all(radius)
	if border.a > 0.0:
		box.border_color = border
		box.set_border_width_all(2)
	return box


func _toggle_vibrate() -> void:
	vibrate = not vibrate
	_save_value("vibrate", vibrate)
	_update_vibrate_text()


func _update_vibrate_text() -> void:
	if vibrate_button != null:
		vibrate_button.text = "Вибрация: вкл" if vibrate else "Вибрация: выкл"


func _on_reset_pressed() -> void:
	if not reset_armed:
		reset_armed = true
		reset_button.text = "Точно сбросить? Нажмите ещё раз"
		status_label.text = "Будут стёрты уровни, монеты и алмазы"
		status_label.add_theme_color_override("font_color", Color("ffb3ba"))
		return

	reset_armed = false
	reset_button.text = "Сбросить прогресс"
	status_label.add_theme_color_override("font_color", Color("8c98b5"))
	_reset_progress()


func _reset_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("game", "level", 0)
	cfg.set_value("game", "unlocked", 1)
	cfg.set_value("game", "coins", 0)
	cfg.set_value("game", "diamonds", 0)
	cfg.set_value("game", "bonus_claimed", {})
	cfg.set_value("game", "cleared", {})
	cfg.set_value("game", "hints", 3)
	cfg.set_value("game", "bg_skin", "sakura")
	cfg.set_value("game", "letter_skin", "classic")
	if cfg.has_section_key("game", "wheel_date"):
		cfg.erase_section_key("game", "wheel_date")
	if cfg.has_section_key("game", "wheel_notice_date"):
		cfg.erase_section_key("game", "wheel_notice_date")
	if cfg.has_section_key("game", "font_skin"):
		cfg.erase_section_key("game", "font_skin")
	cfg.save(SAVE_PATH)
	Energy.reset()
	status_label.text = "Прогресс сброшен"


func _save_value(key: String, value: Variant, section := "game") -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value(section, key, value)
	cfg.save(SAVE_PATH)


func _close() -> void:
	closed.emit()
	queue_free()
