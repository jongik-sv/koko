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
var _diff_btns: Array[Button] = [] # 스테이지 화면 오른쪽 위
var _diff_lock: Label # 잠긴 난이도 설명 (스테이지 화면 왼쪽 위)
var _want_diff := 1 # 고른 난이도 (잠긴 스테이지로 옮기면 Game.difficulty 만 낮추고, 다시 열린 곳으로 가면 돌아온다)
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
## 시작 스킬 지정 (2026-12-08): 중간 스테이지 시작 때 쌓인 레벨업 카드를 고르지 않고 이 순서로 채운다
var _preset_btn: Button
var _preset_root: Control
var _preset_grid: Control
var _preset_ids: Array = []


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
		# 직업 레벨 (2026-12-09, 사용자: "직업을 고르는 화면에 아직 Lv 표시가 없어")
		# 카드 오른쪽 위에 겹쳐 (설명 글 자리를 밀지 않게)
		var lv := _label(b, 11, Color(1.0, 0.79, 0.29))
		lv.text = "Lv %d" % int(Save.cls(cls).level)
		lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lv.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		lv.offset_left = -60
		lv.offset_right = -6
		lv.offset_top = 24
		lv.offset_bottom = 40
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

	# 난이도는 스테이지 화면에서 고른다 (스테이지마다 별로 잠금이 다르다, 2026-12-09)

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
	# 난이도 (왼쪽 위: 효과·잠금 설명, 오른쪽 위: 버튼). 별: 쉬움·보통으로 깨면 어려움, 어려움으로 깨면 매우 어려움
	_stage_diff_label = _label(_stage_root, 9, Color(0.7, 0.68, 0.8))
	_place(_stage_diff_label, Control.PRESET_TOP_LEFT, Vector2(10, 10), Vector2(200, 12))
	_diff_lock = _label(_stage_root, 9, Color(0.6, 0.58, 0.7))
	_diff_lock.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(_diff_lock, Control.PRESET_TOP_LEFT, Vector2(10, 23), Vector2(150, 24))
	var x0 := -10.0
	for i in Game.DIFFS.size():
		x0 -= (60.0 if Game.DIFFS[i].name.length() > 3 else 46.0) + 3.0
	for i in Game.DIFFS.size():
		var db := Button.new()
		db.text = Game.DIFFS[i].name
		db.focus_mode = Control.FOCUS_NONE
		db.add_theme_font_size_override("font_size", 9)
		var bw := 60.0 if Game.DIFFS[i].name.length() > 3 else 46.0
		_place(db, Control.PRESET_TOP_RIGHT, Vector2(x0, 27), Vector2(bw, 17))
		x0 += bw + 3.0
		db.pressed.connect(_pick_diff.bind(i))
		_stage_root.add_child(db)
		_diff_btns.append(db)
	_want_diff = Game.difficulty
	_picker = StagePicker.new()
	_place(_picker, Control.PRESET_CENTER_TOP, Vector2(-300, 62), Vector2(600, 222))
	_stage_root.add_child(_picker)
	_picker.changed.connect(func(_n: int) -> void: _refresh_diff())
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
	_preset_btn = _wide_button("시작 스킬 지정", Color(0.55, 0.9, 1.0), 10)
	_place(_preset_btn, Control.PRESET_BOTTOM_RIGHT, Vector2(-170, -30), Vector2(160, 22))
	_preset_btn.pressed.connect(_open_preset)
	_stage_root.add_child(_preset_btn)
	_build_preset_page()
	_stage_root.hide()


# ---------------------------------------------------------------- 시작 스킬 지정

func _build_preset_page() -> void:
	_preset_root = Control.new()
	_preset_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage_root.add_child(_preset_root)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.06, 0.94)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preset_root.add_child(bg)
	var title := _label(_preset_root, 18, Color(0.55, 0.9, 1.0), 4, Color(0.05, 0.15, 0.35))
	title.text = "시작 스킬 지정"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(title, Control.PRESET_CENTER_TOP, Vector2(-150, 16), Vector2(300, 24))
	var sub := _label(_preset_root, 9, Color(0.8, 0.77, 0.9))
	sub.text = "중간 스테이지부터 시작하면 쌓인 레벨업 카드를 고르지 않고, 누른 순서대로 이 스킬들을 얻고 고르게 올립니다.\n시작 무기는 늘 들고 갑니다. 다 차면 패시브를 올립니다. 비워 두면 예전처럼 카드를 고릅니다."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(sub, Control.PRESET_CENTER_TOP, Vector2(-300, 44), Vector2(600, 28))
	_preset_grid = Control.new()
	_place(_preset_grid, Control.PRESET_CENTER_TOP, Vector2(-290, 84), Vector2(580, 200))
	_preset_root.add_child(_preset_grid)
	var clear := _wide_button("모두 비우기", Color(1.0, 0.55, 0.5), 10)
	_place(clear, Control.PRESET_CENTER_BOTTOM, Vector2(-170, -40), Vector2(150, 24))
	clear.pressed.connect(func() -> void:
		_preset_ids.clear()
		_save_preset())
	_preset_root.add_child(clear)
	var done := _wide_button("완료 [Esc]", Color(1.0, 0.79, 0.29), 11)
	_place(done, Control.PRESET_CENTER_BOTTOM, Vector2(20, -40), Vector2(150, 24))
	done.pressed.connect(_close_preset)
	_preset_root.add_child(done)
	_preset_root.hide()


func _open_preset() -> void:
	_preset_ids = Save.preset(_stage_cls)
	_preset_root.show()
	_fill_preset()


func _close_preset() -> void:
	_preset_root.hide()
	_update_preset_btn()


func _preset_choices() -> Array:
	var start: String = ClassDefs.DEFS[_stage_cls].skills[0]
	var out: Array = []
	for id: String in Upgrades.WEAPONS:
		var cls: Array = Upgrades.WEAPONS[id].classes
		if id != start and (cls.is_empty() or cls.has(_stage_cls)):
			out.append(id)
	return out


func _fill_preset() -> void:
	for c in _preset_grid.get_children():
		c.queue_free()
	var start: String = ClassDefs.DEFS[_stage_cls].skills[0]
	var ids := [start] + _preset_choices()
	var cols := 6
	for i in ids.size():
		var id: String = ids[i]
		var def: Dictionary = Upgrades.WEAPONS[id]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.position = Vector2((i % cols) * 96 + 2, (i / cols) * 92)
		b.size = Vector2(90, 86)
		var on := id == start or _preset_ids.has(id)
		for st in ["normal", "hover", "pressed", "disabled"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.1, 0.16, 0.24, 0.97) if on else Color(0.09, 0.07, 0.14, 0.95)
			sb.border_color = Color(0.55, 0.9, 1.0) if on else (Color(0.5, 0.46, 0.62) if st == "hover" else Color(0.28, 0.25, 0.38))
			sb.set_border_width_all(2 if on else 1)
			sb.set_corner_radius_all(6)
			b.add_theme_stylebox_override(st, sb)
		if id == start:
			b.disabled = true
		else:
			b.pressed.connect(_toggle_preset.bind(id))
		_preset_grid.add_child(b)
		var ic := TextureRect.new()
		if ResourceLoader.exists(def.icon):
			ic.texture = load(def.icon)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.position = Vector2(21, 8)
		ic.size = Vector2(48, 48)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.modulate = Color.WHITE if on else Color(0.6, 0.58, 0.7)
		b.add_child(ic)
		var nm := _label(b, 9, Color.WHITE if on else Color(0.7, 0.68, 0.8))
		nm.text = def.name
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.position = Vector2(0, 62)
		nm.size = Vector2(90, 14)
		var badge := _label(b, 11, Color(1.0, 0.85, 0.35), 3)
		badge.position = Vector2(6, 3)
		badge.size = Vector2(30, 14)
		if id == start:
			badge.text = "시작"
			badge.label_settings.font_size = 9
		elif _preset_ids.has(id):
			badge.text = str(_preset_ids.find(id) + 1)
	var cnt := _label(_preset_grid, 10, Color(0.8, 0.77, 0.9))
	cnt.text = "지정 %d / %d" % [_preset_ids.size(), Upgrades.MAX_WEAPONS - 1]
	cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cnt.position = Vector2(0, ((ids.size() + cols - 1) / cols) * 92 + 2)
	cnt.size = Vector2(580, 14)


func _toggle_preset(id: String) -> void:
	if _preset_ids.has(id):
		_preset_ids.erase(id)
	elif _preset_ids.size() < Upgrades.MAX_WEAPONS - 1:
		_preset_ids.append(id)
	else:
		return
	_save_preset()


func _save_preset() -> void:
	Save.set_preset(_stage_cls, _preset_ids)
	_fill_preset()


func _update_preset_btn() -> void:
	if _preset_btn == null:
		return
	var n := Save.preset(_stage_cls).size()
	_preset_btn.text = "시작 스킬 지정 (%d개)" % n if n > 0 else "시작 스킬 지정 (없음: 카드 고르기)"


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
	_stage_cls_label.text = "직업  %s  Lv %d" % [d.name, int(Save.cls(cls).level)]
	_stage_cls_label.label_settings.font_color = d.color
	_root.hide()
	_stage_root.show()
	_preset_root.hide()
	_update_preset_btn()
	_picker.stars = Save.all_stars()
	_picker.setup(Save.best_stage(), Save.max_start_stage(), Game.start_stage)
	_refresh_diff()


func _stage_back() -> void:
	_stage_root.hide()
	_root.show()


func _start_from_stage() -> void:
	if not _open or not _stage_root.visible or (_preset_root != null and _preset_root.visible):
		return
	_open = false
	Game.difficulty = mini(_want_diff, Save.max_diff(_picker.selected))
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


## 난이도 버튼 누름 (잠긴 것은 소리만)
func _pick_diff(i: int) -> void:
	if i > Save.max_diff(_picker.selected):
		Sfx.play("select", -8.0)
		return
	_want_diff = i
	Sfx.play("select")
	_refresh_diff()


## 고른 스테이지의 별에 맞춰 난이도 버튼 잠금·선택을 다시 그린다
func _refresh_diff() -> void:
	if _picker == null:
		return
	var n := _picker.selected
	var mx := Save.max_diff(n)
	var cur := mini(_want_diff, mx)
	Game.difficulty = cur
	_style_group(_diff_btns, cur, Game.DIFFS.map(func(d: Dictionary) -> Color: return d.color))
	for i in _diff_btns.size():
		var locked := i > mx
		_diff_btns[i].modulate = Color(1, 1, 1, 0.35) if locked else Color.WHITE
		_diff_btns[i].tooltip_text = ("%s · 보석 경험치 ×%s · 직업 숙련 ×%s" % [Game.DIFFS[i].name, str(Game.DIFFS[i].gem), str(Game.DIFFS[i].xp)]) + \
			("\n잠김: " + _lock_reason(i) if locked else "")
	var d: Dictionary = Game.DIFFS[cur]
	_stage_diff_label.text = "난이도  %s · 경험치 ×%s · 숙련 ×%s  [Tab]" % [d.name, str(d.gem), str(d.xp)]
	_stage_diff_label.label_settings.font_color = d.color
	_diff_lock.text = ("%s: %s" % [Game.DIFFS[mx + 1].name, _lock_reason(mx + 1)]) if mx + 1 < Game.DIFFS.size() else "모든 난이도 열림"


static func _lock_reason(i: int) -> String:
	return "쉬움·보통으로 깨면 열림" if i <= 2 else "어려움으로 깨면 열림"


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
	if _preset_root != null and _preset_root.visible:
		if ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode in [KEY_ESCAPE, KEY_ENTER]:
			get_viewport().set_input_as_handled()
			_close_preset()
		return
	if _stage_root != null and _stage_root.visible:
		# 스테이지 지도: ←→ 는 지도가 받는다
		if ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_stage_back()
		elif ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_TAB:
			get_viewport().set_input_as_handled()
			# 열린 난이도 안에서 돈다
			_want_diff = (Game.difficulty + 1) % (Save.max_diff(_picker.selected) + 1)
			Sfx.play("select")
			_refresh_diff()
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
	if ev.is_action_pressed("move_left"):
		_select(maxi(_sel - 1, 0))
	elif ev.is_action_pressed("move_right"):
		_select(mini(_sel + 1, _cards.size() - 1))
	elif ev.is_action_pressed("confirm"):
		_pick(_sel)
