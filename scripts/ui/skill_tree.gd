class_name SkillTreeUi
extends CanvasLayer
## 스킬 트리 (2026-12-10, 사용자: "스킬 시스템도 아예 디아블로 처럼", 고름: "스킬 포인트 직접 배분", "자동 발동 유지").
## 레벨업마다 스킬 포인트 1. K 키(또는 화면의 버튼)로 열고, 칸을 골라 포인트를 찍는다.
## 혼자 할 때는 열려 있는 동안 게임이 멈추고, 협동에서는 멈추지 않는다.
## 칸 목록은 Upgrades.tree_nodes 가 만든다 (방장이 계산해 참가자에게 보낸다). 찍기는 spend(id) 로 알린다.

signal spend(id: String)
signal closed
## 메뉴에서만: 찍은 포인트를 모두 돌려받기 (2026-12-10, 사용자: "스킬 초기화 해줘")
signal reset
## 오른쪽 클릭(또는 X·Backspace)으로 1 내리기. 메뉴, 그리고 게임 중에도 (2026-12-10, 사용자: "6개 유지 + 게임 중 빼기")
signal unspend(id: String)

const COLORS := {
	"cyan": Color(0.25, 0.89, 1.0),
	"gold": Color(1.0, 0.79, 0.29),
	"magenta": Color(1.0, 0.31, 0.72),
}
const GROUPS := [["class", "직업 스킬", 1], ["common", "공용 스킬", 2], ["passive", "패시브", 2], ["train", "단련", 1]]
## 특성 탭 = 예전 메뉴 성장 트리 (2026-12-10 합침). 아이콘·효과 글은 그 화면 도우미를 그대로 쓴다
const ST := preload("res://scripts/ui/skill_tree_view.gd")
const NODE := 30.0
const COL_W := 44.0
const ROW_H := 50.0
const TOP := 64.0
const LEFT := 16.0

var _root: Control
var _lines: Control
var _nodes: Array = []
var _btns := {} # 칸 번호 -> 버튼 (지금 탭에 보이는 칸만)
var _vis: Array = [] # 지금 탭에 보이는 칸 번호 (순서대로)
var _tab := 0 # 0 스킬, 1 특성
var _tab_btns: Array[Button] = []
var _pos: Dictionary = {} # id -> 칸 가운데
var _sel := 0
var _sp := 0
var _open := false
var _title: Label
var _pts: Label
var _d_icon: TextureRect
var _d_name: Label
var _d_lv: Label
var _d_lock: Label
var _d_box: VBoxContainer
var _d_about: Label
var _d_now: Label
var _d_next: Label
var _d_note: Label
var _go: Button
var _panel: Panel
var _hint: Label
var _dim: ColorRect
var _close_b: Button
var _reset_b: Button
var _reset_ms := 0
## 메뉴 성장 화면 안에 끼워 쓸 때 (위 직업 탭 줄은 메뉴 것을 그대로 보이게 아래로 내린다). K 로 닫지 않는다
var embedded := false
var hero_lv := 0 # 오른쪽 위에 같이 보이는 캐릭터 레벨 (0 이면 안 보임)
var _row_h := ROW_H
var _add_mat := CanvasItemMaterial.new()


func _ready() -> void:
	layer = 21
	_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.015, 0.05, 0.96)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_dim = dim
	_title = _label(_root, 20, Color(1.0, 0.82, 0.3), 5)
	_title.text = Loc.t("스킬 트리")
	_place(_title, Control.PRESET_TOP_LEFT, Vector2(LEFT, 8), Vector2(120, 26))
	for k in 2:
		var tb := _btn(_root, [Loc.t("스킬"), Loc.t("특성 (성장 트리)")][k], Color(1.0, 0.82, 0.3))
		_place(tb, Control.PRESET_TOP_LEFT, Vector2(LEFT + 112 + k * 64, 12), Vector2(60 if k == 0 else 100, 20))
		tb.pressed.connect(_set_tab.bind(k))
		_tab_btns.append(tb)
		if k == 1:
			_place(tb, Control.PRESET_TOP_LEFT, Vector2(LEFT + 176, 12), Vector2(104, 20))
	_pts = _label(_root, 13, Color(0.55, 1.0, 0.6), 3)
	_pts.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(_pts, Control.PRESET_TOP_RIGHT, Vector2(-230, 12), Vector2(214, 20))
	_lines = Lines.new()
	_lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.set("ui", self)
	_root.add_child(_lines)
	# 자세히 (오른쪽)
	var panel := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.06, 0.11, 0.97)
	sb.border_color = Color(0.4, 0.34, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	panel.add_theme_stylebox_override("panel", sb)
	_place(panel, Control.PRESET_TOP_RIGHT, Vector2(-252, 36), Vector2(238, 288))
	_root.add_child(panel)
	_panel = panel
	_d_icon = TextureRect.new()
	_d_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_d_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_d_icon.position = Vector2(8, 8)
	_d_icon.size = Vector2(36, 36)
	panel.add_child(_d_icon)
	_d_name = _label(panel, 14, Color.WHITE, 3)
	_d_name.position = Vector2(50, 8)
	_d_name.size = Vector2(180, 18)
	_d_lv = _label(panel, 10, Color(0.75, 0.72, 0.85), 2)
	_d_lv.position = Vector2(50, 28)
	_d_lv.size = Vector2(180, 14)
	_d_lock = _label(panel, 10, Color(1.0, 0.5, 0.45), 2)
	_d_lock.position = Vector2(8, 50)
	_d_lock.size = Vector2(222, 14)
	# 자세히: 하는 일 → 지금 효과 → 다음 레벨 → 각성 (사용자: "각 스킬에 설명도", "상세한 효과까지")
	_d_box = VBoxContainer.new()
	_d_box.position = Vector2(8, 66)
	_d_box.size = Vector2(222, 182)
	_d_box.add_theme_constant_override("separation", 5)
	_d_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_d_box)
	_d_about = _wrap(10, Color(0.92, 0.9, 0.97))
	_d_now = _wrap(9, Color(1.0, 0.86, 0.55))
	_d_next = _wrap(9, Color(0.6, 1.0, 0.65))
	_d_note = _wrap(9, Color(0.85, 0.7, 1.0))
	_go = _btn(panel, Loc.t("포인트 찍기 [Enter]"), Color(0.55, 1.0, 0.6))
	_go.position = Vector2(8, 256)
	_go.size = Vector2(222, 24)
	_go.pressed.connect(func() -> void: _spend_sel())
	var hint := _label(_root, 9, Color(0.62, 0.6, 0.72), 2)
	_hint = hint
	hint.text = Loc.t("레벨업마다 스킬 포인트 1 · 보물 상자 +1 · 두 번 누르면 찍기 · 오른쪽 클릭(X) 1 내리기 · Tab 스킬/특성")
	_place(hint, Control.PRESET_BOTTOM_LEFT, Vector2(LEFT, -26), Vector2(420, 14))
	var close_b := _btn(_root, Loc.t("닫기 [K · Esc]"), Color(0.85, 0.82, 0.95))
	_place(close_b, Control.PRESET_BOTTOM_RIGHT, Vector2(-130, -32), Vector2(116, 22))
	close_b.pressed.connect(close)
	_close_b = close_b
	_reset_b = _btn(_root, Loc.t("초기화 [R]"), Color(1.0, 0.6, 0.5))
	_place(_reset_b, Control.PRESET_TOP_LEFT, Vector2(LEFT + 292, 12), Vector2(120, 20))
	_reset_b.pressed.connect(_on_reset)
	_reset_b.hide()
	_root.hide()


## 메뉴에 끼우기: 위쪽 top 만큼 비워 두고 줄 간격·자세히 칸을 줄인다
func set_embed(top: float) -> void:
	embedded = true
	_root.offset_top = top
	_row_h = 43.0
	# 닫기는 메뉴 위 줄의 「닫기 [Esc]」를 쓰고, 그 자리까지 자세히 칸을 늘린다
	_close_b.hide()
	_reset_b.show()
	_dim.color.a = 1.0 # 뒤의 메뉴 글이 비치지 않게
	_panel.size.y = 360.0 - top - 36.0 - 6.0
	_go.position.y = _panel.size.y - 32.0
	_d_box.size.y = _go.position.y - 72.0
	_d_box.clip_contents = true
	_hint.text = Loc.t("칸을 두 번 누르면 찍기 · 오른쪽 클릭(X) 1 내리기 · Tab 스킬/특성 · Q/E 직업")
	_hint.size.x = 360.0


## 잠깐 알림 (자세히 칸의 빨간 줄)
func show_msg(t: String) -> void:
	_d_lock.text = t
	_d_lock.label_settings.font_color = Color(1.0, 0.5, 0.45)


## 닫힘 알림 없이 숨긴다 (메뉴가 탭을 바꾸거나 닫을 때)
func hide_quiet() -> void:
	_open = false
	_root.hide()


func open(nodes: Array, sp: int) -> void:
	_open = true
	_root.show()
	refresh(nodes, sp)


## 찍은 뒤 새 목록으로 다시 그린다 (고른 칸은 id 로 유지)
func refresh(nodes: Array, sp: int) -> void:
	var keep := str(_nodes[_sel].id) if _sel >= 0 and _sel < _nodes.size() else ""
	_nodes = nodes
	_sp = sp
	_pts.text = ("Lv %d · " % hero_lv if hero_lv > 0 else "") + Loc.f("스킬 포인트  %d", sp)
	_pts.label_settings.font_color = Color(0.55, 1.0, 0.6) if sp > 0 else Color(0.6, 0.58, 0.68)
	_build()
	var idx: int = _vis[0] if not _vis.is_empty() else 0
	var found := false
	for i: int in _vis:
		if str(_nodes[i].id) == keep:
			idx = i
			found = true
	if not found:
		# 처음 열면 (또는 탭을 바꾸면) 찍을 수 있는 첫 칸
		for i: int in _vis:
			if str(_nodes[i].lock) == "":
				idx = i
				break
	_select(idx)


func _build() -> void:
	for b: Button in _btns.values():
		b.queue_free()
	_btns.clear()
	_vis.clear()
	for k in _tab_btns.size():
		_tab_btns[k].modulate = Color.WHITE if k == _tab else Color(0.55, 0.55, 0.6)
	for h in _headers:
		h.queue_free()
	_headers.clear()
	_pos.clear()
	var x := LEFT
	var counts := {}
	var groups: Array = GROUPS if _tab == 0 else []
	if _tab == 1:
		var seen := {}
		for o: Dictionary in _nodes:
			var g := str(o.group)
			if g.begins_with("talent") and not seen.has(g):
				seen[g] = true
				groups.append([g, str(o.gname), 1, o.gcol])
	for g: Array in groups:
		var hd := _label(_root, 10, Color(0.85, 0.8, 0.6) if g.size() < 4 else Color(g[3]), 2)
		hd.text = g[1]
		hd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hd.position = Vector2(x, TOP - 22)
		hd.size = Vector2(COL_W * int(g[2]), 14)
		_headers.append(hd)
		counts[g[0]] = [x, int(g[2])]
		x += COL_W * int(g[2]) + (10.0 if _tab == 0 else 22.0)
	var n_in := {}
	for i in _nodes.size():
		var o: Dictionary = _nodes[i]
		var g := str(o.group)
		if not counts.has(g):
			continue
		var k: int = n_in.get(g, 0)
		n_in[g] = k + 1
		var gx: float = counts[g][0]
		var cols: int = counts[g][1]
		var c := k % cols
		var r := k / cols
		var p := Vector2(gx + c * COL_W + (COL_W - NODE) * 0.5, TOP + r * _row_h)
		_pos[str(o.id)] = p + Vector2(NODE, NODE) * 0.5
		_btns[i] = _node_btn(i, o, p)
		_vis.append(i)
	_lines.queue_redraw()


var _headers: Array[Label] = []


func _node_btn(i: int, o: Dictionary, p: Vector2) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.position = p
	b.size = Vector2(NODE, NODE)
	b.pressed.connect(func() -> void:
		if _sel == i:
			_spend_sel()
		else:
			_select(i))
	b.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
			_select(i)
			unspend.emit(str(_nodes[i].id))
			b.accept_event())
	_root.add_child(b)
	var ic := TextureRect.new()
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.position = Vector2(3, 3)
	ic.size = Vector2(NODE - 6, NODE - 6)
	var path := _icon_path(o)
	ic.texture = _tex(path)
	ic.material = _add_mat if path.contains("/fx/") or path.contains("/fx2/") else null
	var locked := str(o.lock) != "" and int(o.cur) == 0
	ic.modulate = Color(0.35, 0.35, 0.4) if locked else Color.WHITE
	b.add_child(ic)
	var lv := _label(b, 8, Color.WHITE, 2)
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.position = Vector2(-8, NODE)
	lv.size = Vector2(NODE + 16, 11)
	var mx := int(o.max)
	lv.text = ("%d" % int(o.cur)) if mx <= 0 else ("%d/%d" % [int(o.cur), mx])
	if int(o.get("bonus", 0)) > 0:
		lv.text += "+%d" % int(o.bonus)
	if o.kind == "talent":
		lv.text = Loc.t("배움") if int(o.cur) > 0 else (Loc.f("궁극 %d", int(o.cost)) if bool(o.get("cap", false)) else Loc.f("비용 %d", int(o.cost)))
	lv.label_settings.font_color = Color(0.55, 1.0, 0.6) if (str(o.lock) == "" and _sp > 0) else (Color(1.0, 0.86, 0.55) if int(o.cur) > 0 else Color(0.55, 0.52, 0.6))
	return b


func _icon_path(o: Dictionary) -> String:
	if o.kind == "talent":
		var spec: Dictionary = ST.K.node_icon([o.name, o.desc, o.mods])
		var t := str(spec.get("tex", "icons/status_physical.png"))
		return t if t.begins_with("res://") else "res://assets/sprites/" + t
	return str(o.icon)


func _tex(path: String) -> Texture2D:
	return load(path) if path != "" and ResourceLoader.exists(path) else null


func _set_tab(k: int) -> void:
	if k == _tab:
		return
	_tab = k
	var keep := _sp
	_sel = -1
	refresh(_nodes, keep)


func _style(i: int) -> void:
	if not _btns.has(i):
		return
	var o: Dictionary = _nodes[i]
	var c: Color = COLORS.get(o.color, Color.WHITE)
	var on := i == _sel
	var can := str(o.lock) == "" and _sp > 0
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.13, 0.11, 0.2, 0.98) if on else (Color(0.09, 0.08, 0.14, 0.97) if int(o.cur) > 0 else Color(0.05, 0.05, 0.08, 0.95))
		sb.border_color = Color(1.0, 0.95, 0.75) if on else (Color(0.55, 1.0, 0.6) if can else (c.darkened(0.2) if int(o.cur) > 0 else Color(0.25, 0.23, 0.3)))
		sb.set_border_width_all(2 if on or can else 1)
		sb.set_corner_radius_all(4)
		_btns[i].add_theme_stylebox_override(st, sb)


func _select(i: int) -> void:
	if _nodes.is_empty():
		return
	_sel = clampi(i, 0, _nodes.size() - 1)
	for k: int in _btns:
		_style(k)
	var o: Dictionary = _nodes[_sel]
	var path := _icon_path(o)
	_d_icon.texture = _tex(path)
	_d_icon.material = _add_mat if path.contains("/fx/") or path.contains("/fx2/") else null
	_d_name.text = str(o.name)
	_d_name.label_settings.font_color = Color(o.gcol) if o.kind == "talent" else COLORS.get(o.color, Color.WHITE)
	var mx := int(o.max)
	var t := (Loc.f("찍은 수 %d", int(o.cur))) if mx <= 0 else ("Lv %d / %d" % [int(o.cur), mx])
	if int(o.get("bonus", 0)) > 0:
		t += Loc.f("  (장비 +%d)", int(o.bonus))
	var el := str(o.get("elem", ""))
	if el != "" and Elem.NAME.has(el):
		t = Elem.NAME[el] + " · " + t
	if o.kind == "talent":
		t = Loc.f("%s 갈래 · 비용 %d%s", [str(o.gname), int(o.cost), Loc.t(" · 배움") if int(o.cur) > 0 else ""])
	_d_lv.text = t
	var rq: Array = o.req
	var need := (Loc.f("찍은 포인트 %d 이상", int(rq[0])) if int(rq[0]) > 0 else Loc.t("처음부터")) + ((Loc.f(" · 먼저 「%s」", _name_of(str(rq[1])))) if str(rq[1]) != "" else "")
	_d_lock.text = (Loc.t("잠김: ") + str(o.lock)) if str(o.lock) != "" else (Loc.t("조건 ") + need)
	_d_lock.label_settings.font_color = Color(1.0, 0.5, 0.45) if str(o.lock) != "" else Color(0.6, 0.85, 0.65)
	var d: Dictionary = o.get("detail", {})
	_d_about.text = str(d.get("about", o.desc))
	var now := str(d.get("now", ""))
	if o.kind == "talent":
		var rows: PackedStringArray = []
		for r: Array in ST.K.effect_rows(o.mods, Loc.t("궁극기")):
			rows.append(str(r[0]))
		now = Loc.t("효과\n") + "\n".join(rows) if not rows.is_empty() else ""
	_d_now.text = (Loc.t("지금\n") + now) if now != "" and o.kind == "weapon" else now
	# 무기는 「다음 레벨」 줄이 지금 값 → 다음 값을 모두 보여 주므로 「지금」은 다음이 없을 때(최고 레벨)만
	_d_now.visible = now != "" and not (o.kind == "weapon" and str(d.get("next", "")) != "")
	var nx := str(d.get("next", ""))
	_d_next.text = ((Loc.t("다음 레벨\n") if int(o.cur) > 0 else Loc.t("배우면\n")) + nx) if o.kind == "weapon" and nx != "" else nx
	_d_next.visible = nx != ""
	_d_note.text = str(d.get("note", ""))
	_d_note.visible = _d_note.text != ""
	var can := str(o.lock) == "" and _sp > 0
	_go.disabled = not can
	_go.text = Loc.t("포인트 찍기 [Enter]") if can else (Loc.t("포인트 없음") if _sp <= 0 else Loc.t("찍을 수 없음"))
	_lines.queue_redraw()


func _name_of(id: String) -> String:
	for o: Dictionary in _nodes:
		if str(o.id) == id:
			return str(o.name)
	return id


func _spend_sel() -> void:
	if not _open or _sel >= _nodes.size():
		return
	var o: Dictionary = _nodes[_sel]
	if str(o.lock) != "" or _sp <= 0:
		return
	Sfx.play("select")
	spend.emit(str(o.id))


## 두 번 눌러야 초기화 (2초 안에)
func _on_reset() -> void:
	if not embedded or not _open:
		return
	var now := Time.get_ticks_msec()
	if _reset_ms > 0 and now - _reset_ms < 2000:
		_reset_ms = 0
		_reset_b.text = Loc.t("초기화 [R]")
		reset.emit()
		return
	_reset_ms = now
	_reset_b.text = Loc.t("한 번 더 누르면 초기화")
	get_tree().create_timer(2.0, true).timeout.connect(func() -> void:
		if _reset_ms > 0 and Time.get_ticks_msec() - _reset_ms >= 1990:
			_reset_ms = 0
			_reset_b.text = Loc.t("초기화 [R]"))


func close() -> void:
	if not _open:
		return
	_open = false
	_root.hide()
	closed.emit()


func is_open() -> bool:
	return _open


func _unhandled_input(ev: InputEvent) -> void:
	if not _open:
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.physical_keycode:
			KEY_ESCAPE, KEY_K:
				if ev.physical_keycode == KEY_K and embedded:
					return
				close()
				get_viewport().set_input_as_handled()
				return
			KEY_X, KEY_BACKSPACE, KEY_DELETE:
				if _sel >= 0 and _sel < _nodes.size():
					unspend.emit(str(_nodes[_sel].id))
					get_viewport().set_input_as_handled()
					return
			KEY_R:
				if embedded:
					_on_reset()
					get_viewport().set_input_as_handled()
					return
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				_spend_sel()
				get_viewport().set_input_as_handled()
				return
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_TAB:
		_set_tab(1 - _tab)
		get_viewport().set_input_as_handled()
		return
	var at := _vis.find(_sel)
	if at < 0 or _vis.is_empty():
		return
	var mv := 0
	if ev.is_action_pressed("move_left"):
		mv = -1
	elif ev.is_action_pressed("move_right"):
		mv = 1
	elif ev.is_action_pressed("move_up"):
		mv = -2
	elif ev.is_action_pressed("move_down"):
		mv = 2
	if mv != 0:
		_select(_vis[clampi(at + mv, 0, _vis.size() - 1)])


func _label(parent: Node, sz: int, c: Color, outline: int) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = sz
	ls.font_color = c
	ls.outline_size = outline
	ls.outline_color = Color(0.03, 0.02, 0.06)
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _wrap(sz: int, c: Color) -> Label:
	var l := _label(_d_box, sz, c, 2)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 222
	return l


func _btn(parent: Node, text: String, c: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", c)
	b.add_theme_color_override("font_hover_color", c.lightened(0.3))
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.43, 0.5))
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.09, 0.08, 0.14, 0.95)
		sb.border_color = c if st == "hover" else c.darkened(0.45)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		b.add_theme_stylebox_override(st, sb)
	parent.add_child(b)
	return b


func _place(c: Control, preset: int, off: Vector2, sz: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = off.x
	c.offset_top = off.y
	c.offset_right = off.x + sz.x
	c.offset_bottom = off.y + sz.y


## 먼저 찍을 칸 → 이 칸 선
class Lines extends Control:
	var ui: SkillTreeUi

	func _draw() -> void:
		if ui == null:
			return
		for o: Dictionary in ui._nodes:
			var rq: Array = o.req
			var pre := str(rq[1])
			if pre == "" or not ui._pos.has(pre) or not ui._pos.has(str(o.id)):
				continue
			var a: Vector2 = ui._pos[pre]
			var b: Vector2 = ui._pos[str(o.id)]
			var lit := int(o.cur) > 0 or str(o.lock) == ""
			draw_line(a, b, Color(0.55, 1.0, 0.6, 0.55) if lit else Color(0.3, 0.28, 0.36, 0.7), 2.0)
