class_name Settings
extends Object
## 기기에 남기는 설정(user://settings.cfg, [general] 칸). 언어(Locale), 화질(Quality), 소리 크기(AudioDirector).
## 저장 파일(게임 진행)과 따로 둔다: 새 게임을 해도 설정은 그대로다.

const PATH := "user://settings.cfg"
const SECTION := "general"


static func read(key: String, default: Variant = null) -> Variant:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return default
	return cfg.get_value(SECTION, key, default)


static func write(key: String, value: Variant) -> void:
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	cfg.set_value(SECTION, key, value)
	cfg.save(PATH)
