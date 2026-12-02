class_name CropData
extends Resource
## 작물 정의 하나. data/crops/*.tres.
## 물을 준 날만 하루씩 자란다. stage_days 의 합을 채우면 수확할 수 있다.

@export var id: StringName
@export var display_name: String
## 수확하면 얻는 아이템 id.
@export var product_id: StringName
## 성장 단계별로 필요한 날 수. 예: [1, 1, 1, 1] 이면 4일 뒤 수확.
@export var stage_days: PackedInt32Array = PackedInt32Array([1, 1, 1, 1])
## 0이면 수확 후 사라지고, 1 이상이면 그 날 수 뒤 다시 열린다.
@export var regrow_days: int = 0
@export var harvest_count: int = 1
## 수확할 때 하나 더 나올 확률(감자 0.25).
@export var extra_chance: float = 0.0
## 자랄 수 있는 계절(GameClock.Season 값).
@export var seasons: PackedInt32Array = PackedInt32Array([0])
## 다 자란 모습. 비어 있으면 placeholder_color 로 임시 모양을 만든다.
@export var model: PackedScene
## 다 자란 모델을 흙 속으로 내리는 깊이(m, 음수). 당근처럼 뿌리 윗부분만 보여야 할 때.
@export var mature_offset_y: float = 0.0
@export var placeholder_color: Color = Color(0.9, 0.6, 0.3)


func total_days() -> int:
	var total := 0
	for d in stage_days:
		total += d
	return total


## 자란 날 수 → 0(새싹) ~ stage_days.size()(다 자람)
func stage_for_age(age: int) -> int:
	var acc := 0
	for i in stage_days.size():
		acc += stage_days[i]
		if age < acc:
			return i
	return stage_days.size()


func is_mature(age: int) -> bool:
	return age >= total_days()
