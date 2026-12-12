class_name GroundSelect
extends Control
## 사냥터 고르기 (직업 → 사냥터 → 스테이지). 3×2 카드, 열린 사냥터를 고르면 스테이지 지도로 간다.
## 잠긴 사냥터는 어둡게 + 자물쇠, 누르면 까닭(준비 중 · 필요 레벨)을 아래에 띄운다. Grounds.LIST 참고.

signal picked(id: String)
signal back

const CARD := Vector2(190, 108)
const GAP := Vector2(10, 10)
const COLS := 3

var _cards: Array[Button] = []
var _sel := 0
var _lv := 1
var _info: Label
var _msg: Label
var _msg_tw: Tween
var _cls_label: Label


## 자물쇠 그림 (그림 파일 없이 선으로)
class LockIcon extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var gold := Color(0.95, 0.8, 0.4)
		var dark := Color(0.06, 0.04, 0.1)
		# 고리
		draw_arc(c + Vector2(0, -6), 9.0, PI, TAU, 16, dark, 7.0)
		draw_arc(c + Vector2(0, -6), 9.0, PI, TAU, 16, gold, 4.0)
		draw_line(c + Vector2(-9, -6), c + Vector2(-9, 0), dark, 7.0)
		draw_line(c + Vector2(9, -6), c + Vector2(9, 0), dark, 7.0)
		draw_line(c + Vector2(-9, -6), c + Vector2(-9, 0), gold, 4.0)
		draw_line(c + Vector2(9, -6), c + Vector2(9, 0), gold, 4.0)
		# 몸통
		var body := Rect2(c + Vector2(-14, -1), Vector2(28, 21))
		draw_rect(body.grow(2.0), dark)
		draw_rect(body, gold)
		draw_rect(Rect2(body.position + Vector2(2, 2), Vector2(24, 4)), gold.lightened(0.35))
		# 열쇠 구멍
		draw_circle(c + Vector2(0, 7), 3.2, dark)
		draw_rect(Rect2(c + Vector2(-1.5, 8), Vector2(3, 7)), dark)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.03, 0.08, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var title := _label(self, 22, Color(1.0, 0.82, 0.3), 5, Color(0.55, 0.05, 0.4))
	title.text = Loc.t("사냥터")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(title, Control.PRESET_CENTER_TOP, Vector2(-150, 10), Vector2(300, 28))
	var sub := _label(self, 10, Color(0.8, 0.77, 0.9))
	sub.text = Loc.t("사냥터를 고르세요   (←→↑↓ · 클릭, Enter 로 들어가기)")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(sub, Control.PRESET_CENTER_TOP, Vector2(-300, 40), Vector2(600, 14))
	_cls_label = _label(self, 10, Color.WHITE)
	_cls_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(_cls_label, Control.PRESET_TOP_RIGHT, Vector2(-230, 10), Vector2(216, 14))
	var w := COLS * CARD.x + (COLS - 1) * GAP.x
	for i in Grounds.LIST.size():
		var g: Dictionary = Grounds.LIST[i]
		var b := _make_card(g)
		var col := i % COLS
		var row := i / COLS
		_place(b, Control.PRESET_CENTER_TOP, Vector2(-w * 0.5 + col * (CARD.x + GAP.x), 60 + row * (CARD.y + GAP.y)), CARD)
		b.pressed.connect(_pick.bind(i))
		b.mouse_entered.connect(_select.bind(i))
		add_child(b)
		_cards.append(b)
	_info = _label(self, 10, Color(0.85, 0.82, 0.95))
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_info, Control.PRESET_CENTER_TOP, Vector2(-300, 60 + 2 * (CARD.y + GAP.y) + 2), Vector2(600, 14))
	_msg = _label(self, 11, Color(1.0, 0.6, 0.55))
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_msg, Control.PRESET_CENTER_TOP, Vector2(-300, 60 + 2 * (CARD.y + GAP.y) + 18), Vector2(600, 14))
	var bb := Button.new()
	bb.text = Loc.t("← 직업 다시 고르기 [Esc]")
	bb.focus_mode = Control.FOCUS_NONE
	bb.add_theme_font_size_override("font_size", 10)
	_place(bb, Control.PRESET_BOTTOM_LEFT, Vector2(10, -30), Vector2(150, 22))
	bb.pressed.connect(func() -> void: back.emit())
	add_child(bb)
	hide()


func _make_card(g: Dictionary) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.clip_contents = true
	var tex := Grounds.art(g)
	var tr := TextureRect.new()
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.offset_left = 3
	tr.offset_top = 3
	tr.offset_right = -3
	tr.offset_bottom = -3
	if tex != null:
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	else:
		# 그림이 오기 전: 폐허 바닥을 사냥터 색으로 물들여 깐다
		var st: Dictionary = StageDefs.STAGES["ruins"]
		tr.texture = load(st.floor_alt) if ResourceLoader.exists(st.floor_alt) else load(st.floor)
		tr.stretch_mode = TextureRect.STRETCH_TILE
		tr.modulate = g.tint
	var open := bool(g.ready)
	if not open:
		tr.modulate = tr.modulate.darkened(0.4) # 잠긴 사냥터도 그림은 보이게
	b.add_child(tr)
	# 아래쪽 글 뒤 그늘
	var shade := ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.color = Color(0.02, 0.01, 0.05, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	shade.offset_top = -34
	shade.offset_left = 3
	shade.offset_right = -3
	shade.offset_bottom = -3
	b.add_child(shade)
	var nm := _label(b, 12, Color(1.0, 0.9, 0.6) if open else Color(0.6, 0.57, 0.68), 3)
	nm.text = Loc.t(str(g.name))
	_place(nm, Control.PRESET_BOTTOM_LEFT, Vector2(8, -33), Vector2(CARD.x - 16, 16))
	var lv := _label(b, 9, Color(0.75, 0.9, 1.0) if open else Color(0.5, 0.48, 0.58))
	lv.text = str(g.lv) + ("" if open else Loc.t("  ·  준비 중"))
	_place(lv, Control.PRESET_BOTTOM_LEFT, Vector2(8, -17), Vector2(CARD.x - 16, 12))
	if not open:
		var lk := LockIcon.new()
		lk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_place(lk, Control.PRESET_CENTER_TOP, Vector2(-20, 14), Vector2(40, 40))
		b.add_child(lk)
	return b


## 직업을 고른 뒤 연다 (lv: 그 직업 캐릭터 레벨)
func open_for(cls_text: String, cls_color: Color, lv: int) -> void:
	_lv = lv
	_cls_label.text = cls_text
	_cls_label.label_settings.font_color = cls_color
	_msg.text = ""
	show()
	_select(clampi(_sel, 0, _cards.size() - 1))


func _select(i: int) -> void:
	_sel = i
	for k in _cards.size():
		var g: Dictionary = Grounds.LIST[k]
		var c: Color = Color(1.0, 0.8, 0.35) if bool(g.ready) else Color(0.55, 0.5, 0.65)
		var on := k == _sel
		for st in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.1, 0.08, 0.16, 0.98)
			sb.border_color = c if on else c.darkened(0.55)
			sb.set_border_width_all(3 if on else 1)
			sb.set_corner_radius_all(6)
			sb.shadow_color = Color(c.r, c.g, c.b, 0.4 if on else 0.0)
			sb.shadow_size = 6 if on else 0
			_cards[k].add_theme_stylebox_override(st, sb)
	var g: Dictionary = Grounds.LIST[_sel]
	var why := Grounds.lock_reason(g, _lv)
	_info.text = "%s  ·  %s  ·  %s" % [Loc.t(str(g.name)), str(g.lv), Loc.t(str(g.note))] if why == "" else why


func _pick(i: int) -> void:
	if not visible:
		return
	_select(i)
	var g: Dictionary = Grounds.LIST[i]
	var why := Grounds.lock_reason(g, _lv)
	if why != "":
		Sfx.play("select", -8.0)
		_msg.text = Loc.t("잠긴 사냥터입니다")
		_msg.modulate.a = 1.0
		if _msg_tw != null:
			_msg_tw.kill()
		_msg_tw = create_tween()
		_msg_tw.tween_interval(2.2)
		_msg_tw.tween_property(_msg, "modulate:a", 0.0, 0.4)
		return
	Sfx.play("select")
	hide()
	picked.emit(str(g.id))


func _unhandled_input(ev: InputEvent) -> void:
	if not visible:
		return
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		back.emit()
		return
	var n := _cards.size()
	if ev.is_action_pressed("move_left"):
		_select(maxi(_sel - 1, 0))
	elif ev.is_action_pressed("move_right"):
		_select(mini(_sel + 1, n - 1))
	elif ev.is_action_pressed("move_up"):
		_select(maxi(_sel - COLS, 0) if _sel >= COLS else _sel)
	elif ev.is_action_pressed("move_down"):
		_select(mini(_sel + COLS, n - 1) if _sel + COLS < n else _sel)
	elif ev.is_action_pressed("confirm"):
		get_viewport().set_input_as_handled()
		_pick(_sel)
		return
	else:
		return
	get_viewport().set_input_as_handled()


func _label(parent: Node, size: int, c: Color, outline := 2, oc := Color(0.03, 0.02, 0.06)) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = c
	ls.outline_size = outline
	ls.outline_color = oc
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _place(c: Control, preset: int, off: Vector2, sz: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = off.x
	c.offset_top = off.y
	c.offset_right = off.x + sz.x
	c.offset_bottom = off.y + sz.y
