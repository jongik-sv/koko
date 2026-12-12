class_name CreditsUi
extends CanvasLayer
## 크레딧 화면 (2026-12-12 사용자: "크레딧 화면 만들어줘"). 첫 화면 오른쪽 위 「크레딧」 단추로 연다.
## 남이 만든 것을 게임에 넣으면 ENTRIES 에 한 줄 더한다.
##   MIT · OFL 은 저작권 표기와 라이선스 전문을 함께 실어야 한다 → 아래 「라이선스 전문」 칸.
##   CC0 은 표기 의무가 없지만 고마움으로 적는다. 자세한 파일별 출처는 assets/audio/*/CREDITS.txt
## Godot 엔진 구성 요소 라이선스는 길어서(약 7만 자) 단추를 눌렀을 때만 만든다 (약한 폰).
## 조작: 휠·끌기·위아래 키·패드 십자키로 넘기기, 좌우로 단추 고르기, Esc·B·뒤로·닫기 단추로 닫기

signal closed

const CY := Color(0.25, 0.89, 1.0)
const GD := Color(1.0, 0.79, 0.29)
const TXT := Color(0.9, 0.88, 0.97)
const MUTE := Color(0.62, 0.58, 0.72)
const MAX_W := 600.0
const STEP := 28.0 # 위아래 키 한 번에 넘기는 양

## [갈래(한국어 열쇠), 이름, 내용, 라이선스]. 갈래가 앞 줄과 같으면 제목을 다시 쓰지 않는다
const ENTRIES := [
	["만든 이", "jongik-sv", "github.com/jongik-sv/koko", ""],
	["배경음악", "Juhani Junkala",
		"\"Witch's Lair\" (JRPG Music Pack #3)  ·  \"Epic Boss Battle\"\nopengameart.org  ·  SubspaceAudio", "CC0 1.0"],
	["효과음", "Kenney",
		"Impact Sounds · Sci-fi Sounds · Interface Sounds · RPG Audio · Music Jingles\nkenney.nl", "CC0 1.0"],
	["효과음", "artisticdude", "RPG Sound Pack\nopengameart.org", "CC0 1.0"],
	["글꼴", "NanumGothic",
		"Copyright (c) 2010, NHN Corporation (http://www.nhncorp.com)", "SIL Open Font License 1.1"],
	["픽셀 이펙트", "pixelfx",
		"github.com/patch-gg/pixelfx\nCopyright (c) 2026 Patch\nCopyright (c) 2026 Hugo Duprez", "MIT License"],
	["게임 엔진", "Godot Engine", "godotengine.org", "MIT License"],
]

## 나눔고딕 저작권 줄 (assets/fonts/OFL.txt 첫머리. .txt 는 내보내기에 안 들어가므로 여기 옮겨 둔다)
const NANUM_NOTICE := "Copyright (c) 2010, NHN Corporation (http://www.nhncorp.com),\nwith Reserved Font Name Nanum, Naver Nanum, NanumGothic, Naver\nNanumGothic, NanumMyeongjo, Naver NanumMyeongjo, NanumBrush, Naver\nNanumBrush, NanumPen, Naver NanumPen."
const PIXELFX_NOTICE := "pixelfx — https://github.com/patch-gg/pixelfx\nCopyright (c) 2026 Patch\nCopyright (c) 2026 Hugo Duprez"

var _root: Control
var _panel: PanelContainer
var _scroll: ScrollContainer
var _list: VBoxContainer
var _close_btn: Button
var _engine_btn: Button
var _engine_box: VBoxContainer # 엔진 구성 요소 라이선스 (처음 누를 때 만든다)


func _ready() -> void:
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_root.hide()


func open_ui() -> void:
	_root.show()
	_scroll.scroll_vertical = 0
	_layout.call_deferred()
	_close_btn.grab_focus.call_deferred()


func close_ui() -> void:
	_root.hide()
	closed.emit()


func is_open() -> bool:
	return _root != null and _root.visible


# ---------------------------------------------------------------- 만들기

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP # 아래 첫 화면을 누르지 못하게
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.015, 0.04, 0.92)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	_root.resized.connect(_layout)

	_panel = PanelContainer.new()
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.035, 0.028, 0.065, 0.96)
	psb.border_color = Color(0.5, 0.42, 0.7, 0.6)
	psb.set_border_width_all(1)
	psb.set_corner_radius_all(3)
	psb.content_margin_left = 10
	psb.content_margin_right = 6
	psb.content_margin_top = 6
	psb.content_margin_bottom = 8
	_panel.add_theme_stylebox_override("panel", psb)
	_root.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_panel.add_child(v)

	# 위 줄: 제목 · (엔진 구성 요소 라이선스) · 닫기
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	v.add_child(head)
	var title := _label(head, 14, GD, 3)
	title.text = Loc.t("크레딧")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_engine_btn = _button(head, Loc.t("Godot 구성 요소 라이선스"), CY, _show_engine)
	_close_btn = _button(head, Loc.t("닫기"), TXT, close_ui)
	# 좌우로만 오간다 (위아래 키는 글 넘기기. 아래 첫 화면 버튼으로 포커스가 새지 않게)
	for b: Button in [_engine_btn, _close_btn]:
		var other := _close_btn if b == _engine_btn else _engine_btn
		b.focus_neighbor_left = b.get_path_to(other)
		b.focus_neighbor_right = b.get_path_to(other)
		b.focus_neighbor_top = b.get_path_to(b)
		b.focus_neighbor_bottom = b.get_path_to(b)
		b.focus_next = b.get_path_to(other)
		b.focus_previous = b.get_path_to(other)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = false
	v.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 2)
	_scroll.add_child(_list)

	var last_group := ""
	for e: Array in ENTRIES:
		if e[0] != last_group:
			last_group = e[0]
			_gap(8 if _list.get_child_count() > 0 else 0)
			_label(_list, 12, GD).text = Loc.t(e[0])
		var name_row := HBoxContainer.new()
		name_row.add_theme_constant_override("separation", 8)
		_list.add_child(name_row)
		_label(name_row, 11, CY).text = e[1]
		if e[3] != "":
			_label(name_row, 9, MUTE).text = e[3]
		_text(_list, e[2], 10, TXT)

	# 라이선스 전문: 저작권 표기를 함께 실어야 하는 것들
	_gap(14)
	_label(_list, 12, GD).text = Loc.t("라이선스 전문")
	var li := Engine.get_license_info()
	_gap(4)
	_label(_list, 11, CY).text = "Godot Engine — MIT License"
	_text(_list, "This game uses Godot Engine, available under the following license:\n\n" + Engine.get_license_text(), 9, MUTE)
	_gap(8)
	_label(_list, 11, CY).text = "pixelfx — MIT License"
	_text(_list, PIXELFX_NOTICE + "\n\n" + String(li.get("Expat", "")), 9, MUTE)
	_gap(8)
	_label(_list, 11, CY).text = "NanumGothic — SIL Open Font License 1.1"
	_text(_list, NANUM_NOTICE + "\n\n" + String(li.get("OFL-1.1", "")), 9, MUTE)
	_engine_box = VBoxContainer.new()
	_engine_box.add_theme_constant_override("separation", 2)
	_list.add_child(_engine_box)
	_gap(10)


## Godot 엔진에 들어 있는 남의 코드(FreeType, HarfBuzz 등)의 저작권과 라이선스 전문. 처음 누를 때 한 번 만든다
func _show_engine() -> void:
	if _engine_box.get_child_count() == 0:
		var lines := PackedStringArray()
		var used := {}
		for c: Dictionary in Engine.get_copyright_info():
			lines.append("• " + String(c.name))
			for p: Dictionary in c.parts:
				for cr: String in p.copyright:
					lines.append("    © " + cr)
				lines.append("    " + String(p.license))
				for k in String(p.license).replace(" and ", "|").replace(" or ", "|").split("|"):
					used[k.strip_edges()] = true
		_gap(14, _engine_box)
		_label(_engine_box, 12, GD).text = Loc.t("Godot 엔진 구성 요소")
		_text(_engine_box, "\n".join(lines), 9, MUTE)
		var li := Engine.get_license_info()
		var keys: Array = used.keys()
		keys.sort()
		for k: String in keys:
			if not li.has(k):
				continue
			_gap(8, _engine_box)
			_label(_engine_box, 11, CY).text = k
			_text(_engine_box, String(li[k]), 9, MUTE)
	_engine_btn.disabled = true
	_engine_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.grab_focus()
	# 새로 붙은 칸이 자리를 잡은 뒤 그 위치로 넘긴다
	await get_tree().process_frame
	await get_tree().process_frame
	_scroll.scroll_vertical = int(_engine_box.position.y)


func _layout() -> void:
	if _root == null:
		return
	var s := _root.size
	var w := minf(s.x - 16.0, MAX_W)
	_panel.position = Vector2((s.x - w) * 0.5, 8.0).round()
	_panel.size = Vector2(w, s.y - 16.0)


# ---------------------------------------------------------------- 조작

func _input(ev: InputEvent) -> void:
	if not is_open():
		return
	# 위아래는 버튼 포커스를 옮기지 않고 글을 넘긴다 (gui 보다 먼저 받는다)
	var dy := 0.0
	if ev.is_action_pressed("ui_up", true):
		dy = -STEP
	elif ev.is_action_pressed("ui_down", true):
		dy = STEP
	elif ev is InputEventKey and ev.pressed:
		if ev.physical_keycode == KEY_PAGEUP:
			dy = -_scroll.size.y * 0.9
		elif ev.physical_keycode == KEY_PAGEDOWN:
			dy = _scroll.size.y * 0.9
		elif ev.physical_keycode == KEY_HOME and not ev.echo:
			dy = -1e9
		elif ev.physical_keycode == KEY_END and not ev.echo:
			dy = 1e9
	if dy != 0.0:
		_scroll.scroll_vertical = int(clampf(_scroll.scroll_vertical + dy, 0.0, 1e9))
		get_viewport().set_input_as_handled()
		return
	if ev.is_action_pressed("ui_cancel") or (ev is InputEventJoypadButton and ev.pressed and ev.button_index == JOY_BUTTON_START):
		close_ui()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- 조각

func _gap(h: float, parent: Node = null) -> void:
	var g := Control.new()
	g.custom_minimum_size = Vector2(0, h)
	(parent if parent != null else _list).add_child(g)


func _label(parent: Node, size: int, c: Color, outline := 2) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = c
	ls.outline_size = outline
	ls.outline_color = Color(0.03, 0.02, 0.06)
	l.label_settings = ls
	parent.add_child(l)
	return l


## 줄바꿈되는 긴 글 (라이선스 원문은 영어 그대로라 번역 찾기를 끈다)
func _text(parent: Node, s: String, size: int, c: Color) -> Label:
	var l := _label(parent, size, c, 1)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size.x = 40
	l.text = s
	return l


func _button(parent: Node, text: String, c: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(52, 24)
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", c)
	b.add_theme_color_override("font_hover_color", Color(c.r * 1.2, c.g * 1.2, c.b * 1.2))
	b.add_theme_color_override("font_focus_color", Color(c.r * 1.2, c.g * 1.2, c.b * 1.2))
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.08, 0.16, 0.95) if st != "focus" else Color(0, 0, 0, 0)
		sb.border_color = c if st in ["hover", "focus"] else c.darkened(0.5)
		sb.set_border_width_all(2 if st in ["hover", "focus"] else 1)
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b
