class_name Hud
extends CanvasLayer
## 상단 경험치 바, 타이머, 레벨, 처치 수, 궁극기 게이지, 엘리트 체력, 알림, 일시정지·결과 화면.

const CY := Color(0.25, 0.89, 1.0)
const MG := Color(1.0, 0.31, 0.72)
const GD := Color(1.0, 0.79, 0.29)

var game: Node
var _xp_fill: ColorRect
var _time: Label
var _level: Label
var _kills: Label
var _ult_fill: ColorRect
var _ult_label: Label
var _boss_box: Control
var _boss_fill: ColorRect
var _boss_name: Label
var _toast: Label
var _toast_t := 0.0
var _debug: Label
var _overlay: ColorRect
var _overlay_title: Label
var _overlay_body: Label


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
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
	_place(_time, Control.PRESET_CENTER_TOP, Vector2(-40, 12), Vector2(80, 20))

	_level = _label(root, 11, CY)
	_level.position = Vector2(8, 12)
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

	_toast = _label(root, 12, GD)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_toast, Control.PRESET_CENTER, Vector2(-200, -110), Vector2(400, 18))
	_toast.modulate.a = 0.0

	_debug = _label(root, 8, Color(0.6, 0.58, 0.7))
	_debug.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(_debug, Control.PRESET_BOTTOM_RIGHT, Vector2(-208, -14), Vector2(200, 12))

	# 일시정지 / 결과 화면
	_overlay = _rect(root, Color(0.03, 0.02, 0.06, 0.82))
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.hide()
	_overlay_title = _label(_overlay, 28, GD)
	_overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_overlay_title, Control.PRESET_CENTER, Vector2(-250, -70), Vector2(500, 36))
	_overlay_body = _label(_overlay, 12, Color(0.88, 0.85, 0.95))
	_overlay_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_overlay_body, Control.PRESET_CENTER, Vector2(-250, -24), Vector2(500, 120))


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


func toast(text: String) -> void:
	_toast.text = text
	_toast_t = 2.2


func refresh(delta: float) -> void:
	var p: Player = game.local_player
	if p != null:
		var w: float = _xp_fill.get_parent().size.x - 2.0
		_xp_fill.size.x = w * clampf(float(p.xp) / p.xp_next, 0.0, 1.0)
		_level.text = "Lv %d  %s" % [p.level, p.display_name]
		_ult_fill.size.x = 88.0 * p.ult_charge / 100.0
		if p.ult_t > 0.0:
			_ult_label.text = "룬 폭주 %.1f초" % p.ult_t
			_ult_fill.size.x = 88.0 * p.ult_t / Player.ULT_TIME
		elif p.ult_charge >= 100.0:
			_ult_label.text = "궁극기 준비! [Space]"
		else:
			_ult_label.text = "궁극기 %d%%" % int(p.ult_charge)
	var t: float = game.time
	_time.text = "%02d:%02d" % [int(t) / 60, int(t) % 60]
	_kills.text = "처치 %d   금화 %d" % [game.kills, game.gold]
	var boss: EnemyManager.Enemy = game.enemies.elite_alive()
	_boss_box.visible = boss != null
	if boss != null:
		_boss_name.text = boss.def.name
		_boss_fill.size.x = 238.0 * clampf(boss.hp / boss.max_hp, 0.0, 1.0)
	if _toast_t > 0.0:
		_toast_t -= delta
		_toast.modulate.a = clampf(_toast_t / 0.4, 0.0, 1.0)
	_debug.text = "fps %d  적 %d  투사체 %d" % [Engine.get_frames_per_second(), game.enemies.active.size(), game.projectiles.active.size()]


func show_overlay(title: String, body: String, color := GD) -> void:
	_overlay_title.text = title
	_overlay_title.label_settings.font_color = color
	_overlay_body.text = body
	_overlay.show()


func hide_overlay() -> void:
	_overlay.hide()


## 앵커 기준 위치(off)와 크기(sz)로 배치한다. position 을 직접 쓰면 부모 크기에 따라 어긋난다.
func _place(c: Control, preset: int, off: Vector2, sz: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = off.x
	c.offset_top = off.y
	c.offset_right = off.x + sz.x
	c.offset_bottom = off.y + sz.y
