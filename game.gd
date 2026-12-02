extends Node2D
## Игра «Собери слова»: кроссворд из пересекающихся слов,
## кружки с буквами и протяжка пальцем.

const LEVELS := preload("res://levels.gd")
const CURRENCY_ICON := preload("res://currency_icon.gd")
const HINTS := preload("res://hint_costs.gd")
const SKINS := preload("res://skins.gd")

## Ставится из главного меню, чтобы сразу открыть карту уровней.
static var open_map_on_ready := false

const BG_COLOR := Color("0a0e18")
var skin_cell_bg := Color("151b29")
var skin_cell_edge := Color("2c3750")
var skin_cell_text := Color("eef2ff")
var skin_circle_bg := Color("1b2438")
var skin_circle_edge := Color("31405e")
var skin_circle_text := Color("f2f5ff")
var skin_accent := Color("4d8dff")
var skin_solved_bg := Color("1d2942")
var skin_solved_edge := Color("3f5f9e")
const ERROR_COLOR := Color("ff5a6a")
const GRID_TOP := 130.0
const GRID_HEIGHT := 530.0
const SAVE_PATH := "user://progress.cfg"
const REWARD_NEW := 10
const REWARD_REPLAY := 3
const START_HINTS := 3
const MAX_MISTAKES := 3
const CONTINUE_COST := 10

var level_index := 0
var unlocked := 1
var letters: Array = []
var slots: Array = []
var grid_cells := {}
var filled := {}

var bg_texture: Texture2D
var bg_is_gradient := false
var fallback_bg: GradientTexture2D
var top_fade: GradientTexture2D
var map_open := false
var shop_open := false
var level_paid := false
var map_root: Control
var map_grid: GridContainer
var menu_button: Button

var cell_size := 56.0
var grid_origin := Vector2.ZERO
var cell_tl := {}

var circle_centers: Array = []
var circle_radius := 46.0

var selected: Array = []
var dragging := false
var drag_touch := -1
var drag_pos := Vector2.ZERO
var last_drag_pos := Vector2.ZERO
var error_flash := 0.0
var mistakes := 0
var prev_energy := -1
var transitioning := false

# Анимации: буквы летят из кружков в ячейки, ячейка «ждёт» свою букву.
var flyers: Array = []
var cell_hold := {}

# Бонусные слова и валюты.
var coins := 0
var diamonds := 0
var hints := START_HINTS
var vibrate := true
var bonus_data := {}
var bonus_found := {}
var bonus_claimed := {}
var cleared := {}
var diamonds_label: Label
var hint_button: Button
var hint_icon: Control
var hint_panel
var hint_panel_open := false
var hint_pulse := {}

var fade_rect: ColorRect
var toast: Label
var coins_label: Label
var energy_label: Label
var map_status: Label
var mistakes_icon: Control
var fail_panel: Control
var fail_sub: Label
var fail_continue_button: Button
var fail_continue_text: Label
var fail_continue_icon: Control
var chest_holder: Control
var chest_button: Button
var chest_icon: Control
var chest_hint: Label
var double_button: Button
var win_menu_button: Button
var pending_reward := 0
var reward_opened := false
var reward_doubled := false
var ad_open := false
var game_menu: Control
var game_menu_sub: Label
var game_menu_open := false
var win_reward_label: Label

var font: Font
var cell_style: StyleBoxFlat
var solved_style: StyleBoxFlat

@onready var level_label: Label = $HUD/LevelLabel
@onready var win_panel: Control = $HUD/Win
@onready var win_sub: Label = $HUD/Win/Center/Panel/Margin/Box/Sub
@onready var next_button: Button = $HUD/Win/Center/Panel/Margin/Box/Next


func _ready() -> void:
	var start_map := open_map_on_ready
	open_map_on_ready = false

	# Энергия тратится на запуск уровня. При заходе через карту —
	# заплатим, когда игрок выберет уровень или закроет карту.
	if not start_map:
		if not Energy.spend(1):
			call_deferred("_go_to_menu_for_energy")
			return
		level_paid = true

	font = ThemeDB.fallback_font

	var selection := SKINS.load_selection()
	var skin := SKINS.letter_skin(selection["letters"])
	skin_cell_bg = Color(skin["cell_bg"])
	skin_cell_edge = Color(skin["cell_edge"])
	skin_cell_text = Color(skin["cell_text"])
	skin_circle_bg = Color(skin["circle_bg"])
	skin_circle_edge = Color(skin["circle_edge"])
	skin_circle_text = Color(skin["circle_text"])
	skin_accent = Color(skin["accent"])
	skin_solved_bg = Color(skin["solved_bg"])
	skin_solved_edge = Color(skin["solved_edge"])

	cell_style = StyleBoxFlat.new()
	cell_style.bg_color = skin_cell_bg
	cell_style.border_color = skin_cell_edge
	cell_style.set_border_width_all(2)
	cell_style.set_corner_radius_all(10)

	solved_style = StyleBoxFlat.new()
	solved_style.bg_color = skin_solved_bg
	solved_style.border_color = skin_solved_edge
	solved_style.set_border_width_all(2)
	solved_style.set_corner_radius_all(10)

	# Обводка, чтобы подпись читалась на фотографии.
	level_label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.9))
	level_label.add_theme_constant_override("outline_size", 6)

	_style_next_button()
	next_button.pressed.connect(_on_next_pressed)

	if ResourceLoader.exists("res://bonus_words.gd"):
		bonus_data = load("res://bonus_words.gd").BONUS

	_load_progress()

	# Для отладки: godot --path . -- --level=40
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--level="):
			level_index = int(arg.split("=")[1]) - 1

	load_level(level_index)

	_load_background()
	_build_menu_button()
	_build_map()
	_build_fade()
	_build_currency_bar()
	_build_hint_button()
	_build_toast()
	_build_win_menu_button()
	_build_win_reward_label()
	_build_win_chest()
	_build_double_button()
	_build_mistakes_icon()
	_build_fail_panel()
	_build_game_menu()

	Energy.changed.connect(_refresh_energy_label)
	_refresh_energy_label()
	prev_energy = Energy.energy

	if start_map:
		_open_map()


func _go_to_menu_for_energy() -> void:
	get_tree().change_scene_to_file("res://menu.tscn")


func _load_background() -> void:
	var selection := SKINS.load_selection()
	bg_is_gradient = SKINS.is_gradient(selection["bg"])
	bg_texture = SKINS.make_background(selection["bg"])


func _style_next_button() -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("396fd0")
	normal.set_corner_radius_all(18)

	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color("4a82ea")

	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Color("2d5cb0")

	next_button.add_theme_stylebox_override("normal", normal)
	next_button.add_theme_stylebox_override("hover", hover)
	next_button.add_theme_stylebox_override("pressed", pressed)
	next_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	next_button.add_theme_color_override("font_color", Color("ffffff"))
	next_button.add_theme_color_override("font_hover_color", Color("ffffff"))
	next_button.add_theme_color_override("font_pressed_color", Color("e8eeff"))


func _build_win_menu_button() -> void:
	var box: VBoxContainer = $HUD/Win/Center/Panel/Margin/Box
	var button := Button.new()
	button.text = "В меню"
	button.custom_minimum_size = Vector2(300.0, 64.0)
	button.add_theme_font_size_override("font_size", 26)
	button.add_theme_color_override("font_color", Color("e8eeff"))
	button.add_theme_color_override("font_hover_color", Color("ffffff"))
	button.add_theme_stylebox_override(
		"normal", _make_box(Color(0.05, 0.07, 0.12, 0.85), Color(0.35, 0.45, 0.65, 0.9))
	)
	button.add_theme_stylebox_override(
		"hover", _make_box(Color(0.1, 0.14, 0.22, 0.95), Color(0.45, 0.6, 0.85, 1.0))
	)
	button.add_theme_stylebox_override(
		"pressed", _make_box(Color(0.08, 0.11, 0.18, 0.95), Color(0.45, 0.6, 0.85, 1.0))
	)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(_go_to_main_menu)
	box.add_child(button)
	win_menu_button = button


func _go_to_main_menu() -> void:
	get_tree().change_scene_to_file("res://menu.tscn")


func _build_win_reward_label() -> void:
	var box: VBoxContainer = $HUD/Win/Center/Panel/Margin/Box
	win_reward_label = Label.new()
	win_reward_label.visible = false
	win_reward_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_reward_label.add_theme_font_size_override("font_size", 34)
	win_reward_label.add_theme_color_override("font_color", Color("ffd166"))
	win_reward_label.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.0, 0.85))
	win_reward_label.add_theme_constant_override("outline_size", 6)
	box.add_child(win_reward_label)
	# Сразу под подписью «Уровень N пройден».
	box.move_child(win_reward_label, 2)


func _build_win_chest() -> void:
	var box: VBoxContainer = $HUD/Win/Center/Panel/Margin/Box
	chest_holder = Control.new()
	chest_holder.custom_minimum_size = Vector2(0.0, 150.0)
	chest_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(chest_holder)
	box.move_child(chest_holder, 2)

	chest_button = Button.new()
	chest_button.text = ""
	chest_button.custom_minimum_size = Vector2(140.0, 110.0)
	chest_button.anchor_left = 0.5
	chest_button.anchor_right = 0.5
	chest_button.anchor_top = 0.0
	chest_button.anchor_bottom = 0.0
	chest_button.offset_left = -70.0
	chest_button.offset_right = 70.0
	chest_button.offset_top = 0.0
	chest_button.offset_bottom = 110.0
	chest_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	chest_button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	chest_button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	chest_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	chest_button.pressed.connect(_on_chest_pressed)
	chest_holder.add_child(chest_button)

	chest_icon = ChestIcon.new()
	chest_button.add_child(chest_icon)
	chest_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	chest_hint = Label.new()
	chest_hint.text = "Нажмите, чтобы открыть"
	chest_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chest_hint.add_theme_font_size_override("font_size", 20)
	chest_hint.add_theme_color_override("font_color", Color("ffd166"))
	chest_hint.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.0, 0.85))
	chest_hint.add_theme_constant_override("outline_size", 5)
	chest_hint.anchor_left = 0.0
	chest_hint.anchor_right = 1.0
	chest_hint.offset_left = 0.0
	chest_hint.offset_top = 112.0
	chest_hint.offset_right = 0.0
	chest_hint.offset_bottom = 140.0
	chest_holder.add_child(chest_hint)


func _build_double_button() -> void:
	var box: VBoxContainer = $HUD/Win/Center/Panel/Margin/Box
	double_button = Button.new()
	double_button.text = "Удвоить за рекламу ×2"
	double_button.visible = false
	double_button.custom_minimum_size = Vector2(300.0, 64.0)
	double_button.add_theme_font_size_override("font_size", 24)
	double_button.add_theme_color_override("font_color", Color("ffffff"))
	double_button.add_theme_color_override("font_hover_color", Color("ffffff"))
	double_button.add_theme_color_override("font_pressed_color", Color("fff4d6"))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("8a5f14")
	normal.set_corner_radius_all(16)
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color("a3741d")
	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Color("6e4a0e")
	double_button.add_theme_stylebox_override("normal", normal)
	double_button.add_theme_stylebox_override("hover", hover)
	double_button.add_theme_stylebox_override("pressed", pressed)
	double_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	double_button.pressed.connect(_on_double_pressed)
	box.add_child(double_button)
	box.move_child(double_button, 4)


func _build_mistakes_icon() -> void:
	mistakes_icon = MistakeHearts.new()
	$HUD.add_child(mistakes_icon)
	mistakes_icon.anchor_left = 1.0
	mistakes_icon.anchor_right = 1.0
	mistakes_icon.offset_left = -140.0
	mistakes_icon.offset_right = -24.0
	mistakes_icon.offset_top = 72.0
	mistakes_icon.offset_bottom = 102.0
	mistakes_icon.used = mistakes


func _update_mistakes_icon() -> void:
	if mistakes_icon == null:
		return
	mistakes_icon.used = mistakes
	mistakes_icon.queue_redraw()


func _register_mistake() -> void:
	if mistakes >= MAX_MISTAKES:
		return
	mistakes += 1
	_update_mistakes_icon()
	if mistakes < MAX_MISTAKES:
		return

	var failed_index := level_index
	await get_tree().create_timer(0.45).timeout
	if level_index != failed_index or _is_solved() or win_panel.visible or map_open or shop_open:
		return
	_show_fail_panel()


func _show_fail_panel() -> void:
	if fail_panel == null or fail_panel.visible or _is_solved():
		return
	fail_sub.text = "Ошибок: %d из %d" % [MAX_MISTAKES, MAX_MISTAKES]
	if fail_continue_button != null:
		var can_continue := diamonds >= CONTINUE_COST
		fail_continue_button.disabled = not can_continue
		fail_continue_button.tooltip_text = (
			"Нужно %d алмазов" % CONTINUE_COST if not can_continue else ""
		)
		var tint := Color(1, 1, 1, 1) if can_continue else Color(0.6, 0.6, 0.65, 1)
		if fail_continue_text != null:
			fail_continue_text.modulate = tint
		if fail_continue_icon != null:
			fail_continue_icon.modulate = tint
	fail_panel.visible = true
	fail_panel.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(fail_panel, "modulate:a", 1.0, 0.25)
	Audio.play_sfx("error")
	_vibrate(120)


func _on_continue_pressed() -> void:
	if diamonds < CONTINUE_COST:
		fail_sub.text = "Не хватает алмазов: нужно %d" % CONTINUE_COST
		_vibrate(40)
		return

	diamonds -= CONTINUE_COST
	mistakes = MAX_MISTAKES - 1
	_update_diamonds_label()
	_update_mistakes_icon()
	_save_progress_keep_entry()

	fail_panel.visible = false
	_show_toast("Продолжаем — осталось 1 сердце")
	Audio.play_sfx("coin")
	_vibrate(40)


func _build_fail_panel() -> void:
	fail_panel = Control.new()
	fail_panel.visible = false
	$HUD.add_child(fail_panel)
	fail_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	fail_panel.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	fail_panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.078, 0.098, 0.157, 0.98)
	panel_style.border_color = Color(0.231, 0.302, 0.443, 1.0)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(26)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_bottom", 32)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	margin.add_child(box)

	var title := Label.new()
	title.text = "Попытки закончились"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color("eef2ff"))
	box.add_child(title)

	fail_sub = Label.new()
	fail_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fail_sub.add_theme_font_size_override("font_size", 24)
	fail_sub.add_theme_color_override("font_color", Color("aeb9d4"))
	box.add_child(fail_sub)

	fail_continue_button = Button.new()
	fail_continue_button.custom_minimum_size = Vector2(300.0, 72.0)
	fail_continue_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var diamond_normal := StyleBoxFlat.new()
	diamond_normal.bg_color = Color("5b2b9e")
	diamond_normal.set_corner_radius_all(18)
	var diamond_hover: StyleBoxFlat = diamond_normal.duplicate()
	diamond_hover.bg_color = Color("7138bd")
	var diamond_pressed: StyleBoxFlat = diamond_normal.duplicate()
	diamond_pressed.bg_color = Color("47207c")
	var diamond_disabled: StyleBoxFlat = diamond_normal.duplicate()
	diamond_disabled.bg_color = Color(0.18, 0.15, 0.24, 0.9)
	fail_continue_button.add_theme_stylebox_override("normal", diamond_normal)
	fail_continue_button.add_theme_stylebox_override("hover", diamond_hover)
	fail_continue_button.add_theme_stylebox_override("pressed", diamond_pressed)
	fail_continue_button.add_theme_stylebox_override("disabled", diamond_disabled)

	var continue_center := CenterContainer.new()
	continue_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fail_continue_button.add_child(continue_center)
	continue_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var continue_row := HBoxContainer.new()
	continue_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	continue_row.add_theme_constant_override("separation", 8)
	continue_center.add_child(continue_row)

	fail_continue_text = Label.new()
	fail_continue_text.text = "Продолжить · %d" % CONTINUE_COST
	fail_continue_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fail_continue_text.add_theme_font_size_override("font_size", 26)
	fail_continue_text.add_theme_color_override("font_color", Color("ffffff"))
	continue_row.add_child(fail_continue_text)

	fail_continue_icon = CURRENCY_ICON.new()
	fail_continue_icon.kind = "diamond"
	fail_continue_icon.texture = _load_icon("diamond")
	continue_row.add_child(fail_continue_icon)
	fail_continue_icon.custom_minimum_size = Vector2(26.0, 26.0)

	fail_continue_button.pressed.connect(_on_continue_pressed)
	box.add_child(fail_continue_button)

	var restart := Button.new()
	restart.text = "Заново"
	restart.custom_minimum_size = Vector2(300.0, 76.0)
	restart.add_theme_font_size_override("font_size", 30)
	restart.add_theme_color_override("font_color", Color("ffffff"))
	restart.add_theme_color_override("font_hover_color", Color("ffffff"))
	restart.add_theme_color_override("font_pressed_color", Color("e8eeff"))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("396fd0")
	normal.set_corner_radius_all(18)
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color("4a82ea")
	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Color("2d5cb0")
	restart.add_theme_stylebox_override("normal", normal)
	restart.add_theme_stylebox_override("hover", hover)
	restart.add_theme_stylebox_override("pressed", pressed)
	restart.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	restart.pressed.connect(_on_restart_pressed)
	box.add_child(restart)

	var menu := Button.new()
	menu.text = "В меню"
	menu.custom_minimum_size = Vector2(300.0, 64.0)
	menu.add_theme_font_size_override("font_size", 26)
	menu.add_theme_color_override("font_color", Color("e8eeff"))
	menu.add_theme_color_override("font_hover_color", Color("ffffff"))
	menu.add_theme_stylebox_override(
		"normal", _make_box(Color(0.05, 0.07, 0.12, 0.85), Color(0.35, 0.45, 0.65, 0.9))
	)
	menu.add_theme_stylebox_override(
		"hover", _make_box(Color(0.1, 0.14, 0.22, 0.95), Color(0.45, 0.6, 0.85, 1.0))
	)
	menu.add_theme_stylebox_override(
		"pressed", _make_box(Color(0.08, 0.11, 0.18, 0.95), Color(0.45, 0.6, 0.85, 1.0))
	)
	menu.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	menu.pressed.connect(_go_to_main_menu)
	box.add_child(menu)


func _on_restart_pressed() -> void:
	if not Energy.spend(1):
		fail_sub.text = "Нет энергии — %s" % Energy.wait_text()
		_vibrate(40)
		return
	level_paid = true
	fail_panel.visible = false
	load_level(level_index)


func _build_game_menu() -> void:
	game_menu = Control.new()
	game_menu.visible = false
	$HUD.add_child(game_menu)
	game_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.08, 0.86)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	game_menu.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	game_menu.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.078, 0.098, 0.157, 0.98)
	panel_style.border_color = Color(0.231, 0.302, 0.443, 1.0)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(26)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_bottom", 30)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(360.0, 0.0)
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)

	var title := Label.new()
	title.text = "Меню"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color("eef2ff"))
	box.add_child(title)

	game_menu_sub = Label.new()
	game_menu_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_menu_sub.add_theme_font_size_override("font_size", 22)
	game_menu_sub.add_theme_color_override("font_color", Color("aeb9d4"))
	box.add_child(game_menu_sub)

	var resume := _make_game_menu_button("Продолжить", true)
	resume.pressed.connect(_close_game_menu)
	box.add_child(resume)

	var levels := _make_game_menu_button("Выбрать уровень", false)
	levels.pressed.connect(_on_menu_levels)
	box.add_child(levels)

	var sound := _make_game_menu_button("Звук", false)
	sound.pressed.connect(_on_menu_sound)
	box.add_child(sound)

	var restart := _make_game_menu_button("Начать заново", false)
	restart.pressed.connect(_on_menu_restart)
	box.add_child(restart)

	var main_menu := _make_game_menu_button("В главное меню", false)
	main_menu.pressed.connect(_go_to_main_menu)
	box.add_child(main_menu)


func _make_game_menu_button(text_value: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(360.0, 62.0)
	button.add_theme_font_size_override("font_size", 26)
	button.add_theme_color_override("font_color", Color("ffffff"))
	button.add_theme_color_override("font_hover_color", Color("ffffff"))
	button.add_theme_color_override("font_pressed_color", Color("e8eeff"))
	if primary:
		button.add_theme_stylebox_override("normal", _make_box(Color("396fd0"), Color("6fa1ff")))
		button.add_theme_stylebox_override("hover", _make_box(Color("4a82ea"), Color("8ab4ff")))
		button.add_theme_stylebox_override("pressed", _make_box(Color("2d5cb0"), Color("8ab4ff")))
	else:
		button.add_theme_stylebox_override(
			"normal", _make_box(Color(0.05, 0.07, 0.12, 0.85), Color(0.35, 0.45, 0.65, 0.9))
		)
		button.add_theme_stylebox_override(
			"hover", _make_box(Color(0.1, 0.14, 0.22, 0.95), Color(0.5, 0.65, 0.9, 1.0))
		)
		button.add_theme_stylebox_override(
			"pressed", _make_box(Color(0.08, 0.11, 0.18, 0.95), Color(0.5, 0.65, 0.9, 1.0))
		)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button


func _open_game_menu() -> void:
	if game_menu_open or win_panel.visible or fail_panel.visible or ad_open:
		return
	game_menu_sub.text = "Уровень %d из %d" % [level_index + 1, LEVELS.LEVELS.size()]
	game_menu.visible = true
	game_menu_open = true
	Audio.play_sfx("pick")


func _close_game_menu() -> void:
	game_menu_open = false
	game_menu.visible = false


func _on_menu_levels() -> void:
	_close_game_menu()
	_open_map()


func _on_menu_sound() -> void:
	_close_game_menu()
	var settings: Control = load("res://settings.tscn").instantiate()
	settings.show_reset = false
	settings.closed.connect(_on_sound_settings_closed)
	$HUD.add_child(settings)


func _on_sound_settings_closed() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		vibrate = bool(cfg.get_value("game", "vibrate", true))


func _on_menu_restart() -> void:
	_close_game_menu()
	load_level(level_index)


class ChestIcon extends Control:
	var opened := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var wood := Color("8a5a2b")
		var dark := Color("4e3115")
		var gold := Color("ffd166")

		var body := Rect2(w * 0.12, h * 0.40, w * 0.76, h * 0.46)
		draw_rect(body, wood)
		draw_rect(body, dark, false, 2.0)
		draw_rect(Rect2(w * 0.46, h * 0.40, w * 0.08, h * 0.46), gold)
		draw_rect(Rect2(w * 0.16, h * 0.86, w * 0.10, h * 0.05), dark)
		draw_rect(Rect2(w * 0.74, h * 0.86, w * 0.10, h * 0.05), dark)

		if opened:
			draw_circle(Vector2(w * 0.5, h * 0.40), w * 0.22, Color(1.0, 0.85, 0.3, 0.35))
			draw_circle(Vector2(w * 0.42, h * 0.43), w * 0.06, gold)
			draw_circle(Vector2(w * 0.55, h * 0.42), w * 0.055, Color("ffe08a"))
			draw_circle(Vector2(w * 0.49, h * 0.46), w * 0.05, Color("fff0b0"))
			draw_rect(Rect2(w * 0.10, h * 0.06, w * 0.80, h * 0.16), wood)
			draw_rect(Rect2(w * 0.10, h * 0.06, w * 0.80, h * 0.16), dark, false, 2.0)
			draw_rect(Rect2(w * 0.46, h * 0.06, w * 0.08, h * 0.16), gold)
		else:
			draw_rect(Rect2(w * 0.10, h * 0.24, w * 0.80, h * 0.20), wood)
			draw_rect(Rect2(w * 0.10, h * 0.24, w * 0.80, h * 0.20), dark, false, 2.0)
			draw_rect(Rect2(w * 0.46, h * 0.24, w * 0.08, h * 0.20), gold)
			draw_rect(Rect2(w * 0.43, h * 0.42, w * 0.14, h * 0.16), Color("d9a53a"))
			draw_circle(Vector2(w * 0.5, h * 0.49), w * 0.022, Color("6b430f"))


class MistakeHearts extends Control:
	var total := 3
	var used := 0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(total * 32.0, 30.0)

	func _draw() -> void:
		for i in total:
			var filled := i < total - used
			var color := Color("ff5a6a") if filled else Color(0.35, 0.38, 0.48, 0.55)
			var cx := 16.0 + i * 32.0
			var cy := 15.0
			var s := 22.0
			draw_circle(Vector2(cx - s * 0.18, cy - s * 0.1), s * 0.25, color)
			draw_circle(Vector2(cx + s * 0.18, cy - s * 0.1), s * 0.25, color)
			draw_colored_polygon(
				PackedVector2Array([
					Vector2(cx - s * 0.43, cy - s * 0.02),
					Vector2(cx + s * 0.43, cy - s * 0.02),
					Vector2(cx, cy + s * 0.46),
				]),
				color
			)


func load_level(index: int) -> void:
	level_index = clampi(index, 0, LEVELS.LEVELS.size() - 1)
	var data: Dictionary = LEVELS.LEVELS[level_index]

	letters = data["letters"]
	slots.clear()
	grid_cells.clear()
	filled.clear()

	for w in data["words"]:
		var word: String = w["w"]
		var r: int = w["r"]
		var c: int = w["c"]
		var d: int = w["d"]
		var cell_list: Array = []
		for i in word.length():
			var cell := Vector2i(r + (i if d == 1 else 0), c + (i if d == 0 else 0))
			cell_list.append(cell)
			grid_cells[cell] = true
		slots.append({"word": word, "cells": cell_list, "filled": false})

	_layout_grid()
	_layout_circles()

	selected.clear()
	dragging = false
	error_flash = 0.0
	flyers.clear()
	cell_hold.clear()
	hint_pulse.clear()
	bonus_found.clear()
	mistakes = 0
	_update_mistakes_icon()
	if fail_panel != null:
		fail_panel.visible = false
	if menu_button != null:
		menu_button.visible = true
	win_panel.visible = false
	level_label.text = "Уровень %d из %d" % [level_index + 1, LEVELS.LEVELS.size()]
	queue_redraw()


func _layout_grid() -> void:
	var max_r := 0
	var max_c := 0
	for cell in grid_cells:
		max_r = maxi(max_r, cell.x)
		max_c = maxi(max_c, cell.y)

	var rows := max_r + 1
	var cols := max_c + 1

	# Ширина считается от вьюпорта, чтобы сетка не «съезжала» на планшетах.
	var area := Rect2(28.0, GRID_TOP, get_viewport_rect().size.x - 56.0, GRID_HEIGHT)
	cell_size = clampf(
		minf(area.size.x / float(cols), area.size.y / float(rows)),
		24.0, 110.0
	)

	cell_tl.clear()
	for cell in grid_cells:
		cell_tl[cell] = Vector2(cell.y, cell.x) * cell_size

	var grid_size := Vector2(cols, rows) * cell_size
	grid_origin = area.position + (area.size - grid_size) * 0.5


func _layout_circles() -> void:
	circle_centers.clear()
	var n := letters.size()
	if n == 0:
		return

	var view := get_viewport_rect().size
	var wheel := 116.0 if n <= 4 else 126.0
	var center := Vector2(view.x * 0.5, view.y - 360.0)
	for i in n:
		var angle := -PI * 0.5 + TAU * float(i) / float(n)
		circle_centers.append(center + Vector2(cos(angle), sin(angle)) * wheel)


func _draw() -> void:
	var view := get_viewport_rect().size

	if bg_texture != null:
		if bg_is_gradient:
			draw_texture_rect(bg_texture, Rect2(Vector2.ZERO, view), false)
		else:
			# Фото заполняет экран с сохранением пропорций (обрезка по краям).
			var tex_size := bg_texture.get_size()
			var scale := maxf(view.x / tex_size.x, view.y / tex_size.y)
			var draw_size := tex_size * scale
			draw_texture_rect(bg_texture, Rect2((view - draw_size) * 0.5, draw_size), false)
		draw_rect(Rect2(Vector2.ZERO, view), Color(0.03, 0.04, 0.08, 0.4))

		# Затемнение сверху, чтобы «Уровень» и «Меню» читались на любой картинке.
		if top_fade == null:
			var fade := Gradient.new()
			fade.set_color(0, Color(0.0, 0.0, 0.0, 0.55))
			fade.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
			top_fade = GradientTexture2D.new()
			top_fade.gradient = fade
			top_fade.fill_from = Vector2(0.0, 0.0)
			top_fade.fill_to = Vector2(0.0, 1.0)
			top_fade.width = 8
			top_fade.height = 128
		draw_texture_rect(top_fade, Rect2(0.0, 0.0, view.x, 170.0), false)
	else:
		if fallback_bg == null:
			var gradient := Gradient.new()
			gradient.set_color(0, BG_COLOR)
			gradient.set_color(1, Color("182036"))
			fallback_bg = GradientTexture2D.new()
			fallback_bg.gradient = gradient
			fallback_bg.fill_from = Vector2(0.0, 0.0)
			fallback_bg.fill_to = Vector2(0.0, 1.0)
			fallback_bg.width = 8
			fallback_bg.height = 512
		draw_texture_rect(fallback_bg, Rect2(Vector2.ZERO, view), false)

	# Сетка кроссворда.
	for cell in grid_cells:
		var rect := Rect2(grid_origin + cell_tl[cell], Vector2(cell_size, cell_size))
		var solved: bool = filled.has(cell)
		draw_style_box(solved_style if solved else cell_style, rect)
		if solved and not cell_hold.has(cell):
			var letter: String = filled[cell]
			var fs := cell_size * 0.56
			var pos := Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5 + fs * 0.36)
			draw_string(font, pos, letter, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, int(fs), skin_cell_text)

	# Линия, которую ведёт палец.
	if dragging and not selected.is_empty():
		var pts := PackedVector2Array()
		for i in selected:
			pts.append(circle_centers[i])
		pts.append(drag_pos)
		if pts.size() >= 2:
			var color := ERROR_COLOR if error_flash > 0.0 else skin_accent
			draw_polyline(pts, color, 8.0, true)

	# Кружки с буквами.
	for i in circle_centers.size():
		var center: Vector2 = circle_centers[i]
		var is_selected: bool = selected.has(i)
		draw_circle(center, circle_radius, skin_accent if is_selected else skin_circle_bg)
		draw_arc(center, circle_radius, 0.0, TAU, 48, skin_accent if is_selected else skin_circle_edge, 3.0, true)

		var fs := 38
		draw_string(
			font,
			Vector2(center.x - circle_radius, center.y + fs * 0.36),
			letters[i],
			HORIZONTAL_ALIGNMENT_CENTER,
			circle_radius * 2.0,
			fs,
			skin_circle_text
		)

	# Летящие в ячейки буквы.
	for flyer in flyers:
		if flyer["delay"] > 0.0 or flyer["time"] >= 1.0:
			continue
		var t: float = flyer["time"]
		var ease_t := 1.0 - pow(1.0 - t, 3.0)
		var start: Vector2 = flyer["from"]
		var finish: Vector2 = flyer["to"]
		var pos := start.lerp(finish, ease_t)
		var fs := int(38.0 + 16.0 * ease_t)
		draw_string(
			font,
			Vector2(pos.x - 45.0, pos.y + fs * 0.36),
			flyer["letter"],
			HORIZONTAL_ALIGNMENT_CENTER,
			90.0,
			fs,
			skin_cell_text
		)

	# Вспышка вокруг ячейки, открытой подсказкой.
	for cell in hint_pulse:
		var pulse_t: float = hint_pulse[cell]
		var pulse_rect := Rect2(grid_origin + cell_tl[cell], Vector2(cell_size, cell_size))
		var grow := (1.0 - pulse_t) * 16.0
		draw_rect(pulse_rect.grow(grow), Color(1.0, 0.82, 0.3, pulse_t), false, 3.0)

	# Что игрок уже набрал.
	if dragging and not selected.is_empty():
		var typed := ""
		for i in selected:
			typed += letters[i]
		draw_string(
			font,
			Vector2(0.0, view.y - 86.0),
			typed,
			HORIZONTAL_ALIGNMENT_CENTER,
			view.x,
			38,
			skin_cell_text
		)


func _process(delta: float) -> void:
	var animating := false

	if error_flash > 0.0:
		error_flash -= delta
		# Не стираем новую протяжку, если игрок уже начал вести заново.
		if error_flash <= 0.0 and not dragging:
			selected.clear()
		animating = true

	if not flyers.is_empty():
		var alive: Array = []
		for flyer in flyers:
			if flyer["delay"] > 0.0:
				flyer["delay"] -= delta
				alive.append(flyer)
				animating = true
				continue
			flyer["time"] += delta / 0.30
			if flyer["time"] < 1.0:
				alive.append(flyer)
				animating = true
		flyers = alive

	if not cell_hold.is_empty():
		var landed: Array = []
		for cell in cell_hold.keys():
			cell_hold[cell] -= delta
			if cell_hold[cell] <= 0.0:
				landed.append(cell)
		for cell in landed:
			cell_hold.erase(cell)
		animating = true

	if not hint_pulse.is_empty():
		var faded: Array = []
		for cell in hint_pulse.keys():
			hint_pulse[cell] -= delta / 0.6
			if hint_pulse[cell] <= 0.0:
				faded.append(cell)
		for cell in faded:
			hint_pulse.erase(cell)
		animating = true

	if animating:
		queue_redraw()

	var current_energy := Energy.energy
	if (
		prev_energy >= 0
		and prev_energy < Energy.MAX_ENERGY
		and current_energy >= Energy.MAX_ENERGY
	):
		_show_toast("Энергия полностью восстановлена")
	prev_energy = current_energy


func _unhandled_input(event: InputEvent) -> void:
	if win_panel.visible or fail_panel.visible or game_menu_open or ad_open or map_open or shop_open or hint_panel_open:
		return

	if event is InputEventScreenTouch:
		if event.pressed:
			if dragging:
				return
			var idx := _circle_at(event.position)
			if idx >= 0:
				dragging = true
				drag_touch = event.index
				selected = [idx]
				drag_pos = event.position
				last_drag_pos = event.position
				Audio.play_sfx("pick")
				_vibrate(10)
				queue_redraw()
		elif dragging and event.index == drag_touch:
			dragging = false
			drag_touch = -1
			_finish_selection()
	elif event is InputEventScreenDrag and dragging:
		# Второй палец не должен ломать текущую протяжку.
		if event.index != drag_touch:
			return
		drag_pos = event.position
		# Ведём отрезок от прошлой точки: при быстром движении палец
		# перескакивает кружки, и без этого буквы терялись.
		_add_circles_along(last_drag_pos, event.position)
		last_drag_pos = event.position
		queue_redraw()


func _add_circles_along(from: Vector2, to: Vector2) -> void:
	var seg := to - from
	var seg_len_sq := seg.length_squared()
	var hits: Array = []

	for i in circle_centers.size():
		if selected.has(i):
			continue
		var center: Vector2 = circle_centers[i]
		var t := 0.0
		if seg_len_sq > 0.01:
			t = clampf((center - from).dot(seg) / seg_len_sq, 0.0, 1.0)
		var closest := from + seg * t
		if center.distance_to(closest) <= circle_radius * 1.05:
			hits.append({"t": t, "i": i})

	hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["t"] < b["t"])
	var before := selected.size()
	for hit in hits:
		if not selected.has(hit["i"]):
			selected.append(hit["i"])

	if selected.size() > before:
		Audio.play_sfx("letter", 0.06)
		_vibrate(10)


func _circle_at(pos: Vector2) -> int:
	for i in circle_centers.size():
		if pos.distance_to(circle_centers[i]) <= circle_radius * 1.2:
			return i
	return -1


func _finish_selection() -> void:
	if selected.size() < 2:
		selected.clear()
		queue_redraw()
		return

	var word := ""
	for i in selected:
		word += letters[i]
	_try_word(word)


func _try_word(word: String) -> bool:
	# Слова читаются только слева направо/сверху вниз: перевёрнутый
	# порядок букв не засчитывается.

	# Сначала ищем незаполненную ячейку: анаграммы вроде «нос»/«сон»
	# не должны считаться уже найденным словом.
	for slot in slots:
		if slot["filled"]:
			continue
		if slot["word"] == word:
			_fill_slot(slot)
			return true

	# Уже найденное слово просто принимаем без ошибки.
	for slot in slots:
		if slot["filled"] and slot["word"] == word:
			selected.clear()
			queue_redraw()
			return true

	# Бонусное слово: его нет в сетке, но оно собирается из этих букв.
	var bonus: Array = bonus_data.get(level_index + 1, [])
	for bonus_word in bonus:
		if bonus_word != word:
			continue
		var claim_key := "%d:%s" % [level_index + 1, bonus_word]
		# Бонус, полученный когда-то раньше, второй раз монету не даёт.
		if bonus_claimed.has(claim_key):
			selected.clear()
			queue_redraw()
			return true
		bonus_claimed[claim_key] = true
		bonus_found[bonus_word] = true
		coins += 1
		Audio.play_sfx("coin")
		_update_coins_label()
		_save_progress_keep_entry()
		_show_toast("Бонус: " + String(bonus_word).to_upper())
		_vibrate(25)
		selected.clear()
		queue_redraw()
		return true

	# Не подошло: подсвечиваем линию красным на мгновение.
	error_flash = 0.35
	Audio.play_sfx("error")

	# Если это слово, прочитанное задом наперёд, подскажем, в чём дело.
	var reversed := ""
	for i in range(word.length() - 1, -1, -1):
		reversed += word[i]
	var reverse_hint := false
	for slot in slots:
		if slot["word"] == reversed and not slot["filled"]:
			reverse_hint = true
			break
	if not reverse_hint:
		for bonus_word in bonus_data.get(level_index + 1, []):
			if String(bonus_word) == reversed:
				reverse_hint = true
				break
	if reverse_hint:
		_show_toast("Слова читаются только слева направо")

	_vibrate(60)
	_register_mistake()
	queue_redraw()
	return false


func _fill_slot(slot: Dictionary) -> void:
	slot["filled"] = true
	var word: String = slot["word"]
	var cells: Array = slot["cells"]

	# Каждая буква «вылетает» из своего кружка и приземляется в ячейку.
	var used_circles := {}
	for i in cells.size():
		var cell: Vector2i = cells[i]
		# Буква, уже стоящая от пересекающегося слова, не должна мигать.
		var already_there := filled.has(cell)
		filled[cell] = word[i]
		if already_there:
			continue

		var from := Vector2(360.0, 890.0)
		for k in letters.size():
			if letters[k] == word[i] and not used_circles.has(k):
				used_circles[k] = true
				from = circle_centers[k]
				break

		var delay := 0.02 + i * 0.045
		flyers.append({
			"letter": word[i],
			"from": from,
			"to": _cell_center(cell),
			"time": 0.0,
			"delay": delay,
		})
		cell_hold[cell] = delay + 0.30

	_vibrate(40)

	selected.clear()
	dragging = false
	error_flash = 0.0
	queue_redraw()

	# Буквы из этого слова могли закрыть и пересекающиеся слова.
	_mark_completed_slots()

	if _is_solved():
		Audio.play_sfx("win")
		_on_level_solved()
	else:
		Audio.play_sfx("word")


func _is_solved() -> bool:
	for slot in slots:
		if not slot["filled"]:
			return false
	return true


## Помечает собранными все слова, у которых уже заполнены все клетки.
## Нужно для подсказок и пересечений: буквы могут прийти из другого слова.
func _mark_completed_slots() -> void:
	for slot in slots:
		if slot["filled"]:
			continue
		var complete := true
		for cell in slot["cells"]:
			if not filled.has(cell):
				complete = false
				break
		if complete:
			slot["filled"] = true


func _on_level_solved() -> void:
	var solved_index := level_index
	if fail_panel != null:
		fail_panel.visible = false
	win_sub.text = "Уровень %d пройден" % (level_index + 1)
	next_button.text = "Дальше" if level_index + 1 < LEVELS.LEVELS.size() else "Заново"

	# Первое прохождение уровня даёт больше монет, повтор — меньше.
	var is_new := not cleared.has(level_index + 1)
	var reward := REWARD_NEW if is_new else REWARD_REPLAY
	if is_new:
		cleared[level_index + 1] = true
	pending_reward = reward
	reward_opened = false
	reward_doubled = false

	unlocked = maxi(unlocked, mini(level_index + 2, LEVELS.LEVELS.size()))
	# При переигровке старого уровня не откатываем точку входа назад.
	var next_index := maxi(level_index + 1, unlocked - 1)
	_save_progress(next_index)
	_vibrate(90)

	# Даём буквам долететь до ячеек и только потом показываем панель.
	await get_tree().create_timer(0.55).timeout
	# За это время могли уйти на карту или на другой уровень.
	if level_index != solved_index or map_open:
		return
	win_panel.visible = true
	win_panel.modulate.a = 0.0
	if menu_button != null:
		menu_button.visible = false
	var tween := create_tween()
	tween.tween_property(win_panel, "modulate:a", 1.0, 0.25)
	_prepare_chest()


func _prepare_chest() -> void:
	chest_icon.set("opened", false)
	chest_icon.queue_redraw()
	chest_hint.visible = true
	chest_button.disabled = false
	chest_button.scale = Vector2.ONE
	win_reward_label.visible = false
	double_button.visible = false
	next_button.visible = false
	if win_menu_button != null:
		win_menu_button.visible = false

	chest_button.offset_top = -150.0
	chest_button.offset_bottom = -40.0
	var tween := create_tween()
	tween.tween_property(chest_button, "offset_top", 0.0, 0.6).set_trans(
		Tween.TRANS_BOUNCE
	).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(chest_button, "offset_bottom", 110.0, 0.6).set_trans(
		Tween.TRANS_BOUNCE
	).set_ease(Tween.EASE_OUT)


func _save_coins_only() -> void:
	_save_progress_keep_entry()


func _save_progress_keep_entry() -> void:
	# Не трогаем сохранённую точку входа: её меняет только победа.
	_save_progress(-1)


func _on_chest_pressed() -> void:
	if reward_opened:
		return
	reward_opened = true
	chest_icon.set("opened", true)
	chest_icon.queue_redraw()
	chest_hint.visible = false
	chest_button.disabled = true

	coins += pending_reward
	_update_coins_label()
	_save_coins_only()
	win_reward_label.text = "+%d %s" % [pending_reward, _coins_word(pending_reward)]
	win_reward_label.visible = true
	win_reward_label.modulate.a = 1.0
	_spawn_coin_rain(pending_reward)
	_pulse_coins_label()

	next_button.visible = true
	if win_menu_button != null:
		win_menu_button.visible = true
	double_button.visible = true
	Audio.play_sfx("coin")

	chest_button.pivot_offset = chest_button.size * 0.5
	var tween := create_tween()
	tween.tween_property(chest_button, "scale", Vector2(1.12, 1.12), 0.1)
	tween.tween_property(chest_button, "scale", Vector2.ONE, 0.15)


func _on_double_pressed() -> void:
	if not reward_opened or reward_doubled:
		return
	double_button.visible = false
	_show_reward_ad(
		func() -> void:
			reward_doubled = true
			coins += pending_reward
			_update_coins_label()
			_save_coins_only()
			var total := pending_reward * 2
			win_reward_label.text = "+%d %s" % [total, _coins_word(total)]
			_spawn_coin_rain(pending_reward)
			_pulse_coins_label()
			Audio.play_sfx("coin")
			_show_toast("Награда удвоена!")
	)


func _show_reward_ad(callback: Callable) -> void:
	ad_open = true

	var overlay := Control.new()
	$HUD.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.01, 0.03, 0.96)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.078, 0.098, 0.157, 0.98)
	style.border_color = Color(0.231, 0.302, 0.443, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(26)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 44)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_right", 44)
	margin.add_theme_constant_override("margin_bottom", 32)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)

	var title := Label.new()
	title.text = "Реклама"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color("eef2ff"))
	box.add_child(title)

	var note := Label.new()
	note.text = "Демонстрация: награда удвоится"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 20)
	note.add_theme_color_override("font_color", Color("8c98b5"))
	box.add_child(note)

	var count := Label.new()
	count.text = "3"
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.add_theme_font_size_override("font_size", 64)
	count.add_theme_color_override("font_color", Color("ffd166"))
	box.add_child(count)

	for number in [3, 2, 1]:
		count.text = str(number)
		await get_tree().create_timer(1.0).timeout

	overlay.queue_free()
	ad_open = false
	callback.call()


func _coins_word(amount: int) -> String:
	var last_two := amount % 100
	var last := amount % 10
	if last_two >= 11 and last_two <= 14:
		return "монет"
	if last == 1:
		return "монета"
	if last >= 2 and last <= 4:
		return "монеты"
	return "монет"


func _spawn_coin_rain(amount: int) -> void:
	var texture := _load_icon("coin")
	if texture == null:
		return

	var view := get_viewport_rect().size
	var count := mini(maxi(amount, 3), 10)
	for i in count:
		var coin := TextureRect.new()
		coin.texture = texture
		coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		coin.size = Vector2(46.0, 46.0)
		coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Ниже панели победы, чтобы монеты не закрывали текст.
		coin.z_index = -1
		$HUD.add_child(coin)

		var x := randf_range(60.0, view.x - 60.0)
		coin.position = Vector2(x, -90.0 - randf() * 160.0)
		coin.rotation = randf_range(-0.6, 0.6)
		coin.modulate.a = 0.0

		var fall_time := randf_range(1.0, 1.5)
		var tween := create_tween()
		tween.tween_interval(i * 0.05)
		tween.tween_property(coin, "modulate:a", 1.0, 0.12)
		tween.parallel().tween_property(coin, "position:y", view.y + 90.0, fall_time).set_trans(
			Tween.TRANS_QUAD
		).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(coin, "position:x", x + randf_range(-70.0, 70.0), fall_time)
		tween.parallel().tween_property(
			coin, "rotation", coin.rotation + randf_range(-2.0, 2.0), fall_time
		)
		tween.tween_property(coin, "modulate:a", 0.0, 0.2)
		tween.tween_callback(coin.queue_free)


func _pulse_coins_label() -> void:
	if coins_label == null:
		return
	coins_label.pivot_offset = coins_label.size * 0.5
	var tween := create_tween()
	tween.tween_property(coins_label, "scale", Vector2(1.3, 1.3), 0.12).set_trans(
		Tween.TRANS_BACK
	)
	tween.tween_property(coins_label, "scale", Vector2.ONE, 0.22)


func _on_next_pressed() -> void:
	if not Energy.spend(1):
		_open_shop("energy", true, "Энергия закончилась — докупите")
		return
	level_paid = true
	var next_i := level_index + 1
	if next_i >= LEVELS.LEVELS.size():
		next_i = 0
	_go_to_level(next_i)


func _go_to_level(index: int) -> void:
	if transitioning:
		return
	transitioning = true

	if fade_rect == null:
		load_level(index)
		transitioning = false
		return

	var tween := create_tween()
	tween.tween_property(fade_rect, "color:a", 1.0, 0.16)
	await tween.finished
	load_level(index)
	var tween2 := create_tween()
	tween2.tween_property(fade_rect, "color:a", 0.0, 0.24)
	await tween2.finished
	transitioning = false


func _load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		level_index = clampi(int(cfg.get_value("game", "level", 0)), 0, LEVELS.LEVELS.size() - 1)
		unlocked = clampi(int(cfg.get_value("game", "unlocked", 1)), 1, LEVELS.LEVELS.size())
		coins = int(cfg.get_value("game", "coins", 0))
		diamonds = int(cfg.get_value("game", "diamonds", 0))
		hints = clampi(int(cfg.get_value("game", "hints", START_HINTS)), 0, 999)
		vibrate = bool(cfg.get_value("game", "vibrate", true))
		var claims = cfg.get_value("game", "bonus_claimed", {})
		if claims is Dictionary:
			bonus_claimed = claims
		var cleared_data = cfg.get_value("game", "cleared", {})
		if cleared_data is Dictionary:
			cleared = cleared_data


func _save_progress(index: int = -1) -> void:
	var cfg := ConfigFile.new()
	# Читаем старый файл, чтобы не стереть настройки (музыка и т.п.).
	cfg.load(SAVE_PATH)
	if index >= 0:
		cfg.set_value("game", "level", clampi(index, 0, LEVELS.LEVELS.size() - 1))
	cfg.set_value("game", "unlocked", unlocked)
	cfg.set_value("game", "coins", coins)
	cfg.set_value("game", "diamonds", diamonds)
	cfg.set_value("game", "hints", hints)
	cfg.set_value("game", "vibrate", vibrate)
	cfg.set_value("game", "bonus_claimed", bonus_claimed)
	cfg.set_value("game", "cleared", cleared)
	cfg.save(SAVE_PATH)


# --- Мелкие помощники ----------------------------------------------------


func _cell_center(cell: Vector2i) -> Vector2:
	if not cell_tl.has(cell):
		return grid_origin
	return grid_origin + cell_tl[cell] + Vector2(cell_size, cell_size) * 0.5


func _vibrate(ms: int) -> void:
	if vibrate and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


func _build_fade() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)

	fade_rect = ColorRect.new()
	fade_rect.color = Color(0.02, 0.03, 0.06, 0.0)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fade_rect)
	fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_currency_bar() -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 16)
	bar.offset_left = 28.0
	bar.offset_top = 66.0
	bar.offset_right = 580.0
	bar.offset_bottom = 104.0
	$HUD.add_child(bar)

	var diamond_icon := CURRENCY_ICON.new()
	diamond_icon.kind = "diamond"
	diamond_icon.texture = _load_icon("diamond")
	bar.add_child(diamond_icon)

	diamonds_label = _make_count_label(str(diamonds), Color("e8ddff"))
	bar.add_child(diamonds_label)

	bar.add_child(_make_plus_button("diamonds"))

	var coin_icon := CURRENCY_ICON.new()
	coin_icon.kind = "coin"
	coin_icon.texture = _load_icon("coin")
	bar.add_child(coin_icon)

	coins_label = _make_count_label(str(coins), Color("ffd166"))
	bar.add_child(coins_label)

	bar.add_child(_make_plus_button("coins"))

	var energy_icon := CURRENCY_ICON.new()
	energy_icon.kind = "energy"
	energy_icon.texture = _load_icon("energy")
	bar.add_child(energy_icon)

	energy_label = _make_count_label("", Color("9fe8ff"))
	bar.add_child(energy_label)

	bar.add_child(_make_plus_button("energy"))


func _refresh_energy_label() -> void:
	if energy_label != null:
		energy_label.text = "%d/%d" % [Energy.energy, Energy.MAX_ENERGY]


func _make_plus_button(section := "coins") -> Button:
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
		"normal", _make_box(Color(0.05, 0.07, 0.12, 0.85), Color(0.35, 0.45, 0.65, 0.9))
	)
	button.add_theme_stylebox_override(
		"hover", _make_box(Color(0.1, 0.14, 0.22, 0.95), Color(0.5, 0.65, 0.9, 1.0))
	)
	button.add_theme_stylebox_override(
		"pressed", _make_box(Color(0.08, 0.11, 0.18, 0.95), Color(0.5, 0.65, 0.9, 1.0))
	)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(_open_shop.bind(section))
	return button


func _open_shop(section := "coins", allow_over_win := false, status_text := "") -> void:
	if shop_open or fail_panel.visible or game_menu_open or ad_open or map_open:
		return
	if win_panel.visible and not allow_over_win:
		return
	shop_open = true
	var shop: Control = load("res://shop.tscn").instantiate()
	shop.initial_section = section
	shop.closed.connect(_on_shop_closed)
	shop.purchased.connect(_on_shop_purchased)
	$HUD.add_child(shop)
	if status_text != "" and shop.has_method("set_status"):
		shop.set_status(status_text)


func _on_shop_closed() -> void:
	shop_open = false


func _on_shop_purchased(_kind: String, _amount: int) -> void:
	# Магазин уже записал покупку — подхватываем актуальные значения.
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		coins = int(cfg.get_value("game", "coins", coins))
		diamonds = int(cfg.get_value("game", "diamonds", diamonds))
		hints = clampi(int(cfg.get_value("game", "hints", hints)), 0, 999)
	_update_coins_label()
	_update_diamonds_label()
	_update_hint_button()
	_refresh_energy_label()
	_save_progress_keep_entry()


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


func _update_coins_label() -> void:
	if coins_label != null:
		coins_label.text = str(coins)
	_update_hint_button()


class HintIcon extends Control:
	var texture: Texture2D
	var count := 0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		var cx := size.x * 0.5
		var cy := 30.0

		if texture != null:
			draw_texture_rect(
				texture,
				Rect2(Vector2(cx - 22.0, 8.0), Vector2(44.0, 44.0)),
				false
			)
		else:
			var line := Color(0.94, 0.96, 1.0)
			var w := 2.4

			# лучи
			for angle in [-2.6, -2.1, -1.57, -1.05, -0.5]:
				var dir := Vector2(cos(angle), sin(angle))
				draw_line(
					Vector2(cx, cy) + dir * 17.5,
					Vector2(cx, cy) + dir * 21.5,
					line,
					w,
					true
				)

			# колба: окружность с вырезом снизу, где начинается шейка
			draw_arc(
				Vector2(cx, cy),
				13.0,
				deg_to_rad(112.0),
				deg_to_rad(428.0),
				40,
				line,
				w,
				true
			)

			# шейка
			draw_line(Vector2(cx - 5.0, cy + 12.0), Vector2(cx - 5.0, cy + 19.0), line, w, true)
			draw_line(Vector2(cx + 5.0, cy + 12.0), Vector2(cx + 5.0, cy + 19.0), line, w, true)

			# цоколь
			draw_line(Vector2(cx - 7.0, cy + 19.0), Vector2(cx + 7.0, cy + 19.0), line, w, true)
			draw_line(Vector2(cx - 7.0, cy + 23.5), Vector2(cx + 7.0, cy + 23.5), line, w, true)
			draw_line(Vector2(cx - 4.0, cy + 28.0), Vector2(cx + 4.0, cy + 28.0), line, w, true)

		# Остаток подсказок под лампочкой.
		draw_string(
			font,
			Vector2(0.0, size.y - 12.0),
			str(count),
			HORIZONTAL_ALIGNMENT_CENTER,
			size.x,
			24,
			Color("ffd166") if count > 0 else Color("ff8f9a")
		)


func _build_hint_button() -> void:
	hint_button = Button.new()
	hint_button.custom_minimum_size = Vector2(100.0, 100.0)

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.05, 0.07, 0.12, 0.8)
	normal.border_color = Color("9e7a2e")
	normal.set_border_width_all(3)
	normal.set_corner_radius_all(50)

	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color(0.1, 0.14, 0.22, 0.92)
	hover.border_color = Color("d8a94a")

	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Color(0.07, 0.1, 0.16, 0.95)
	pressed.border_color = Color("d8a94a")

	hint_button.add_theme_stylebox_override("normal", normal)
	hint_button.add_theme_stylebox_override("hover", hover)
	hint_button.add_theme_stylebox_override("pressed", pressed)
	hint_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	# Круглая кнопка справа от колеса букв, на уровне верхнего кружка.
	hint_button.anchor_left = 1.0
	hint_button.anchor_right = 1.0
	hint_button.anchor_top = 1.0
	hint_button.anchor_bottom = 1.0
	hint_button.offset_left = -127.0
	hint_button.offset_right = -27.0
	hint_button.offset_top = -545.0
	hint_button.offset_bottom = -445.0
	hint_button.pressed.connect(_use_hint)
	$HUD.add_child(hint_button)

	var icon := HintIcon.new()
	icon.texture = _load_icon("hint")
	hint_button.add_child(icon)
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hint_icon = icon

	_update_hint_button()


func _update_hint_button() -> void:
	if hint_button == null:
		return
	hint_button.tooltip_text = "Подсказок: %d" % hints
	hint_button.modulate = Color(1, 1, 1, 1) if hints > 0 else Color(0.75, 0.75, 0.82, 1)
	if hint_icon != null:
		hint_icon.set("count", hints)
		hint_icon.queue_redraw()


func _use_hint() -> void:
	if win_panel.visible or fail_panel.visible or game_menu_open or ad_open or map_open or shop_open or hint_panel_open or _is_solved():
		return

	var letter_counts := {}
	for cell in grid_cells:
		if filled.has(cell):
			continue
		var cell_letter := _letter_for_cell(cell)
		if cell_letter != "":
			letter_counts[cell_letter] = int(letter_counts.get(cell_letter, 0)) + 1

	var unique_letters: Array = []
	for level_letter in letters:
		var lower := String(level_letter).to_lower()
		if not unique_letters.has(lower):
			unique_letters.append(lower)

	hint_panel_open = true
	hint_panel = load("res://hint_panel.tscn").instantiate()
	hint_panel.hints_count = hints
	hint_panel.letters = unique_letters
	hint_panel.letter_counts = letter_counts
	hint_panel.selected.connect(_on_hint_selected)
	hint_panel.letter_selected.connect(_on_hint_letter_selected)
	hint_panel.closed.connect(_on_hint_panel_closed)
	hint_panel.shop_requested.connect(_on_hint_shop_requested)
	$HUD.add_child(hint_panel)


func _close_hint_panel() -> void:
	if hint_panel != null and is_instance_valid(hint_panel):
		hint_panel.queue_free()
	hint_panel = null
	hint_panel_open = false


func _on_hint_panel_closed() -> void:
	hint_panel = null
	hint_panel_open = false


func _on_hint_shop_requested() -> void:
	_close_hint_panel()
	_open_shop("hints")


func _on_hint_selected(kind: String) -> void:
	_close_hint_panel()
	if _is_solved():
		return
	var cost: int = int(HINTS.COSTS.get(kind, 1))
	if hints < cost:
		_show_toast("Не хватает подсказок")
		_open_shop("hints")
		return

	hints -= cost
	_update_hint_button()
	_save_progress_keep_entry()

	match kind:
		"word":
			_hint_open_word()
		_:
			_hint_open_letter()

	_show_toast("Подсказок осталось: %d" % hints)


func _on_hint_letter_selected(letter: String) -> void:
	_close_hint_panel()
	if _is_solved():
		return

	var cells: Array = []
	for cell in grid_cells:
		if not filled.has(cell) and _letter_for_cell(cell) == letter:
			cells.append(cell)
	if cells.is_empty():
		_show_toast("Эта буква уже открыта")
		return

	var cost: int = int(HINTS.COSTS.get("letter_all", 3))
	if hints < cost:
		_show_toast("Не хватает подсказок")
		_open_shop("hints")
		return

	hints -= cost
	_update_hint_button()
	_save_progress_keep_entry()

	var delay := 0.02
	for cell in cells:
		_reveal_cell(cell, delay)
		delay += 0.05
	_finish_hint("letter_all")
	_show_toast("Подсказок осталось: %d" % hints)


func _hint_open_letter() -> void:
	var empty: Array = []
	for cell in grid_cells:
		if not filled.has(cell):
			empty.append(cell)
	if not empty.is_empty():
		_reveal_cell(empty[randi() % empty.size()], 0.02)
	_finish_hint("letter")


func _hint_open_word() -> void:
	var candidates: Array = []
	for slot in slots:
		if slot["filled"]:
			continue
		for cell in slot["cells"]:
			if not filled.has(cell):
				candidates.append(slot)
				break
	if candidates.is_empty():
		_finish_hint("word")
		return

	var slot: Dictionary = candidates[randi() % candidates.size()]
	var delay := 0.02
	for cell in slot["cells"]:
		if not filled.has(cell):
			_reveal_cell(cell, delay)
			delay += 0.05
	_finish_hint("word")


func _reveal_cell(cell: Vector2i, delay: float) -> bool:
	if filled.has(cell):
		return false
	var letter := _letter_for_cell(cell)
	if letter == "":
		return false
	filled[cell] = letter
	hint_pulse[cell] = 1.0
	cell_hold[cell] = 0.32 + delay
	flyers.append({
		"letter": letter,
		"from": hint_button.global_position + hint_button.size * 0.5,
		"to": _cell_center(cell),
		"time": 0.0,
		"delay": delay,
	})
	return true


func _finish_hint(kind: String) -> void:
	_mark_completed_slots()
	var solved_now := _is_solved()
	var sound := "hint"
	if solved_now:
		sound = "win"
	elif kind != "letter":
		sound = "word"
	Audio.play_sfx(sound)
	_vibrate(30)
	queue_redraw()
	if solved_now:
		_on_level_solved()


func _letter_for_cell(cell: Vector2i) -> String:
	for slot in slots:
		var idx: int = slot["cells"].find(cell)
		if idx >= 0:
			return String(slot["word"]).substr(idx, 1)
	return ""


func _update_diamonds_label() -> void:
	if diamonds_label != null:
		diamonds_label.text = str(diamonds)


func _build_toast() -> void:
	toast = Label.new()
	toast.add_theme_font_size_override("font_size", 30)
	toast.add_theme_color_override("font_color", Color("ffd166"))
	toast.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	toast.add_theme_constant_override("outline_size", 6)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.modulate.a = 0.0
	$HUD.add_child(toast)
	toast.anchor_right = 1.0
	toast.anchor_top = 1.0
	toast.anchor_bottom = 1.0
	toast.offset_top = -172.0
	toast.offset_bottom = -124.0


func _show_toast(text: String) -> void:
	if toast == null:
		return
	toast.text = text
	toast.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_property(toast, "modulate:a", 0.0, 0.9).set_delay(0.7)


# --- Кнопка «Меню» и карта уровней ---------------------------------------


func _build_menu_button() -> void:
	menu_button = Button.new()
	menu_button.text = "Меню"
	menu_button.add_theme_font_size_override("font_size", 24)
	menu_button.add_theme_color_override("font_color", Color("e8eeff"))
	menu_button.add_theme_color_override("font_hover_color", Color("ffffff"))
	menu_button.add_theme_stylebox_override(
		"normal", _make_box(Color(0.05, 0.07, 0.12, 0.75), Color(0.35, 0.45, 0.65, 0.9))
	)
	menu_button.add_theme_stylebox_override(
		"hover", _make_box(Color(0.1, 0.14, 0.22, 0.92), Color(0.45, 0.6, 0.85, 1.0))
	)
	menu_button.add_theme_stylebox_override(
		"pressed", _make_box(Color(0.08, 0.11, 0.18, 0.95), Color(0.45, 0.6, 0.85, 1.0))
	)
	menu_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	menu_button.anchor_left = 1.0
	menu_button.anchor_right = 1.0
	menu_button.offset_left = -150.0
	menu_button.offset_right = -24.0
	menu_button.offset_top = 18.0
	menu_button.offset_bottom = 66.0
	menu_button.pressed.connect(_open_game_menu)
	$HUD.add_child(menu_button)


func _make_box(bg: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(16)
	return box


func _build_map() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)

	map_root = Control.new()
	map_root.visible = false
	layer.add_child(map_root)
	map_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 1.0)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	map_root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var title := Label.new()
	title.text = "Карта уровней"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 44)
	title.add_theme_color_override("font_color", Color("eef2ff"))
	map_root.add_child(title)
	title.anchor_right = 1.0
	title.offset_top = 36.0
	title.offset_bottom = 108.0

	var close := Button.new()
	close.text = "Назад"
	close.add_theme_font_size_override("font_size", 24)
	close.add_theme_color_override("font_color", Color("e8eeff"))
	close.add_theme_stylebox_override(
		"normal", _make_box(Color(0.05, 0.07, 0.12, 0.85), Color(0.35, 0.45, 0.65, 0.9))
	)
	close.add_theme_stylebox_override(
		"hover", _make_box(Color(0.1, 0.14, 0.22, 0.95), Color(0.45, 0.6, 0.85, 1.0))
	)
	close.add_theme_stylebox_override(
		"pressed", _make_box(Color(0.08, 0.11, 0.18, 0.95), Color(0.45, 0.6, 0.85, 1.0))
	)
	close.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	close.anchor_left = 1.0
	close.anchor_right = 1.0
	close.offset_left = -136.0
	close.offset_right = -24.0
	close.offset_top = 44.0
	close.offset_bottom = 92.0
	close.pressed.connect(_close_map)
	map_root.add_child(close)

	map_status = Label.new()
	map_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	map_status.add_theme_font_size_override("font_size", 24)
	map_status.add_theme_color_override("font_color", Color("ff9aa6"))
	map_status.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.9))
	map_status.add_theme_constant_override("outline_size", 5)
	map_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_status.modulate.a = 0.0
	map_root.add_child(map_status)
	map_status.anchor_left = 0.0
	map_status.anchor_right = 1.0
	map_status.anchor_top = 1.0
	map_status.anchor_bottom = 1.0
	map_status.offset_top = -100.0
	map_status.offset_bottom = -64.0

	var to_menu := Button.new()
	to_menu.text = "В меню"
	to_menu.add_theme_font_size_override("font_size", 24)
	to_menu.add_theme_color_override("font_color", Color("e8eeff"))
	to_menu.add_theme_stylebox_override(
		"normal", _make_box(Color(0.05, 0.07, 0.12, 0.85), Color(0.35, 0.45, 0.65, 0.9))
	)
	to_menu.add_theme_stylebox_override(
		"hover", _make_box(Color(0.1, 0.14, 0.22, 0.95), Color(0.45, 0.6, 0.85, 1.0))
	)
	to_menu.add_theme_stylebox_override(
		"pressed", _make_box(Color(0.08, 0.11, 0.18, 0.95), Color(0.45, 0.6, 0.85, 1.0))
	)
	to_menu.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	to_menu.offset_left = 24.0
	to_menu.offset_right = 160.0
	to_menu.offset_top = 44.0
	to_menu.offset_bottom = 92.0
	to_menu.pressed.connect(_go_to_main_menu)
	map_root.add_child(to_menu)

	var scroll := ScrollContainer.new()
	map_root.add_child(scroll)
	scroll.anchor_right = 1.0
	scroll.anchor_bottom = 1.0
	scroll.offset_left = 24.0
	scroll.offset_top = 132.0
	scroll.offset_right = -24.0
	scroll.offset_bottom = -28.0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	map_grid = GridContainer.new()
	map_grid.columns = 5
	map_grid.add_theme_constant_override("h_separation", 10)
	map_grid.add_theme_constant_override("v_separation", 10)
	map_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(map_grid)


func _rebuild_map() -> void:
	for child in map_grid.get_children():
		map_grid.remove_child(child)
		child.queue_free()

	var done_style := _make_box(Color("22345a"), Color("38517f"))
	var current_style := _make_box(Color("396fd0"), Color("6fa1ff"))
	var free_style := _make_box(Color("182338"), Color("2e3d5c"))
	var locked_style := _make_box(Color("0f1420"), Color("1c2438"))

	for i in LEVELS.LEVELS.size():
		var b := Button.new()
		b.text = str(i + 1)
		b.custom_minimum_size = Vector2(0.0, 104.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 32)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

		if i >= unlocked:
			b.disabled = true
			b.add_theme_stylebox_override("disabled", locked_style)
			b.add_theme_color_override("font_disabled_color", Color("46506a"))
		else:
			b.add_theme_color_override("font_color", Color("eef2ff"))
			b.pressed.connect(_on_level_pressed.bind(i))

			var style := free_style
			if i == level_index:
				style = current_style
			elif i < unlocked - 1:
				style = done_style

			b.add_theme_stylebox_override("normal", style)
			b.add_theme_stylebox_override("hover", style)
			b.add_theme_stylebox_override("pressed", style)

		map_grid.add_child(b)


func _open_map() -> void:
	if map_open or game_menu_open:
		return
	_rebuild_map()
	map_open = true
	$HUD.visible = false
	map_root.visible = true


func _close_map() -> void:
	# Если уровень ещё не оплачен (заход через «Выбрать уровень»),
	# списываем энергию при возврате к игре.
	if not level_paid:
		if not Energy.spend(1):
			_map_message("Нет энергии — " + Energy.wait_text())
			return
		level_paid = true
	map_open = false
	map_root.visible = false
	$HUD.visible = true


func _map_message(text: String) -> void:
	if map_status == null:
		return
	map_status.text = text
	map_status.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(2.0)
	tween.tween_property(map_status, "modulate:a", 0.0, 0.4)


func _on_level_pressed(index: int) -> void:
	if not Energy.spend(1):
		_map_message("Нет энергии — " + Energy.wait_text())
		return
	level_paid = true
	_close_map()
	_go_to_level(index)
