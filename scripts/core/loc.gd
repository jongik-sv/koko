class_name Loc
extends RefCounted
## 한국어 · 영어 (2026-12-12 사용자: "이제 한국어, 영어 둘다 되게도 해줘").
## 한국어 글을 그대로 열쇠로 쓰고 영어는 LocEn.EN 표에서 찾는다 (없으면 한국어 그대로).
##   코드의 글:  Loc.f("가방 %d / %d", [a, b])   (형식 글 통째가 열쇠)
##   상수 표(직업·무기·장비·적 이름 등)는 한국어 그대로 두고 보여 줄 때 Loc.t(이름).
##   Label·Button 의 글이 열쇠와 똑같으면 Godot 가 알아서 바꾼다 (TranslationServer).
## 언어는 저장(Save.data.lang)에 두고, 처음에는 OS 언어. 시험: --lang=en
## 바꾸면 화면을 다시 불러온다 (보이는 글을 하나하나 다시 그리지 않는다).
## 알려진 한계: 협동에서 방장이 만들어 보낸 글(알림 등)은 방장 언어로 온다.

static var lang := "ko"
static var _tr: Translation
## --loc-audit: 영어 표에 없어 한국어로 남은 글을 모은다 (번역 빠짐 점검용)
static var audit_on := false
static var missing := {}


## 저장된 언어(비면 OS 언어)를 쓴다. --lang= 이 있으면 그것이 먼저
static func apply(pref: String) -> void:
	var l := pref
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			l = a.get_slice("=", 1)
		elif a == "--loc-audit":
			audit_on = true
	if l not in ["ko", "en"]:
		l = "ko" if OS.get_locale_language() == "ko" else "en"
	lang = l
	if _tr == null:
		_tr = LocTr.new()
		_tr.locale = "en"
	# 한국어일 때는 번역을 빼 둔다 (빼지 않으면 대체 언어 en 으로 떨어져 한국어 화면에도 영어가 나온다)
	if lang == "en":
		if not TranslationServer.get_loaded_locales().has("en"):
			TranslationServer.add_translation(_tr)
	else:
		TranslationServer.remove_translation(_tr)
	TranslationServer.set_locale(lang)


## 끝낼 때 번역을 먼저 뺀다 (스크립트 번역이 TranslationServer 에 남은 채 끝나면 종료 중 충돌) — Save._exit_tree
static func shutdown() -> void:
	if _tr != null:
		TranslationServer.remove_translation(_tr)
		_tr = null


static func t(s: String) -> String:
	if lang != "en":
		return s
	if LocEn.EN.has(s):
		return LocEn.EN[s]
	if not has_hangul(s):
		return s
	if _cache.has(s):
		return _cache[s]
	var out := _pieces(s)
	if _cache.size() > 4000:
		_cache.clear()
	_cache[s] = out
	if audit_on and has_hangul(out):
		missing[s] = out
	return out


## 표에 통째로 없는 글 (이름을 이어 붙인 글 · "피해 +8%" 같은 효과 글): 한글 덩어리마다 표에서 찾아 바꾼다.
## 덩어리가 통째로 없으면 낱말을 앞에서부터 가장 길게 맞는 열쇠로 나눈다. 모르는 낱말은 한국어로 남는다
static var _cache := {}
static var _re: RegEx


static func _pieces(s: String) -> String:
	if _re == null:
		_re = RegEx.create_from_string("[\\x{AC00}-\\x{D7A3}\\x{3131}-\\x{318E}]+(?: [\\x{AC00}-\\x{D7A3}\\x{3131}-\\x{318E}]+)*")
	var out := ""
	var at := 0
	for m in _re.search_all(s):
		out += s.substr(at, m.get_start() - at) + _phrase(m.get_string())
		at = m.get_end()
	return out + s.substr(at)


static func _phrase(p: String) -> String:
	if LocEn.EN.has(p):
		return LocEn.EN[p]
	var w := p.split(" ")
	var parts: Array[String] = []
	var i := 0
	while i < w.size():
		var hit := false
		for j in range(w.size(), i, -1):
			var k := " ".join(w.slice(i, j))
			if LocEn.EN.has(k) and str(LocEn.EN[k]) != "":
				parts.append(LocEn.EN[k])
				i = j
				hit = true
				break
		if not hit:
			parts.append(w[i])
			i += 1
	return " ".join(parts)


## Label·Button 자동 번역도 Loc.t 를 탄다 (이어 붙인 글까지)
class LocTr extends Translation:
	func _get_message(src: StringName, _ctx: StringName) -> StringName:
		var s := String(src)
		var o := Loc.t(s)
		return StringName(o) if o != s else &""


static func has_hangul(s: String) -> bool:
	for i in s.length():
		var c := s.unicode_at(i)
		if (c >= 0xAC00 and c <= 0xD7A3) or (c >= 0x3131 and c <= 0x318E):
			return true
	return false


## 형식 글: 형식도, 글로 된 값(직업·무기·장비 이름 등)도 바꾼 뒤 채운다.  Loc.f("%s 장착", [이름])
static func f(fmt: String, args: Variant) -> String:
	var a: Array = args if args is Array else [args]
	if lang == "en":
		a = a.map(func(x: Variant) -> Variant: return t(str(x)) if (x is String or x is StringName) else x)
	return t(fmt) % a


static func en() -> bool:
	return lang == "en"
