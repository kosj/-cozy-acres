extends Node
## 게임 언어(한국어/영어) 고르기와 저장.
## 코드의 글은 한국어 원문을 그대로 쓰고 tr("…")로 감싼다. 영어는 locale/en/*.po 에 있다.
## 처음에는 저장된 설정을 쓰고, 없으면 영어로 시작한다(기본 언어 영어, 2026-12-10). 한국어는 설정에서 고른다.

signal language_changed(code: String)

const LANGUAGES := {"en": "English", "ko": "한국어"}  # notr: 언어 이름은 그 언어로 쓴다
const SETTINGS_PATH := "user://settings.cfg"
const FALLBACK := "en"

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


## 처음 켤 때 언어: 기기 언어와 상관없이 영어.
static func detect() -> String:
	return "en"


func _apply(code: String) -> void:
	_language = code
	TranslationServer.set_locale(code)
	# 웹 첫 화면(엔진이 뜨기 전 불러오기 카드)이 같은 언어로 나오게 브라우저에 남긴다(tools/web_shell).
	if OS.has_feature("web"):
		JavaScriptBridge.eval("try{localStorage.setItem('cozyAcresLang','%s')}catch(e){}" % code, true)


func _load_saved() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return ""
	return str(cfg.get_value("general", "language", ""))


## 한국어 조사 고르기: "%s을(를)"처럼 받침에 따라 갈리는 자리를 앞 글자에 맞춘다("달래을(를)" → "달래를").
## 영어 글에는 이런 자리가 없어 그대로다. 알림(HUD)과 창 글(Dialogs._wrap)에서 부른다.
const _JOSA := {"을(를)": ["을", "를"], "를(을)": ["을", "를"], "은(는)": ["은", "는"], "는(은)": ["은", "는"],  # notr
	"이(가)": ["이", "가"], "가(이)": ["이", "가"], "과(와)": ["과", "와"], "와(과)": ["과", "와"],  # notr
	"아(야)": ["아", "야"], "(이)에요": ["이에요", "예요"], "(으)로": ["으로", "로"], "(이)라고": ["이라고", "라고"]}  # notr
static var _josa_re: RegEx


static func josa(text: String) -> String:
	if not text.contains("("):
		return text
	if _josa_re == null:
		var keys := PackedStringArray()
		for k: String in _JOSA:
			keys.append(k.replace("(", "\\(").replace(")", "\\)"))
		_josa_re = RegEx.create_from_string("([\\x{AC00}-\\x{D7A3}0-9A-Za-z])(" + "|".join(keys) + ")")
	var out := ""
	var at := 0
	for m in _josa_re.search_all(text):
		var ch := m.get_string(1)
		var pair: Array = _JOSA[m.get_string(2)]
		var code := ch.unicode_at(0)
		var final := 0
		if code >= 0xAC00 and code <= 0xD7A3:
			final = (code - 0xAC00) % 28
		elif ch.is_valid_int():
			# 숫자 읽는 소리: 1 일, 3 삼, 6 육, 7 칠, 8 팔, 0 영/공 → 받침 있음, 2 이, 4 사, 5 오, 9 구 → 없음
			final = 0 if ch in ["2", "4", "5", "9"] else (8 if ch in ["1", "7", "8"] else 1)
		var key := m.get_string(2)
		var pick: String = pair[0] if final != 0 else pair[1]
		# "(으)로"는 받침이 ㄹ(8)이면 "로"
		if key == "(으)로" and final == 8:  # notr
			pick = "로"  # notr
		out += text.substr(at, m.get_start(2) - at) + pick
		at = m.get_end(2)
	return out + text.substr(at)

