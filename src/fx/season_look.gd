extends Node
## 계절 풍경: 땅·풀·나무·덤불·들꽃 색을 계절에 맞게 바꾼다(셰이더 전역 값 4개).
##   season_grass  땅·풀 색(rgb)과 섞는 정도(a). 여름은 짙은 초록, 가을은 황금빛, 겨울은 누런 마른풀
##   season_leaf   나무·덤불 잎 색(rgb)과 섞는 정도(a). 초록 텍셀에만 먹인다(줄기는 그대로)
##   season_snow   눈 덮임(0~1). 겨울에 땅 군데군데와 잎 윗면에 눈
##   season_flowers 들꽃이 남는 비율(0~1)
## 작물은 계절과 상관없이 제 색이다(셰이더의 seasonal 값이 0).

const PRESETS := {
	GameClock.Season.SPRING: {"grass": Color(1, 1, 1, 0), "leaf": Color(1, 1, 1, 0), "snow": 0.0, "flowers": 1.0},
	GameClock.Season.SUMMER: {"grass": Color(0.33, 0.58, 0.2, 0.45), "leaf": Color(0.3, 0.56, 0.2, 0.35), "snow": 0.0, "flowers": 0.75},
	GameClock.Season.FALL: {"grass": Color(0.74, 0.62, 0.34, 0.55), "leaf": Color(1.12, 0.5, 0.17, 0.85), "snow": 0.0, "flowers": 0.25},
	GameClock.Season.WINTER: {"grass": Color(0.86, 0.82, 0.62, 0.6), "leaf": Color(0.42, 0.52, 0.42, 0.65), "snow": 0.85, "flowers": 0.0},
}

var current := -1


func _ready() -> void:
	EventBus.season_changed.connect(func(_s: int) -> void: apply(GameClock.season))
	EventBus.game_loaded.connect(func(_slot: int) -> void: apply(GameClock.season))
	EventBus.day_started.connect(func(_d: int) -> void: apply(GameClock.season))
	apply(GameClock.season)


func apply(season: int) -> void:
	current = season
	var p: Dictionary = PRESETS.get(season, PRESETS[GameClock.Season.SPRING])
	RenderingServer.global_shader_parameter_set(&"season_grass", p["grass"])
	RenderingServer.global_shader_parameter_set(&"season_leaf", p["leaf"])
	RenderingServer.global_shader_parameter_set(&"season_snow", p["snow"])
	RenderingServer.global_shader_parameter_set(&"season_flowers", p["flowers"])
