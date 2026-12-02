class_name HeartRow
extends Control
## 호감도 하트 줄. value(0~10)만큼 하트를 채운다. 마지막 칸은 남은 비율만큼 옅게 채운다.
## 그림 파일 없이 하트 곡선을 직접 그려서 어떤 화면 배율에서도 선명하다.

const COUNT := 10
const FULL := Color(0.86, 0.28, 0.34)
const EMPTY := Color(0.36, 0.26, 0.22, 0.35)
const OUTLINE := Color(0.32, 0.18, 0.14, 0.8)

@export var value := 0.0:
	set(v):
		value = clampf(v, 0.0, COUNT)
		queue_redraw()
@export var heart_size := 20.0
@export var gap := 4.0

var _shape := PackedVector2Array()


func _ready() -> void:
	custom_minimum_size = Vector2(COUNT * (heart_size + gap) - gap, heart_size)
	# 하트 곡선 x = 16 sin³t, y = 13 cos t − 5 cos 2t − 2 cos 3t − cos 4t 를 칸 크기에 맞춘다.
	for i in 28:
		var t := TAU * i / 28.0
		var x := 16.0 * pow(sin(t), 3)
		var y := 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)
		_shape.append(Vector2(x, -y) / 34.0 * heart_size)


func _draw() -> void:
	for i in COUNT:
		var center := Vector2(i * (heart_size + gap) + heart_size * 0.5, heart_size * 0.48)
		var pts := PackedVector2Array()
		for p in _shape:
			pts.append(center + p)
		var fill := clampf(value - i, 0.0, 1.0)
		draw_colored_polygon(pts, EMPTY)
		if fill > 0.0:
			draw_colored_polygon(pts, Color(FULL, 0.35 + 0.65 * fill) if fill < 1.0 else FULL)
		pts.append(pts[0])
		draw_polyline(pts, OUTLINE, 1.5, true)
