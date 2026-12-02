@tool
class_name PaperStyle
extends StyleBox
## 종이 한 장을 그리는 StyleBox. 그림 파일 없이 선과 다각형으로 그려 어떤 화면 배율에서도 선명하다.
## - 손그림 테두리(wobble): 모서리가 조금씩 흔들린다. 같은 크기면 늘 같은 모양(seed).
## - 먹 그림자: 흐리지 않고 아래로 밀린 그림자.
## - 결(grain): 크라프트지 섬유 무늬를 바둑판처럼 깐다.
## - 아래끝 톱니(전표), 위쪽 철(일력), 가로줄·여백선(공책), 구멍(꼬리표), 형광펜 띠.

enum Edge { STRAIGHT, ZIGZAG }

@export var fill := Color("#D4B587")
@export var grain: Texture2D
@export var grain_color := Color(0.35, 0.22, 0.1, 0.0)
@export var outline := Color("#26352B")
@export var outline_width := 2.0
@export var shadow := Color(0.149, 0.208, 0.169, 0.36)
@export var shadow_offset := Vector2(0, 4)
@export var corner := 3.0
## 테두리가 흔들리는 정도(px)
@export var wobble := 0.7
@export var seed := 1
@export var bottom_edge := Edge.STRAIGHT
@export var tooth := 12.0
## 일력 철(위쪽 띠). 높이가 0이면 없다.
@export var binding := Color(0, 0, 0, 0)
@export var binding_height := 0.0
## 공책 가로줄. 간격이 0이면 없다.
@export var rule_spacing := 0.0
@export var rule_color := Color(0.45, 0.6, 0.78, 0.55)
@export var rule_top := 0.0
## 공책 여백선(왼쪽에서 떨어진 거리). 0이면 없다.
@export var margin_x := 0.0
@export var margin_color := Color(0.75, 0.3, 0.25, 0.55)
## 꼬리표 구멍 자리(왼쪽 위에서). x가 음수면 없다.
@export var hole := Vector2(-1, -1)
## 형광펜 띠로 그린다(테두리·그림자 없음).
@export var marker := false
## 그리는 상자를 이만큼(px) 밖으로 키운다(초점 테두리처럼 단추 바깥에 둘러 그릴 때)
@export var grow := 0.0


func _draw(ci: RID, rect: Rect2) -> void:
	var rs := RenderingServer
	if grow != 0.0:
		rect = rect.grow(grow)
	if marker:
		_draw_marker(ci, rect)
		return
	var pts := _outline_points(rect)
	if shadow.a > 0.0 and shadow_offset != Vector2.ZERO:
		var sh := PackedVector2Array()
		for p in pts:
			sh.append(p + shadow_offset)
		rs.canvas_item_add_polygon(ci, sh, PackedColorArray([shadow]))
	rs.canvas_item_add_polygon(ci, pts, PackedColorArray([fill]))
	if grain and grain_color.a > 0.0:
		var size := grain.get_size()
		var uvs := PackedVector2Array()
		for p in pts:
			uvs.append((p + Vector2(seed * 97, seed * 61)) / size)
		rs.canvas_item_set_default_texture_repeat(ci, RenderingServer.CANVAS_ITEM_TEXTURE_REPEAT_ENABLED)
		rs.canvas_item_add_polygon(ci, pts, PackedColorArray([grain_color]), uvs, grain.get_rid())
	if rule_spacing > 0.0:
		var y := rect.position.y + rule_top
		while y < rect.end.y - 6.0:
			rs.canvas_item_add_line(ci, Vector2(rect.position.x + 2, y), Vector2(rect.end.x - 2, y), rule_color, 1.0)
			y += rule_spacing
	if margin_x > 0.0:
		var x := rect.position.x + margin_x
		for dx in [0.0, 3.0]:
			rs.canvas_item_add_line(ci, Vector2(x + dx, rect.position.y + 2), Vector2(x + dx, rect.end.y - 2), margin_color, 1.0)
	if binding_height > 0.0:
		var band := Rect2(rect.position, Vector2(rect.size.x, binding_height))
		rs.canvas_item_add_rect(ci, band, binding)
		# 철에 박힌 쇠못 두 개
		var stud := binding.darkened(0.45)
		for fx in [0.22, 0.78]:
			rs.canvas_item_add_circle(ci, band.position + Vector2(band.size.x * fx, band.size.y * 0.5), 2.5, stud)
		rs.canvas_item_add_line(ci, Vector2(rect.position.x, band.end.y), Vector2(rect.end.x, band.end.y), outline, 1.5)
	if hole.x >= 0.0:
		# 꼬리표 구멍: 덧댄 고리 + 뚫린 구멍 + 위로 빠져나가는 노끈
		var c := rect.position + hole
		var ring := fill.lightened(0.25)
		rs.canvas_item_add_circle(ci, c, 8.0, ring)
		_circle_line(ci, c, 8.0, Color(outline, 0.7), 1.0)
		rs.canvas_item_add_circle(ci, c, 4.0, Color(outline, 0.9))
		var twine := PackedVector2Array()
		var top := Vector2(c.x - 14.0, rect.position.y - 26.0)
		for i in 9:
			var t := i / 8.0
			var a := c.lerp(Vector2(c.x + 10.0, c.y - 10.0), t)
			var b := Vector2(c.x + 10.0, c.y - 10.0).lerp(top, t)
			twine.append(a.lerp(b, t))
		rs.canvas_item_add_polyline(ci, twine, PackedColorArray([Color("#8A6A43")]), 2.5, true)
	if outline.a > 0.0 and outline_width > 0.0:
		var closed := pts.duplicate()
		closed.append(pts[0])
		rs.canvas_item_add_polyline(ci, closed, PackedColorArray([outline]), outline_width, true)


## 모서리를 둥글린 사각형 둘레를 따라 점을 찍고 조금씩 흔든다.
func _outline_points(rect: Rect2) -> PackedVector2Array:
	var r := minf(corner, minf(rect.size.x, rect.size.y) * 0.5)
	var pts := PackedVector2Array()
	var step := 14.0
	var zig := bottom_edge == Edge.ZIGZAG
	# 위쪽 (왼→오)
	_edge(pts, rect.position + Vector2(r, 0), Vector2(rect.end.x - r, rect.position.y), step)
	_arc(pts, Vector2(rect.end.x - r, rect.position.y + r), r, -PI * 0.5, 0.0)
	# 오른쪽 (위→아래)
	var bottom_y := rect.end.y - (0.0 if not zig else 0.0)
	_edge(pts, Vector2(rect.end.x, rect.position.y + r), Vector2(rect.end.x, bottom_y - (0.0 if zig else r)), step)
	if zig:
		# 아래쪽 톱니 (오→왼)
		var n := maxi(2, int(rect.size.x / tooth))
		var w := rect.size.x / n
		for i in range(n, -1, -1):
			var x := rect.position.x + i * w
			pts.append(Vector2(x, rect.end.y - (0.0 if i % 2 == 0 else tooth * 0.5)))
	else:
		_arc(pts, Vector2(rect.end.x - r, rect.end.y - r), r, 0.0, PI * 0.5)
		_edge(pts, Vector2(rect.end.x - r, rect.end.y), Vector2(rect.position.x + r, rect.end.y), step)
		_arc(pts, Vector2(rect.position.x + r, rect.end.y - r), r, PI * 0.5, PI)
	# 왼쪽 (아래→위)
	_edge(pts, Vector2(rect.position.x, rect.end.y - (0.0 if zig else r)), Vector2(rect.position.x, rect.position.y + r), step)
	_arc(pts, Vector2(rect.position.x + r, rect.position.y + r), r, PI, PI * 1.5)
	if wobble > 0.0:
		var center := rect.get_center()
		for i in pts.size():
			var n := _noise(i)
			var dir := (pts[i] - center).normalized()
			pts[i] += dir * n * wobble
	return _dedupe(pts)


func _edge(pts: PackedVector2Array, a: Vector2, b: Vector2, step: float) -> void:
	var n := maxi(1, int(a.distance_to(b) / step))
	for i in n:
		pts.append(a.lerp(b, float(i) / n))


func _arc(pts: PackedVector2Array, c: Vector2, r: float, from: float, to: float) -> void:
	if r < 0.5:
		pts.append(c)
		return
	var n := maxi(2, int(r / 2.0))
	for i in n + 1:
		var t := lerpf(from, to, float(i) / n)
		pts.append(c + Vector2(cos(t), sin(t)) * r)


## 점 번호마다 정해진 -1..1 값. 이웃끼리 비슷해서 선이 부드럽게 흔들린다.
func _noise(i: int) -> float:
	var a := _hash(i / 3)
	var b := _hash(i / 3 + 1)
	var t := float(i % 3) / 3.0
	return lerpf(a, b, t * t * (3.0 - 2.0 * t))


func _hash(i: int) -> float:
	var x := sin(float(i) * 12.9898 + float(seed) * 78.233) * 43758.5453
	return (x - floorf(x)) * 2.0 - 1.0


func _dedupe(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		if out.is_empty() or out[out.size() - 1].distance_squared_to(p) > 0.25:
			out.append(p)
	if out.size() > 2 and out[0].distance_squared_to(out[out.size() - 1]) < 0.25:
		out.remove_at(out.size() - 1)
	return out


## 형광펜으로 그은 띠: 위아래가 살짝 기울고 양 끝이 거칠다.
func _draw_marker(ci: RID, rect: Rect2) -> void:
	var top := rect.position.y + rect.size.y * 0.18
	var bottom := rect.end.y - rect.size.y * 0.12
	var left := rect.position.x - 2.0
	var right := rect.end.x + 2.0
	var pts := PackedVector2Array([
		Vector2(left + 3, top + 1), Vector2(right - 2, top - 1),
		Vector2(right + 2, lerpf(top, bottom, 0.35)), Vector2(right - 1, lerpf(top, bottom, 0.7)),
		Vector2(right + 1, bottom - 1), Vector2(left + 1, bottom + 1),
		Vector2(left - 2, lerpf(top, bottom, 0.6)), Vector2(left + 1, lerpf(top, bottom, 0.3)),
	])
	RenderingServer.canvas_item_add_polygon(ci, pts, PackedColorArray([fill]))


func _circle_line(ci: RID, c: Vector2, r: float, color: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in 25:
		var t := TAU * i / 24.0
		pts.append(c + Vector2(cos(t), sin(t)) * r)
	RenderingServer.canvas_item_add_polyline(ci, pts, PackedColorArray([color]), width, true)
