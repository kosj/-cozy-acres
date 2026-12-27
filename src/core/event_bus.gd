extends Node
## 시스템 간 통신용 전역 시그널 모음.
## 시스템끼리 서로를 직접 참조하지 않고, 여기 시그널을 보내고 받기만 한다.
## 예: GameClock이 day_ended를 보내면 작물 성장, NPC 일과, 자동 저장이 각자 반응한다.

@warning_ignore_start("unused_signal")

# 시간
signal day_started(day: int)
signal day_ended(day: int)
signal time_changed(minutes: int)
signal season_changed(season: int)

# 농사·월드
signal tile_changed(cell: Vector2i)

# 인벤토리·경제
signal item_added(item_id: StringName, amount: int)
signal item_removed(item_id: StringName, amount: int)
signal hotbar_selected(index: int)
signal money_changed(total: int)

# 플레이어 행동과 화면 안내
## 지금 상호작용하면 무슨 일이 일어나는지 (빈 문자열이면 숨김). 예: "수확", "출하 상자"
signal prompt_changed(text: String)
signal toast(text: String)
signal tool_used(tool: int, cell: Vector2i, success: bool)
## 파티클 효과 요청. kind: dirt, water, stone, wood, leaf, sparkle
signal fx_requested(kind: StringName, cell: Vector2i)
signal crop_harvested(crop_id: StringName, cell: Vector2i)
signal crop_planted(crop_id: StringName, cell: Vector2i)
## 상점에서 산 물건, 출하 상자에 넣은 물건 (튜토리얼·통계용)
signal item_bought(item_id: StringName, count: int)
signal item_shipped(item_id: StringName, count: int)
signal open_shop
signal request_sleep
## 하루 정산 화면에 보여 줄 내용: {"date": String, "sales": Array[{name, count, price}], "total": int, "passed_out": bool}
signal show_day_summary(summary: Dictionary)
signal day_summary_closed
## 한 해 돌아보기 창(YearBook.review)
signal show_year_review(review: Dictionary)
signal year_review_closed

# 저장
signal game_saved(slot: int)
signal game_loaded(slot: int)

# 설정
signal quality_changed(preset: int)
signal input_mode_changed(is_touch: bool)

## 축제 놀이(FestivalGame)가 시작되거나(true) 끝났다(false). 화면 정보·길 안내·손에 든 도구·앞을 가리는 깃발 줄이 비켜난다.
signal stage_changed(playing: bool)

@warning_ignore_restore("unused_signal")
