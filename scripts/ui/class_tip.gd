class_name ClassTip
extends PanelContainer
## 직업 카드 설명 풍선. Godot 기본 툴팁(크고 늦게 뜸) 대신, 카드에 마우스를 올리면 바로 카드 위(자리가 없으면 아래)에 뜬다.
## 직업 색 테두리, 작은 글씨 한 줄씩. 화면 밖으로 나가지 않게 위치를 맞춘다.
## 터치: 카드를 누르면 잠깐(2.5초) 보였다가 사라진다.

const W := 236.0
## 궁극기 한 줄 (Player.cast_ult 의 알림 줄과 같은 내용)
const ULT_LINE := {
	"rune_surge": "재사용 대기 절반, 투사체 증가",
	"iron_citadel": "3초 무적·도발, 주변 적을 끌어모아 0.5초마다 내려찍음",
	"execution_dance": "3초 회피 100%, 적을 끌어당기며 약한 적부터 20번 벰",
	"doom_toll": "종이 여러 번 울려 주변 적을 모두 때리고 기절시킴",
	"radiant_fall": "2초 동안 빛기둥이 강한 적부터 내리꽂힘",
	"legion": "강력한 해골 기사 10기가 6초 동안 싸웁니다",
}

var _v: VBoxContainer
var _sb: StyleBoxFlat
var _hide_at := -1.0
var _cls := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_level = true
	z_index = 100
	_sb = StyleBoxFlat.new()
	_sb.bg_color = Color(0.06, 0.05, 0.1, 0.97)
	_sb.set_border_width_all(1)
	_sb.set_corner_radius_all(5)
	_sb.content_margin_left = 8
	_sb.content_margin_right = 8
	_sb.content_margin_top = 5
	_sb.content_margin_bottom = 6
	_sb.shadow_color = Color(0, 0, 0, 0.55)
	_sb.shadow_size = 5
	add_theme_stylebox_override("panel", _sb)
	_v = VBoxContainer.new()
	_v.add_theme_constant_override("separation", 1)
	_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_v)
	custom_minimum_size = Vector2(W, 0)
	hide()


func _line(text: String, sz: int, c: Color) -> void:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = sz
	ls.font_color = c
	ls.outline_size = 2
	ls.outline_color = Color(0.03, 0.02, 0.06)
	l.label_settings = ls
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(W - 16.0, 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_v.add_child(l)


## 카드(화면 좌표 rect) 옆에 직업 설명을 띄운다. touch 면 잠깐만
func show_for(cls: String, card: Rect2, touch := false) -> void:
	_hide_at = (Time.get_ticks_msec() / 1000.0 + 2.5) if touch else -1.0
	if cls != _cls or not visible:
		_cls = cls
		_fill(cls)
	show()
	reset_size()
	_place.call_deferred(card)


func hide_for(cls: String) -> void:
	if cls == _cls and _hide_at < 0.0:
		hide()


func _fill(cls: String) -> void:
	for c in _v.get_children():
		c.queue_free()
	var d: Dictionary = ClassDefs.DEFS[cls]
	_sb.border_color = d.color
	_line("%s  ·  %s" % [d.name, d.role], 12, d.color)
	_line(d.desc, 9, Color(0.9, 0.88, 0.97))
	_line(Loc.t("패시브  ") + String(d.passive), 9, Color(0.75, 0.95, 0.8))
	var first: String = d.skills[0]
	var others: Array[String] = []
	for id: String in d.skills.slice(1):
		others.append(Loc.t(Upgrades.WEAPONS[id].name))
	_line(Loc.f("시작 스킬  %s   (레벨업으로: %s)", [Upgrades.WEAPONS[first].name, ", ".join(others)]), 9, Color(1.0, 0.85, 0.45))
	_line(Loc.f("궁극기  %s: %s", [d.ult_name, ULT_LINE.get(d.ult, "")]), 9, Color(1.0, 0.55, 0.8))


func _place(card: Rect2) -> void:
	var vp := get_viewport_rect().size
	var sz := get_combined_minimum_size()
	size = sz
	var x := clampf(card.get_center().x - sz.x / 2.0, 4.0, vp.x - sz.x - 4.0)
	var y := card.position.y - sz.y - 4.0
	if y < 4.0:
		y = minf(card.end.y + 4.0, vp.y - sz.y - 4.0)
	global_position = Vector2(x, y)


func _process(_delta: float) -> void:
	if visible and _hide_at > 0.0 and Time.get_ticks_msec() / 1000.0 >= _hide_at:
		_hide_at = -1.0
		hide()
