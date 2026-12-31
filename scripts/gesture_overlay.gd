extends Control
class_name GestureOverlay

var points := PackedVector2Array()
var color := Color("#9af2ac")
var cursor := Vector2.ZERO
var show_cursor := false
var radar_players: Array = []
var radar_ball := Vector2.ZERO
var radar_enabled := true
var raised := false
var portrait := false
var bottom_inset := 0.0
var attack_dir := -1.0
const RAISED_COLOR := Color("#ffd166")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	if show_cursor:
		draw_arc(cursor, 16.0, 0.0, TAU, 32, Color(0.65, 1.0, 0.7, 0.9), 2.5, true)
		draw_circle(cursor, 3.5, color)
	if points.size() >= 2:
		var ink := RAISED_COLOR if raised else color
		draw_polyline(points, Color(0.02, 0.1, 0.12, 0.65), 10.0, true)
		draw_polyline(points, ink, 4.5, true)
		var end := points[points.size()-1]
		var heading := (end - points[maxi(0, points.size()-3)]).normalized()
		if heading.length() > 0.0:
			draw_polyline(PackedVector2Array([end-heading*18.0+heading.orthogonal()*10.0, end, end-heading*18.0-heading.orthogonal()*10.0]), ink, 4.0, true)
		# Above the fingertip, so the hand does not hide it.
		var text := "Elevado" if raised else "Raso"
		var font := get_theme_default_font()
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		var at := Vector2(clampf(end.x-width*0.5, 8.0, size.x-width-8.0), maxf(40.0, end.y-64.0))
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 8, Color(0.02,0.1,0.12,0.9))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, ink)
	if radar_enabled:
		var r := Rect2(Vector2(size.x*0.5-63, size.y-94-bottom_inset), Vector2(126, 72))
		if portrait:
			r = Rect2(Vector2(size.x-108, size.y-152-bottom_inset), Vector2(92, 136))
		draw_style_box(_radar_style(), r)
		var pitch := r.grow(-6)
		draw_rect(pitch, Color(0.8,0.9,0.86,0.5), false, 1.0)
		var center := pitch.get_center()
		if portrait:
			draw_line(Vector2(pitch.position.x,center.y),Vector2(pitch.end.x,center.y),Color(0.8,0.9,0.86,0.5),1.0,true)
		else:
			draw_line(Vector2(center.x,pitch.position.y),Vector2(center.x,pitch.end.y),Color(0.8,0.9,0.86,0.5),1.0,true)
		draw_arc(center, 8, 0, TAU, 24, Color(0.8,0.9,0.86,0.5),1.0,true)
		for p in radar_players:
			var pos: Vector2 = p.pos
			draw_circle(_radar_point(pos,pitch),2.9,Color("#83baff") if p.team==0 else Color("#ff9675"))
		draw_circle(_radar_point(radar_ball,pitch),3.3,Color.WHITE)

func _radar_point(pos: Vector2, rect: Rect2) -> Vector2:
	if portrait:
		# Same heading as the camera: the user always attacks upwards.
		return rect.position + Vector2(clampf((34.0-pos.x*attack_dir)/68.0,0,1)*rect.size.x,clampf((52.5-pos.y*attack_dir)/105.0,0,1)*rect.size.y)
	return rect.position + Vector2(clampf((52.5-pos.y)/105.0,0,1)*rect.size.x,clampf((pos.x+34.0)/68.0,0,1)*rect.size.y)

func _radar_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color=Color(0.015,0.075,0.085,0.84)
	s.set_corner_radius_all(8)
	return s
