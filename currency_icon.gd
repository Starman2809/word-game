extends Control
## Значок валюты: картинка из assets или нарисованный запасной вариант.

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
	elif kind == "diamond":
		var pts := PackedVector2Array([
			Vector2(s * 0.18, s * 0.34),
			Vector2(s * 0.34, s * 0.14),
			Vector2(s * 0.66, s * 0.14),
			Vector2(s * 0.82, s * 0.34),
			Vector2(s * 0.50, s * 0.90),
		])
		draw_colored_polygon(pts, Color("8e44ff"))
		draw_colored_polygon(
			PackedVector2Array([
				Vector2(s * 0.18, s * 0.34),
				Vector2(s * 0.50, s * 0.34),
				Vector2(s * 0.50, s * 0.90),
			]),
			Color("6a1fd0")
		)
		draw_colored_polygon(
			PackedVector2Array([
				Vector2(s * 0.50, s * 0.34),
				Vector2(s * 0.82, s * 0.34),
				Vector2(s * 0.50, s * 0.90),
			]),
			Color("b06cff")
		)
		draw_colored_polygon(
			PackedVector2Array([
				Vector2(s * 0.18, s * 0.34),
				Vector2(s * 0.34, s * 0.14),
				Vector2(s * 0.50, s * 0.34),
			]),
			Color("c99bff")
		)
		draw_colored_polygon(
			PackedVector2Array([
				Vector2(s * 0.50, s * 0.34),
				Vector2(s * 0.66, s * 0.14),
				Vector2(s * 0.82, s * 0.34),
			]),
			Color("a05cff")
		)
	else:
		# Энергия: молния.
		var bolt := PackedVector2Array([
			Vector2(s * 0.58, s * 0.06),
			Vector2(s * 0.24, s * 0.56),
			Vector2(s * 0.45, s * 0.56),
			Vector2(s * 0.36, s * 0.94),
			Vector2(s * 0.78, s * 0.44),
			Vector2(s * 0.56, s * 0.44),
		])
		draw_colored_polygon(bolt, Color("7ee7ff"))
		var inner := PackedVector2Array([
			Vector2(s * 0.55, s * 0.18),
			Vector2(s * 0.33, s * 0.54),
			Vector2(s * 0.49, s * 0.54),
			Vector2(s * 0.42, s * 0.82),
			Vector2(s * 0.68, s * 0.46),
			Vector2(s * 0.53, s * 0.46),
		])
		draw_colored_polygon(inner, Color("d8f6ff"))
