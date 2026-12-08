class_name LevelUpUi
extends CanvasLayer
## 레벨업 카드 3장. 1인은 게임을 멈추고 고른다.
## 협동(M3)에서는 멈추지 않고, 고르는 플레이어만 잠시 무적이 된다.
## 조작: 1·2·3 키, 좌우 + 확인, 마우스 클릭, 게임패드.

signal chosen(index: int)
## 성소: 다시 뽑기 / 카드 지우기 (지우기 모드에서 카드를 누르면 그 카드를 지운다)
signal reroll
signal banish(index: int)

const COLORS := {
	"cyan": Color(0.25, 0.89, 1.0),
	"gold": Color(1.0, 0.79, 0.29),
	"magenta": Color(1.0, 0.31, 0.72),
}

var _root: Control
var _cards: Array[Button] = []
var _sel := 0
var _opts: Array = []
var _open := false
var _title: Label
var _reroll_btn: Button
var _banish_btn: Button
var _rerolls := 0
var _banishes := 0
var _banish_mode := false
var _add_mat := CanvasItemMaterial.new()


func _ready() -> void:
	layer = 20
	_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.07, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_title = Label.new()
	var ls := LabelSettings.new()
	ls.font_size = 26
	ls.font_color = Color(1.0, 0.82, 0.3)
	ls.outline_size = 6
	ls.outline_color = Color(0.55, 0.05, 0.4)
	_title.label_settings = ls
	_title.text = "LEVEL UP!"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_title, Control.PRESET_CENTER_TOP, Vector2(-150, 30), Vector2(300, 34))
	_root.add_child(_title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_place(row, Control.PRESET_CENTER, Vector2(-237, -120), Vector2(474, 254))
	_root.add_child(row)
	for i in 3:
		var b := Button.new()
		b.custom_minimum_size = Vector2(148, 244)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_pick.bind(i))
		b.mouse_entered.connect(func() -> void: _select(i))
		row.add_child(b)
		var v := VBoxContainer.new()
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.offset_left = 10
		v.offset_right = -10
		v.offset_top = 12
		v.offset_bottom = -10
		v.add_theme_constant_override("separation", 6)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(v)
		# 속성 아이콘 (카드 왼쪽 위)
		var el := TextureRect.new()
		el.name = "Elem"
		el.position = Vector2(8, 8)
		el.size = Vector2(16, 16)
		el.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		el.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		el.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(el)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(0, 56)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.name = "Icon"
		v.add_child(icon)
		for nm in ["Name", "Lv", "Desc", "Stats"]:
			var l := Label.new()
			l.name = nm
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var s := LabelSettings.new()
			s.font_size = {"Name": 14, "Lv": 10, "Desc": 10, "Stats": 9}[nm]
			s.outline_size = 2
			s.outline_color = Color(0.03, 0.02, 0.06)
			l.label_settings = s
			v.add_child(l)
		_cards.append(b)
	# 다시 뽑기·지우기 버튼 (카드 아래). 남은 횟수가 0이면 숨긴다
	var brow := HBoxContainer.new()
	brow.alignment = BoxContainer.ALIGNMENT_CENTER
	brow.add_theme_constant_override("separation", 12)
	_place(brow, Control.PRESET_CENTER, Vector2(-200, 140), Vector2(400, 26))
	_root.add_child(brow)
	_reroll_btn = _small_btn(brow, Color(0.25, 0.89, 1.0))
	_reroll_btn.pressed.connect(func() -> void:
		if _open and _rerolls > 0:
			Sfx.play("select")
			reroll.emit())
	_banish_btn = _small_btn(brow, Color(1.0, 0.45, 0.45))
	_banish_btn.pressed.connect(func() -> void:
		if _open and _banishes > 0:
			_banish_mode = not _banish_mode
			_refresh_extra())
	_root.hide()


func _small_btn(parent: Node, c: Color) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(150, 24)
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", c)
	b.add_theme_color_override("font_hover_color", c.lightened(0.3))
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.09, 0.08, 0.14, 0.95)
		sb.border_color = c if st != "normal" else c.darkened(0.45)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		b.add_theme_stylebox_override(st, sb)
	parent.add_child(b)
	return b


func _refresh_extra() -> void:
	_reroll_btn.visible = _rerolls > 0
	_reroll_btn.text = "다시 뽑기 [R]  %d번 남음" % _rerolls
	_banish_btn.visible = _banishes > 0
	_banish_btn.text = ("지울 카드를 누르세요 [X 취소]" if _banish_mode else "카드 지우기 [X]  %d번 남음" % _banishes)
	for k in _cards.size():
		_cards[k].modulate = Color(1.0, 0.6, 0.6) if _banish_mode else Color.WHITE


func open(opts: Array, player_name: String, rerolls := 0, banishes := 0) -> void:
	_opts = opts
	_open = true
	_rerolls = rerolls
	_banishes = banishes
	_banish_mode = false
	_refresh_extra()
	_title.text = "LEVEL UP!" if player_name == "" else "LEVEL UP! " + player_name
	for i in 3:
		var o: Dictionary = opts[i]
		var b := _cards[i]
		var c: Color = COLORS[o.color]
		var v := b.get_child(0)
		var ic: TextureRect = v.get_node("Icon")
		ic.texture = load(o.icon)
		# 이펙트 이미지는 검은 배경이라 가산 블렌딩으로 배경을 지운다
		ic.material = _add_mat if String(o.icon).contains("/fx/") or String(o.icon).contains("/fx2/") else null
		var elem := Elem.of(o.id) if o.kind == "weapon" else ""
		var et: TextureRect = b.get_node("Elem")
		var ep := Elem.icon(elem)
		et.texture = load(ep) if ep != "" else null
		var nm: Label = v.get_node("Name")
		nm.text = o.name
		nm.label_settings.font_color = c
		var lv: Label = v.get_node("Lv")
		lv.text = "새로 획득" if o.level == 1 and o.kind == "weapon" else ("" if o.level == 0 else "Lv %d" % o.level)
		if elem != "":
			lv.text = Elem.NAME[elem] + " · " + lv.text
		lv.label_settings.font_color = Color(0.7, 0.68, 0.8) if elem == "" else Elem.COLOR[elem].lerp(Color(0.8, 0.78, 0.9), 0.3)
		var ds: Label = v.get_node("Desc")
		ds.text = o.desc
		ds.label_settings.font_color = Color(0.9, 0.88, 0.96)
		# 자세한 수치 (지금 → 다음)
		var stl: Label = v.get_node("Stats")
		stl.text = str(o.get("stats", ""))
		stl.label_settings.font_color = Color(1.0, 0.86, 0.55)
	_select(1)
	_root.show()


func _select(i: int) -> void:
	_sel = i
	for k in 3:
		var c: Color = COLORS[_opts[k].color] if k < _opts.size() else Color.WHITE
		var on := k == _sel
		for st in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.09, 0.08, 0.14, 0.97) if not on else Color(0.13, 0.11, 0.2, 0.98)
			sb.border_color = c if on else c.darkened(0.45)
			sb.set_border_width_all(3 if on else 2)
			sb.set_corner_radius_all(6)
			sb.shadow_color = Color(c.r, c.g, c.b, 0.45 if on else 0.0)
			sb.shadow_size = 8 if on else 0
			_cards[k].add_theme_stylebox_override(st, sb)


func _pick(i: int) -> void:
	if not _open:
		return
	if _banish_mode:
		# 회복·금화 카드는 지울 수 없다
		if i < _opts.size() and _opts[i].kind in ["weapon", "passive"]:
			Sfx.play("select")
			_banish_mode = false
			banish.emit(i)
		return
	Sfx.play("select")
	_open = false
	_root.hide()
	chosen.emit(i)


## 협동: 남은 시간 표시 (시간이 다 되면 가운데 카드가 골라진다)
func set_countdown(t: float) -> void:
	_title.text = "LEVEL UP!   %d초 · 고르는 동안 무적" % ceili(maxf(t, 0.0))


## 시간이 다 되어 방장이 대신 골랐을 때 닫는다
func close() -> void:
	_open = false
	_root.hide()


func is_open() -> bool:
	return _open


func _unhandled_input(ev: InputEvent) -> void:
	if not _open or not visible: # 일시정지로 잠깐 숨긴 동안은 카드를 고르지 않는다
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.physical_keycode:
			KEY_1: _pick(0)
			KEY_2: _pick(1)
			KEY_3: _pick(2)
			KEY_R:
				if _rerolls > 0:
					reroll.emit()
			KEY_X:
				if _banishes > 0:
					_banish_mode = not _banish_mode
					_refresh_extra()
	if ev.is_action_pressed("move_left"):
		_select(maxi(_sel - 1, 0))
	elif ev.is_action_pressed("move_right"):
		_select(mini(_sel + 1, 2))
	elif ev.is_action_pressed("confirm"):
		_pick(_sel)


## 앵커 기준 위치(off)와 크기(sz)로 배치한다. position 을 직접 쓰면 부모 크기에 따라 어긋난다.
func _place(c: Control, preset: int, off: Vector2, sz: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = off.x
	c.offset_top = off.y
	c.offset_right = off.x + sz.x
	c.offset_bottom = off.y + sz.y
