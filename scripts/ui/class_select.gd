class_name ClassSelectUi
extends CanvasLayer
## 판 시작 전 직업 선택 화면. 모든 직업을 처음부터 고를 수 있다.
## 조작: 숫자 키, 좌우 + 확인(Enter), 마우스 클릭. 난이도는 Tab 또는 오른쪽 위 버튼.

signal chosen(class_id: String)
## 메뉴로 돌아가기 (친구와 협동하려면 메뉴에서 방 만들기 / 참가하기)
signal back

var _root: Control
var _cards: Array[Button] = []
var _sel := 0
var _open := false
var _detail: Label
var _diff_btns: Array[Button] = []
var _start_btns: Array[Button] = []
var _solo_only: Array[Control] = [] # 협동 로비에서 열 때 숨기는 것 (난이도·시작 시점은 방장 로비에서 정한다)
var _back_btn: Button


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
	_place(row, Control.PRESET_CENTER_TOP, Vector2(-311, 64), Vector2(622, 222))
	_root.add_child(row)
	for i in ClassDefs.ORDER.size():
		var cls: String = ClassDefs.ORDER[i]
		var d: Dictionary = ClassDefs.DEFS[cls]
		var b := Button.new()
		b.custom_minimum_size = Vector2(99, 222)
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
		var art := TextureRect.new()
		art.texture = load(d.dir + d.prefix + "_idle_0.png")
		art.modulate = d.get("tint", Color.WHITE)
		art.custom_minimum_size = Vector2(0, 58)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(art)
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
	_place(_detail, Control.PRESET_CENTER_TOP, Vector2(-300, 292), Vector2(600, 60))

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

	# 테스트용 시작 시점 (왼쪽 위)
	var sl := _label(_root, 9, Color(0.7, 0.68, 0.8))
	sl.text = "시작 시점 [S] (테스트)"
	_place(sl, Control.PRESET_TOP_LEFT, Vector2(10, 10), Vector2(170, 12))
	_solo_only.append(sl)
	for i in Game.STARTS.size():
		var sb := Button.new()
		sb.text = Game.STARTS[i].name
		sb.focus_mode = Control.FOCUS_NONE
		sb.add_theme_font_size_override("font_size", 9)
		_place(sb, Control.PRESET_TOP_LEFT, Vector2(10 + i * 58, 24), Vector2(55, 18))
		sb.pressed.connect(_set_start.bind(i))
		_root.add_child(sb)
		_start_btns.append(sb)
		_solo_only.append(sb)
	_set_start(Game.start_choice)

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


func _go_back() -> void:
	if not _open:
		return
	_open = false
	_root.hide()
	back.emit()


func _set_start(i: int) -> void:
	Game.start_choice = i
	_style_group(_start_btns, i, [Color(0.25, 0.89, 1.0), Color(1.0, 0.79, 0.29), Color(1.0, 0.31, 0.72)])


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


## 협동 로비에서 쓸 때: 난이도·시작 시점을 숨기고 돌아가기 글자를 바꾼다
func set_lobby_mode() -> void:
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
	var d: Dictionary = ClassDefs.DEFS[ClassDefs.ORDER[_sel]]
	var names: Array[String] = []
	for id: String in d.skills:
		names.append(Upgrades.WEAPONS[id].name)
	_detail.text = "스킬: %s\n궁극기: %s    패시브: %s" % [", ".join(names), d.ult_name, d.passive]


func _pick(i: int) -> void:
	if not _open:
		return
	_open = false
	_root.hide()
	chosen.emit(ClassDefs.ORDER[i])


func _unhandled_input(ev: InputEvent) -> void:
	if not _open:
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
		if ev.physical_keycode == KEY_S:
			_set_start((Game.start_choice + 1) % Game.STARTS.size())
			return
	if ev.is_action_pressed("move_left"):
		_select(maxi(_sel - 1, 0))
	elif ev.is_action_pressed("move_right"):
		_select(mini(_sel + 1, _cards.size() - 1))
	elif ev.is_action_pressed("confirm"):
		_pick(_sel)
