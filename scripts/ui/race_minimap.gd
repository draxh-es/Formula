class_name RaceMiniMap
extends Control
## F1 AutoRace PC — Yarış mini haritası: kalın beyaz pist çizgisi + araç noktaları.
## markers: [{"point": Vector2 (0..1), "color": Color, "radius": float, "player": bool}]

var outline: PackedVector2Array = PackedVector2Array()
var start_point: Vector2 = Vector2(-1.0, -1.0)
var markers: Array[Dictionary] = []
var padding: float = 14.0


func set_track(spline: TrackSpline) -> void:
	outline = spline.get_2d_outline_points(160)
	start_point = spline.world_to_map_point(spline.get_position_at(0.0))
	queue_redraw()


func set_markers(new_markers: Array[Dictionary]) -> void:
	markers = new_markers
	queue_redraw()


func _map(point: Vector2) -> Vector2:
	var map_size: float = minf(size.x, size.y) - padding * 2.0
	var origin: Vector2 = (size - Vector2(map_size, map_size)) * 0.5
	return origin + point * map_size


func _draw() -> void:
	if outline.size() < 3:
		return
	var points: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in outline:
		points.append(_map(point))
	points.append(points[0])
	draw_polyline(points, Color(0.0, 0.0, 0.0, 0.55), 8.0, true)
	draw_polyline(points, Color(0.96, 0.96, 0.98), 4.5, true)
	if start_point.x >= 0.0:
		var start: Vector2 = _map(start_point)
		draw_rect(Rect2(start - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), Color(0.05, 0.05, 0.05))
		draw_rect(Rect2(start - Vector2(4.0, 4.0), Vector2(4.0, 4.0)), Color.WHITE)
		draw_rect(Rect2(start, Vector2(4.0, 4.0)), Color.WHITE)
	# Önce rakipler, en son oyuncu (üstte görünsün).
	for pass_index: int in range(2):
		for marker: Dictionary in markers:
			var is_player_marker: bool = bool(marker.get("player", false))
			if (pass_index == 0) == is_player_marker:
				continue
			var at: Vector2 = _map(marker.get("point", Vector2.ZERO))
			var radius: float = float(marker.get("radius", 4.0))
			if is_player_marker:
				draw_circle(at, radius + 2.5, Color(0.88, 0.02, 0.0))
				draw_circle(at, radius, Color(1.0, 0.84, 0.0))
			else:
				draw_circle(at, radius + 1.2, Color(0.0, 0.0, 0.0, 0.7))
				draw_circle(at, radius, marker.get("color", Color.WHITE))
