extends Node2D
## Игра «Собери слова»: кроссворд из пересекающихся слов,
## кружки с буквами и протяжка пальцем.

const LEVELS := preload("res://levels.gd")

const BG_COLOR := Color("0a0e18")
const CELL_BG := Color("151b29")
const CELL_EDGE := Color("2c3750")
const CELL_TEXT := Color("eef2ff")
const CIRCLE_BG := Color("1b2438")
const CIRCLE_EDGE := Color("31405e")
const CIRCLE_TEXT := Color("f2f5ff")
const ACCENT := Color("4d8dff")
const ERROR_COLOR := Color("ff5a6a")
const GRID_TOP := 130.0
const GRID_HEIGHT := 530.0
const SAVE_PATH := "user://progress.cfg"
const HINT_COST := 5

var level_index := 0
var unlocked := 1
var letters: Array = []
var slots: Array = []
var grid_cells := {}
var filled := {}

var bg_texture: Texture2D
var fallback_bg: GradientTexture2D
var top_fade: GradientTexture2D
var map_open := false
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
var transitioning := false

# Анимации: буквы летят из кружков в ячейки, ячейка «ждёт» свою букву.
var flyers: Array = []
var cell_hold := {}

# Бонусные слова и валюты.
var coins := 0
var diamonds := 0
var bonus_data := {}
var bonus_found := {}
var bonus_claimed := {}
var diamonds_label: Label
var hint_button: Button
var hint_pulse := {}

var fade_rect: ColorRect
var toast: Label
var coins_label: Label

var font: Font
var cell_style: StyleBoxFlat
var solved_style: StyleBoxFlat

@onready var level_label: Label = $HUD/LevelLabel
@onready var win_panel: Control = $HUD/Win
@onready var win_sub: Label = $HUD/Win/Center/Panel/Margin/Box/Sub
@onready var next_button: Button = $HUD/Win/Center/Panel/Margin/Box/Next


func _ready() -> void:
	font = ThemeDB.fallback_font

	cell_style = StyleBoxFlat.new()
	cell_style.bg_color = CELL_BG
	cell_style.border_color = CELL_EDGE
	cell_style.set_border_width_all(2)
	cell_style.set_corner_radius_all(10)

	solved_style = StyleBoxFlat.new()
	solved_style.bg_color = Color("1d2942")
	solved_style.border_color = Color("3f5f9e")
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


func _load_background() -> void:
	for file_name in ["bg.png", "bg.jpg", "bg.jpeg", "bg.webp"]:
		var path: String = "res://assets/" + str(file_name)
		if ResourceLoader.exists(path):
			bg_texture = load(path)
			return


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
	bonus_found.clear()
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
		# Фон заполняет экран с сохранением пропорций (обрезка по краям).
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
			draw_string(font, pos, letter, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, int(fs), CELL_TEXT)

	# Линия, которую ведёт палец.
	if dragging and not selected.is_empty():
		var pts := PackedVector2Array()
		for i in selected:
			pts.append(circle_centers[i])
		pts.append(drag_pos)
		if pts.size() >= 2:
			var color := ERROR_COLOR if error_flash > 0.0 else ACCENT
			draw_polyline(pts, color, 8.0, true)

	# Кружки с буквами.
	for i in circle_centers.size():
		var center: Vector2 = circle_centers[i]
		var is_selected: bool = selected.has(i)
		draw_circle(center, circle_radius, ACCENT if is_selected else CIRCLE_BG)
		draw_arc(center, circle_radius, 0.0, TAU, 48, ACCENT if is_selected else CIRCLE_EDGE, 3.0, true)

		var fs := 38
		draw_string(
			font,
			Vector2(center.x - circle_radius, center.y + fs * 0.36),
			letters[i],
			HORIZONTAL_ALIGNMENT_CENTER,
			circle_radius * 2.0,
			fs,
			CIRCLE_TEXT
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
			Color(1.0, 1.0, 1.0, 1.0)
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
			Color(0.92, 0.96, 1.0, 0.95)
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


func _unhandled_input(event: InputEvent) -> void:
	if win_panel.visible or map_open:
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
	var reversed := ""
	for i in range(word.length() - 1, -1, -1):
		reversed += word[i]

	# Сначала ищем незаполненную ячейку: анаграммы вроде «нос»/«сон»
	# не должны считаться уже найденным словом.
	for slot in slots:
		if slot["filled"]:
			continue
		if slot["word"] == word or slot["word"] == reversed:
			_fill_slot(slot)
			return true

	# Уже найденное слово просто принимаем без ошибки.
	for slot in slots:
		if slot["filled"] and (slot["word"] == word or slot["word"] == reversed):
			selected.clear()
			queue_redraw()
			return true

	# Бонусное слово: его нет в сетке, но оно собирается из этих букв.
	var bonus: Array = bonus_data.get(level_index + 1, [])
	for bonus_word in bonus:
		if bonus_word != word and bonus_word != reversed:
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
		_update_coins_label()
		_save_progress(level_index)
		_show_toast("Бонус: " + String(bonus_word).to_upper())
		_vibrate(25)
		selected.clear()
		queue_redraw()
		return true

	# Не подошло: подсвечиваем линию красным на мгновение.
	error_flash = 0.35
	_vibrate(60)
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

	if _is_solved():
		_on_level_solved()


func _is_solved() -> bool:
	for slot in slots:
		if not slot["filled"]:
			return false
	return true


func _on_level_solved() -> void:
	var solved_index := level_index
	win_sub.text = "Уровень %d пройден" % (level_index + 1)
	next_button.text = "Дальше" if level_index + 1 < LEVELS.LEVELS.size() else "Заново"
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
	var tween := create_tween()
	tween.tween_property(win_panel, "modulate:a", 1.0, 0.25)


func _on_next_pressed() -> void:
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
		var claims = cfg.get_value("game", "bonus_claimed", {})
		if claims is Dictionary:
			bonus_claimed = claims


func _save_progress(index: int) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("game", "level", clampi(index, 0, LEVELS.LEVELS.size() - 1))
	cfg.set_value("game", "unlocked", unlocked)
	cfg.set_value("game", "coins", coins)
	cfg.set_value("game", "diamonds", diamonds)
	cfg.set_value("game", "bonus_claimed", bonus_claimed)
	cfg.save(SAVE_PATH)


# --- Мелкие помощники ----------------------------------------------------


func _cell_center(cell: Vector2i) -> Vector2:
	if not cell_tl.has(cell):
		return grid_origin
	return grid_origin + cell_tl[cell] + Vector2(cell_size, cell_size) * 0.5


func _vibrate(ms: int) -> void:
	if OS.has_feature("mobile"):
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


class CurrencyIcon extends Control:
	var kind := "coin"
	var texture: Texture2D

	func _ready() -> void:
		custom_minimum_size = Vector2(30.0, 30.0)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		if texture != null:
			draw_texture_rect(texture, Rect2(Vector2.ZERO, size), false)
			return

		var s := minf(size.x, size.y)

		if kind == "coin":
			var center := size * 0.5
			var r := s * 0.46
			draw_circle(center, r, Color("a86f0d"))
			draw_circle(center, r * 0.87, Color("f0b429"))
			draw_circle(center, r * 0.68, Color("ffd75e"))
			draw_arc(center, r * 0.9, 0.0, TAU, 32, Color("c98d18"), 2.0, true)
			var fs := int(r * 1.3)
			draw_string(
				ThemeDB.fallback_font,
				Vector2(0.0, center.y + fs * 0.36),
				"S",
				HORIZONTAL_ALIGNMENT_CENTER,
				size.x,
				fs,
				Color("8a5a00")
			)
		else:
			var pts := PackedVector2Array([
				Vector2(s * 0.18, s * 0.34),
				Vector2(s * 0.34, s * 0.14),
				Vector2(s * 0.66, s * 0.14),
				Vector2(s * 0.82, s * 0.34),
				Vector2(s * 0.50, s * 0.90),
			])
			draw_colored_polygon(pts, Color("8e44ff"))
			draw_colored_polygon(
				PackedVector2Array([Vector2(s * 0.18, s * 0.34), Vector2(s * 0.50, s * 0.34), Vector2(s * 0.50, s * 0.90)]),
				Color("6a1fd0")
			)
			draw_colored_polygon(
				PackedVector2Array([Vector2(s * 0.50, s * 0.34), Vector2(s * 0.82, s * 0.34), Vector2(s * 0.50, s * 0.90)]),
				Color("b06cff")
			)
			draw_colored_polygon(
				PackedVector2Array([Vector2(s * 0.18, s * 0.34), Vector2(s * 0.34, s * 0.14), Vector2(s * 0.50, s * 0.34)]),
				Color("c99bff")
			)
			draw_colored_polygon(
				PackedVector2Array([Vector2(s * 0.50, s * 0.34), Vector2(s * 0.66, s * 0.14), Vector2(s * 0.82, s * 0.34)]),
				Color("a05cff")
			)


func _build_currency_bar() -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 20)
	bar.offset_left = 28.0
	bar.offset_top = 66.0
	bar.offset_right = 360.0
	bar.offset_bottom = 104.0
	$HUD.add_child(bar)

	var diamond_icon := CurrencyIcon.new()
	diamond_icon.kind = "diamond"
	diamond_icon.texture = _load_icon("diamond")
	bar.add_child(diamond_icon)

	diamonds_label = _make_count_label(str(diamonds), Color("e8ddff"))
	bar.add_child(diamonds_label)

	var coin_icon := CurrencyIcon.new()
	coin_icon.kind = "coin"
	coin_icon.texture = _load_icon("coin")
	bar.add_child(coin_icon)

	coins_label = _make_count_label(str(coins), Color("ffd166"))
	bar.add_child(coins_label)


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

		# цена под лампочкой
		draw_string(
			font,
			Vector2(0.0, size.y - 12.0),
			str(HINT_COST),
			HORIZONTAL_ALIGNMENT_CENTER,
			size.x,
			24,
			Color("ffd166")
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

	_update_hint_button()


func _update_hint_button() -> void:
	if hint_button == null:
		return
	var affordable := coins >= HINT_COST
	hint_button.modulate = Color(1, 1, 1, 1) if affordable else Color(0.55, 0.55, 0.62, 1)


func _use_hint() -> void:
	if win_panel.visible or map_open:
		return

	if coins < HINT_COST:
		_show_toast("Нужно %d монет" % HINT_COST)
		_vibrate(40)
		return

	var empty: Array = []
	for cell in grid_cells:
		if not filled.has(cell):
			empty.append(cell)
	if empty.is_empty():
		return

	var cell: Vector2i = empty[randi() % empty.size()]
	var letter := _letter_for_cell(cell)
	if letter == "":
		return

	coins -= HINT_COST
	_update_coins_label()
	_save_progress(level_index)

	filled[cell] = letter
	hint_pulse[cell] = 1.0
	cell_hold[cell] = 0.32
	flyers.append({
		"letter": letter,
		"from": hint_button.global_position + hint_button.size * 0.5,
		"to": _cell_center(cell),
		"time": 0.0,
		"delay": 0.02,
	})

	_show_toast("−%d монет" % HINT_COST)
	_vibrate(30)
	queue_redraw()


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
	menu_button.pressed.connect(_open_map)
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
	dim.color = Color(0.02, 0.03, 0.06, 0.94)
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
	if map_open:
		return
	_rebuild_map()
	map_open = true
	$HUD.visible = false
	map_root.visible = true


func _close_map() -> void:
	map_open = false
	map_root.visible = false
	$HUD.visible = true


func _on_level_pressed(index: int) -> void:
	_close_map()
	_go_to_level(index)
