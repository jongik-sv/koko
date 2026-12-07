class_name ClassSelectUi
extends CanvasLayer
## 판 시작 전 직업 선택 화면. 모든 직업을 처음부터 고를 수 있다.
## 조작: 숫자 키, 좌우 + 확인(Enter), 마우스 클릭. 난이도는 Tab 또는 오른쪽 위 버튼.
## 혼자 하기: 직업을 고르면 다음 장에서 시작 스테이지를 고른다 (스테이지 지도, scripts/ui/stage_picker.gd).

signal chosen(class_id: String)
## 메뉴로 돌아가기 (친구와 협동하려면 메뉴에서 방 만들기 / 참가하기)
signal back

var _root: Control
var _cards: Array[Button] = []
var _sel := 0
var _open := false
var _detail: Label
var _arts: Array[ClassPortrait] = []
var _diff_btns: Array[Button] = []
var _ai_btns: Array[Button] = [] # AI 파티원 수 (출발 화면)
var _solo_only: Array[Control] = [] # 협동 로비에서 열 때 숨기는 것 (난이도·시작 스테이지는 방장 로비에서 정한다)
var _back_btn: Button
var _lobby_mode := false
# 둘째 장: 시작 스테이지 지도
var _stage_root: Control
var _picker: StagePicker
var _stage_cls := ""
var _stage_cls_label: Label
var _stage_diff_label: Label


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.03, 0.08, 0.92)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)

	var title := _label(_root, 30, Color(1.0, 0.82, 0.3), 6, Color(0.55, 0.05, 0.4))
	title.text = "KOKO"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(title, Control.PRESET_CENTER_TOP, Vector2(-150, 10), Vector2(300, 36))
	var sub := _label(_root, 11, Color(0.8, 0.77, 0.9))
	sub.text = "직업을 고르세요   (1~%d, 좌우 + Enter, 클릭)" % ClassDefs.ORDER.size()
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(sub, Control.PRESET_CENTER_TOP, Vector2(-200, 46), Vector2(400, 14))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	_place(row, Control.PRESET_CENTER_TOP, Vector2(-311, 62), Vector2(622, 234))
	_root.add_child(row)
	for i in ClassDefs.ORDER.size():
		var cls: String = ClassDefs.ORDER[i]
		var d: Dictionary = ClassDefs.DEFS[cls]
		var b := Button.new()
		b.custom_minimum_size = Vector2(99, 234)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_pick.bind(i))
		b.mouse_entered.connect(_select.bind(i))
		row.add_child(b)
		var v := VBoxContainer.new()
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.offset_left = 5
		v.offset_right = -5
		v.offset_top = 6
		v.offset_bottom = -6
		v.add_theme_constant_override("separation", 3)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(v)
		var role := _label(v, 9, d.color)
		role.text = d.role
		role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		# 캐릭터 그림: 픽셀 그대로 2배, 고른 카드는 움직이고 발밑이 빛난다
		var art := ClassPortrait.new()
		art.setup(cls, 2)
		art.custom_minimum_size = Vector2(0, 77)
		v.add_child(art)
		_arts.append(art)
		var nm := _label(v, 12, d.color)
		nm.text = d.name
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		for k in ClassDefs.STAT_LABELS.size():
			var h := HBoxContainer.new()
			h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_theme_constant_override("separation", 4)
			v.add_child(h)
			var l := _label(h, 8, Color(0.7, 0.68, 0.8))
			l.text = ClassDefs.STAT_LABELS[k]
			l.custom_minimum_size = Vector2(20, 0)
			var bar_bg := ColorRect.new()
			bar_bg.color = Color(0.16, 0.14, 0.24)
			bar_bg.custom_minimum_size = Vector2(62, 4)
			bar_bg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(bar_bg)
			var fill := ColorRect.new()
			fill.color = d.color
			fill.size = Vector2(62.0 * d.stats[k] / 100.0, 4)
			fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar_bg.add_child(fill)
		var ds := _label(v, 8, Color(0.88, 0.86, 0.95))
		ds.text = d.desc
		ds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_cards.append(b)

	_detail = _label(_root, 10, Color(0.88, 0.86, 0.95))
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(_detail, Control.PRESET_CENTER_TOP, Vector2(-300, 300), Vector2(600, 52))

	# 난이도 (오른쪽 위)
	var dl := _label(_root, 9, Color(0.7, 0.68, 0.8))
	dl.text = "난이도 [Tab]"
	_place(dl, Control.PRESET_TOP_RIGHT, Vector2(-160, 10), Vector2(150, 12))
	_solo_only.append(dl)
	dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for i in Game.DIFFS.size():
		var db := Button.new()
		db.text = Game.DIFFS[i].name
		db.focus_mode = Control.FOCUS_NONE
		db.add_theme_font_size_override("font_size", 9)
		_place(db, Control.PRESET_TOP_RIGHT, Vector2(-160 + i * 51, 24), Vector2(48, 18))
		db.pressed.connect(_set_diff.bind(i))
		_root.add_child(db)
		_diff_btns.append(db)
		_solo_only.append(db)
	_set_diff(Game.difficulty)

	# 메뉴로 돌아가기 (왼쪽 아래)
	var bb := Button.new()
	bb.text = "← 메뉴로 [Esc]"
	bb.focus_mode = Control.FOCUS_NONE
	bb.add_theme_font_size_override("font_size", 10)
	bb.add_theme_color_override("font_color", Color(0.85, 0.82, 0.95))
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.08, 0.16, 0.95)
		sb.border_color = Color(0.7, 0.68, 0.8) if st != "normal" else Color(0.35, 0.33, 0.45)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		bb.add_theme_stylebox_override(st, sb)
	_place(bb, Control.PRESET_BOTTOM_LEFT, Vector2(10, -30), Vector2(110, 22))
	bb.pressed.connect(_go_back)
	_back_btn = bb
	_root.add_child(bb)
	_root.hide()
	_build_stage_page()


## 둘째 장: 스테이지 지도 (깬 스테이지 + 다음 하나에서 시작)
func _build_stage_page() -> void:
	_stage_root = Control.new()
	_stage_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_stage_root)
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.03, 0.08, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage_root.add_child(bg)
	# 바닥: 폐허 바닥을 어둡게 깔아 지도 느낌을 낸다
	var st: Dictionary = StageDefs.STAGES["ruins"]
	var ftex: Texture2D = load(st.floor_alt) if ResourceLoader.exists(st.floor_alt) else load(st.floor)
	if ftex != null:
		var fl := TextureRect.new()
		fl.texture = ftex
		fl.stretch_mode = TextureRect.STRETCH_TILE
		fl.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		fl.modulate = Color(0.3, 0.28, 0.4, 0.55)
		fl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stage_root.add_child(fl)
		var shade := ColorRect.new()
		shade.color = Color(0.03, 0.02, 0.06, 0.55)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stage_root.add_child(shade)
	var title := _label(_stage_root, 22, Color(1.0, 0.82, 0.3), 5, Color(0.55, 0.05, 0.4))
	title.text = "시작 스테이지"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(title, Control.PRESET_CENTER_TOP, Vector2(-150, 14), Vector2(300, 28))
	var sub := _label(_stage_root, 10, Color(0.8, 0.77, 0.9))
	sub.text = "깬 스테이지와 그다음 스테이지에서 시작할 수 있습니다   (←→ · 클릭, Enter 로 출발)"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(sub, Control.PRESET_CENTER_TOP, Vector2(-300, 46), Vector2(600, 14))
	_stage_cls_label = _label(_stage_root, 10, Color.WHITE)
	_stage_cls_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(_stage_cls_label, Control.PRESET_TOP_RIGHT, Vector2(-170, 10), Vector2(160, 14))
	_stage_diff_label = _label(_stage_root, 9, Color(0.7, 0.68, 0.8))
	_stage_diff_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(_stage_diff_label, Control.PRESET_TOP_RIGHT, Vector2(-170, 25), Vector2(160, 12))
	_picker = StagePicker.new()
	_place(_picker, Control.PRESET_CENTER_TOP, Vector2(-300, 62), Vector2(600, 222))
	_stage_root.add_child(_picker)
	# AI 파티원: 실제 사람 없이 나를 따라다니며 함께 싸운다 (적도 인원만큼 강해진다)
	var al := _label(_stage_root, 9, Color(0.7, 0.68, 0.8))
	al.text = "AI 파티원 (따라다니며 함께 싸움, 적도 그만큼 강해짐)"
	al.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(al, Control.PRESET_CENTER_BOTTOM, Vector2(-150, -104), Vector2(300, 12))
	Game.ai_party = clampi(int(Save.data.get("ai_party", Game.ai_party)), 0, 3)
	var labels := ["없음", "1명", "2명", "3명"]
	for i in 4:
		var ab := Button.new()
		ab.text = labels[i]
		ab.focus_mode = Control.FOCUS_NONE
		ab.add_theme_font_size_override("font_size", 9)
		_place(ab, Control.PRESET_CENTER_BOTTOM, Vector2(-104 + i * 52, -90), Vector2(48, 18))
		ab.pressed.connect(_set_ai.bind(i))
		_stage_root.add_child(ab)
		_ai_btns.append(ab)
	_set_ai(Game.ai_party, false)
	var go := _wide_button("출발!  [Enter]", Color(1.0, 0.79, 0.29), 13)
	_place(go, Control.PRESET_CENTER_BOTTOM, Vector2(-80, -66), Vector2(160, 30))
	go.pressed.connect(_start_from_stage)
	_stage_root.add_child(go)
	var back := _wide_button("← 직업 다시 고르기 [Esc]", Color(0.85, 0.82, 0.95), 10)
	_place(back, Control.PRESET_BOTTOM_LEFT, Vector2(10, -30), Vector2(150, 22))
	back.pressed.connect(_stage_back)
	_stage_root.add_child(back)
	_stage_root.hide()


func _wide_button(text: String, c: Color, fs: int) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", fs)
	b.add_theme_color_override("font_color", c)
	b.add_theme_color_override("font_hover_color", c.lightened(0.2))
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.1, 0.18, 0.97) if st != "normal" else Color(0.1, 0.08, 0.16, 0.95)
		sb.border_color = c if st != "normal" else c.darkened(0.45)
		sb.set_border_width_all(2 if st != "normal" else 1)
		sb.set_corner_radius_all(5)
		b.add_theme_stylebox_override(st, sb)
	return b


func _open_stage_page(cls: String) -> void:
	_stage_cls = cls
	var d: Dictionary = ClassDefs.DEFS[cls]
	_stage_cls_label.text = "직업  %s" % d.name
	_stage_cls_label.label_settings.font_color = d.color
	_stage_diff_label.text = "난이도  %s" % Game.DIFFS[Game.difficulty].name
	_root.hide()
	_stage_root.show()
	_picker.setup(Save.best_stage(), Save.max_start_stage(), Game.start_stage)


func _stage_back() -> void:
	_stage_root.hide()
	_root.show()


func _start_from_stage() -> void:
	if not _open or not _stage_root.visible:
		return
	_open = false
	Game.start_stage = _picker.selected
	Save.set_start_stage(_picker.selected)
	_stage_root.hide()
	print("[select] class=%s start_stage=%d" % [_stage_cls, Game.start_stage])
	chosen.emit(_stage_cls)


func _go_back() -> void:
	if not _open:
		return
	if _stage_root != null and _stage_root.visible:
		_stage_back()
		return
	_open = false
	_root.hide()
	back.emit()


func _style_group(btns: Array[Button], sel: int, colors: Array) -> void:
	for k in btns.size():
		var c: Color = colors[k]
		var on := k == sel
		btns[k].add_theme_color_override("font_color", c if on else Color(0.55, 0.52, 0.65))
		btns[k].add_theme_color_override("font_hover_color", c)
		for st in ["normal", "hover", "pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.13, 0.11, 0.2, 0.95) if on else Color(0.07, 0.06, 0.12, 0.9)
			sb.border_color = c if on else Color(0.3, 0.28, 0.4)
			sb.set_border_width_all(2 if on else 1)
			sb.set_corner_radius_all(4)
			btns[k].add_theme_stylebox_override(st, sb)


func _set_ai(i: int, save := true) -> void:
	Game.ai_party = i
	_style_group(_ai_btns, i, [Color(0.75, 0.72, 0.85), Color(0.45, 1.0, 0.8), Color(0.45, 1.0, 0.8), Color(0.45, 1.0, 0.8)])
	if save:
		Save.data["ai_party"] = i
		Save.save()


func _set_diff(i: int) -> void:
	Game.difficulty = i
	_style_group(_diff_btns, i, Game.DIFFS.map(func(d: Dictionary) -> Color: return d.color))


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


## 협동 로비에서 쓸 때: 난이도를 숨기고(시작 스테이지는 방장이 로비에서) 돌아가기 글자를 바꾼다
func set_lobby_mode() -> void:
	_lobby_mode = true
	for c in _solo_only:
		c.hide()
	_back_btn.text = "← 로비로 [Esc]"


func open(preselect: String) -> void:
	_open = true
	_root.show()
	_select(maxi(ClassDefs.ORDER.find(preselect), 0))


func _select(i: int) -> void:
	_sel = i
	for k in _cards.size():
		var c: Color = ClassDefs.DEFS[ClassDefs.ORDER[k]].color
		var on := k == _sel
		for st in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.13, 0.11, 0.2, 0.98) if on else Color(0.08, 0.07, 0.13, 0.96)
			sb.border_color = c if on else c.darkened(0.55)
			sb.set_border_width_all(3 if on else 1)
			sb.set_corner_radius_all(6)
			sb.shadow_color = Color(c.r, c.g, c.b, 0.45 if on else 0.0)
			sb.shadow_size = 8 if on else 0
			_cards[k].add_theme_stylebox_override(st, sb)
		_arts[k].active = on
	var d: Dictionary = ClassDefs.DEFS[ClassDefs.ORDER[_sel]]
	var names: Array[String] = []
	for id: String in d.skills:
		names.append(Upgrades.WEAPONS[id].name)
	_detail.text = "스킬: %s\n궁극기: %s    패시브: %s" % [", ".join(names), d.ult_name, d.passive]


func _pick(i: int) -> void:
	if not _open or (_stage_root != null and _stage_root.visible):
		return
	if not _lobby_mode:
		_open_stage_page(ClassDefs.ORDER[i])
		return
	_open = false
	_root.hide()
	chosen.emit(ClassDefs.ORDER[i])


func _unhandled_input(ev: InputEvent) -> void:
	if not _open:
		return
	if _stage_root != null and _stage_root.visible:
		# 스테이지 지도: ←→ 는 지도가 받는다
		if ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_stage_back()
		elif ev.is_action_pressed("confirm"):
			get_viewport().set_input_as_handled()
			_start_from_stage()
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var k: int = ev.physical_keycode - KEY_1
		if k >= 0 and k < _cards.size():
			_pick(k)
			return
		if ev.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_go_back()
			return
		if ev.physical_keycode == KEY_TAB:
			_set_diff((Game.difficulty + 1) % Game.DIFFS.size())
			return
	if ev.is_action_pressed("move_left"):
		_select(maxi(_sel - 1, 0))
	elif ev.is_action_pressed("move_right"):
		_select(mini(_sel + 1, _cards.size() - 1))
	elif ev.is_action_pressed("confirm"):
		_pick(_sel)
