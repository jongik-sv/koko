class_name Hud
extends CanvasLayer
## 상단 경험치 바, 타이머, 레벨, 처치 수, 궁극기 게이지, 엘리트 체력, 알림, 일시정지·결과 화면.

const CY := Color(0.25, 0.89, 1.0)
const MG := Color(1.0, 0.31, 0.72)
const GD := Color(1.0, 0.79, 0.29)
const POTION_ICON := "res://assets/sprites/items/potion.png"

signal pause_pressed
signal ult_pressed
signal blink_pressed
signal potion_pressed

var _sp_btn: Button
var game: Node
var _xp_fill: ColorRect
var _time: Label
var _diff: Label # 난이도 (스테이지·시간 아래, 2026-12-08 사용자 요청)
var _level: Label
var _kills: Label
var _sound: SoundToggles
var _ult_fill: ColorRect
var _ult_label: Label
var _boss_box: Control
var _boss_fill: ColorRect
var _stag_fill: ColorRect # 무력화 게이지 (체력바 아래)
## 내 캐릭터에 걸린 상태이상 아이콘 (궁극기 게이지 위). Player.status_bits 비트 순서와 같다.
const STATUS_ICONS := ["status_chill", "status_poison", "status_shock", "status_vulnerable", "status_root", "status_stun", "status_fire", "status_bleed"]
var _status_row: HBoxContainer
var _status_icons: Array[TextureRect] = []
var _status_shown := -1
var _buff_row: Control # 내게 걸린 버프·디버프: 아이콘 + 남은 초. 올리거나 누르면 툴팁
var _buff_cells: Array = [] # [Rect2(줄 좌표), id]
var _tip: PanelContainer
var _tip_label: Label
var _tip_id := ""
var _tip_touch_t := 0.0
var _buff_tex := {}
var _buff_key := ""
var _boss_name: Label
var _toast: Label
var _toast_t := 0.0
var _aw_icon: TextureRect # 각성할 때 가운데 크게 뜨는 무기 아이콘
var _aw_t := 0.0
var _debug: Label
var _overlay: ColorRect
var _blink_fill: ColorRect
var _blink_label: Label
var _blink_icon: TextureRect
var _potion_box: ColorRect # 체력 물약 버튼 (순간이동 오른쪽)
var _potion_label: Label
var _potion_icon: TextureRect
var _banner: Label
var _banner_sub: Label
var _banner_t := 0.0
var _flash: ColorRect
var _stage_banner: StageBanner # 스테이지 클리어 축하 띠
var _stage_tw: Tween
var _overlay_title: Label
var _overlay_body: Label
var _overlay_buttons: HBoxContainer # 일시정지·결과 화면 버튼 (마우스·터치용)
var _party: Control # 파티 체력 (왼쪽 위): 동료들 (나는 쓰러졌을 때만)
var _orb: HpOrb # 내 체력 구슬 (왼쪽 아래, 휴대폰은 왼쪽 위)
var _vignette: ColorRect # 체력이 적으면 화면 가장자리가 붉게 맥박친다
var _font: Font
var _mouse_widgets: Array[Control] = [] # 터치 모드에서는 숨기는 마우스용 버튼과 게이지
var touch: TouchControls


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# 체력이 적을 때 화면 가장자리 붉은 맥박 (다른 HUD 아래에 깔린다)
	_vignette = _rect(root, Color.WHITE)
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vm := ShaderMaterial.new()
	vm.shader = Shader.new()
	vm.shader.code = VIGNETTE_SHADER
	_vignette.material = vm
	_vignette.hide()

	# 경험치 바 (화면 맨 위 전폭)
	var xp_bg := _rect(root, Color(0.06, 0.05, 0.1, 0.9))
	xp_bg.set_anchors_preset(Control.PRESET_TOP_WIDE)
	xp_bg.offset_left = 6
	xp_bg.offset_right = -6
	xp_bg.offset_top = 4
	xp_bg.offset_bottom = 10
	_xp_fill = _rect(xp_bg, CY)
	_xp_fill.position = Vector2(1, 1)
	_xp_fill.size = Vector2(0, 4)

	_time = _label(root, 16, Color.WHITE)
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_time, Control.PRESET_CENTER_TOP, Vector2(-100, 12), Vector2(200, 20))
	_diff = _label(root, 9, Color.WHITE)
	_diff.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_diff, Control.PRESET_CENTER_TOP, Vector2(-60, 33), Vector2(120, 12))

	_level = _label(root, 11, CY)
	_level.position = Vector2(8, 12)
	# 스킬 포인트 (2026-12-10 디아블로식 스킬 트리): 남은 포인트가 있으면 보이고, 누르면 스킬 트리
	_sp_btn = Button.new()
	_sp_btn.focus_mode = Control.FOCUS_NONE
	_sp_btn.add_theme_font_size_override("font_size", 10)
	_sp_btn.add_theme_color_override("font_color", Color(0.55, 1.0, 0.6))
	_sp_btn.add_theme_color_override("font_hover_color", Color(0.8, 1.0, 0.8))
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.12, 0.07, 0.85)
		sb.border_color = Color(0.55, 1.0, 0.6) if st != "normal" else Color(0.3, 0.6, 0.35)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(3)
		sb.content_margin_left = 4
		sb.content_margin_right = 4
		_sp_btn.add_theme_stylebox_override(st, sb)
	# 가운데 위, 스테이지·난이도 글 아래 (왼쪽 위에 두면 스테이지 제목과 겹쳤다)
	_sp_btn.position = Vector2(255, 44)
	_sp_btn.size = Vector2(130, 16)
	_sp_btn.pressed.connect(func() -> void: game.open_tree())
	_sp_btn.hide()
	root.add_child(_sp_btn)
	# 파티 체력 목록 (레벨 아래). 직접 그린다.
	_font = ThemeDB.fallback_font
	_party = Control.new()
	_party.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_party.position = Vector2(8, 28)
	_party.size = Vector2(150, 80)
	_party.draw.connect(_draw_party)
	root.add_child(_party)
	_kills = _label(root, 10, Color(0.75, 0.72, 0.85))
	_kills.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(_kills, Control.PRESET_TOP_RIGHT, Vector2(-128, 12), Vector2(120, 14))

	# 내 체력 구슬 (왼쪽 아래 구석)
	_orb = HpOrb.new()
	_orb.setup(24.0)
	_place(_orb, Control.PRESET_BOTTOM_LEFT, Vector2(6, -6 - _orb.size.y), _orb.size)
	root.add_child(_orb)

	# 궁극기 게이지 (체력 구슬 오른쪽)
	var ult_bg := _rect(root, Color(0.06, 0.05, 0.1, 0.9))
	_place(ult_bg, Control.PRESET_BOTTOM_LEFT, Vector2(76, -16), Vector2(90, 6))
	_ult_fill = _rect(ult_bg, MG)
	_ult_fill.position = Vector2(1, 1)
	_ult_fill.size = Vector2(0, 4)
	_ult_label = _label(root, 9, Color(0.85, 0.8, 0.95))
	_place(_ult_label, Control.PRESET_BOTTOM_LEFT, Vector2(76, -30), Vector2(0, 0))
	# 마우스용: 궁극기 게이지를 누르면 궁극기, 오른쪽 위 버튼은 일시정지
	var ult_btn := _hit_button(root, "")
	_place(ult_btn, Control.PRESET_BOTTOM_LEFT, Vector2(72, -34), Vector2(110, 30))
	ult_btn.pressed.connect(func() -> void: ult_pressed.emit())
	# 순간이동 버튼 (궁극기 게이지 오른쪽). 아래에서 차오르는 막대가 재사용 대기
	var blink_bg := _rect(root, Color(0.06, 0.05, 0.1, 0.9))
	_place(blink_bg, Control.PRESET_BOTTOM_LEFT, Vector2(188, -34), Vector2(30, 28))
	_blink_fill = _rect(blink_bg, Color(0.25, 0.89, 1.0, 0.35))
	_blink_fill.position = Vector2(1, 1)
	_blink_fill.size = Vector2(28, 26)
	# 아이콘 (2026-12-09, 사용자: "순간이동도 아이콘으로"). 대기 중이면 어둡게 + 남은 초
	_blink_icon = TextureRect.new()
	_blink_icon.texture = load("res://assets/sprites/icons/blink.png")
	_blink_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_blink_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_blink_icon.position = Vector2(3, 2)
	_blink_icon.size = Vector2(24, 24)
	_blink_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blink_bg.add_child(_blink_icon)
	_blink_label = _label(blink_bg, 10, Color(0.9, 0.95, 1.0))
	_blink_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_blink_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_blink_label.size = Vector2(30, 28)
	var blink_btn := _hit_button(root, "")
	_place(blink_btn, Control.PRESET_BOTTOM_LEFT, Vector2(188, -34), Vector2(30, 28))
	blink_btn.pressed.connect(func() -> void: blink_pressed.emit())
	# 체력 물약 버튼 (순간이동 오른쪽): 물약 그림 + 남은 수, 없으면 흐리게
	_potion_box = _rect(root, Color(0.08, 0.2, 0.11, 0.9)) # 초록빛 바탕 (생명의 사당 색)
	_place(_potion_box, Control.PRESET_BOTTOM_LEFT, Vector2(224, -34), Vector2(30, 28))
	_potion_icon = TextureRect.new()
	if ResourceLoader.exists(POTION_ICON):
		_potion_icon.texture = load(POTION_ICON)
	_potion_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_potion_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_potion_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_potion_icon.position = Vector2(1, 1)
	_potion_icon.size = Vector2(18, 18)
	_potion_box.add_child(_potion_icon)
	_potion_label = _label(_potion_box, 8, Color(0.9, 1.0, 0.92))
	_potion_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_potion_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_potion_label.size = Vector2(29, 28)
	var potion_btn := _hit_button(root, "")
	_place(potion_btn, Control.PRESET_BOTTOM_LEFT, Vector2(224, -34), Vector2(30, 28))
	potion_btn.tooltip_text = Loc.t("체력 물약 [H]: 최대 체력 40% 회복")
	potion_btn.pressed.connect(func() -> void: potion_pressed.emit())
	var pause_btn := _hit_button(root, "II")
	_place(pause_btn, Control.PRESET_TOP_RIGHT, Vector2(-26, 28), Vector2(18, 16))
	pause_btn.pressed.connect(func() -> void: pause_pressed.emit())
	_mouse_widgets = [ult_bg, _ult_label, ult_btn, blink_bg, blink_btn, _potion_box, potion_btn, pause_btn]
	# 배경음 · 효과음 켜기/끄기 (2026-12-12 사용자: "화면 가장 위에 배경끄기 효과음 끄기"). 일시정지 단추 왼쪽
	_sound = SoundToggles.new()
	_place(_sound, Control.PRESET_TOP_RIGHT, Vector2(-68, 28), Vector2(39, 16))
	root.add_child(_sound)
	_status_row = HBoxContainer.new()
	_status_row.add_theme_constant_override("separation", 2)
	_status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_status_row, Control.PRESET_BOTTOM_LEFT, Vector2(76, -54), Vector2(160, 16))
	root.add_child(_status_row)
	for nm: String in STATUS_ICONS:
		var tr := TextureRect.new()
		var path := "res://assets/sprites/icons/%s_s.png" % nm
		if ResourceLoader.exists(path):
			tr.texture = load(path)
		tr.custom_minimum_size = Vector2(16, 16)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.hide()
		_status_row.add_child(tr)
		_status_icons.append(tr)
	_buff_row = Control.new()
	_buff_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_buff_row, Control.PRESET_BOTTOM_LEFT, Vector2(76, -60), Vector2(300, 22))
	_status_row.hide() # 상태이상도 버프 줄에 (남은 초와 함께)
	_buff_row.draw.connect(_draw_buffs)
	root.add_child(_buff_row)
	touch = TouchControls.new()
	touch.hide()
	root.add_child(touch)

	# 엘리트 체력
	_boss_box = Control.new()
	_place(_boss_box, Control.PRESET_CENTER_TOP, Vector2(-120, 32), Vector2(240, 20))
	_boss_box.hide()
	root.add_child(_boss_box)
	_boss_name = _label(_boss_box, 10, MG)
	_boss_name.size = Vector2(240, 12)
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var bb := _rect(_boss_box, Color(0.06, 0.05, 0.1, 0.9))
	bb.position = Vector2(0, 13)
	bb.size = Vector2(240, 5)
	_boss_fill = _rect(bb, MG)
	_boss_fill.position = Vector2(1, 1)
	_boss_fill.size = Vector2(238, 3)
	var sb := _rect(_boss_box, Color(0.06, 0.05, 0.1, 0.9))
	sb.position = Vector2(40, 19)
	sb.size = Vector2(160, 3)
	_stag_fill = _rect(sb, GD)
	_stag_fill.position = Vector2(1, 1)
	_stag_fill.size = Vector2(0, 1)

	_toast = _label(root, 12, GD)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_toast, Control.PRESET_CENTER, Vector2(-200, -110), Vector2(400, 18))
	_toast.modulate.a = 0.0
	_aw_icon = TextureRect.new()
	_aw_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_aw_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_aw_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_aw_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_aw_icon, Control.PRESET_CENTER, Vector2(-24, -88), Vector2(48, 48)) # 알림 글자 바로 아래, 캐릭터 위
	_aw_icon.pivot_offset = Vector2(24, 24)
	_aw_icon.modulate.a = 0.0
	root.add_child(_aw_icon)

	_debug = _label(root, 8, Color(0.6, 0.58, 0.7))
	_debug.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(_debug, Control.PRESET_BOTTOM_RIGHT, Vector2(-208, -14), Vector2(200, 12))

	# 궁극기 연출: 화면 번쩍임 + 가운데 큰 이름
	_flash = _rect(root, Color(1, 1, 1, 0))
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_banner = _label(root, 26, GD)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_banner, Control.PRESET_CENTER, Vector2(-250, -84), Vector2(500, 34))
	_banner.pivot_offset = Vector2(250, 17)
	_banner.modulate.a = 0.0
	_banner_sub = _label(root, 11, Color(0.95, 0.92, 1.0))
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_banner_sub, Control.PRESET_CENTER, Vector2(-250, -50), Vector2(500, 16))
	_banner_sub.modulate.a = 0.0
	# 스테이지 클리어 축하 띠 (궁극기 띠와 따로 움직인다. 누르기를 막지 않는다)
	_stage_banner = StageBanner.new()
	_stage_banner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage_banner.hide()
	root.add_child(_stage_banner)

	# 일시정지 / 결과 화면
	_overlay = _rect(root, Color(0.03, 0.02, 0.06, 0.82))
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.hide()
	_overlay_title = _label(_overlay, 28, GD)
	_overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_overlay_title, Control.PRESET_CENTER, Vector2(-250, -70), Vector2(500, 36))
	_overlay_body = _label(_overlay, 12, Color(0.88, 0.85, 0.95))
	_overlay_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_overlay_body, Control.PRESET_CENTER, Vector2(-250, -24), Vector2(500, 120))
	_overlay_buttons = HBoxContainer.new()
	_overlay_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_overlay_buttons.add_theme_constant_override("separation", 10)
	_place(_overlay_buttons, Control.PRESET_CENTER, Vector2(-300, 96), Vector2(600, 30))
	_overlay.add_child(_overlay_buttons)


func _hit_button(parent: Node, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 9)
	b.add_theme_color_override("font_color", Color(0.8, 0.77, 0.9))
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.08, 0.16, 0.0 if text == "" else 0.7)
		if st == "hover":
			sb.border_color = Color(0.6, 0.5, 0.8, 0.6)
			sb.set_border_width_all(1)
		sb.set_corner_radius_all(3)
		b.add_theme_stylebox_override(st, sb)
	parent.add_child(b)
	return b


func _rect(parent: Node, c: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func _label(parent: Node, size: int, c: Color) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = c
	ls.outline_size = 3
	ls.outline_color = Color(0.04, 0.03, 0.07)
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## 궁극기 이름을 화면 가운데 크게 띄우고 직업 색으로 번쩍인다.
func ult_banner(title: String, sub: String, color: Color) -> void:
	_flash.color = Color(color.r, color.g, color.b, 0.35)
	# 궁극기 띠가 이름과 설명을 보여 주면 가운데 큰 글씨는 띄우지 않는다
	if game != null and game.fx != null and game.fx.ult.cutin_line(sub):
		return
	_banner.text = title + "!"
	_banner.label_settings.font_color = Color(color.r * 1.3, color.g * 1.3, color.b * 1.3)
	_banner.label_settings.outline_size = 6
	_banner.label_settings.outline_color = Color(color.r * 0.3, color.g * 0.2, color.b * 0.35)
	_banner_sub.text = sub
	_banner_t = 1.6
	_flash.color = Color(color.r, color.g, color.b, 0.35)


## 각성: 무기 아이콘이 튀어나오듯 커졌다가 사라진다
func awaken_show(id: String) -> void:
	if game.sync != null and Net.is_authority():
		game.sync.push_event("awaken", [id])
	var path := Upgrades.awaken_icon(id)
	if path == "":
		return
	_aw_icon.texture = load(path)
	_aw_t = 2.6


func toast(text: String) -> void:
	if game.sync != null and Net.is_authority():
		game.sync.push_event("toast", [text])
	_toast.text = text
	_toast_t = 2.2


## 스테이지 클리어: 화면 가운데에 큰 금빛 띠를 약 2.2초 띄운다 (누르기를 막지 않는다).
## HUD 에 묶인 트윈으로 움직여서 레벨업 창이 게임을 멈춰도 끝까지 돈다.
func stage_banner(title: String, sub := "") -> void:
	if game != null and game.sync != null and Net.is_authority():
		game.sync.push_event("banner", [title, sub])
	if _stage_tw != null and _stage_tw.is_valid():
		_stage_tw.kill()
	_stage_banner.start(title, sub)
	_stage_tw = create_tween()
	_stage_tw.tween_method(_stage_banner.step, 0.0, StageBanner.DUR, StageBanner.DUR)
	_stage_tw.tween_callback(_stage_banner.hide)


## 한 줄에 한 명: 직업 색 점, 이름, 체력 막대(보호막은 위에 덧칠). 쓰러지면 남은 시간과 부활 진행.
## 내 체력은 구슬이 보여 주므로, 나는 쓰러졌거나 죽었을 때만 줄에 넣는다.
func _draw_party() -> void:
	var y := 0.0
	for p: Player in game.players:
		var me: bool = p == game.local_player
		if me and p.alive and not p.downed:
			continue
		var c: Color = p.cdef.color
		var name: String = Loc.t(p.display_name if p.display_name != "" else p.cdef.name)
		_party.draw_circle(Vector2(3, y + 5), 3.0, c)
		_party.draw_string(_font, Vector2(9, y + 8), name, HORIZONTAL_ALIGNMENT_LEFT, 100, 8, Color.WHITE if me else Color(0.85, 0.83, 0.92))
		var bar := Rect2(9, y + 11, 70, 4)
		_party.draw_rect(bar, Color(0.06, 0.04, 0.1, 0.9))
		if p.downed:
			_party.draw_rect(Rect2(bar.position, Vector2(bar.size.x * p.bleed_t / p.bleed_max(), bar.size.y)), Color(0.3, 0.8, 0.45) if p.second_wind else Color(0.7, 0.15, 0.2))
			if p.revive_progress > 0.0:
				_party.draw_rect(Rect2(bar.position, Vector2(bar.size.x * p.revive_progress, 2)), Color(0.5, 2.0, 0.8))
			if p.second_wind:
				_party.draw_string(_font, Vector2(83, y + 15), Loc.f("두 번째 숨 %d초", ceili(p.bleed_t)), HORIZONTAL_ALIGNMENT_LEFT, 80, 8, Color(0.5, 1.0, 0.65))
			else:
				_party.draw_string(_font, Vector2(83, y + 15), Loc.f("쓰러짐 %d초", ceili(p.bleed_t)), HORIZONTAL_ALIGNMENT_LEFT, 70, 8, Color(1.0, 0.4, 0.45))
		elif not p.alive:
			_party.draw_string(_font, Vector2(83, y + 15), Loc.t("사망"), HORIZONTAL_ALIGNMENT_LEFT, 70, 8, Color(0.6, 0.55, 0.65))
		else:
			var k := clampf(p.hp / p.max_hp, 0.0, 1.0)
			var hc := Color(0.35, 1.0, 0.55) if k > 0.5 else (Color(1.0, 0.8, 0.3) if k > 0.25 else Color(1.0, 0.3, 0.35))
			_party.draw_rect(Rect2(bar.position, Vector2(bar.size.x * k, bar.size.y)), hc)
			if p.shield > 0.0:
				_party.draw_rect(Rect2(bar.position, Vector2(bar.size.x * minf(p.shield / p.max_hp, 1.0), 1.5)), Color(0.7, 0.85, 1.3))
			_party.draw_string(_font, Vector2(83, y + 15), "%d/%d" % [ceili(p.hp), ceili(p.max_hp)], HORIZONTAL_ALIGNMENT_LEFT, 60, 7, Color(0.75, 0.72, 0.85))
		y += 19.0


func refresh(delta: float) -> void:
	var p: Player = game.local_player
	_orb.track(p, delta)
	_vignette.visible = _orb.low > 0.0
	if _vignette.visible:
		_vignette.material.set_shader_parameter("amount", _orb.low)
	if p != null:
		var w: float = _xp_fill.get_parent().size.x - 2.0
		_xp_fill.size.x = w * clampf(float(p.xp) / p.xp_next, 0.0, 1.0)
		_level.text = "Lv %d  %s" % [p.level, Loc.t(p.display_name)]
		_sp_btn.visible = p.pending_levels > 0 and game.state == Game.State.RUNNING
		if _sp_btn.visible:
			var t := Loc.f("스킬 포인트 %d  [K]", p.pending_levels)
			if _sp_btn.text != t:
				_sp_btn.text = t
			_sp_btn.modulate.a = 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.006)
		_ult_fill.size.x = 88.0 * p.ult_charge / 100.0
		if p.ult_t > 0.0:
			_ult_label.text = Loc.f("%s %.1f초", [p.cdef.ult_name, p.ult_t])
			_ult_fill.size.x = 88.0 * clampf(p.ult_t / p.ult_total, 0.0, 1.0)
		elif p.ult_charge >= 100.0:
			_ult_label.text = Loc.t("궁극기 준비! [Q]")
		else:
			_ult_label.text = Loc.f("궁극기 %d%%", int(p.ult_charge))
	_party.queue_redraw()
	var t: float = maxf(game.stage_t(), 0.0)
	if t >= Game.STAGE_LEN:
		_time.text = Loc.f("스테이지 %d  보스전", game.stage_no)
	else:
		_time.text = Loc.f("스테이지 %d  %02d:%02d", [game.stage_no, int(t) / 60, int(t) % 60])
	if game.fast != 1.0:
		_time.text += "  ×%s" % str(snappedf(game.fast, 0.1)).trim_suffix(".0")
	var dd: Dictionary = Game.DIFFS[clampi(Game.difficulty, 0, Game.DIFFS.size() - 1)]
	# 보스 체력 막대가 같은 자리(시간 아래)에 뜨면 그 아래로 비킨다
	var dy := 58.0 if _boss_box.visible else 33.0
	if _diff.offset_top != dy:
		_place(_diff, Control.PRESET_CENTER_TOP, Vector2(-60, dy), Vector2(120, 12))
	# 스킬 포인트 단추는 난이도 글 아래로 (2026-12-12 사용자: "보스 체력바와 스킬포인트 바가 겹쳐져 있어")
	_sp_btn.position.y = dy + 13.0
	var dtxt := Loc.t("난이도 ") + Loc.t(dd.name)
	if _diff.text != dtxt:
		_diff.text = dtxt
		_diff.label_settings.font_color = dd.color
	_kills.text = Loc.f("처치 %d   금화 %d", [game.kills, p.gold if p != null else 0])
	# 보스·엘리트 체력: 참가자는 방장이 보낸 값 (game.boss_hud = [이름, 비율])
	var bh: Array = game.boss_hud
	if not game.is_client():
		var boss: EnemyManager.Enemy = game.enemies.elite_alive()
		bh = [] if boss == null else [boss.def.name, boss.hp / boss.max_hp, boss.stag / boss.stag_need, boss.stag_t > 0.0]
	_boss_box.visible = not bh.is_empty()
	if not bh.is_empty():
		_boss_name.text = Loc.t(str(bh[0]))
		_boss_fill.size.x = 238.0 * clampf(bh[1], 0.0, 1.0)
		# 무력화 게이지: 차오르는 금색, 무력화 중이면 가득 찬 채 깜빡임
		var broken: bool = bh.size() > 3 and bh[3]
		var sr: float = 1.0 if broken else (bh[2] if bh.size() > 2 else 0.0)
		_stag_fill.size.x = 158.0 * clampf(sr, 0.0, 1.0)
		_stag_fill.color = Color(1.0, 0.95, 0.6) if broken and int(game.time * 8.0) % 2 == 0 else GD
	if p != null:
		var bl: Array = p.buff_list()
		var key := str(bl) + ("b" if int(game.time * 4.0) % 2 == 0 else "")
		if key != _buff_key:
			_buff_key = key
			_buff_row.set_meta("list", bl)
			_buff_row.queue_redraw()
	_update_tip(delta)
	if p != null:
		var cd: float = p.blink_cd / Player.BLINK_CD
		_blink_fill.size.y = 26.0 * (1.0 - cd)
		_blink_fill.position.y = 1.0 + 26.0 * cd
		_blink_fill.color = Color(0.25, 0.89, 1.0, 0.7 if cd <= 0.0 else 0.25)
		_blink_label.text = "" if cd <= 0.0 else "%.0f" % ceilf(p.blink_cd)
		_blink_icon.modulate = Color.WHITE if cd <= 0.0 else Color(0.45, 0.5, 0.6, 0.55)
		# 체력 물약: 남은 수 (H 키). 없으면 흐리게, 마신 직후 1초는 조금 어둡게
		_potion_label.text = "H\n%d" % p.potions
		var pa := 0.35 if p.potions <= 0 else (0.6 if p.potion_cd > 0.0 else 1.0)
		_potion_box.modulate = Color(1, 1, 1, pa)
	if _banner_t > 0.0:
		_banner_t -= delta
		var k := 1.6 - _banner_t # 지난 시간
		var a := clampf(_banner_t / 0.4, 0.0, 1.0)
		_banner.modulate.a = a
		_banner_sub.modulate.a = a
		_banner.scale = Vector2.ONE * (1.0 + maxf(0.25 - k, 0.0) * 2.0)
	if _flash.color.a > 0.0:
		_flash.color.a = maxf(_flash.color.a - delta * 1.2, 0.0)
	if _aw_t > 0.0:
		_aw_t -= delta
		var k := 2.6 - _aw_t
		_aw_icon.modulate.a = clampf(_aw_t / 0.5, 0.0, 1.0)
		_aw_icon.scale = Vector2.ONE * (1.0 + maxf(0.3 - k, 0.0) * 2.5 + 0.04 * sin(k * 6.0))
	if _toast_t > 0.0:
		_toast_t -= delta
		_toast.modulate.a = clampf(_toast_t / 0.4, 0.0, 1.0)
	_debug.text = Loc.f("fps %d  적 %d  투사체 %d", [Engine.get_frames_per_second(), game.enemies.active.size(), game.projectiles.active.size()])
	if Perf.lite():
		_perf_line(delta)


## 가벼운 모드(휴대폰·웹) 진단 줄 (2026-12-12, 폰 22fps: 계산이 느린지 그리기가 느린지 가르려고).
## 둘째 줄: 물리 한 번 ms x 프레임당 물리 횟수 · 처리 ms · 그리기 CPU/GPU ms · 그리기 호출 수 · L(가벼운 모드)
var _pf_t := 0.0
var _pf_n := 0
var _pf_phys := 0
var _pf_line := ""
var _pf_on := false


func _perf_line(delta: float) -> void:
	var vp := get_viewport().get_viewport_rid()
	if not _pf_on:
		_pf_on = true
		RenderingServer.viewport_set_measure_render_time(vp, true)
		_pf_phys = Engine.get_physics_frames()
	_pf_t += delta
	_pf_n += 1
	if _pf_t >= 1.0:
		var pf := Engine.get_physics_frames()
		var ticks := float(pf - _pf_phys) / maxf(1.0, float(_pf_n))
		_pf_phys = pf
		# 게임 계산: 물리 한 번에 쓴 ms x 프레임당 물리 횟수 / 효과(fx) 처리 ms / 그리기 CPU ms / 그리기 호출 수
		var logic := float(game.perf_logic_us) / maxf(1.0, float(game.perf_ticks)) / 1000.0
		var fxms := float(game.fx.perf_us) / maxf(1.0, float(_pf_n)) / 1000.0
		game.perf_logic_us = 0
		game.perf_ticks = 0
		game.fx.perf_us = 0
		var rc := RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		_pf_line = "game %.1fx%.1f  fx %.1f  draw %.1f  dc %d  L" % [logic, ticks, fxms, rc, dc]
		_pf_t = 0.0
		_pf_n = 0
	_debug.text += "\n" + _pf_line


## 휴대폰: 마우스용 버튼을 숨기고 터치 조작을 켠다
func set_touch_mode(on: bool) -> void:
	touch.game = game
	touch.visible = on
	for w in _mouse_widgets:
		w.visible = not on
	# 휴대폰: 오른쪽 아래는 궁극기 버튼과 겹치므로 fps 는 오른쪽 위 처치·금화 아래로 (2026-12-12 사용자: "fps 표시 넣어줘")
	if on:
		# 터치 일시정지 단추(오른쪽 끝 원) 왼쪽에 소리 단추, fps 는 그 아래 줄로
		_place(_sound, Control.PRESET_TOP_RIGHT, Vector2(-86, 30), Vector2(39, 16))
		_place(_debug, Control.PRESET_TOP_RIGHT, Vector2(-268, 48), Vector2(230, 24))
	else:
		_place(_sound, Control.PRESET_TOP_RIGHT, Vector2(-68, 28), Vector2(39, 16))
		_place(_debug, Control.PRESET_BOTTOM_RIGHT, Vector2(-238, -26), Vector2(230, 24))
		_debug.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	if on:
		# 왼쪽 60% 는 어디든 조이스틱이 생기므로 아래쪽은 엄지에 가린다.
		# 구슬은 작게 왼쪽 위(레벨 글자 아래)로, 동료 목록은 그 오른쪽, 상태 아이콘은 구슬 아래로
		_orb.setup(18.0)
		_place(_orb, Control.PRESET_TOP_LEFT, Vector2(4, 24), _orb.size)
		_party.position = Vector2(_orb.size.x + 10, 28)
		_place(_status_row, Control.PRESET_TOP_LEFT, Vector2(8, 26 + _orb.size.y), Vector2(120, 16))
		_place(_buff_row, Control.PRESET_TOP_LEFT, Vector2(8, 26 + _orb.size.y), Vector2(300, 22))


func overlay_visible() -> bool:
	return _overlay.visible


## buttons: [[글자, 색, 누르면 할 일], ...]
func show_overlay(title: String, body: String, color := GD, buttons: Array = []) -> void:
	_overlay_title.text = title
	_overlay_title.label_settings.font_color = color
	_overlay_body.text = body
	for c in _overlay_buttons.get_children():
		c.queue_free()
	# 버튼이 많으면 줄여서 한 줄 가운데에 (2026-12-09: 5개면 오른쪽으로 넘쳐 가운데가 어긋남)
	var bw := minf(108.0, (590.0 - 10.0 * (buttons.size() - 1)) / maxf(buttons.size(), 1.0))
	for spec: Array in buttons:
		var mb := _menu_button(spec[0], spec[1], spec[2])
		mb.custom_minimum_size.x = bw
		_overlay_buttons.add_child(mb)
	_overlay.show()


func _menu_button(text: String, c: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(108, 28)
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", c)
	b.add_theme_color_override("font_hover_color", Color(c.r * 1.25, c.g * 1.25, c.b * 1.25))
	b.add_theme_color_override("font_pressed_color", c)
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.08, 0.16, 0.95)
		sb.border_color = c if st != "normal" else c.darkened(0.45)
		sb.set_border_width_all(2 if st != "normal" else 1)
		sb.set_corner_radius_all(5)
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(cb)
	return b


func hide_overlay() -> void:
	_overlay.hide()
	hide_skills()


## 내 스킬 화면에서 돌아올 때: 같은 일시정지 화면 다시
func show_overlay_again() -> void:
	_overlay.show()


## 앵커 기준 위치(off)와 크기(sz)로 배치한다. position 을 직접 쓰면 부모 크기에 따라 어긋난다.
func _place(c: Control, preset: int, off: Vector2, sz: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = off.x
	c.offset_top = off.y
	c.offset_right = off.x + sz.x
	c.offset_bottom = off.y + sz.y


## 스테이지 클리어 띠: 어두운 띠가 가운데서 양옆으로 펼쳐지고 금빛 선이 위아래를 두른다.
## 큰 제목이 튀어나오고(커졌다 줄어듦) 빛줄기가 한 번 훑고, 금빛 반짝이가 사방으로 튄다. 그림 파일 없이 도형만 쓴다.
class StageBanner extends Control:
	const DUR := 2.2
	const BAND_Y := -102.0 # 화면 가운데 기준 띠 위쪽 (캐릭터 머리 위)
	const BAND_H := 66.0
	const GOLD := Color(1.0, 0.82, 0.36)
	var _t := 0.0
	var _title: Label
	var _sub: Label
	## 반짝이: [방향, 빠르기, 크기, 색, 늦게 시작, 수명]
	var _sparks: Array = []
	var _rng := RandomNumberGenerator.new() # 게임 난수(GameRng)를 건드리지 않게 따로

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_title = _mk(30, Color(1.0, 0.88, 0.42), 8, Color(0.42, 0.14, 0.02))
		_title.label_settings.shadow_color = Color(1.0, 0.62, 0.15, 0.45)
		_title.label_settings.shadow_size = 14
		_title.label_settings.shadow_offset = Vector2.ZERO
		_put(_title, BAND_Y + 6.0, 40.0)
		_sub = _mk(12, Color(0.98, 0.95, 1.0), 4, Color(0.06, 0.03, 0.1))
		_put(_sub, BAND_Y + 45.0, 16.0)

	func _mk(sz: int, c: Color, outline: int, oc: Color) -> Label:
		var l := Label.new()
		var ls := LabelSettings.new()
		ls.font_size = sz
		ls.font_color = c
		ls.outline_size = outline
		ls.outline_color = oc
		l.label_settings = ls
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(l)
		return l

	## 가운데 기준 폭 640 줄. 크기를 정한 뒤 회전·크기 중심을 가운데로
	func _put(l: Label, y: float, h: float) -> void:
		l.set_anchors_preset(Control.PRESET_CENTER)
		l.offset_left = -320.0
		l.offset_right = 320.0
		l.offset_top = y
		l.offset_bottom = y + h
		l.pivot_offset = Vector2(320.0, h * 0.5)

	func start(title: String, sub: String) -> void:
		_title.text = title
		_sub.text = sub
		_sub.visible = sub != ""
		_sparks.clear()
		_rng.randomize()
		for i in 34:
			# 대부분 옆으로 튀게 (띠를 따라), 몇 개는 위아래로
			var side := 1.0 if i % 2 == 0 else -1.0
			var ang := _rng.randf_range(-0.55, 0.55) + (0.0 if side > 0.0 else PI)
			if i % 7 == 0:
				ang = _rng.randf_range(-PI, 0.0)
			var c := GOLD if i % 3 != 0 else Color(1.0, 0.97, 0.85)
			_sparks.append([Vector2.from_angle(ang), _rng.randf_range(90.0, 260.0), _rng.randf_range(2.0, 4.5), c,
				_rng.randf_range(0.0, 0.25) + (0.0 if i < 24 else 0.7), _rng.randf_range(0.8, 1.3)])
		step(0.0)
		show()

	func step(t: float) -> void:
		_t = t
		var out := clampf((DUR - t) / 0.4, 0.0, 1.0) # 끝에 사라짐
		# 제목: 0.2배에서 1.35배로 튀어나왔다가 1배로, 이후 살짝 숨쉬기
		var s := 1.0 + 0.02 * sin(t * 5.0)
		if t < 0.16:
			s = lerpf(0.2, 1.35, t / 0.16)
		elif t < 0.34:
			s = lerpf(1.35, 1.0, (t - 0.16) / 0.18)
		_title.scale = Vector2.ONE * s
		_title.modulate.a = clampf(t / 0.08, 0.0, 1.0) * out
		var ks := clampf((t - 0.28) / 0.25, 0.0, 1.0)
		_sub.modulate.a = ks * out
		_sub.position.y = (BAND_Y + 45.0) + size.y * 0.5 + (1.0 - ks) * 8.0
		queue_redraw()

	func _draw() -> void:
		var out := clampf((DUR - _t) / 0.4, 0.0, 1.0)
		var cx := size.x * 0.5
		var top := size.y * 0.5 + BAND_Y
		var kin := 1.0 - pow(1.0 - clampf(_t / 0.3, 0.0, 1.0), 3.0)
		var hw := size.x * 0.5 * kin
		# 띠: 가운데 진하고 양끝으로 옅어진다
		var dark := Color(0.06, 0.03, 0.1, 0.78 * out)
		var clear := Color(dark.r, dark.g, dark.b, 0.0)
		_grad(cx - hw, cx, top, BAND_H, clear, dark)
		_grad(cx, cx + hw, top, BAND_H, dark, clear)
		# 위아래 금빛 선
		var g := Color(GOLD.r, GOLD.g, GOLD.b, 0.95 * out)
		var g0 := Color(g.r, g.g, g.b, 0.0)
		for y: float in [top - 1.0, top + BAND_H - 1.0]:
			_grad(cx - hw, cx, y, 2.0, g0, g)
			_grad(cx, cx + hw, y, 2.0, g, g0)
		# 빛줄기: 띠를 왼쪽에서 오른쪽으로 한 번 훑는다
		var kw := clampf((_t - 0.22) / 0.7, 0.0, 1.0)
		if kw > 0.0 and kw < 1.0:
			var x := lerpf(cx - hw - 80.0, cx + hw + 40.0, kw)
			var a := 0.3 * sin(kw * PI) * out
			draw_colored_polygon(PackedVector2Array([Vector2(x + 26.0, top), Vector2(x + 64.0, top),
				Vector2(x + 38.0, top + BAND_H), Vector2(x, top + BAND_H)]), Color(1.0, 0.97, 0.85, a))
			draw_colored_polygon(PackedVector2Array([Vector2(x + 70.0, top), Vector2(x + 80.0, top),
				Vector2(x + 54.0, top + BAND_H), Vector2(x + 44.0, top + BAND_H)]), Color(1.0, 0.97, 0.85, a * 0.6))
		# 반짝이: 제목 가운데서 사방으로, 마름모가 작아지며 사라진다
		var o := Vector2(cx, top + 26.0)
		for sp: Array in _sparks:
			var age: float = _t - float(sp[4])
			var life: float = sp[5]
			if age <= 0.0 or age >= life:
				continue
			var k := age / life
			var d: Vector2 = sp[0]
			var p := o + d * float(sp[1]) * (1.0 - pow(1.0 - k, 2.0)) + Vector2(0.0, 30.0 * k * k)
			var r: float = float(sp[2]) * (1.0 - k)
			if r < 0.4:
				continue # 너무 작은 마름모는 삼각형 나누기가 실패한다
			var c: Color = sp[3]
			c.a = (1.0 - k) * out
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r * 1.6), p + Vector2(r, 0), p + Vector2(0, r * 1.6), p + Vector2(-r, 0)]), c)

	## 가로 그라데이션 사각형 (왼쪽 색 a → 오른쪽 색 b)
	func _grad(x0: float, x1: float, y: float, h: float, a: Color, b: Color) -> void:
		if x1 - x0 < 0.5:
			return
		draw_polygon(PackedVector2Array([Vector2(x0, y), Vector2(x1, y), Vector2(x1, y + h), Vector2(x0, y + h)]),
			PackedColorArray([a, b, b, a]))


const VIGNETTE_SHADER := """
shader_type canvas_item;
uniform float amount = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float v = smoothstep(0.5, 1.35, length(p * vec2(0.85, 1.0)));
	COLOR = vec4(0.7, 0.0, 0.04, v * amount);
}
"""

## 구슬 안쪽: 유리 속 붉은 물. 물높이 = 체력 비율, 물결치는 수면, 방금 잃은 체력(옅은 띠)이
## 천천히 빠지고, 보호막은 물 위에 푸른 층으로 얹힌다. 회복하면 잠깐 초록, 쓰러지면 잿빛.
const ORB_SHADER := """
shader_type canvas_item;
uniform float fill = 1.0;
uniform float ghost = 1.0;
uniform float shield = 0.0;
uniform float flash = 0.0;
uniform float low = 0.0;
uniform float hit = 0.0;
uniform float gray = 0.0;

float surface(float level, float x, float t) {
	// 가득 차거나 비면 물결을 줄여 구슬 가장자리에 틈이 보이지 않게
	float amp = 0.028 * smoothstep(0.0, 0.06, level) * smoothstep(1.0, 0.94, level);
	return level + amp * (sin(x * 5.0 + t * 2.3) * 0.65 + sin(x * 11.0 - t * 3.4) * 0.35);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float aa = fwidth(d) * 1.5;
	float mask = 1.0 - smoothstep(1.0 - aa, 1.0, d);
	float h = 1.0 - UV.y; // 바닥 0, 꼭대기 1
	float t = TIME;
	float s_hp = surface(fill, p.x, t);
	float s_gh = surface(ghost, p.x, t + 0.7);
	float s_sh = surface(min(fill + shield, 1.0), p.x, t + 1.3);
	// 빈 유리: 아주 어두운 자줏빛, 가운데가 조금 밝다
	vec3 col = mix(vec3(0.09, 0.03, 0.05), vec3(0.02, 0.01, 0.02), d);
	// 방금 잃은 체력: 옅은 주홍 띠
	if (h < s_gh && h >= s_hp) {
		col = mix(col, vec3(0.95, 0.45, 0.32), 0.6);
	}
	if (h < s_hp) {
		// 물: 바닥은 검붉고 수면 쪽이 밝다, 천천히 도는 소용돌이 무늬
		float k = clamp(h / max(fill, 0.05), 0.0, 1.0);
		vec3 deep = vec3(0.28, 0.0, 0.03);
		vec3 bright = vec3(0.92, 0.07, 0.1);
		col = mix(deep, bright, pow(k, 0.8));
		float swirl = sin(p.x * 6.0 + sin(p.y * 4.0 + t * 0.9) * 2.0 + t * 0.6) * sin(p.y * 7.0 - t * 0.7);
		col += vec3(0.12, 0.01, 0.02) * swirl;
		// 수면 바로 아래 밝은 줄
		col = mix(col, vec3(1.0, 0.45, 0.4), smoothstep(0.045, 0.0, s_hp - h) * 0.75);
		// 회복: 잠깐 초록빛
		col = mix(col, vec3(0.25, 0.95, 0.45) * (0.55 + 0.45 * k), flash * 0.8);
	}
	// 보호막: 물 위 푸르스름한 층, 가볍게 반짝인다
	if (shield > 0.0 && h >= s_hp && h < s_sh) {
		float glint = 0.5 + 0.5 * sin(p.x * 14.0 + h * 30.0 - t * 4.0);
		col = mix(col, vec3(0.55, 0.78, 1.0), 0.65 + 0.15 * glint);
		col = mix(col, vec3(0.95, 0.98, 1.0), smoothstep(0.035, 0.0, s_sh - h) * 0.8);
	}
	// 공 모양 그늘: 가장자리로 갈수록 어둡게
	col *= mix(1.0, 0.42, smoothstep(0.45, 1.0, d));
	// 체력이 적으면 안쪽 테두리가 붉게 맥박친다, 맞으면 잠깐 밝게
	col += vec3(0.9, 0.05, 0.05) * low * smoothstep(0.7, 1.0, d);
	col += vec3(0.35, 0.1, 0.1) * hit;
	// 쓰러짐·죽음: 잿빛
	float lum = dot(col, vec3(0.3, 0.55, 0.15));
	col = mix(col, vec3(lum) * 0.7, gray);
	// 유리 광택: 왼쪽 위 넓고 부드러운 빛 + 작은 반짝점, 오른쪽 아래 반사광
	vec2 q = p - vec2(-0.32, -0.42);
	float gl = smoothstep(0.42, 0.0, length(q * vec2(1.0, 1.7)));
	col += vec3(1.0, 0.95, 0.95) * gl * 0.32;
	col += vec3(1.0) * smoothstep(0.11, 0.0, length(p - vec2(-0.42, -0.5))) * 0.65;
	float rim_light = smoothstep(0.78, 0.97, d) * smoothstep(0.2, 0.9, p.x + p.y);
	col += vec3(1.0, 0.75, 0.7) * rim_light * 0.18;
	COLOR = vec4(col, mask);
}
"""


## 디아블로풍 체력 구슬 (그림 파일 없이 셰이더와 도형으로 그린다).
## 뒤판 그림자 → 유리 속 물(셰이더) → 청동 테두리·받침·수치 글자 순서로 겹친다.
class HpOrb extends Control:
	var r := 24.0
	var low := 0.0 # 0~1, 체력이 적을 때 맥박 세기 (HUD 가 화면 가장자리에도 쓴다)
	var _glass: ColorRect
	var _front: Control
	var _font: Font
	var _ghost := 1.0
	var _ghost_hold := 0.0
	var _last_k := -1.0
	var _last_max := -1.0
	var _rise := 0.0
	var _rise_t := 0.0
	var _flash := 0.0
	var _hit := 0.0
	var _t := 0.0
	var _txt := ""
	var _state := 0 # 0 살아 있음, 1 쓰러짐, 2 죽음
	var _bleed := 0.0
	var _bleed_max := 30.0
	var _sw := false # 두 번째 숨 대기 (초록 고리, "일어남 n")
	var _revive := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_font = ThemeDB.fallback_font
		_glass = ColorRect.new()
		_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = Shader.new()
		m.shader.code = ORB_SHADER
		_glass.material = m
		add_child(_glass)
		_front = Control.new()
		_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_front.draw.connect(_draw_front)
		add_child(_front)

	## 반지름을 정하고 크기를 맞춘다 (테두리·받침 몫 8 을 둘레에 더한다)
	func setup(radius: float) -> void:
		r = radius
		size = Vector2.ONE * (r + 8.0) * 2.0
		_glass.position = Vector2.ONE * 8.0
		_glass.size = Vector2.ONE * r * 2.0
		_front.size = size
		queue_redraw()

	func _mat() -> ShaderMaterial:
		return _glass.material as ShaderMaterial

	## 매 프레임: 내 캐릭터 값(참가자는 방장이 보낸 hp·max_hp·shield)으로 상태를 갱신한다
	func track(p: Player, delta: float) -> void:
		_t += delta
		if p == null:
			return
		var mx: float = maxf(p.max_hp, 1.0)
		var k := clampf(p.hp / mx, 0.0, 1.0)
		_state = 2 if not p.alive and not p.downed else (1 if p.downed else 0)
		_bleed = p.bleed_t
		_bleed_max = p.bleed_max()
		_sw = p.second_wind
		_revive = p.revive_progress
		if _state != 0:
			k = 0.0
		if _last_k < 0.0 or not is_equal_approx(mx, _last_max):
			# 처음이거나 최대 체력이 바뀌었으면(레벨업 등) 번쩍이지 않고 그대로 맞춘다
			_ghost = maxf(_ghost if _last_k >= 0.0 else k, k)
			_rise = 0.0
		elif k > _last_k:
			# 작은 회복(흡혈 등)이 이어져도 매번 번쩍이지 않게 0.25초 동안 모아서 본다
			_rise += k - _last_k
			if _rise > 0.02:
				_flash = 1.0
				_rise = 0.0
		elif k < _last_k:
			_ghost_hold = 0.45
			# 자잘한 도트 피해에는 흔들지 않는다 (최대 체력 1.5% 이상 한 번에 잃을 때만)
			if _last_k - k > 0.015:
				_hit = 1.0
		_rise_t -= delta
		if _rise_t <= 0.0:
			_rise_t = 0.25
			_rise = 0.0
		_last_k = k
		_last_max = mx
		# 잃은 체력 띠: 잠깐 머물렀다가 천천히 빠진다. 회복하면 바로 따라 올라간다
		if k >= _ghost:
			_ghost = k
		elif _ghost_hold > 0.0:
			_ghost_hold -= delta
		else:
			_ghost = move_toward(_ghost, k, delta * maxf(0.12, (_ghost - k) * 1.6))
		_flash = maxf(_flash - delta * 2.2, 0.0)
		_hit = maxf(_hit - delta * 5.0, 0.0)
		# 30% 아래: 낮을수록 세고 빠르게 맥박
		low = 0.0
		if _state == 0 and k < 0.3:
			var sev := 1.0 - k / 0.3
			low = (0.35 + 0.45 * sev) * (0.55 + 0.45 * sin(_t * (5.0 + 4.0 * sev)))
		var m := _mat()
		m.set_shader_parameter("fill", k)
		m.set_shader_parameter("ghost", _ghost)
		m.set_shader_parameter("shield", 0.0 if _state != 0 else clampf(p.shield / mx, 0.0, 1.0))
		m.set_shader_parameter("flash", _flash)
		m.set_shader_parameter("low", maxf(low, 0.0))
		m.set_shader_parameter("hit", _hit)
		m.set_shader_parameter("gray", 0.0 if _state == 0 else 1.0)
		if _state == 1:
			_txt = (Loc.t("일어남 %d") if _sw else Loc.t("쓰러짐 %d")) % ceili(_bleed)
		elif _state == 2:
			_txt = Loc.t("사망")
		elif p.shield > 0.0:
			_txt = "%d+%d" % [ceili(p.hp), ceili(p.shield)]
		else:
			_txt = "%d / %d" % [ceili(p.hp), ceili(mx)]
		# 맞으면 살짝 흔들린다
		_glass.position = Vector2.ONE * 8.0 + Vector2(sin(_t * 70.0), cos(_t * 53.0)) * _hit * 1.2
		_front.queue_redraw()

	## 뒤판: 구슬 뒤 그림자와 받침대 바닥
	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c + Vector2(0, 1.5), r + 5.0, Color(0, 0, 0, 0.45))
		draw_circle(c, r + 1.0, Color(0.03, 0.02, 0.03))

	## 앞판: 청동 테두리, 아래를 감싸는 받침, 둘레 징, 위 장식, 수치 글자
	func _draw_front() -> void:
		var c := size * 0.5
		var dark := Color(0.12, 0.09, 0.08)
		var bronze := Color(0.5, 0.38, 0.24)
		var light := Color(0.86, 0.7, 0.45)
		# 테두리: 두꺼운 어두운 띠 + 안팎 밝은 선, 위쪽이 빛을 받아 더 밝다
		_front.draw_arc(c, r + 2.0, 0.0, TAU, 72, dark, 4.0, true)
		_front.draw_arc(c, r + 0.4, 0.0, TAU, 72, bronze, 1.0, true)
		_front.draw_arc(c, r + 4.0, 0.0, TAU, 72, Color(0.32, 0.24, 0.16), 1.0, true)
		_front.draw_arc(c, r + 0.4, PI * 1.08, PI * 1.92, 32, light, 1.0, true)
		# 아래를 감싸 쥐는 받침 (양 끝은 갈고리처럼 뾰족)
		var a0 := PI * 0.14
		var a1 := PI * 0.86
		_front.draw_arc(c, r + 5.0, a0, a1, 40, dark, 3.4, true)
		_front.draw_arc(c, r + 6.4, a0 + 0.05, a1 - 0.05, 40, bronze, 1.0, true)
		for a: float in [a0, a1]:
			var dir := Vector2.from_angle(a)
			var tip := c + dir * (r + 5.0) + dir.orthogonal() * (-1.0 if a == a0 else 1.0) * 5.0
			var b0 := c + dir * (r + 3.0)
			var b1 := c + dir * (r + 7.2)
			_front.draw_colored_polygon(PackedVector2Array([b0, tip, b1]), bronze)
		# 둘레 징 10개
		for i in 10:
			var a := TAU * float(i) / 10.0 - PI * 0.5
			var pos := c + Vector2.from_angle(a) * (r + 2.0)
			_front.draw_circle(pos, 1.25, light if sin(a) < 0.0 else bronze)
		# 꼭대기 마름모 장식
		var top := c + Vector2(0, -(r + 3.5))
		_front.draw_colored_polygon(PackedVector2Array([top + Vector2(0, -4.0), top + Vector2(3.0, 0), top + Vector2(0, 3.0), top + Vector2(-3.0, 0)]), dark)
		_front.draw_colored_polygon(PackedVector2Array([top + Vector2(0, -2.6), top + Vector2(1.8, 0), top + Vector2(0, 1.8), top + Vector2(-1.8, 0)]), Color(0.95, 0.2, 0.22))
		# 체력이 적으면 테두리 바깥이 붉게 빛난다
		if low > 0.0:
			_front.draw_arc(c, r + 3.0, 0.0, TAU, 72, Color(1.0, 0.12, 0.1, low * 0.8), 2.5, true)
			_front.draw_arc(c, r + 5.5, 0.0, TAU, 72, Color(1.0, 0.1, 0.1, low * 0.3), 3.0, true)
		# 회복: 테두리에 초록 빛
		if _flash > 0.0:
			_front.draw_arc(c, r + 3.0, 0.0, TAU, 72, Color(0.4, 1.0, 0.55, _flash * 0.85), 2.5, true)
		# 쓰러짐: 남은 시간(빨강)과 부활 진행(초록) 고리
		if _state == 1:
			_front.draw_arc(c, r + 2.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(_bleed / _bleed_max, 0.0, 1.0), 48, Color(0.4, 1.0, 0.55) if _sw else Color(1.0, 0.25, 0.25), 2.0, true)
			if _revive > 0.0:
				_front.draw_arc(c, r - 2.0, -PI * 0.5, -PI * 0.5 + TAU * _revive, 48, Color(0.4, 1.0, 0.6), 2.5, true)
		# 수치: 구슬 한가운데 (아래에 두면 체력이 적을 때 남은 물을 가린다)
		var fs := 8 if r >= 22.0 else 7
		var w := r * 2.0 + 8.0
		var tp := c + Vector2(-w * 0.5, float(fs) * 0.4)
		var tc := Color(1.0, 0.85, 0.85) if low <= 0.0 else Color(1.0, 0.55 + 0.3 * (1.0 - low), 0.55)
		_front.draw_string_outline(_font, tp, Loc.t(_txt), HORIZONTAL_ALIGNMENT_CENTER, w, fs, 3, Color(0.05, 0.02, 0.03, 0.95))
		_front.draw_string(_font, tp, Loc.t(_txt), HORIZONTAL_ALIGNMENT_CENTER, w, fs, tc)


## 버프·디버프 줄: 아이콘(둘레 고리 = 남은 시간, 버프 금색·디버프 빨강) + 오른쪽 아래 남은 초. 3초 남으면 깜빡인다
func _draw_buffs() -> void:
	var bl: Array = _buff_row.get_meta("list", [])
	_buff_cells.clear()
	var x := 0.0
	var blink := int(game.time * 4.0) % 2 == 0
	for b: Array in bl:
		var info: Array = Player.BUFF_SHOW.get(b[0], ["", "", "", false])
		var left: int = b[1]
		var total: float = maxf(float(b[2]), 1.0)
		var bad: bool = info[3]
		_buff_cells.append([Rect2(x, 0, 20, 22), b[0]])
		var c := Vector2(x + 9, 9)
		var fade := 0.35 if (left <= 3 and total > 3.0 and blink and b.size() <= 3) else 1.0
		_buff_row.draw_circle(c, 9.0, Color(0.05, 0.04, 0.08, 0.8 * fade))
		var k := clampf(float(left) / total, 0.0, 1.0)
		var rc := Color(1.0, 0.35, 0.35) if bad else Color(1.0, 0.85, 0.35)
		_buff_row.draw_arc(c, 8.5, -PI / 2.0, -PI / 2.0 + TAU * k, 24, Color(rc.r, rc.g, rc.b, 0.95 * fade), 1.5)
		var path: String = info[2]
		if not _buff_tex.has(path):
			_buff_tex[path] = load(path) if path != "" and ResourceLoader.exists(path) else null
		var tex: Texture2D = _buff_tex[path]
		if tex != null:
			_buff_row.draw_texture_rect(tex, Rect2(c - Vector2(6, 6), Vector2(12, 12)), false, Color(1, 1, 1, fade))
		var txt: String = b[3] if b.size() > 3 else str(left)
		var tp := Vector2(x + (7 if b.size() > 3 else 11), 21)
		_buff_row.draw_string_outline(_font, tp, Loc.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 3, Color(0.03, 0.02, 0.06, 0.95))
		_buff_row.draw_string(_font, tp, Loc.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1.0, 0.75, 0.75) if bad else Color(1.0, 0.95, 0.7))
		x += 22.0


## 툴팁: 마우스가 아이콘 위에 있거나, 누른 뒤 2.5초 동안
func _update_tip(delta: float) -> void:
	var id := ""
	_tip_touch_t = maxf(_tip_touch_t - delta, 0.0)
	if _tip_touch_t > 0.0:
		id = _tip_id
	elif _buff_row.is_visible_in_tree():
		var mp := _buff_row.get_local_mouse_position()
		for cell: Array in _buff_cells:
			if (cell[0] as Rect2).has_point(mp):
				id = cell[1]
				break
	if id != "" and not _row_has(id):
		id = ""
	if id == "":
		if _tip != null:
			_tip.hide()
		_tip_id = ""
		return
	_show_tip(id)


func _row_has(id: String) -> bool:
	for cell: Array in _buff_cells:
		if cell[1] == id:
			return true
	return false


func _show_tip(id: String) -> void:
	if _tip == null:
		_tip = PanelContainer.new()
		_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.06, 0.05, 0.1, 0.94)
		sb.border_color = Color(0.5, 0.45, 0.65)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		sb.set_content_margin_all(5)
		_tip.add_theme_stylebox_override("panel", sb)
		_tip_label = _slabel(9, Color(0.92, 0.9, 0.98), "")
		_tip.add_child(_tip_label)
		_buff_row.get_parent().add_child(_tip)
	var info: Array = Player.BUFF_SHOW.get(id, ["", "", "", false])
	var left := 0
	for b: Array in _buff_row.get_meta("list", []):
		if b[0] == id:
			left = b[1]
	_tip_id = id
	var shown := ""
	for b: Array in _buff_row.get_meta("list", []):
		if b[0] == id and b.size() > 3:
			shown = str(b[3])
	_tip_label.text = ("%s  %s\n%s" % [info[0], shown, info[1]]) if shown != "" else (Loc.f("%s  (%d초 남음)\n%s", [info[0], left, info[1]]))
	_tip_label.label_settings.font_color = Color(1.0, 0.7, 0.7) if info[3] else Color(1.0, 0.9, 0.6)
	_tip.reset_size()
	var cell_x := 0.0
	for cell: Array in _buff_cells:
		if cell[1] == id:
			cell_x = (cell[0] as Rect2).position.x
	var gp := _buff_row.global_position + Vector2(cell_x, 0)
	var y := gp.y - _tip.size.y - 4.0
	if y < 0.0:
		y = gp.y + 26.0 # 휴대폰(위쪽 줄): 아래로
	_tip.position = Vector2(clampf(gp.x, 2.0, _buff_row.get_viewport_rect().size.x - _tip.size.x - 2.0), y)
	_tip.show()


## 휴대폰: 아이콘을 누르면 툴팁 (조이스틱보다 먼저 받는다, TouchControls 가 묻는다)
func effects_tap(screen_pos: Vector2) -> bool:
	if not _buff_row.is_visible_in_tree():
		return false
	var lp := screen_pos - _buff_row.global_position
	for cell: Array in _buff_cells:
		if (cell[0] as Rect2).grow(3.0).has_point(lp):
			_tip_id = cell[1]
			_tip_touch_t = 2.5
			return true
	return false


# ---------------------------------------------------------------- 내 스킬 화면 (일시정지·도움말의 "내 스킬", K)

var _skills: ColorRect
var _skills_list: VBoxContainer
var _skills_back: Callable
var _skill_tex := {}


func skills_visible() -> bool:
	return _skills != null and _skills.visible


## rows: Upgrades.skill_sheet. 비어 있으면 "불러오는 중" (참가자는 방장 답을 기다린다)
func show_skills(rows: Array, back: Callable) -> void:
	if _skills == null:
		_build_skills()
	_skills_back = back
	_overlay.hide()
	_skills.show()
	show_skills_rows(rows)


func show_skills_rows(rows: Array) -> void:
	if not skills_visible():
		return
	for c in _skills_list.get_children():
		c.queue_free()
	if rows.is_empty():
		_skills_list.add_child(_slabel(11, Color(0.8, 0.78, 0.9), Loc.t("불러오는 중…")))
		return
	for r: Dictionary in rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := TextureRect.new()
		ic.custom_minimum_size = Vector2(26, 26)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var path: String = r.get("icon", "")
		if path != "":
			if not _skill_tex.has(path):
				_skill_tex[path] = load(path) if ResourceLoader.exists(path) else null
			ic.texture = _skill_tex[path]
		row.add_child(ic)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var head: String = r.name
		if int(r.get("max", 0)) > 0:
			head += "   Lv %d / %d" % [int(r.level), int(r.max)] + (Loc.f("  (+%d 장비)", int(r.bonus)) if int(r.get("bonus", 0)) > 0 else "")
		col.add_child(_slabel(11, GD, head))
		if str(r.get("desc", "")) != "":
			col.add_child(_slabel(9, Color(0.9, 0.88, 0.96), str(r.desc), true))
		if str(r.get("stats", "")) != "":
			col.add_child(_slabel(9, Color(0.45, 0.88, 1.0), str(r.stats), true))
		row.add_child(col)
		_skills_list.add_child(row)


func hide_skills() -> void:
	if _skills != null:
		_skills.hide()


func skills_back() -> void:
	hide_skills()
	if _skills_back.is_valid():
		_skills_back.call()


func _build_skills() -> void:
	_skills = _rect(_overlay.get_parent(), Color(0.03, 0.02, 0.06, 0.9))
	_skills.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_skills.mouse_filter = Control.MOUSE_FILTER_STOP
	var t := _label(_skills, 18, GD)
	t.text = Loc.t("내 스킬")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(t, Control.PRESET_CENTER_TOP, Vector2(-150, 10), Vector2(300, 24))
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_place(sc, Control.PRESET_FULL_RECT, Vector2.ZERO, Vector2.ZERO)
	sc.offset_left = 40
	sc.offset_right = -40
	sc.offset_top = 40
	sc.offset_bottom = -44
	_skills.add_child(sc)
	_skills_list = VBoxContainer.new()
	_skills_list.add_theme_constant_override("separation", 7)
	_skills_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_skills_list)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	_place(btns, Control.PRESET_CENTER_BOTTOM, Vector2(-150, -36), Vector2(300, 28))
	btns.add_child(_menu_button(Loc.t("돌아가기"), CY, skills_back))
	_skills.add_child(btns)


func _slabel(size: int, c: Color, text: String, wrap := false) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = c
	ls.outline_size = 3
	ls.outline_color = Color(0.04, 0.03, 0.07)
	l.label_settings = ls
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 480
	return l


# ---------------------------------------------------------------- 보스 전리품 카드

const IGRID := preload("res://scripts/ui/item_grid.gd")
var _loot: PanelContainer
var _loot_tw: Tween


## 보스 전리품: 화면 위쪽 가운데에 아이콘·등급·이름·옵션 카드를 6초 띄운다 (누르기는 막지 않는다)
func loot_show(item: Dictionary, mailed := false) -> void:
	if _loot != null:
		_loot.queue_free()
	var t := Equipment.tier_of(item)
	var tc := Equipment.tier_color(t)
	_loot = PanelContainer.new()
	_loot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.04, 0.09, 0.93)
	sb.border_color = tc
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	sb.shadow_color = Color(tc.r, tc.g, tc.b, 0.45)
	sb.shadow_size = 8
	_loot.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loot.add_child(row)
	var ic: Control = IGRID.U.make_icon(item, 44.0)
	ic.custom_minimum_size = Vector2(44, 44)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(ic)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	col.add_child(_slabel(10, GD, Loc.t("보스 전리품!")))
	col.add_child(_slabel(13, tc, "[%s] %s  ·  Lv %d" % [Equipment.tier_name(t), Loc.t(str(item.get("name", "?"))), int(item.get("ilvl", 1))]))
	var mods := Equipment.describe_mods(item.get("mods", {}))
	if mods != "":
		var ml := _slabel(9, Color(0.85, 0.9, 1.0), mods, true)
		ml.custom_minimum_size.x = 240
		col.add_child(ml)
	if mailed:
		col.add_child(_slabel(9, Color(1.0, 0.6, 0.45), Loc.t("가방이 가득 차 우편함으로 보냈습니다 · 메뉴 '상점 · 가방'의 우편함에서 받기")))
	else:
		col.add_child(_slabel(9, Color(0.7, 0.68, 0.8), Loc.t("가방에 넣었습니다 · 정비 화면에서 장착")))
	_overlay.get_parent().add_child(_loot)
	_loot.reset_size()
	var vw := _loot.get_viewport_rect().size.x
	_loot.position = Vector2((vw - _loot.size.x) * 0.5, 64)
	_loot.pivot_offset = _loot.size * 0.5
	_loot.scale = Vector2(0.6, 0.6)
	_loot.modulate.a = 0.0
	if _loot_tw != null:
		_loot_tw.kill()
	_loot_tw = create_tween()
	_loot_tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_loot_tw.tween_property(_loot, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_loot_tw.parallel().tween_property(_loot, "modulate:a", 1.0, 0.2)
	_loot_tw.tween_interval(6.0)
	_loot_tw.tween_property(_loot, "modulate:a", 0.0, 0.5)
	_loot_tw.tween_callback(_loot.queue_free)
	Sfx.play("chest")
