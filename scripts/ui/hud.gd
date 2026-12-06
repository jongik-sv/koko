class_name Hud
extends CanvasLayer
## 상단 경험치 바, 타이머, 레벨, 처치 수, 궁극기 게이지, 엘리트 체력, 알림, 일시정지·결과 화면.

const CY := Color(0.25, 0.89, 1.0)
const MG := Color(1.0, 0.31, 0.72)
const GD := Color(1.0, 0.79, 0.29)

signal pause_pressed
signal ult_pressed
signal blink_pressed

var game: Node
var _xp_fill: ColorRect
var _time: Label
var _level: Label
var _kills: Label
var _ult_fill: ColorRect
var _ult_label: Label
var _boss_box: Control
var _boss_fill: ColorRect
var _stag_fill: ColorRect # 무력화 게이지 (체력바 아래)
## 내 캐릭터에 걸린 상태이상 아이콘 (궁극기 게이지 위). Player.status_bits 비트 순서와 같다.
const STATUS_ICONS := ["status_chill", "status_poison", "status_shock", "status_vulnerable", "status_root", "status_stun"]
var _status_row: HBoxContainer
var _status_icons: Array[TextureRect] = []
var _status_shown := -1
var _boss_name: Label
var _toast: Label
var _toast_t := 0.0
var _aw_icon: TextureRect # 각성할 때 가운데 크게 뜨는 무기 아이콘
var _aw_t := 0.0
var _debug: Label
var _overlay: ColorRect
var _blink_fill: ColorRect
var _blink_label: Label
var _banner: Label
var _banner_sub: Label
var _banner_t := 0.0
var _flash: ColorRect
var _overlay_title: Label
var _overlay_body: Label
var _overlay_buttons: HBoxContainer # 일시정지·결과 화면 버튼 (마우스·터치용)
var _party: Control # 파티 체력 (왼쪽 위): 나 + 동료들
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
	_place(_time, Control.PRESET_CENTER_TOP, Vector2(-70, 12), Vector2(140, 20))

	_level = _label(root, 11, CY)
	_level.position = Vector2(8, 12)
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

	# 궁극기 게이지 (왼쪽 아래)
	var ult_bg := _rect(root, Color(0.06, 0.05, 0.1, 0.9))
	_place(ult_bg, Control.PRESET_BOTTOM_LEFT, Vector2(8, -16), Vector2(90, 6))
	_ult_fill = _rect(ult_bg, MG)
	_ult_fill.position = Vector2(1, 1)
	_ult_fill.size = Vector2(0, 4)
	_ult_label = _label(root, 9, Color(0.85, 0.8, 0.95))
	_place(_ult_label, Control.PRESET_BOTTOM_LEFT, Vector2(8, -30), Vector2(0, 0))
	# 마우스용: 궁극기 게이지를 누르면 궁극기, 오른쪽 위 버튼은 일시정지
	var ult_btn := _hit_button(root, "")
	_place(ult_btn, Control.PRESET_BOTTOM_LEFT, Vector2(4, -34), Vector2(110, 30))
	ult_btn.pressed.connect(func() -> void: ult_pressed.emit())
	# 점멸 버튼 (궁극기 게이지 오른쪽). 아래에서 차오르는 막대가 재사용 대기
	var blink_bg := _rect(root, Color(0.06, 0.05, 0.1, 0.9))
	_place(blink_bg, Control.PRESET_BOTTOM_LEFT, Vector2(120, -34), Vector2(30, 28))
	_blink_fill = _rect(blink_bg, Color(0.25, 0.89, 1.0, 0.35))
	_blink_fill.position = Vector2(1, 1)
	_blink_fill.size = Vector2(28, 26)
	_blink_label = _label(blink_bg, 8, Color(0.9, 0.95, 1.0))
	_blink_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_blink_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_blink_label.size = Vector2(30, 28)
	var blink_btn := _hit_button(root, "")
	_place(blink_btn, Control.PRESET_BOTTOM_LEFT, Vector2(120, -34), Vector2(30, 28))
	blink_btn.pressed.connect(func() -> void: blink_pressed.emit())
	var pause_btn := _hit_button(root, "II")
	_place(pause_btn, Control.PRESET_TOP_RIGHT, Vector2(-26, 28), Vector2(18, 16))
	pause_btn.pressed.connect(func() -> void: pause_pressed.emit())
	_mouse_widgets = [ult_bg, _ult_label, ult_btn, blink_bg, blink_btn, pause_btn]
	_status_row = HBoxContainer.new()
	_status_row.add_theme_constant_override("separation", 2)
	_status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_status_row, Control.PRESET_BOTTOM_LEFT, Vector2(8, -54), Vector2(120, 16))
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
	_place(_overlay_buttons, Control.PRESET_CENTER, Vector2(-250, 96), Vector2(500, 30))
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


## 한 줄에 한 명: 직업 색 점, 이름, 체력 막대(보호막은 위에 덧칠). 쓰러지면 남은 시간과 부활 진행.
func _draw_party() -> void:
	var y := 0.0
	for p: Player in game.players:
		var me: bool = p == game.local_player
		var c: Color = p.cdef.color
		var name: String = p.display_name if p.display_name != "" else p.cdef.name
		_party.draw_circle(Vector2(3, y + 5), 3.0, c)
		_party.draw_string(_font, Vector2(9, y + 8), name, HORIZONTAL_ALIGNMENT_LEFT, 100, 8, Color.WHITE if me else Color(0.85, 0.83, 0.92))
		var bar := Rect2(9, y + 11, 70, 4)
		_party.draw_rect(bar, Color(0.06, 0.04, 0.1, 0.9))
		if p.downed:
			_party.draw_rect(Rect2(bar.position, Vector2(bar.size.x * p.bleed_t / Player.BLEED_TIME, bar.size.y)), Color(0.7, 0.15, 0.2))
			if p.revive_progress > 0.0:
				_party.draw_rect(Rect2(bar.position, Vector2(bar.size.x * p.revive_progress, 2)), Color(0.5, 2.0, 0.8))
			_party.draw_string(_font, Vector2(83, y + 15), "쓰러짐 %d초" % ceili(p.bleed_t), HORIZONTAL_ALIGNMENT_LEFT, 70, 8, Color(1.0, 0.4, 0.45))
		elif not p.alive:
			_party.draw_string(_font, Vector2(83, y + 15), "사망", HORIZONTAL_ALIGNMENT_LEFT, 70, 8, Color(0.6, 0.55, 0.65))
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
	if p != null:
		var w: float = _xp_fill.get_parent().size.x - 2.0
		_xp_fill.size.x = w * clampf(float(p.xp) / p.xp_next, 0.0, 1.0)
		_level.text = "Lv %d  %s" % [p.level, p.display_name]
		_ult_fill.size.x = 88.0 * p.ult_charge / 100.0
		if p.ult_t > 0.0:
			_ult_label.text = "%s %.1f초" % [p.cdef.ult_name, p.ult_t]
			_ult_fill.size.x = 88.0 * clampf(p.ult_t / p.ult_total, 0.0, 1.0)
		elif p.ult_charge >= 100.0:
			_ult_label.text = "궁극기 준비! [Space]"
		else:
			_ult_label.text = "궁극기 %d%%" % int(p.ult_charge)
	_party.queue_redraw()
	var t: float = game.time
	_time.text = "%02d:%02d" % [int(t) / 60, int(t) % 60]
	if game.fast != 1.0:
		_time.text += "  ×%s" % str(snappedf(game.fast, 0.1)).trim_suffix(".0")
	_kills.text = "처치 %d   금화 %d" % [game.kills, game.gold]
	# 보스·엘리트 체력: 참가자는 방장이 보낸 값 (game.boss_hud = [이름, 비율])
	var bh: Array = game.boss_hud
	if not game.is_client():
		var boss: EnemyManager.Enemy = game.enemies.elite_alive()
		bh = [] if boss == null else [boss.def.name, boss.hp / boss.max_hp, boss.stag / boss.stag_need, boss.stag_t > 0.0]
	_boss_box.visible = not bh.is_empty()
	if not bh.is_empty():
		_boss_name.text = bh[0]
		_boss_fill.size.x = 238.0 * clampf(bh[1], 0.0, 1.0)
		# 무력화 게이지: 차오르는 금색, 무력화 중이면 가득 찬 채 깜빡임
		var broken: bool = bh.size() > 3 and bh[3]
		var sr: float = 1.0 if broken else (bh[2] if bh.size() > 2 else 0.0)
		_stag_fill.size.x = 158.0 * clampf(sr, 0.0, 1.0)
		_stag_fill.color = Color(1.0, 0.95, 0.6) if broken and int(game.time * 8.0) % 2 == 0 else GD
	if p != null and p.status_bits != _status_shown:
		_status_shown = p.status_bits
		for k in _status_icons.size():
			_status_icons[k].visible = p.status_bits & (1 << k) != 0
	if p != null:
		var cd: float = p.blink_cd / Player.BLINK_CD
		_blink_fill.size.y = 26.0 * (1.0 - cd)
		_blink_fill.position.y = 1.0 + 26.0 * cd
		_blink_fill.color = Color(0.25, 0.89, 1.0, 0.7 if cd <= 0.0 else 0.25)
		_blink_label.text = "점멸" if cd <= 0.0 else "%.0f" % ceilf(p.blink_cd)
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
	_debug.text = "fps %d  적 %d  투사체 %d" % [Engine.get_frames_per_second(), game.enemies.active.size(), game.projectiles.active.size()]


## 휴대폰: 마우스용 버튼을 숨기고 터치 조작을 켠다
func set_touch_mode(on: bool) -> void:
	touch.game = game
	touch.visible = on
	for w in _mouse_widgets:
		w.visible = not on
	_debug.visible = not on # 오른쪽 아래 궁극기 버튼과 겹친다


func overlay_visible() -> bool:
	return _overlay.visible


## buttons: [[글자, 색, 누르면 할 일], ...]
func show_overlay(title: String, body: String, color := GD, buttons: Array = []) -> void:
	_overlay_title.text = title
	_overlay_title.label_settings.font_color = color
	_overlay_body.text = body
	for c in _overlay_buttons.get_children():
		c.queue_free()
	for spec: Array in buttons:
		_overlay_buttons.add_child(_menu_button(spec[0], spec[1], spec[2]))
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


## 앵커 기준 위치(off)와 크기(sz)로 배치한다. position 을 직접 쓰면 부모 크기에 따라 어긋난다.
func _place(c: Control, preset: int, off: Vector2, sz: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = off.x
	c.offset_top = off.y
	c.offset_right = off.x + sz.x
	c.offset_bottom = off.y + sz.y
