extends Node
## 게임 언어(한국어/영어) 고르기와 저장.
## 코드의 글은 한국어 원문을 그대로 쓰고 tr("…")로 감싼다. 영어는 locale/en/*.po 에 있다.
## 처음에는 저장된 설정을, 없으면 기기(웹은 브라우저) 언어를 보고 고른다: 한국어면 ko, 아니면 en.

signal language_changed(code: String)

const LANGUAGES := {"ko": "한국어", "en": "English"}  # notr: 언어 이름은 그 언어로 쓴다
const SETTINGS_PATH := "user://settings.cfg"
const FALLBACK := "ko"

var _language := FALLBACK


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var saved := _load_saved()
	if LANGUAGES.has(saved):
		_apply(saved)
	else:
		_apply(detect())


func language() -> String:
	return _language


func is_english() -> bool:
	return _language == "en"


## 언어를 바꾼다. save 가 false 면 설정 파일에 남기지 않는다(테스트용).
func set_language(code: String, save := true) -> void:
	if not LANGUAGES.has(code):
		code = FALLBACK
	var changed := code != _language
	_apply(code)
	if save:
		var cfg := ConfigFile.new()
		cfg.load(SETTINGS_PATH)
		cfg.set_value("general", "language", code)
		cfg.save(SETTINGS_PATH)
	if changed:
		language_changed.emit(code)


## 기기 언어로 고른다. 한국어가 아니면 영어.
static func detect() -> String:
	return "ko" if OS.get_locale_language() == "ko" else "en"


func _apply(code: String) -> void:
	_language = code
	TranslationServer.set_locale(code)


func _load_saved() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return ""
	return str(cfg.get_value("general", "language", ""))
