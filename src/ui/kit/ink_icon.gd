@tool
class_name InkIcon
extends Control
## 먹선으로 그린 작은 그림. 그림 파일이 없어 어떤 배율에서도 선명하다.
## 선 굵기는 칸 크기에 맞춰 바뀐다(24px에서 2px).

enum Kind { COIN, SUN, RAIN, CLOUD, NOTEBOOK, TALK, GIFT, CHECK, DROP, MOON, KEY, TAP, MENU }

@export var kind := Kind.COIN:
	set(v):
		kind = v
		queue_redraw()
@export var ink := Color("#26352B"):
	set(v):
		ink = v
		queue_redraw()
## 그림 안에서 바뀌는 글자(KEY 아이콘의 글쇠 이름)
@export var text := "":
	set(v):
		text = v
		queue_redraw()
@export var filled := true:
	set(v):
		filled = v
		queue_redraw()


func _init(k: Kind = Kind.COIN, px: float = 24.0) -> void:
	kind = k
	custom_minimum_size = Vector2(px, px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _draw() -> void:
	var s := minf(size.x, size.y)
	var o := (size - Vector2(s, s)) * 0.5
	var w := maxf(1.5, s / 12.0)
	var c := o + Vector2(s, s) * 0.5
	match kind:
		Kind.COIN:
			draw_circle(c, s * 0.42, Look.BRASS)
			_ring(c, s * 0.42, w)
			_ring(c, s * 0.27, w * 0.6, Color(ink, 0.55))
			draw_line(c + Vector2(0, -s * 0.13), c + Vector2(0, s * 0.13), ink, w * 0.8, true)
		Kind.SUN:
			draw_circle(c, s * 0.22, Look.BRASS)
			_ring(c, s * 0.22, w)
			for i in 8:
				var d := Vector2.from_angle(TAU * i / 8.0 + 0.2)
				draw_line(c + d * s * 0.32, c + d * s * 0.45, ink, w, true)
		Kind.CLOUD, Kind.RAIN:
			var cc := c + (Vector2(0, -s * 0.1) if kind == Kind.RAIN else Vector2.ZERO)
			_cloud(cc, s, w)
			if kind == Kind.RAIN:
				for i in 3:
					var p := cc + Vector2((i - 1) * s * 0.2, s * 0.24)
					draw_line(p, p + Vector2(-s * 0.06, s * 0.16), Look.RAIN, w * 1.1, true)
		Kind.MOON:
			# 초승달: 큰 원의 왼쪽 호 + 두 끝을 잇는 안쪽 곡선(2차 베지어)
			var pts := PackedVector2Array()
			var r := s * 0.38
			for i in 21:
				var t := lerpf(PI * 0.25, PI * 1.75, i / 20.0)
				pts.append(c + Vector2(cos(t), sin(t)) * r)
			var top := pts[pts.size() - 1]
			var bottom := pts[0]
			var ctrl := c + Vector2(-r * 0.95, 0)
			for i in range(1, 20):
				var t := i / 20.0
				pts.append(top.lerp(ctrl, t).lerp(ctrl.lerp(bottom, t), t))
			draw_colored_polygon(pts, Look.BRASS)
			pts.append(pts[0])
			draw_polyline(pts, ink, w, true)
		Kind.NOTEBOOK:
			var r := Rect2(o + Vector2(s * 0.2, s * 0.14), Vector2(s * 0.62, s * 0.74))
			draw_rect(r, Look.PAGE)
			draw_rect(r, ink, false, w)
			draw_line(Vector2(r.position.x + s * 0.14, r.position.y), Vector2(r.position.x + s * 0.14, r.end.y), Look.SEAL, w * 0.7)
			for i in 3:
				var y := r.position.y + r.size.y * (0.35 + i * 0.2)
				draw_line(Vector2(r.position.x + s * 0.22, y), Vector2(r.end.x - s * 0.08, y), Color(ink, 0.6), w * 0.6)
			for i in 3:
				var p := Vector2(r.position.x, r.position.y + r.size.y * (0.2 + i * 0.3))
				_ring(p, s * 0.06, w * 0.7)
		Kind.TALK:
			var r := Rect2(o + Vector2(s * 0.12, s * 0.16), Vector2(s * 0.76, s * 0.52))
			var pts := _round_rect(r, s * 0.14)
			var tail := PackedVector2Array([Vector2(r.position.x + s * 0.2, r.end.y - 1), Vector2(r.position.x + s * 0.16, r.end.y + s * 0.2), Vector2(r.position.x + s * 0.4, r.end.y - 1)])
			if filled:
				draw_colored_polygon(pts, Look.PAGE)
				draw_colored_polygon(tail, Look.PAGE)
			pts.append(pts[0])
			draw_polyline(pts, ink, w, true)
			draw_polyline(tail, ink, w, true)
		Kind.GIFT:
			var r := Rect2(o + Vector2(s * 0.16, s * 0.36), Vector2(s * 0.68, s * 0.5))
			draw_rect(r, Look.KRAFT_LIGHT if filled else Color(0, 0, 0, 0))
			draw_rect(Rect2(r.position.x + r.size.x * 0.42, r.position.y, r.size.x * 0.16, r.size.y), Look.SEAL)
			draw_rect(r, ink, false, w)
			var top := r.position + Vector2(r.size.x * 0.5, 0)
			draw_arc(top + Vector2(-s * 0.1, -s * 0.06), s * 0.1, 0, TAU, 16, ink, w, true)
			draw_arc(top + Vector2(s * 0.1, -s * 0.06), s * 0.1, 0, TAU, 16, ink, w, true)
		Kind.CHECK:
			var pts := PackedVector2Array([c + Vector2(-s * 0.3, 0), c + Vector2(-s * 0.08, s * 0.24), c + Vector2(s * 0.34, -s * 0.26)])
			draw_polyline(pts, Look.SPROUT, w * 1.6, true)
		Kind.DROP:
			var pts := PackedVector2Array()
			for i in 21:
				var t := lerpf(-PI * 0.15, PI * 1.15, i / 20.0)
				pts.append(c + Vector2(0, s * 0.12) + Vector2(cos(t), sin(t)) * s * 0.26)
			pts.append(c + Vector2(0, -s * 0.42))
			draw_colored_polygon(pts, Look.RAIN)
			pts.append(pts[0])
			draw_polyline(pts, ink, w, true)
		Kind.KEY:
			# 글쇠 모양: 흰 종이 사각형 + 아래 두꺼운 그림자
			var r := Rect2(o + Vector2(s * 0.06, s * 0.08), Vector2(s * 0.88, s * 0.78))
			draw_rect(Rect2(r.position + Vector2(0, s * 0.08), r.size), ink)
			draw_rect(r, Look.PAGE)
			draw_rect(r, ink, false, w * 0.8)
			if text != "":
				var font := Look.HAND
				var fs := int(s * 0.62)
				var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
				draw_string(font, Vector2(r.get_center().x - ts.x * 0.5, r.get_center().y + font.get_ascent(fs) * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
		Kind.MENU:
			# 손으로 그은 세 줄
			for i in 3:
				var y := o.y + s * (0.28 + i * 0.22)
				draw_line(Vector2(o.x + s * 0.18, y + (i - 1) * 0.6), Vector2(o.x + s * 0.82, y - (i - 1) * 0.4), ink, w * 1.2, true)
		Kind.TAP:
			# 터치 행동 버튼 모양
			draw_circle(c + Vector2(0, s * 0.06), s * 0.4, ink)
			draw_circle(c, s * 0.4, Look.KRAFT_LIGHT)
			_ring(c, s * 0.4, w)
			draw_circle(c, s * 0.12, ink)


func _ring(c: Vector2, r: float, w: float, color: Color = Color(0, 0, 0, 0)) -> void:
	draw_arc(c, r, 0.0, TAU, maxi(16, int(r * 2.0)), ink if color.a == 0.0 else color, w, true)


func _cloud(c: Vector2, s: float, w: float) -> void:
	var pts := PackedVector2Array()
	var bumps := [[Vector2(-0.2, 0.04), 0.16, PI * 0.5, PI * 1.5], [Vector2(-0.04, -0.08), 0.2, PI * 1.05, PI * 1.85], [Vector2(0.2, 0.0), 0.15, PI * 1.4, PI * 2.5]]
	for b in bumps:
		var bc: Vector2 = c + b[0] * s
		for i in 9:
			var t := lerpf(b[2], b[3], i / 8.0)
			pts.append(bc + Vector2(cos(t), sin(t)) * b[1] * s)
	pts.append(c + Vector2(s * 0.2, s * 0.15))
	pts.append(c + Vector2(-s * 0.2, s * 0.2))
	draw_colored_polygon(pts, Look.PAGE)
	pts.append(pts[0])
	draw_polyline(pts, ink, w, true)


func _round_rect(r: Rect2, rad: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var corners := [[r.position + Vector2(rad, rad), PI], [Vector2(r.end.x - rad, r.position.y + rad), PI * 1.5], [r.end - Vector2(rad, rad), 0.0], [Vector2(r.position.x + rad, r.end.y - rad), PI * 0.5]]
	for k in corners:
		for i in 5:
			var t: float = k[1] + PI * 0.5 * i / 4.0
			pts.append(k[0] + Vector2(cos(t), sin(t)) * rad)
	return pts
