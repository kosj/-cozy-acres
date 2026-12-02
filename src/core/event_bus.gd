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

# 저장
signal game_saved(slot: int)
signal game_loaded(slot: int)

# 설정
signal quality_changed(preset: int)
signal input_mode_changed(is_touch: bool)

@warning_ignore_restore("unused_signal")
