class_name IconGlyph
extends Control
## F1 AutoRace PC — Kodla çizilen basit vektör ikonlar (harici görsel YOK).
## Türler: home, race (damalı bayrak), garage (anahtar), design (fırça), drivers (kask), shop (kutu),
## missions (liste), leagues (kupa), vip (taç), settings (dişli), play (üçgen), coin, diamond, target, lock, star.

var kind: String = "home"
var color: Color = Color.WHITE


func _init(icon_kind: String = "home", icon_color: Color = Color.WHITE, icon_size: float = 28.0) -> void:
	kind = icon_kind
	color = icon_color
	custom_minimum_size = Vector2(icon_size, icon_size)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_icon(icon_kind: String, icon_color: Color) -> void:
	kind = icon_kind
	color = icon_color
	queue_redraw()


func _draw() -> void:
	var s: float = minf(size.x, size.y)
	var o: Vector2 = (size - Vector2(s, s)) * 0.5
	var w: float = maxf(s * 0.085, 1.5)
	match kind:
		"home":
			_poly(o, s, [Vector2(0.5, 0.12), Vector2(0.9, 0.48), Vector2(0.78, 0.48), Vector2(0.78, 0.88), Vector2(0.22, 0.88), Vector2(0.22, 0.48), Vector2(0.1, 0.48)])
			draw_rect(Rect2(o + Vector2(0.42, 0.62) * s, Vector2(0.16, 0.26) * s), Color(0, 0, 0, 0.55))
		"race":
			draw_line(o + Vector2(0.18, 0.1) * s, o + Vector2(0.18, 0.92) * s, color, w)
			var cell: float = 0.16
			for row: int in range(3):
				for col: int in range(4):
					var filled: bool = (row + col) % 2 == 0
					var rect: Rect2 = Rect2(o + Vector2(0.22 + col * cell, 0.12 + row * cell) * s, Vector2(cell, cell) * s)
					draw_rect(rect, color if filled else Color(color, 0.25))
		"garage":
			draw_line(o + Vector2(0.22, 0.78) * s, o + Vector2(0.62, 0.38) * s, color, w * 1.6)
			draw_arc(o + Vector2(0.7, 0.3) * s, s * 0.17, deg_to_rad(110), deg_to_rad(400), 18, color, w * 1.3)
			draw_circle(o + Vector2(0.2, 0.8) * s, s * 0.07, color)
		"design":
			draw_line(o + Vector2(0.78, 0.14) * s, o + Vector2(0.42, 0.56) * s, color, w * 1.5)
			_poly(o, s, [Vector2(0.38, 0.52), Vector2(0.5, 0.64), Vector2(0.3, 0.88), Vector2(0.12, 0.88), Vector2(0.16, 0.72)])
		"drivers":
			draw_circle(o + Vector2(0.5, 0.48) * s, s * 0.34, color)
			draw_rect(Rect2(o + Vector2(0.3, 0.4) * s, Vector2(0.48, 0.14) * s), Color(0.05, 0.06, 0.08, 0.9))
			draw_rect(Rect2(o + Vector2(0.18, 0.72) * s, Vector2(0.64, 0.12) * s), color)
		"shop":
			_poly(o, s, [Vector2(0.12, 0.36), Vector2(0.88, 0.36), Vector2(0.82, 0.88), Vector2(0.18, 0.88)])
			draw_rect(Rect2(o + Vector2(0.08, 0.24) * s, Vector2(0.84, 0.14) * s), color.lightened(0.15))
			draw_rect(Rect2(o + Vector2(0.44, 0.24) * s, Vector2(0.12, 0.64) * s), Color(0, 0, 0, 0.45))
		"missions":
			for i: int in range(3):
				var y: float = 0.22 + i * 0.28
				draw_circle(o + Vector2(0.2, y) * s, s * 0.07, color)
				draw_line(o + Vector2(0.36, y) * s, o + Vector2(0.88, y) * s, color, w * 1.2)
		"leagues":
			_poly(o, s, [Vector2(0.24, 0.12), Vector2(0.76, 0.12), Vector2(0.7, 0.42), Vector2(0.58, 0.54), Vector2(0.42, 0.54), Vector2(0.3, 0.42)])
			draw_arc(o + Vector2(0.24, 0.26) * s, s * 0.12, deg_to_rad(90), deg_to_rad(270), 10, color, w)
			draw_arc(o + Vector2(0.76, 0.26) * s, s * 0.12, deg_to_rad(-90), deg_to_rad(90), 10, color, w)
			draw_rect(Rect2(o + Vector2(0.45, 0.54) * s, Vector2(0.1, 0.18) * s), color)
			draw_rect(Rect2(o + Vector2(0.3, 0.72) * s, Vector2(0.4, 0.14) * s), color)
		"vip":
			_poly(o, s, [Vector2(0.12, 0.3), Vector2(0.32, 0.52), Vector2(0.5, 0.2), Vector2(0.68, 0.52), Vector2(0.88, 0.3), Vector2(0.8, 0.78), Vector2(0.2, 0.78)])
			draw_rect(Rect2(o + Vector2(0.2, 0.8) * s, Vector2(0.6, 0.08) * s), color)
		"settings":
			var c: Vector2 = o + Vector2(0.5, 0.5) * s
			for i: int in range(8):
				var a: float = TAU * float(i) / 8.0
				draw_line(c + Vector2(cos(a), sin(a)) * s * 0.26, c + Vector2(cos(a), sin(a)) * s * 0.44, color, w * 1.6)
			draw_circle(c, s * 0.3, color)
			draw_circle(c, s * 0.12, Color(0.05, 0.06, 0.08, 0.95))
		"play":
			_poly(o, s, [Vector2(0.26, 0.14), Vector2(0.86, 0.5), Vector2(0.26, 0.86)])
		"coin":
			draw_circle(o + Vector2(0.5, 0.5) * s, s * 0.42, color)
			draw_circle(o + Vector2(0.5, 0.5) * s, s * 0.3, color.darkened(0.25))
		"diamond":
			_poly(o, s, [Vector2(0.5, 0.1), Vector2(0.88, 0.42), Vector2(0.5, 0.9), Vector2(0.12, 0.42)])
			draw_line(o + Vector2(0.12, 0.42) * s, o + Vector2(0.88, 0.42) * s, color.lightened(0.4), w * 0.7)
		"target":
			draw_arc(o + Vector2(0.5, 0.5) * s, s * 0.4, 0.0, TAU, 32, color, w)
			draw_arc(o + Vector2(0.5, 0.5) * s, s * 0.24, 0.0, TAU, 24, color, w)
			draw_circle(o + Vector2(0.5, 0.5) * s, s * 0.08, color)
		"lock":
			draw_arc(o + Vector2(0.5, 0.42) * s, s * 0.2, PI, TAU, 14, color, w * 1.3)
			draw_rect(Rect2(o + Vector2(0.24, 0.42) * s, Vector2(0.52, 0.44) * s), color)
		"star":
			var points: Array = []
			for i: int in range(10):
				var a: float = -PI * 0.5 + TAU * float(i) / 10.0
				var r: float = 0.44 if i % 2 == 0 else 0.19
				points.append(Vector2(0.5 + cos(a) * r, 0.52 + sin(a) * r))
			_poly(o, s, points)
		_:
			draw_circle(o + Vector2(0.5, 0.5) * s, s * 0.3, color)


func _poly(origin: Vector2, s: float, points: Array) -> void:
	var packed: PackedVector2Array = PackedVector2Array()
	for p: Variant in points:
		packed.append(origin + (p as Vector2) * s)
	draw_colored_polygon(packed, color)
