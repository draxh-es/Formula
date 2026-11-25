class_name TrackMinimap
extends Control
## F1 AutoRace PC — Gelişmiş yarış mini haritası (Aşama 14).
##   • Pist çizgisi, start/finish damalı işareti, GP'de turuncu pit yolu
##   • Sarı bayrakta ilgili sektör sarı vurgulanır
##   • Rakip noktaları, Güvenlik Aracı (turuncu elmas), oyuncu en üstte
## cars_data: [{"point": Vector2 (0..1), "color": Color, "radius": float, "player": bool}]

const SECTOR_SAMPLES: int = 60

var _outline: PackedVector2Array = PackedVector2Array()
var _pit_lane: PackedVector2Array = PackedVector2Array()
var _sector_paths: Array[PackedVector2Array] = []
var _start_point: Vector2 = Vector2(-1.0, -1.0)
var _markers: Array[Dictionary] = []
var _safety_car_point: Vector2 = Vector2(-1.0, -1.0)
var _yellow_sector: int = -1
var _spline: TrackSpline
var padding: float = 14.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup_track(spline: TrackSpline, _track_data: Dictionary, is_gp: bool) -> void:
	_spline = spline
	_outline = spline.get_2d_outline_points(180)
	_start_point = spline.world_to_map_point(spline.get_position_at(0.0))
	_sector_paths.clear()
	var length: float = spline.get_total_length()
	for sector: int in range(3):
		var path: PackedVector2Array = PackedVector2Array()
		for i: int in range(SECTOR_SAMPLES + 1):
			var d: float = length * (float(sector) + float(i) / float(SECTOR_SAMPLES)) / 3.0
			path.append(spline.world_to_map_point(spline.get_position_at(d)))
		_sector_paths.append(path)
	_pit_lane = PackedVector2Array()
	if is_gp:
		var entry: float = spline.get_pit_entry_distance()
		var window: float = spline.get_pit_window_length()
		for i: int in range(41):
			_pit_lane.append(spline.world_to_map_point(spline.get_pit_lane_position(entry + window * float(i) / 40.0)))
	queue_redraw()


## safety_car_ratio: 0..1 tur oranı (-1 = pistte değil). yellow_sector: 1..3 (-1 = yok).
func update_markers(cars_data: Array[Dictionary], safety_car_ratio: float, yellow_sector: int) -> void:
	_markers = cars_data
	_yellow_sector = yellow_sector
	if safety_car_ratio >= 0.0 and _spline != null:
		_safety_car_point = _spline.world_to_map_point(_spline.get_position_at(safety_car_ratio * _spline.get_total_length()))
	else:
		_safety_car_point = Vector2(-1.0, -1.0)
	queue_redraw()


func _map(point: Vector2) -> Vector2:
	var map_size: float = minf(size.x, size.y) - padding * 2.0
	var origin: Vector2 = (size - Vector2(map_size, map_size)) * 0.5
	return origin + point * map_size


func _mapped(points: PackedVector2Array, close: bool) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in points:
		result.append(_map(point))
	if close and result.size() > 0:
		result.append(result[0])
	return result


func _draw() -> void:
	if _outline.size() < 3:
		return
	var track: PackedVector2Array = _mapped(_outline, true)
	draw_polyline(track, Color(0.0, 0.0, 0.0, 0.55), 8.0, true)
	draw_polyline(track, Color(0.96, 0.96, 0.98), 4.5, true)
	if _pit_lane.size() > 1:
		draw_polyline(_mapped(_pit_lane, false), Color(1.0, 0.6, 0.15, 0.85), 2.0, true)
	if _yellow_sector >= 1 and _yellow_sector <= _sector_paths.size():
		draw_polyline(_mapped(_sector_paths[_yellow_sector - 1], false), Color(1.0, 0.85, 0.1), 5.5, true)
	if _start_point.x >= 0.0:
		var start: Vector2 = _map(_start_point)
		draw_rect(Rect2(start - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), Color(0.05, 0.05, 0.05))
		draw_rect(Rect2(start - Vector2(4.0, 4.0), Vector2(4.0, 4.0)), Color.WHITE)
		draw_rect(Rect2(start, Vector2(4.0, 4.0)), Color.WHITE)
	if _safety_car_point.x >= 0.0:
		var sc: Vector2 = _map(_safety_car_point)
		var diamond: PackedVector2Array = PackedVector2Array([sc + Vector2(0, -7), sc + Vector2(7, 0), sc + Vector2(0, 7), sc + Vector2(-7, 0)])
		draw_colored_polygon(diamond, Color(1.0, 0.6, 0.05))
		draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), Color.BLACK, 1.2)
	# Önce rakipler, en son oyuncu (üstte görünsün).
	for pass_index: int in range(2):
		for marker: Dictionary in _markers:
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
