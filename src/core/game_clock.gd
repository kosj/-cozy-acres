extends Node
## 게임 안의 시간과 날짜.
## 하루는 06:00에 시작해 26:00(다음 날 새벽 2시)에 강제로 끝난다.
## 기본값은 현실 1초 = 게임 1분이라 하루가 약 20분이다.
## 10분마다 EventBus.time_changed를 보낸다.

enum Season { SPRING, SUMMER, FALL, WINTER }

const DAY_START_MINUTES := 6 * 60
const DAY_END_MINUTES := 26 * 60
const DAYS_PER_SEASON := 28
## 한국어 원문. 화면에 보일 때는 season_name()으로 옮긴다.
const SEASON_NAMES := ["봄", "여름", "가을", "겨울"]

## 현실 1초에 흐르는 게임 분. 기본은 Balance.data.seconds_per_game_minute 의 역수(0.7초 → 약 1.43분).
## 디버그 때 높이면 빨리 감기가 된다.
var game_minutes_per_second: float = 1.0

var day: int = 1
var season: Season = Season.SPRING
var year: int = 1
var minutes: int = DAY_START_MINUTES
var running: bool = false

var _accum: float = 0.0
## 창이 포커스를 잃어서 우리가 멈췄는지. 메뉴가 멈춘 것은 풀지 않기 위해 구분한다.
var _paused_by_focus := false
## 마지막 하루가 26:00에 쓰러져서 끝났는지.
var passed_out := false
## 마지막 하루가 끝난 시각(분). 늦게 잘수록 다음 날 기력이 덜 찬다.
var ended_at_minutes := DAY_START_MINUTES


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	game_minutes_per_second = default_speed()


## 밸런스 수치에 맞는 시간 속도(게임 분/현실 초).
## 하루 길이 설정(메뉴): Balance.seconds_per_game_minute(0.7초, 하루 14분)에 곱하는 빠르기.
## 기본 "보통"은 하루 10분. 밭일·마을 다녀오기를 다 해도 하루의 절반쯤이라(tests/balance/day_budget) 14분은 빈 시간이 길었다.
const DAY_LENGTHS := {"long": 1.0, "normal": 1.4, "short": 2.0}
const DEFAULT_DAY_LENGTH := "normal"


static func day_length() -> String:
	var v := str(Settings.read("day_length", DEFAULT_DAY_LENGTH))
	return v if DAY_LENGTHS.has(v) else DEFAULT_DAY_LENGTH


## 하루 길이를 바꾼다(바로 적용).
func set_day_length(key: String) -> void:
	if not DAY_LENGTHS.has(key):
		return
	Settings.write("day_length", key)
	game_minutes_per_second = default_speed()


## 하루(6시~26시)가 현실 몇 분인지
static func day_minutes(key: String) -> float:
	return 20.0 * 60.0 * Balance.data.seconds_per_game_minute / float(DAY_LENGTHS[key]) / 60.0


func default_speed() -> float:
	return float(DAY_LENGTHS[day_length()]) / maxf(Balance.data.seconds_per_game_minute, 0.01)


func _process(delta: float) -> void:
	if not running:
		return
	_accum += delta * game_minutes_per_second
	while _accum >= 1.0:
		_accum -= 1.0
		minutes += 1
		if minutes % 10 == 0:
			EventBus.time_changed.emit(minutes)
		if minutes >= DAY_END_MINUTES:
			end_day(true)
			return


func _notification(what: int) -> void:
	# 브라우저 탭이 가려지거나 창이 포커스를 잃으면 시간을 멈춘다.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if running and is_inside_tree() and not get_tree().paused:
			get_tree().paused = true
			_paused_by_focus = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		if is_inside_tree() and _paused_by_focus:
			get_tree().paused = false
			_paused_by_focus = false


func start_day() -> void:
	minutes = DAY_START_MINUTES
	_accum = 0.0
	running = true
	EventBus.day_started.emit(day)
	EventBus.time_changed.emit(minutes)


## 하던 하루를 그 시각부터 이어 간다(하루 중간 저장을 불러왔을 때).
## day_started 는 보내지 않는다: 아침 일(편지·의뢰·애정 정리)은 저장하기 전에 이미 했다.
func resume_day() -> void:
	_accum = 0.0
	running = true
	EventBus.time_changed.emit(minutes)


## 잠자리에 들거나 26:00이 되면 호출된다.
## 날짜를 먼저 넘긴 뒤 day_ended(끝난 날)를 보낸다. 그래야 이 시그널에서 저장하면 다음 날 아침으로 저장된다.
func end_day(fainted: bool = false) -> void:
	running = false
	passed_out = fainted
	ended_at_minutes = minutes
	var finished_day := day
	var season_changed := false
	day += 1
	if day > DAYS_PER_SEASON:
		day = 1
		season = ((season + 1) % 4) as Season
		season_changed = true
		if season == Season.SPRING:
			year += 1
	EventBus.day_ended.emit(finished_day)
	if season_changed:
		EventBus.season_changed.emit(season)


## 시즌을 넘어 이어지는 날 번호(0부터). 주(7일) 계산에 쓴다.
func total_days() -> int:
	return (year - 1) * DAYS_PER_SEASON * 4 + int(season) * DAYS_PER_SEASON + day - 1


## 06:00 = 0.0, 26:00 = 1.0. 하늘색과 조명 보간에 쓴다.
func get_day_fraction() -> float:
	return clampf(float(minutes - DAY_START_MINUTES) / float(DAY_END_MINUTES - DAY_START_MINUTES), 0.0, 1.0)


func format_time() -> String:
	var hour := floori(minutes / 60.0) % 24
	return "%02d:%02d" % [hour, minutes % 60]


## 예: "1년차 봄 5일" / "Spring 5, Year 1"
func format_date() -> String:
	return tr("{year}년차 {season} {day}일").format({"year": year, "season": season_name(), "day": day})


## 지금 계절 이름(고른 언어로).
func season_name(s: int = -1) -> String:
	return tr(SEASON_NAMES[season if s < 0 else s])


## 새 게임: 1년차 봄 1일 아침, 멈춘 채로.
func reset() -> void:
	day = 1
	season = Season.SPRING
	year = 1
	minutes = DAY_START_MINUTES
	running = false
	passed_out = false
	_accum = 0.0


func to_dict() -> Dictionary:
	return {"day": day, "season": season, "year": year}


func from_dict(d: Dictionary) -> void:
	day = int(d.get("day", 1))
	season = int(d.get("season", 0)) as Season
	year = int(d.get("year", 1))
	minutes = DAY_START_MINUTES
	running = false
