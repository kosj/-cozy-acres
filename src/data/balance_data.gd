class_name BalanceData
extends Resource
## 게임 난이도를 정하는 수치를 한곳에 모은다. data/balance/default.tres.
## 작물 가격·성장일은 data/crops, data/items 에 있고, 여기는 그 밖의 규칙 수치다.
## 기준값과 근거는 docs/balance.md, 자동 검사는 tests/balance/ 를 본다.
## 수치를 바꾸면 tests/balance/balance_test.tscn 을 돌려 난이도 곡선이 기준 범위 안인지 확인한다.

@export_group("시작")
@export var start_money := 500
## 처음 가방에 드는 씨앗 (아이템 id → 개수)
@export var start_seeds := {&"turnip_seeds": 15}

@export_group("하루")
## 현실 몇 초가 게임 1분인가. 0.7초면 06:00~26:00 하루가 14분이다.
@export var seconds_per_game_minute := 0.7
## 이 시각(분) 이후에 자면 다음 날 기력이 줄어든다. 24:00 = 1440.
@export var late_bed_minutes := 24 * 60
## 26:00에 쓰러졌을 때 다음 날 기력 비율. 24:00~26:00 사이에 자면 1.0 → 이 값으로 선형으로 준다.
@export var pass_out_energy_ratio := 0.5
## 쓰러지면 잃는 돈 비율과 상한.
@export var pass_out_money_ratio := 0.1
@export var pass_out_money_cap := 1000

@export_group("기력과 도구")
@export var max_energy := 270
## 괭이·도끼·곡괭이·물뿌리개 한 번에 드는 기력.
@export var tool_energy := 2
## 맨손으로 잡초 뽑기 기력.
@export var weed_energy := 0
## 물뿌리개 한 번 채우면 줄 수 있는 칸 수.
@export var water_capacity := 40

@export_group("날씨")
## 계절별 비 올 확률 (봄, 여름, 가을, 겨울).
@export var rain_chance := PackedFloat32Array([0.183, 0.15, 0.183, 0.0])
## 겨울에 눈 오는 날 비율(보기만 바뀐다)
@export var snow_chance := 0.22
## 첫해 봄 날짜별 고정 날씨. 비우면 확률대로. 기준 게임처럼 3일에 첫 비를 보여 줘 자동 물주기를 알려 준다.
@export var first_spring_weather := {1: &"sunny", 2: &"sunny", 3: &"rain", 4: &"sunny", 5: &"sunny"}

@export_group("호감도")
@export var points_per_heart := 250
@export var max_hearts := 10
@export var talk_points := 20
@export var gift_points := {&"loved": 80, &"liked": 45, &"neutral": 20, &"disliked": -20, &"hated": -40}
## 한 사람에게 하루 1번, 한 주(7일)에 이만큼까지 선물할 수 있다.
@export var gifts_per_week := 2
## 한 주에 선물을 꽉 채워 주면 다음 주 첫날 더해 주는 점수.
@export var full_week_gift_bonus := 10
## 만난 적 있는 사람과 하루 동안 말을 안 하면 줄어드는 점수. 이 하트 이상이면 줄지 않는다.
@export var decay_per_day := 2
@export var decay_stop_hearts := 10


func energy_after_sleep(bed_minutes: int, passed_out: bool) -> int:
	if passed_out:
		return int(max_energy * pass_out_energy_ratio)
	if bed_minutes <= late_bed_minutes:
		return max_energy
	var t := clampf(float(bed_minutes - late_bed_minutes) / float(GameClock.DAY_END_MINUTES - late_bed_minutes), 0.0, 1.0)
	return int(max_energy * lerpf(1.0, pass_out_energy_ratio, t))


func pass_out_penalty(money: int) -> int:
	return mini(int(money * pass_out_money_ratio), pass_out_money_cap)
