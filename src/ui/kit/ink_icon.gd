@tool
class_name InkIcon
extends Control
## 먹선으로 그린 작은 그림. 그림 파일이 없어 어떤 배율에서도 선명하다.
## 선 굵기는 칸 크기에 맞춰 바뀐다(24px에서 2px).

enum Kind { COIN, SUN, RAIN, CLOUD, NOTEBOOK, TALK, GIFT, CHECK, DROP, MOON, KEY, TAP, MENU, BAG, JOURNAL, SNOW }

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


## 날씨 그림: 비·눈·맑음(밤이면 달).
static func weather_kind(weather: StringName, night: bool) -> Kind:
	if weather == &"rain":
		return Kind.RAIN
	if weather == &"snow":
		return Kind.SNOW
	return Kind.MOON if night else Kind.SUN


func _init(k: Kind = Kind.COIN, px: float = 24.0) -> void:
	kind = k
	custom_minimum_size = Vector2(px, px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


## 그림을 화면 크기 그대로 작은 텍스처에 한 번 구워 두고 그 뒤로는 그 한 장만 그린다(2026-12 성능).
## 먹선 그림 하나가 선·원·다각형 10여 개라 그리기 호출도 10여 번이었다. HUD 단추 그림만으로 한 프레임 그리기 호출
## 189번 중 50번 가까이를 썼다(tests/perf_breakdown --counts). 처음 한두 프레임은 굽는 동안 선으로 그린다.
## 굽는 열쇠: 그림 종류·화면 픽셀 크기·잉크색·글자·채움. 창 크기가 바뀌면 새로 굽는다.
static var cache_enabled := true
static var _cache := {}
static var _holder: Node
static var _premult: CanvasItemMaterial
var _baking := false
var _waiting := false


func _draw() -> void:
	if cache_enabled and not _baking and not Engine.is_editor_hint():
		var tex := _baked()
		if tex:
			material = _premult
			draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false)
			return
		material = null
	_draw_lines()


## 구운 그림(아직 굽는 중이거나 구울 수 없으면 null)
func _baked() -> Texture2D:
	if size.x < 1.0 or size.y < 1.0 or not is_inside_tree() or DisplayServer.get_name() == "headless":
		return null
	var sc := get_viewport().get_final_transform().get_scale() * get_global_transform_with_canvas().get_scale()
	var px := Vector2i(ceili(size.x * sc.x), ceili(size.y * sc.y))
	if px.x < 2 or px.y < 2 or px.x > 512 or px.y > 512:
		return null
	var key := "%d|%d|%d|%s|%s|%s" % [kind, px.x, px.y, ink.to_html(), text, filled]
	var e: Dictionary = _cache.get(key, {})
	if e.is_empty():
		if _holder == null or not is_instance_valid(_holder):
			_holder = Node.new()
			_holder.name = "InkIconCache"
			get_tree().root.add_child.call_deferred(_holder)
		if _premult == null:
			_premult = CanvasItemMaterial.new()
			_premult.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
		if _cache.size() > 256:
			for k in _cache:
				(_cache[k]["vp"] as Node).queue_free()
			_cache.clear()
		var vp := SubViewport.new()
		vp.size = px
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var baker := InkIcon.new(kind, minf(size.x, size.y))
		baker._baking = true
		baker.ink = ink
		baker.text = text
		baker.filled = filled
		baker.size = size
		# 화면 픽셀 크기로 키워 그린다(뷰포트 canvas_transform 은 트리에 들어가기 전에 못 바꾼다)
		baker.scale = Vector2(float(px.x) / size.x, float(px.y) / size.y)
		vp.add_child(baker)
		_holder.add_child.call_deferred(vp)
		e = {"vp": vp, "frame": Engine.get_frames_drawn()}
		_cache[key] = e
	if Engine.get_frames_drawn() < int(e["frame"]) + 3:
		_redraw_later()
		return null
	return (e["vp"] as SubViewport).get_texture()


func _redraw_later() -> void:
	if _waiting:
		return
	_waiting = true
	for i in 4:
		await get_tree().process_frame
		if not is_inside_tree():
			_waiting = false
			return
	_waiting = false
	queue_redraw()


func _draw_lines() -> void:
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
		Kind.SNOW:
			# 구름 + 아래 눈송이 세 개
			var cc := c + Vector2(0, -s * 0.1)
			_cloud(cc, s, w)
			for i in 3:
				var p := cc + Vector2((i - 1) * s * 0.22, s * 0.3)
				for k in 3:
					var d := Vector2.from_angle(PI * k / 3.0) * s * 0.07
					draw_line(p - d, p + d, Look.RAIN, w * 0.8, true)
		Kind.BAG:
			# 천 가방: 둥근 몸통 + 덮개 + 끈
			var body := Rect2(o + Vector2(s * 0.16, s * 0.34), Vector2(s * 0.68, s * 0.52))
			var pts := _round_rect(body, s * 0.12)
			draw_colored_polygon(pts, Look.KRAFT_LIGHT)
			pts.append(pts[0])
			draw_polyline(pts, ink, w, true)
			draw_arc(c + Vector2(0, -s * 0.12), s * 0.2, PI, TAU, 16, ink, w, true)
			var flap := PackedVector2Array([body.position, body.position + Vector2(body.size.x, 0), Vector2(c.x, body.position.y + s * 0.2)])
			draw_colored_polygon(flap, Look.KRAFT)
			flap.append(flap[0])
			draw_polyline(flap, ink, w, true)
			draw_circle(Vector2(c.x, body.position.y + s * 0.2), s * 0.05, Look.SEAL)
		Kind.JOURNAL:
			# 끈으로 묶은 공책 + 작은 새싹
			var r := Rect2(o + Vector2(s * 0.18, s * 0.12), Vector2(s * 0.64, s * 0.78))
			draw_rect(r, Look.SPROUT.lerp(Look.PAGE, 0.55))
			draw_rect(r, ink, false, w)
			draw_line(Vector2(r.position.x + s * 0.1, r.position.y), Vector2(r.position.x + s * 0.1, r.end.y), ink, w * 0.7)
			var stem := Vector2(c.x + s * 0.04, r.position.y + r.size.y * 0.66)
			draw_line(stem, stem + Vector2(0, -s * 0.24), Look.SPROUT.darkened(0.3), w, true)
			draw_circle(stem + Vector2(-s * 0.08, -s * 0.22), s * 0.07, Look.SPROUT)
			draw_circle(stem + Vector2(s * 0.08, -s * 0.26), s * 0.07, Look.SPROUT)
			draw_line(Vector2(r.position.x, r.position.y + r.size.y * 0.5), Vector2(r.end.x, r.position.y + r.size.y * 0.5), Look.SEAL, w * 0.8)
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
