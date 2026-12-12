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
var _warn_box: PanelContainer # 잠긴 것을 누르면 가운데에 잠깐 뜨는 안내 (2026-12-12 사용자: "레벨이 안되는데 새로운 판을 열려고 하면 메시지를 잘 띄워줘")
var _warn_label: Label
var _warn_tw: Tween
var _warn_armed := false # 난이도를 낮췄다고 알린 뒤 한 번 더 누르면 출발
var _want_diff := 1 # 고른 난이도 (잠긴 스테이지로 옮기면 Game.difficulty 만 낮추고, 다시 열린 곳으로 가면 돌아온다)
var _ai_btns: Array[Button] = [] # AI 파티원 수 (출발 화면)
var _ai_label: Label # AI 파티원 안내 + 남은 파티 소환권
var _solo_only: Array[Control] = [] # 협동 로비에서 열 때 숨기는 것 (난이도·시작 스테이지는 방장 로비에서 정한다)
var _back_btn: Button
var _lobby_mode := false
# 둘째 장: 시작 스테이지 지도
var _stage_root: Control
var _picker: StagePicker
var _stage_cls := ""
var _stage_cls_label: Label
var _name_edit: LineEdit # 캐릭터 이름 (직업마다)
var _stage_diff_label: Label
var _ground: GroundSelect # 사냥터 고르기 (직업 → 사냥터 → 스테이지, 2026-12-12)
## 시작 스킬 지정 (2026-12-08): 중간 스테이지 시작 때 쌓인 레벨업 카드를 고르지 않고 이 순서로 채운다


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
	sub.text = Loc.f("직업을 고르세요   (1~%d, 좌우 + Enter, 클릭)", ClassDefs.ORDER.size())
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
		# 2026-12-10: 캐릭터가 판이 끝나도 남으므로 큰 글자는 캐릭터 레벨, 아래 작은 글자는 성장 트리(직업) 레벨
		var lv := _label(b, 11, Color(1.0, 0.79, 0.29))
		lv.text = "Lv %d" % Save.hero_level(cls)
		lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lv.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		lv.offset_left = -60
		lv.offset_right = -6
		lv.offset_top = 24
		lv.offset_bottom = 40
		var tl := _label(b, 7, Color(0.75, 0.72, 0.88))
		tl.text = (Loc.f("포인트 %d", Save.points_left(cls))) if Save.points_left(cls) > 0 else ""
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tl.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		tl.offset_left = -60
		tl.offset_right = -6
		tl.offset_top = 39
		tl.offset_bottom = 49
		for k in ClassDefs.STAT_LABELS.size():
			var h := HBoxContainer.new()
			h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_theme_constant_override("separation", 4)
			v.add_child(h)
			var l := _label(h, 8, Color(0.7, 0.68, 0.8))
			l.text = ClassDefs.STAT_LABELS[k]
			l.custom_minimum_size = Vector2(34 if Loc.en() else 20, 0) # 영어 이름표가 길어 막대를 줄인다
			var bw := 48.0 if Loc.en() else 62.0
			var bar_bg := ColorRect.new()
			bar_bg.color = Color(0.16, 0.14, 0.24)
			bar_bg.custom_minimum_size = Vector2(bw, 4)
			bar_bg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(bar_bg)
			var fill := ColorRect.new()
			fill.color = d.color
			fill.size = Vector2(bw * d.stats[k] / 100.0, 4)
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
	bb.text = Loc.t("← 메뉴로 [Esc]")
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
	_ground = GroundSelect.new()
	add_child(_ground)
	_ground.picked.connect(func(_id: String) -> void: _open_stage_page(_stage_cls))
	_ground.back.connect(func() -> void:
		_ground.hide()
		_root.show())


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
	title.text = Loc.t("시작 스테이지")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(title, Control.PRESET_CENTER_TOP, Vector2(-150, 14), Vector2(300, 28))
	var sub := _label(_stage_root, 10, Color(0.8, 0.77, 0.9))
	sub.text = Loc.t("깬 스테이지와 그다음 스테이지에서 시작할 수 있습니다   (←→ · 클릭, Enter 로 출발)")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(sub, Control.PRESET_CENTER_TOP, Vector2(-300, 46), Vector2(600, 14))
	_stage_cls_label = _label(_stage_root, 10, Color.WHITE)
	_stage_cls_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(_stage_cls_label, Control.PRESET_TOP_RIGHT, Vector2(-190, 10), Vector2(176, 14))
	# 캐릭터 이름 (2026-12-12 사용자: "캐릭터명도 자기가 정하도록 하자. 그래서 파티창에 표시되도록 하자")
	_name_edit = LineEdit.new()
	_name_edit.max_length = Save.NAME_MAX
	_name_edit.placeholder_text = Loc.t("캐릭터 이름 (비우면 직업 이름)")
	_name_edit.add_theme_font_size_override("font_size", 9)
	_name_edit.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for nst in ["normal", "focus"]:
		var nsb := StyleBoxFlat.new()
		nsb.bg_color = Color(0.08, 0.07, 0.14, 0.95)
		nsb.border_color = Color(0.55, 0.85, 1.0) if nst == "focus" else Color(0.35, 0.33, 0.5)
		nsb.set_border_width_all(1)
		nsb.set_corner_radius_all(4)
		nsb.content_margin_left = 6
		nsb.content_margin_right = 6
		_name_edit.add_theme_stylebox_override(nst, nsb)
	# 오른쪽 아래 (2026-12-12 사용자: 오른쪽 위에 두니 난이도 단추와 "겹쳤어")
	_place(_name_edit, Control.PRESET_BOTTOM_RIGHT, Vector2(-150, -30), Vector2(140, 20))
	var nl := _label(_stage_root, 9, Color(0.7, 0.68, 0.8))
	nl.text = Loc.t("캐릭터 이름")
	nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(nl, Control.PRESET_BOTTOM_RIGHT, Vector2(-150, -44), Vector2(140, 12))
	_name_edit.text_changed.connect(func(t: String) -> void: Save.set_char_name(_stage_cls, t))
	_name_edit.text_submitted.connect(func(_t: String) -> void: _name_edit.release_focus())
	_stage_root.add_child(_name_edit)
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
	_picker.locked_pick.connect(func(n: int) -> void:
		_warn(Loc.f("%d스테이지는 아직 잠겨 있습니다\n%d스테이지를 먼저 깨면 열립니다", [n, _picker.max_open])))
	# AI 파티원: 실제 사람 없이 나를 따라다니며 함께 싸운다 (적도 인원만큼 강해진다)
	var al := _label(_stage_root, 9, Color(0.7, 0.68, 0.8))
	_ai_label = al
	al.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(al, Control.PRESET_CENTER_BOTTOM, Vector2(-150, -100), Vector2(300, 12))
	Game.ai_party = clampi(int(Save.data.get("ai_party", Game.ai_party)), 0, 3)
	var labels := [Loc.t("없음"), Loc.t("1명"), Loc.t("2명"), Loc.t("3명")]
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
	var go := _wide_button(Loc.t("출발!  [Enter]"), Color(1.0, 0.79, 0.29), 13)
	_place(go, Control.PRESET_CENTER_BOTTOM, Vector2(-80, -66), Vector2(160, 30))
	go.pressed.connect(_start_from_stage)
	_stage_root.add_child(go)
	var back := _wide_button(Loc.t("← 직업 다시 고르기 [Esc]"), Color(0.85, 0.82, 0.95), 10)
	_place(back, Control.PRESET_BOTTOM_LEFT, Vector2(10, -30), Vector2(150, 22))
	back.pressed.connect(_stage_back)
	_build_warn()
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
	_stage_cls_label.text = Loc.f("직업  %s  Lv %d · 스킬 포인트 %d", [d.name, Save.hero_level(cls), Save.points_left(cls)])
	_refresh_diff()
	_stage_cls_label.label_settings.font_color = d.color
	_name_edit.text = Save.char_name(cls)
	_set_ai(Game.ai_party, false) # 남은 파티 소환권 다시 보여 주기
	if _picker != null:
		_picker.hero_lv = Save.hero_level(cls)
	_root.hide()
	_stage_root.show()
	_picker.stars = Save.all_stars()
	_picker.setup(Save.best_stage(), Save.max_start_stage(), Game.start_stage)
	# 2026-12-12 (사용자: "게임 시작하러 들어가면 도전 할 수 있는 최고 스테이지를 자동 선택하게 해줘"):
	# 이 직업이 지금 할 수 있는 가장 높은 사다리 칸(난이도 x 10 + 스테이지)을 고른다
	var best := _best_rung()
	_picker.setup(Save.best_stage(), Save.max_start_stage(), best.x)
	_want_diff = best.y
	_refresh_diff()


## 고를 수 있는 스테이지 중 (그 스테이지에서 열린 가장 높은 난이도) 사다리 칸이 가장 높은 곳: (스테이지, 난이도)
func _best_rung() -> Vector2i:
	var out := Vector2i(1, 0)
	var top := -1
	for n in range(1, _picker.max_open + 1):
		var d := _max_diff(n)
		if d * 10 + n > top:
			top = d * 10 + n
			out = Vector2i(n, d)
	return out


func _stage_back() -> void:
	_stage_root.hide()
	_open_ground(_stage_cls)


## 사냥터 고르기 열기 (스테이지 지도에서 돌아올 때도)
func _open_ground(cls: String) -> void:
	_stage_cls = cls
	var d: Dictionary = ClassDefs.DEFS[cls]
	_root.hide()
	_ground.open_for(Loc.f("직업  %s  Lv %d", [d.name, Save.hero_level(cls)]), d.color, Save.hero_level(cls))


## 사다리 잠금 + 이 직업 캐릭터 레벨 제한
func _max_diff(n: int) -> int:
	return Save.max_diff_lv(Save.all_stars(), n, Save.hero_level(_stage_cls))


func _start_from_stage() -> void:
	if not _open or not _stage_root.visible:
		return
	var mx := _max_diff(_picker.selected)
	if _want_diff > mx and not _warn_armed:
		# 고른 난이도가 이 스테이지·이 캐릭터 레벨로는 잠겼다: 몰래 낮추지 말고 알린 뒤 한 번 더 누르면 출발
		_warn(_lock_msg(_want_diff) + Loc.f("\n%s(으)로 시작하려면 한 번 더 누르세요", Game.DIFFS[mx].name))
		_warn_armed = true
		return
	_warn_armed = false
	_open = false
	Game.difficulty = mini(_want_diff, mx)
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
	if _ground != null and _ground.visible:
		_ground.hide()
		_root.show()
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
	if Save.tickets() <= 0:
		i = 0 # 파티 소환권이 없으면 AI 파티원을 못 부른다
	Game.ai_party = i
	if _ai_label != null:
		_ai_label.text = Loc.f("AI 파티원 (적도 그만큼 강해짐) · 판마다 파티 소환권 1장, 남은 %d장", Save.tickets())
	for k in _ai_btns.size():
		_ai_btns[k].disabled = k > 0 and Save.tickets() <= 0
	_style_group(_ai_btns, i, [Color(0.75, 0.72, 0.85), Color(0.45, 1.0, 0.8), Color(0.45, 1.0, 0.8), Color(0.45, 1.0, 0.8)])
	if save:
		Save.data["ai_party"] = i
		Save.save()


## 가운데 안내 상자 (잠긴 것을 누르면 3초 동안)
func _build_warn() -> void:
	_warn_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.04, 0.06, 0.95)
	sb.border_color = Color(1.0, 0.45, 0.45)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	_warn_box.add_theme_stylebox_override("panel", sb)
	_warn_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_warn_box, Control.PRESET_CENTER, Vector2(-190, -40), Vector2(380, 0))
	_warn_label = _label(_warn_box, 12, Color(1.0, 0.85, 0.85))
	_warn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warn_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warn_label.custom_minimum_size = Vector2(360, 0) # 글자 줄바꿈은 최소 폭이 0 이라 없으면 한 글자씩 세로로 선다
	_stage_root.add_child(_warn_box)
	_warn_box.hide()


func _warn(msg: String) -> void:
	Sfx.play("select", -8.0)
	_warn_label.text = msg
	_warn_box.reset_size()
	var h := _warn_box.get_combined_minimum_size().y
	_place(_warn_box, Control.PRESET_CENTER, Vector2(-190, -h * 0.5 - 30.0), Vector2(380, h))
	_warn_box.modulate.a = 1.0
	_warn_box.show()
	if _warn_tw != null:
		_warn_tw.kill()
	_warn_tw = create_tween()
	_warn_tw.tween_interval(2.6)
	_warn_tw.tween_property(_warn_box, "modulate:a", 0.0, 0.5)
	_warn_tw.tween_callback(_warn_box.hide)


## 난이도 d 가 잠긴 까닭을 한 문장으로 (레벨이면 몇 레벨 더 필요한지까지)
func _lock_msg(d: int) -> String:
	var n := _picker.selected
	var lv := Save.hero_level(_stage_cls)
	var need := Save.req_level(d)
	if d <= Save.max_diff_in(Save.all_stars(), n) and lv < need:
		return Loc.f("%s 잠김: %s Lv %d 필요\n지금 Lv %d · %d레벨 더 올리면 열립니다", [Game.DIFFS[d].name, ClassDefs.DEFS[_stage_cls].name, need, lv, need - lv])
	return Loc.f("%s 잠김: %s", [Game.DIFFS[d].name, Save.diff_reason(Save.all_stars(), d, n, lv)])


## 난이도 버튼 누름 (잠긴 것은 까닭을 가운데에 띄운다)
func _pick_diff(i: int) -> void:
	if i > _max_diff(_picker.selected):
		_warn(_lock_msg(i))
		return
	_want_diff = i
	Sfx.play("select")
	_refresh_diff()


## 고른 스테이지의 별에 맞춰 난이도 버튼 잠금·선택을 다시 그린다
func _refresh_diff() -> void:
	if _picker == null:
		return
	_warn_armed = false
	var n := _picker.selected
	var mx := _max_diff(n)
	var cur := mini(_want_diff, mx)
	Game.difficulty = cur
	_style_group(_diff_btns, cur, Game.DIFFS.map(func(d: Dictionary) -> Color: return d.color))
	for i in _diff_btns.size():
		var locked := i > mx
		_diff_btns[i].modulate = Color(1, 1, 1, 0.35) if locked else Color.WHITE
		_diff_btns[i].tooltip_text = (Loc.f("%s · 경험치 ×%s", [Game.DIFFS[i].name, str(Game.DIFFS[i].gem)])) + \
			(Loc.t("\n잠김: ") + Save.diff_reason(Save.all_stars(), i, n, Save.hero_level(_stage_cls)) if locked else "")
	var d: Dictionary = Game.DIFFS[cur]
	_stage_diff_label.text = Loc.f("난이도  %s · 경험치 ×%s  [Tab]", [d.name, str(d.gem)])
	_stage_diff_label.label_settings.font_color = d.color
	_diff_lock.text = ("%s: %s" % [Game.DIFFS[mx + 1].name, Save.diff_reason(Save.all_stars(), mx + 1, n, Save.hero_level(_stage_cls))]) if mx + 1 < Game.DIFFS.size() else Loc.t("모든 난이도 열림")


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
	_back_btn.text = Loc.t("← 로비로 [Esc]")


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
		names.append(Loc.t(Upgrades.WEAPONS[id].name))
	_detail.text = Loc.f("스킬: %s\n궁극기: %s    패시브: %s", [", ".join(names), d.ult_name, d.passive])


func _pick(i: int) -> void:
	if not _open or (_stage_root != null and _stage_root.visible) or (_ground != null and _ground.visible):
		return
	if not _lobby_mode:
		_open_ground(ClassDefs.ORDER[i])
		return
	_open = false
	_root.hide()
	chosen.emit(ClassDefs.ORDER[i])


func _unhandled_input(ev: InputEvent) -> void:
	if not _open or (_ground != null and _ground.visible): # 사냥터 화면은 제 입력을 스스로 받는다
		return
	if _stage_root != null and _stage_root.visible:
		# 스테이지 지도: ←→ 는 지도가 받는다
		if ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_stage_back()
		elif ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_TAB:
			get_viewport().set_input_as_handled()
			# 열린 난이도 안에서 돈다
			_want_diff = (Game.difficulty + 1) % (_max_diff(_picker.selected) + 1)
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
