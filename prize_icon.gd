extends Control
## Значок приза: монета, алмаз, подсказка, энергия или колесо.

var kind := "coins"
var amount := 0
var badge := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_prize(self, kind, size * 0.5, minf(size.x, size.y) * 0.92)
	if badge:
		draw_circle(Vector2(size.x * 0.82, size.y * 0.18), size.x * 0.12, Color("ffd166"))
		draw_circle(Vector2(size.x * 0.82, size.y * 0.18), size.x * 0.07, Color("ff9f43"))


static func draw_prize(canvas: CanvasItem, prize_kind: String, pos: Vector2, s: float) -> void:
	match prize_kind:
		"coins":
			var r := s * 0.5
			canvas.draw_circle(pos, r, Color("a86f0d"))
			canvas.draw_circle(pos, r * 0.85, Color("f0b429"))
			canvas.draw_circle(pos, r * 0.66, Color("ffd75e"))
			canvas.draw_arc(pos, r * 0.9, 0.0, TAU, 24, Color("c98d18"), maxf(1.0, s * 0.08), true)
		"diamonds":
			var top_left := pos + Vector2(-s * 0.44, s * 0.02)
			var top_mid_left := pos + Vector2(-s * 0.10, -s * 0.46)
			var top_mid_right := pos + Vector2(s * 0.10, -s * 0.46)
			var top_right := pos + Vector2(s * 0.44, s * 0.02)
			canvas.draw_colored_polygon(
				PackedVector2Array([top_left, top_mid_left, top_mid_right, top_right, pos + Vector2(0.0, s * 0.5)]),
				Color("8e44ff")
			)
			canvas.draw_colored_polygon(
				PackedVector2Array([top_left, top_mid_left, pos + Vector2(0.0, s * 0.5)]),
				Color("6a1fd0")
			)
			canvas.draw_colored_polygon(
				PackedVector2Array([top_right, top_mid_right, pos + Vector2(0.0, s * 0.5)]),
				Color("b06cff")
			)
		"energy":
			var bolt := PackedVector2Array([
				pos + Vector2(s * 0.16, -s * 0.48),
				pos + Vector2(-s * 0.30, s * 0.06),
				pos + Vector2(-s * 0.02, s * 0.06),
				pos + Vector2(-s * 0.10, s * 0.48),
				pos + Vector2(s * 0.34, -s * 0.06),
				pos + Vector2(s * 0.06, -s * 0.06),
			])
			canvas.draw_colored_polygon(bolt, Color("7ee7ff"))
			canvas.draw_polyline(
				PackedVector2Array([bolt[0], bolt[1], bolt[2], bolt[3], bolt[4], bolt[5], bolt[0]]),
				Color("2b8aa8"),
				maxf(1.0, s * 0.07)
			)
		"hints":
			var line := Color("ffe8a8")
			var w := maxf(1.5, s * 0.09)
			canvas.draw_arc(
				pos + Vector2(0.0, -s * 0.06), s * 0.28, deg_to_rad(112.0), deg_to_rad(428.0), 20, line, w, true
			)
			canvas.draw_line(pos + Vector2(-s * 0.12, s * 0.21), pos + Vector2(s * 0.12, s * 0.21), line, w, true)
			canvas.draw_line(pos + Vector2(-s * 0.09, s * 0.31), pos + Vector2(s * 0.09, s * 0.31), line, w, true)
			canvas.draw_line(pos + Vector2(-s * 0.05, s * 0.40), pos + Vector2(s * 0.05, s * 0.40), line, w, true)
			for angle in [-2.6, -2.1, -1.57, -1.05, -0.5]:
				var dir := Vector2(cos(angle), sin(angle))
				canvas.draw_line(
					pos + Vector2(0.0, -s * 0.06) + dir * s * 0.36,
					pos + Vector2(0.0, -s * 0.06) + dir * s * 0.45,
					line,
					w,
					true
				)
		"wheel":
			var colors := [
				Color("2d5cb0"), Color("5b2b9e"), Color("1f6f8b"), Color("2b7a4b"),
				Color("8a5f14"), Color("7138bd"), Color("3f5f9e"), Color("9a7218"),
			]
			var radius := s * 0.46
			var step := TAU / float(colors.size())
			for i in colors.size():
				var start := float(i) * step
				var pts := PackedVector2Array([pos])
				for k in 6:
					var angle := start + step * float(k) / 5.0
					pts.append(pos + Vector2(cos(angle), sin(angle)) * radius)
				canvas.draw_colored_polygon(pts, colors[i])
			canvas.draw_arc(pos, radius, 0.0, TAU, 40, Color("ffd166"), maxf(1.5, s * 0.06), true)
			canvas.draw_circle(pos, s * 0.10, Color("1b2438"))
