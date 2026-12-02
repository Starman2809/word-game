extends Control
## Колесо фортуны: один спин в день, призы — валюта, подсказки и энергия.

signal closed
signal prize_won(text: String)

const SAVE_PATH := "user://progress.cfg"
const PRIZE_ICON := preload("res://prize_icon.gd")

const ACCENT := Color("396fd0")
const ACCENT_HOVER := Color("4a82ea")
const ACCENT_PRESSED := Color("2d5cb0")

const SEGMENTS := [
	{"type": "coins", "amount": 50, "color": Color("2d5cb0")},
	{"type": "diamonds", "amount": 10, "color": Color("5b2b9e")},
	{"type": "hints", "amount": 1, "color": Color("1f6f8b")},
	{"type": "energy", "amount": 1, "color": Color("2b7a4b")},
	{"type": "coins", "amount": 100, "color": Color("8a5f14")},
	{"type": "hints", "amount": 3, "color": Color("7138bd")},
	{"type": "diamonds", "amount": 5, "color": Color("3f5f9e")},
	{"type": "energy", "amount": 2, "color": Color("9a7218")},
]

var wheel: Control
var pointer: Control
var spin_button: Button
var result_label: Label
var result_icon: Control
var status_label: Label
var can_spin := true
var spinning := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	can_spin = _load_spin_available()
	_build()


func _load_spin_available() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return true
	return str(cfg.get_value("game", "wheel_date", "")) != Time.get_date_string_from_system()


func _blocked_indices() -> Array:
	var blocked: Array = []
	for i in SEGMENTS.size():
		var prize: Dictionary = SEGMENTS[i]
		if String(prize["type"]) == "energy":
			if Energy.energy + int(prize["amount"]) > Energy.MAX_ENERGY:
				blocked.append(i)
	return blocked


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.92)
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
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(370.0, 0.0)
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)

	var title := Label.new()
	title.text = "Колесо фортуны"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color("eef2ff"))
	box.add_child(title)

	status_label = Label.new()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 18)
	status_label.add_theme_color_override("font_color", Color("8c98b5"))
	status_label.text = "Один спин в день" if can_spin else "Следующее вращение — завтра"
	box.add_child(status_label)

	var holder := Control.new()
	holder.custom_minimum_size = Vector2(320.0, 336.0)
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(holder)

	wheel = Wheel.new()
	wheel.segments = SEGMENTS
	wheel.blocked_indices = _blocked_indices()
	wheel.size = Vector2(320.0, 320.0)
	wheel.position = Vector2(0.0, 16.0)
	holder.add_child(wheel)

	pointer = Pointer.new()
	pointer.size = Vector2(30.0, 22.0)
	pointer.position = Vector2(145.0, 4.0)
	holder.add_child(pointer)

	result_label = Label.new()
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.custom_minimum_size = Vector2(0.0, 30.0)
	result_label.add_theme_font_size_override("font_size", 26)
	result_label.add_theme_color_override("font_color", Color("ffd166"))

	var result_row := HBoxContainer.new()
	result_row.alignment = BoxContainer.ALIGNMENT_CENTER
	result_row.add_theme_constant_override("separation", 8)
	result_row.custom_minimum_size = Vector2(0.0, 32.0)
	box.add_child(result_row)

	result_icon = PRIZE_ICON.new()
	result_icon.visible = false
	result_icon.custom_minimum_size = Vector2(30.0, 30.0)
	result_row.add_child(result_icon)
	result_row.add_child(result_label)

	spin_button = Button.new()
	spin_button.text = "Крутить" if can_spin else "Приходите завтра"
	spin_button.disabled = not can_spin
	spin_button.custom_minimum_size = Vector2(370.0, 64.0)
	spin_button.add_theme_font_size_override("font_size", 28)
	spin_button.add_theme_color_override("font_color", Color("ffffff"))
	spin_button.add_theme_color_override("font_hover_color", Color("ffffff"))
	spin_button.add_theme_color_override("font_pressed_color", Color("e8eeff"))
	spin_button.add_theme_stylebox_override("normal", _flat_box(ACCENT, 16))
	spin_button.add_theme_stylebox_override("hover", _flat_box(ACCENT_HOVER, 16))
	spin_button.add_theme_stylebox_override("pressed", _flat_box(ACCENT_PRESSED, 16))
	spin_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	spin_button.pressed.connect(_spin)
	box.add_child(spin_button)

	var close := Button.new()
	close.text = "Готово"
	close.custom_minimum_size = Vector2(370.0, 64.0)
	close.add_theme_font_size_override("font_size", 26)
	close.add_theme_color_override("font_color", Color("e8eeff"))
	close.add_theme_color_override("font_hover_color", Color("ffffff"))
	close.add_theme_stylebox_override(
		"normal", _flat_box(Color(0.05, 0.07, 0.12, 0.85), 16)
	)
	close.add_theme_stylebox_override("hover", _flat_box(Color(0.1, 0.14, 0.22, 0.95), 16))
	close.add_theme_stylebox_override("pressed", _flat_box(Color(0.08, 0.11, 0.18, 0.95), 16))
	close.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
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


func _flat_box(bg: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.set_corner_radius_all(radius)
	return box


func _spin() -> void:
	if spinning or not can_spin:
		return
	spinning = true
	can_spin = false
	spin_button.disabled = true
	spin_button.text = "Крутим…"
	status_label.text = "Следующее вращение — завтра"
	result_label.text = ""

	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("game", "wheel_date", Time.get_date_string_from_system())
	cfg.save(SAVE_PATH)
	Notifications.refresh_wheel()

	var index := -1
	var blocked := _blocked_indices()
	wheel.set("blocked_indices", blocked)
	wheel.queue_redraw()
	var eligible: Array = []
	for i in SEGMENTS.size():
		if not blocked.has(i):
			eligible.append(i)
	if eligible.is_empty():
		spinning = false
		can_spin = true
		spin_button.disabled = false
		spin_button.text = "Крутить"
		return
	index = eligible[randi() % eligible.size()]
	var step := TAU / float(SEGMENTS.size())
	var middle := (float(index) + 0.5) * step
	var target := -PI * 0.5 - middle + TAU * 4.0
	while target <= wheel.rotation + TAU * 2.0:
		target += TAU

	var tween := create_tween()
	tween.tween_property(wheel, "rotation", target, 3.6).set_trans(
		Tween.TRANS_QUART
	).set_ease(Tween.EASE_OUT)
	await tween.finished

	var prize: Dictionary = SEGMENTS[index]
	_award(prize)
	result_icon.set("kind", prize["type"])
	result_icon.set("amount", prize["amount"])
	result_icon.visible = true
	result_icon.queue_redraw()
	result_label.text = "+%d" % int(prize["amount"])
	spin_button.text = "До завтра"
	spinning = false
	prize_won.emit("+%d" % int(prize["amount"]))


func _award(prize: Dictionary) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	var kind := String(prize["type"])
	var amount := int(prize["amount"])
	match kind:
		"coins":
			cfg.set_value("game", "coins", int(cfg.get_value("game", "coins", 0)) + amount)
		"diamonds":
			cfg.set_value("game", "diamonds", int(cfg.get_value("game", "diamonds", 0)) + amount)
		"hints":
			cfg.set_value("game", "hints", int(cfg.get_value("game", "hints", 0)) + amount)
		"energy":
			# Energy.add сам сохраняет файл; не перезаписываем его старым снимком.
			Energy.add(amount)
			return
	cfg.save(SAVE_PATH)


func _close() -> void:
	closed.emit()
	queue_free()


class Wheel extends Control:
	var segments: Array = []
	var blocked_indices: Array = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		pivot_offset = size * 0.5

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.47
		var step := TAU / float(segments.size())

		for i in segments.size():
			var start := float(i) * step
			var finish := start + step
			var points := PackedVector2Array([center])
			for k in 9:
				var angle := start + (finish - start) * float(k) / 8.0
				points.append(center + Vector2(cos(angle), sin(angle)) * radius)
			var sector_color: Color = segments[i]["color"]
			if blocked_indices.has(i):
				sector_color = sector_color.darkened(0.55)
			draw_colored_polygon(points, sector_color)
			draw_line(
				center,
				center + Vector2(cos(start), sin(start)) * radius,
				Color(0.0, 0.0, 0.0, 0.15),
				2.0
			)

			var mid := (start + finish) * 0.5
			var direction := Vector2(cos(mid), sin(mid))
			PRIZE_ICON.draw_prize(
				self, String(segments[i]["type"]), center + direction * radius * 0.56, 30.0
			)
			draw_string(
				ThemeDB.fallback_font,
				center + direction * radius * 0.80 + Vector2(-40.0, 7.0),
				"+%d" % int(segments[i]["amount"]),
				HORIZONTAL_ALIGNMENT_CENTER,
				80.0,
				18,
				Color("ffffff")
			)

		draw_arc(center, radius, 0.0, TAU, 72, Color("ffd166"), 4.0, true)
		draw_circle(center, 20.0, Color("1b2438"))
		draw_arc(center, 20.0, 0.0, TAU, 32, Color("ffd166"), 3.0, true)


class Pointer extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var cx := size.x * 0.5
		var points := PackedVector2Array([
			Vector2(cx - 12.0, 0.0),
			Vector2(cx + 12.0, 0.0),
			Vector2(cx, 18.0),
		])
		draw_colored_polygon(points, Color("ffd166"))
		draw_polyline(
			PackedVector2Array([points[0], points[1], points[2], points[0]]),
			Color("7a4b10"),
			2.0
		)
