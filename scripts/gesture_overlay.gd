extends Control
class_name GestureOverlay

var points := PackedVector2Array()
var color := Color("#9af2ac")
var cursor := Vector2.ZERO
var show_cursor := false
var radar_players: Array = []
var radar_ball := Vector2.ZERO
var radar_enabled := true

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	if show_cursor:
		draw_arc(cursor, 16.0, 0.0, TAU, 32, Color(0.65, 1.0, 0.7, 0.9), 2.5, true)
		draw_circle(cursor, 3.5, color)
	if points.size() >= 2:
		draw_polyline(points, Color(0.02, 0.1, 0.12, 0.65), 10.0, true)
		draw_polyline(points, color, 4.5, true)
		var end := points[points.size()-1]
		var heading := (end - points[maxi(0, points.size()-3)]).normalized()
		if heading.length() > 0.0:
			draw_polyline(PackedVector2Array([end-heading*18.0+heading.orthogonal()*10.0, end, end-heading*18.0-heading.orthogonal()*10.0]), color, 4.0, true)
	if radar_enabled:
		var r := Rect2(Vector2(size.x*0.5-63, size.y-94), Vector2(126, 72))
		draw_style_box(_radar_style(), r)
		var pitch := r.grow(-6)
		draw_rect(pitch, Color(0.8,0.9,0.86,0.5), false, 1.0)
		var center := pitch.get_center()
		draw_line(Vector2(center.x,pitch.position.y),Vector2(center.x,pitch.end.y),Color(0.8,0.9,0.86,0.5),1.0,true)
		draw_arc(center, 8, 0, TAU, 24, Color(0.8,0.9,0.86,0.5),1.0,true)
		for p in radar_players:
			var pos: Vector2 = p.pos
			draw_circle(_radar_point(pos,pitch),2.9,Color("#83baff") if p.team==0 else Color("#ff9675"))
		draw_circle(_radar_point(radar_ball,pitch),3.3,Color.WHITE)

func _radar_point(pos: Vector2, rect: Rect2) -> Vector2:
	return rect.position + Vector2(clampf((52.5-pos.y)/105.0,0,1)*rect.size.x,clampf((pos.x+34.0)/68.0,0,1)*rect.size.y)

func _radar_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color=Color(0.015,0.075,0.085,0.84)
	s.set_corner_radius_all(8)
	return s
