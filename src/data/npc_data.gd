class_name NpcData
extends Resource
## 마을 사람 한 명의 정의: 이름, 모델, 선물 취향, 하루 일과.
## 대사는 data/dialogue.csv 에 npc id 로 따로 둔다.

@export var id: StringName
@export var display_name: String
## 이름표 밑에 붙는 짧은 소개. 예: "잡화점 주인"
@export var role: String
## 모델 파일 경로. 웹에서는 마을 에셋이 따로 받는 묶음(town.pck)에 들어 있어서,
## 시작할 때 불러오지 않고 마을을 만들 때 Npc 가 경로로 불러온다(ContentPacks 참고).
@export_file("*.glb", "*.tscn") var model_path: String
## 모델이 없을 때 임시 모습 색, 대화창 이름표 색.
@export var color := Color(0.6, 0.5, 0.4)
@export var walk_speed := 1.6
## 걷기 동작이 발 미끄러짐 없이 맞는 이동 속도(m/s).
@export var walk_anim_speed := 1.4

## 목소리 높이(1 = 기준). 인사·감탄과 대화 글이 찍힐 때 나는 웅얼거림에 쓴다.
@export_range(0.5, 1.6) var voice_pitch := 1.0

@export_group("생일·결혼")
## 생일: 계절(0 봄 ~ 3 겨울, -1 없음)과 날. 그날 선물은 호감도가 세 배로 오른다.
@export var birthday_season := -1
@export var birthday_day := 0
## 결혼할 수 있는 사람(어른 주민). 8하트에서 꽃다발을 받으면 사귀고, 10하트에서 나무 기러기로 청혼한다.
@export var marriageable := false

@export_group("선물")
@export var loved: PackedStringArray
@export var liked: PackedStringArray
@export var disliked: PackedStringArray

@export_group("일과")
## 밤에 들어가 있는 집 문 표식 이름. 첫 일과 전, 마지막 "inside" 뒤에는 보이지 않는다.
@export var home: StringName
## 한 줄에 하나: "HH:MM 표식이름 [inside]". 시각이 되면 그 표식으로 걸어간다.
## inside 가 붙으면 도착해서 안으로 들어간다(사라진다).
@export var schedule: PackedStringArray
## 비 오는 날 일과. 비어 있으면 평소 일과를 쓴다.
@export var rain_schedule: PackedStringArray
## 가게 주인이면 계산대 표식 이름. 영업시간에 여기 서 있으면 말을 걸 때 "물건 사기"를 고를 수 있다.
@export var shop_marker: StringName
## 말을 걸 때 고를 수 있는 일거리. "tools" 면 도구 손보기(PlayerState.UPGRADES).
@export var service: StringName


## 모델을 불러온다. 파일이 아직 없으면(웹에서 마을 묶음을 받기 전) null.
func load_model() -> PackedScene:
	if model_path.is_empty() or not ResourceLoader.exists(model_path):
		return null
	return ResKeep.load_kept(model_path) as PackedScene


## 선물 반응: &"loved", &"liked", &"disliked", &"neutral"
func taste(item_id: StringName) -> StringName:
	var key := String(item_id)
	if loved.has(key):
		return &"loved"
	if liked.has(key):
		return &"liked"
	if disliked.has(key):
		return &"disliked"
	return &"neutral"


## 오늘 일과를 [{"t": 분, "to": 표식, "inside": bool}] 로 돌려준다(시각 순).
func steps(raining: bool) -> Array[Dictionary]:
	var src := rain_schedule if raining and not rain_schedule.is_empty() else schedule
	var out: Array[Dictionary] = []
	for line in src:
		var parts := line.strip_edges().split(" ", false)
		if parts.size() < 2:
			continue
		var hm := parts[0].split(":")
		out.append({
			"t": int(hm[0]) * 60 + int(hm[1]),
			"to": StringName(parts[1]),
			"inside": parts.size() > 2 and parts[2] == "inside",
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["t"] < b["t"])
	return out
