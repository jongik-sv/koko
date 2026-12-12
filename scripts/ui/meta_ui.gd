class_name MetaUi
extends CanvasLayer
## 메뉴의 '성장' 화면: 성소(공용 제단, 해골 금화) + 직업 스킬트리(직업 숙련 포인트). 판 안 정비 화면에서도 T 로 연다.
## 위 줄: 닫기 · 직업 얼굴 탭(성소 제단 탭 + 직업 6개) · 해골 금화. 그 아래 직업 머리(얼굴, 레벨 배지, 숙련 막대, 남은 포인트 보석).
## 가운데: 갈래 3개 × 노드 5개 나무 (또는 성소 제단 카드). 오른쪽: 고른 노드·제단 자세히 (고정 칸, 툴팁 없음) + 버튼.
## 조작:
##   마우스  가리키면 고르고 자세히 보기, 누르면 배우기, 오른쪽 누르기 내려놓기. 제단은 두 번 눌러야 올린다 (금화는 못 돌려받음)
##   터치    누르면 고르기, 한 번 더 누르거나 버튼 = 배우기·올리기, 버튼 = 내려놓기
##   키보드  화살표 고르기, Enter·Space 배우기, X 내려놓기, Q/E·Tab 탭, R 초기화(두 번), Esc 닫기
##   패드    방향 고르기, A 배우기, X 내려놓기, LB/RB 탭, Y 초기화(두 번), B·Start 닫기
## 그리기 조각은 skill_tree_view.gd (ST). 배우기·사기는 Save 가 판정한다.

signal closed
## 성장 화면에서 장비 가방을 열어 달라 (메뉴에서만, 2026-12-09 사용자: "직관적인 육성 시스템" → 성장 화면 하나로)
signal want_bag

const ST := preload("res://scripts/ui/skill_tree_view.gd")
const IG := preload("res://scripts/ui/item_grid.gd")
const CY := Color(0.25, 0.89, 1.0)
const GD := Color(1.0, 0.79, 0.29)
const MG := Color(1.0, 0.31, 0.72)
const MUTE := Color(0.7, 0.68, 0.8)
const BAD := Color(1.0, 0.45, 0.45)
const OK := Color(0.45, 1.0, 0.55)
const FW := 624.0
const FH := 356.0
const TOP := 36.0 # 머리 줄
const HEAD_H := 40.0
const BODY_Y := 80.0
const BODY_H := 250.0
const TREE_W := 430.0
const TAB_W := 46.0
const TAB_X := 104.0
## 초기화 두 번째 누름을 기다리는 시간(ms)
const RESET_MS := 3000

var _root: Control
var _frame: Control
var _coins: Label
var _coin_icon: TextureRect
var _tabs: Array = []
var _tab := 0 # 0 = 성소, 1.. = 직업 (ClassDefs.ORDER 순서)
var _header: ST.Header
var _tree: ST.SkillTree
var _altars: ST.Altars
var _info: ST.Info
var _reset_btn: Button
var _msg: Label
var _hint: Label
var _goal: Label # 다음 목표 한 줄 (알림이 없을 때 그 자리에)
var _bag_btn: Button
## 메뉴에서 열 때만 장비 가방 버튼을 보인다 (판 안 정비에서는 정비 화면이 가방)
var allow_bag := false
## 메뉴에서만: 스킬 트리(무기·패시브·단련 + 특성)를 게임 밖에서도 찍는다 (2026-12-10, 사용자: "메뉴에서도 스킬 탭 찍을 수 있게").
## 판 안 정비 화면에서는 끈다 (그때는 판 안 캐릭터가 따로 있으므로 게임 중 K 로 찍는다)
var allow_skills := false
var _skill_btn: Button
var _skill_ui: SkillTreeUi
var _sk_p: Player
var _cur := Vector2i(0, 0) # 나무에서 고른 노드 (갈래, 번호)
var _alt_cur := 0 # 성소에서 고른 제단
var _alt_armed := -1 # 누르기로 한 번 고른 제단 (금화는 되돌릴 수 없으니 두 번 눌러야 산다)
var _reset_ms := 0


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


# ---------------------------------------------------------------- 공개 함수 (menu.gd, game.gd 가 쓴다)

## tab: 0 = 성소, 1.. = 직업. -1 이면 마지막으로 고른 직업, -2 면 지금 탭 그대로 (가방에서 돌아올 때)
func open_ui(tab := -1) -> void:
	_build()
	_root.show()
	_bag_btn.visible = allow_bag
	if tab == -2:
		tab = _tab
	elif tab < 0:
		tab = 1 + maxi(ClassDefs.ORDER.find(String(Save.data.last_class)), 0)
	_set_tab(clampi(tab, 0, ClassDefs.ORDER.size()))


## 닫지 않고 잠깐 숨긴다 (가방을 열 때, closed 신호 없음)
func hide_ui() -> void:
	if _root != null:
		_root.hide()
	if _skill_ui != null:
		_skill_ui.hide_quiet()


func close_ui() -> void:
	if _skill_ui != null:
		_skill_ui.hide_quiet()
	if _sk_p != null:
		_sk_p.free()
		_sk_p = null
	if _root != null:
		_root.hide()
	closed.emit()


func is_open() -> bool:
	return _root != null and _root.visible


# ---------------------------------------------------------------- 만들기 (한 번)

func _build() -> void:
	if _root != null:
		return
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.025, 0.045, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)
	_frame = Control.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.set_anchors_preset(Control.PRESET_CENTER)
	_frame.offset_left = -FW * 0.5
	_frame.offset_right = FW * 0.5
	_frame.offset_top = -FH * 0.5
	_frame.offset_bottom = FH * 0.5
	_root.add_child(_frame)

	# 위 줄: 닫기 · 탭 · 해골 금화
	var close := IG.U.button(_frame, Loc.t("← 닫기 [Esc]"), MUTE, close_ui, 9)
	IG.U.place(close, Vector2(0, 5), Vector2(88, 22))
	var cls_list: Array[String] = [""]
	for c: String in ClassDefs.ORDER:
		cls_list.append(c)
	for i in cls_list.size():
		var t := ST.Tab.new()
		t.setup(cls_list[i])
		IG.U.place(t, Vector2(TAB_X + i * (TAB_W + 4), 0), Vector2(TAB_W, 32))
		t.pressed.connect(_on_tab.bind(i))
		_frame.add_child(t)
		_tabs.append(t)
	var tabs_end := TAB_X + cls_list.size() * (TAB_W + 4) - 4
	for k in 2:
		var kl := IG.U.label(_frame, 9, MUTE.darkened(0.15))
		kl.text = "Q" if k == 0 else "E"
		kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		IG.U.place(kl, Vector2(TAB_X - 14 if k == 0 else tabs_end + 2, 10), Vector2(12, 12))
	_coin_icon = TextureRect.new()
	_coin_icon.texture = ST.K.tex("items/coin.png")
	_coin_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_coin_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_coin_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(_coin_icon)
	_coins = IG.U.label(_frame, 13, GD, 3)
	_coins.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	IG.U.place(_coins, Vector2(FW - 150, 8), Vector2(150, 18))

	# 머리 (직업 / 성소)
	_header = ST.Header.new()
	IG.U.place(_header, Vector2(0, TOP), Vector2(FW, HEAD_H))
	_frame.add_child(_header)
	_reset_btn = IG.U.button(_frame, "", MUTE, _on_reset, 9)
	IG.U.place(_reset_btn, Vector2(FW - 96, TOP + 9), Vector2(90, 22))
	_skill_btn = IG.U.button(_frame, Loc.t("스킬 트리 [K]"), GD, _open_skills, 9)
	IG.U.place(_skill_btn, Vector2(FW - 92, BODY_Y + BODY_H + 1), Vector2(92, 17))

	# 가운데: 나무 / 제단, 오른쪽: 자세히
	_tree = ST.SkillTree.new()
	IG.U.place(_tree, Vector2(0, BODY_Y), Vector2(TREE_W, BODY_H))
	_frame.add_child(_tree)
	_tree.hovered.connect(func(b: int, i: int) -> void: _select(Vector2i(b, i)))
	_tree.tapped.connect(_on_node_tap)
	_tree.alt.connect(func(b: int, i: int) -> void:
		_select(Vector2i(b, i))
		_unlearn())
	_altars = ST.Altars.new()
	IG.U.place(_altars, Vector2(0, BODY_Y), Vector2(TREE_W, BODY_H))
	_frame.add_child(_altars)
	_altars.hovered.connect(func(i: int) -> void: _select_altar(i))
	_altars.tapped.connect(_on_altar_tap)
	_info = ST.Info.new()
	_info.position = Vector2(TREE_W + 6, BODY_Y)
	_frame.add_child(_info)
	_info.build(Vector2(FW - TREE_W - 6, BODY_H))
	_info.act.connect(_act)
	_info.act2.connect(_unlearn)

	# 아래: 알림 한 줄 + 조작 안내
	_msg = IG.U.label(_frame, 10, GD)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg.clip_text = true
	_msg.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	IG.U.place(_msg, Vector2(100, BODY_Y + BODY_H + 3), Vector2(FW - 200, 13))
	_goal = IG.U.label(_frame, 10, CY)
	_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_goal.clip_text = true
	_goal.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	IG.U.place(_goal, Vector2(100, BODY_Y + BODY_H + 3), Vector2(FW - 200, 13))
	_bag_btn = IG.U.button(_frame, Loc.t("장비 가방 [B]"), GD, func() -> void: want_bag.emit(), 9)
	IG.U.place(_bag_btn, Vector2(0, BODY_Y + BODY_H + 1), Vector2(92, 17))
	_bag_btn.visible = false
	_hint = IG.U.label(_frame, 8, MUTE.darkened(0.15))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.clip_text = true
	IG.U.place(_hint, Vector2(0, BODY_Y + BODY_H + 17), Vector2(FW, 11))
	_root.hide()


# ---------------------------------------------------------------- 탭

func _cls() -> String:
	return ClassDefs.ORDER[_tab - 1] if _tab > 0 else ""


func _on_tab(i: int) -> void:
	if i != _tab:
		Sfx.play("select")
	_set_tab(i)


func _set_tab(i: int) -> void:
	_tab = i
	_msg.text = ""
	_reset_ms = 0
	for k in _tabs.size():
		_tabs[k].set_selected(k == i)
	var c := _cls()
	_header.set_cls(c)
	_tree.visible = c != ""
	_altars.visible = c == ""
	_reset_btn.visible = c != ""
	_skill_btn.visible = false
	# 2026-12-10 사용자: "아직 예전 스킬 UI 가 있어", "스킬 트리 합친다고 한거 아니야?" -> 직업 탭은 새 스킬 트리만 보인다
	var embed := c != "" and allow_skills
	_header.visible = not embed
	_info.visible = not embed
	if embed:
		_tree.visible = false
		_reset_btn.visible = false
		_open_skills()
	elif _skill_ui != null:
		_skill_ui.hide_quiet()
	if c != "":
		_tree.set_cls(c)
		_cur = _first_node(c)
		_hint.text = Loc.t("화살표 고르기 · Enter 배우기 · X·오른쪽 누르기 내려놓기 · Q/E 탭 · R 초기화 · K 스킬 트리 · Esc 닫기   (터치: 누르면 고르고 한 번 더 누르면 배움)")
	else:
		_alt_cur = 0
		_alt_armed = -1
		for k in Meta.SANCT.size():
			var d: Dictionary = Meta.SANCT[k]
			var r := Save.sanct_rank(d.id)
			if r < int(d.max) and int(Save.data.coins) >= Meta.sanct_cost(d.id, r):
				_alt_cur = k
				break
		_hint.text = Loc.t("화살표 고르기 · Enter 올리기 · Q/E 탭 · Esc 닫기   (마우스·터치: 누르면 고르고 한 번 더 누르면 올림)")
	_refresh()


## 처음 고를 노드: 배울 수 있는 첫 노드, 없으면 맨 위 왼쪽
func _first_node(c: String) -> Vector2i:
	for i in 5:
		for b in Meta.TREES[c].size():
			if ST.K.node_state(c, b, i).st == "can":
				return Vector2i(b, i)
	return Vector2i(0, 0)


func _refresh() -> void:
	_coins.text = Loc.f("해골 금화 %d", int(Save.data.coins))
	var tw := IG.U.text_w(_coins.text, 13, false, 3)
	IG.U.place(_coin_icon, Vector2(FW - tw - 20, 9), Vector2(16, 16))
	for k in _tabs.size():
		var t: ST.Tab = _tabs[k]
		t.notify = _tab_notify(k)
		t.queue_redraw()
	_header.queue_redraw()
	_goal.text = _goal_text()
	_reset_btn.text = Loc.t("정말 초기화? [R]") if _reset_armed() else Loc.t("초기화 (무료) [R]")
	IG.U.set_btn_color(_reset_btn, BAD if _reset_armed() else MUTE)
	if _cls() != "":
		_tree.cur = _cur
		_tree.queue_redraw()
		_show_node()
	else:
		_altars.cur = _alt_cur
		_altars.queue_redraw()
		_show_altar()


## 탭의 알림 점: 직업은 지금 배울 노드가 있을 때, 성소는 올릴 수 있는 제단이 있을 때
func _tab_notify(k: int) -> bool:
	if k == 0:
		for d: Dictionary in Meta.SANCT:
			var r := Save.sanct_rank(d.id)
			if r < int(d.max) and int(Save.data.coins) >= Meta.sanct_cost(d.id, r):
				return true
		return false
	var id: String = ClassDefs.ORDER[k - 1]
	# 한 번도 안 한 직업은 저장에 만들지 않고 점도 띄우지 않는다
	return Save.data.classes.has(id) and ST.K.any_learnable(id)


## 다음 목표: 지금 할 수 있는 일, 없으면 무엇을 더 모으면 무엇이 되는지
func _goal_text() -> String:
	var c := _cls()
	if c == "":
		var best := {}
		var best_need := 1 << 30
		for d: Dictionary in Meta.SANCT:
			var r := Save.sanct_rank(d.id)
			if r >= int(d.max):
				continue
			var cost := Meta.sanct_cost(d.id, r)
			if int(Save.data.coins) >= cost:
				return Loc.t("지금 올릴 수 있는 제단이 있습니다 · 빛나는 제단을 누르세요")
			if cost < best_need:
				best_need = cost
				best = d
		if best.is_empty():
			return Loc.t("모든 제단을 끝까지 올렸습니다")
		return Loc.f("다음 목표: 해골 금화 %d 더 → %s %d단계", [best_need - int(Save.data.coins), best.name, Save.sanct_rank(best.id) + 1])
	var left := Save.points_left(c)
	if left > 0 and ST.K.any_learnable(c):
		return Loc.f("스킬 포인트 %d개 남음 · 빛나는 노드를 눌러 배우세요 (게임 중 K 스킬 트리와 같은 포인트)", left)
	var t := Loc.t("캐릭터 레벨업마다 스킬 포인트 +1 · 게임 중 K 스킬 트리(스킬·특성)와 같은 포인트를 씁니다")
	if left > 0:
		t = Loc.f("남은 스킬 포인트 %d개는 다음 노드에 모자랍니다 · ", left) + t
	return t


func _process(_dt: float) -> void:
	if _goal != null:
		_goal.visible = _msg.text == ""
	if _reset_ms != 0 and not _reset_armed() and is_open():
		_reset_ms = 0
		_refresh()


# ---------------------------------------------------------------- 자세히 보기

func _show_node() -> void:
	var c := _cls()
	var b := _cur.x
	var i := _cur.y
	var bd: Dictionary = Meta.TREES[c][b]
	var nd: Array = bd.nodes[i]
	var st := ST.K.node_state(c, b, i)
	var cost: int = Meta.COST[i]
	var d := {
		"icon": ST.K.node_icon(nd), "col": bd.color, "name": nd[0],
		"sub": Loc.f("%s 갈래 · %d단계 · 비용 %d", [bd.name, i + 1, cost]),
		"pips": [cost, cost if st.st == "have" else 0, bd.color],
		"desc": nd[1], "effects": _useful_effects(str(nd[1]), ST.K.effect_rows(nd[2], str(ClassDefs.DEFS[c].ult_name))),
		"why": st.why,
	}
	match str(st.st):
		"have":
			d.state = Loc.t("배움")
			d.state_col = OK
			d.btn = Loc.t("배웠습니다")
			d.btn_col = OK
			var can_un := ST.K.can_unlearn(c, b, i)
			d.btn2 = Loc.t("내려놓기 [X]") if can_un else Loc.t("아래 노드부터 내려놓기")
			d.btn2_on = can_un
		"can":
			d.state = Loc.t("배울 수 있음")
			d.state_col = GD
			d.why = Loc.f("배우면 남은 포인트 %d → %d", [Save.points_left(c), Save.points_left(c) - cost])
			d.btn = Loc.t("배우기  [Enter]")
			d.btn_on = true
		"swap":
			d.state = Loc.t("궁극 바꾸기")
			d.state_col = MG
			d.btn = Loc.t("궁극 바꾸기  [Enter]")
			d.btn_on = true
			d.btn_col = MG
		"poor":
			d.state = Loc.t("잠김 · 포인트 부족")
			d.state_col = BAD
			d.why = str(st.why) + Loc.t(". 캐릭터 레벨업마다 스킬 포인트 1")
			d.btn = Loc.t("포인트 부족")
			d.btn_col = BAD
		_:
			d.state = Loc.t("잠김")
			d.state_col = BAD
			d.btn = Loc.t("잠김")
			d.btn_col = MUTE
	# 스킬 설명 (2026-12-09, 사용자: "스킬 설명이 없으니까 어렵네"): 노드가 건드리는 스킬·궁극기가 무엇인지 적는다
	d.extra = _skill_notes(c, nd[2])
	if Meta.is_cap(Meta.TREES[c][b], i) and st.st != "swap": # 바꾸기 상태는 이유 줄에 이미 나온다
		d.extra.append([Loc.t("궁극 노드는 직업마다 하나만 켤 수 있습니다"), MUTE])
	_info.show_data(d)


## 노드 효과가 가리키는 스킬(무기)과 궁극기의 기본 설명 줄
func _skill_notes(c: String, mods: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	for k: String in mods:
		if not ":" in k:
			continue
		var wid := k.get_slice(":", 1)
		if seen.has(wid) or not Upgrades.WEAPONS.has(wid):
			continue
		seen[wid] = true
		var w := Upgrades.make_weapon(wid)
		w.level = 0
		out.append(["「%s」 %s" % [Upgrades.WEAPONS[wid].name, w.next_desc_base()], IG.DESC_COL.lightened(0.15)])
	if mods.has("cap") or mods.has("ult_time") or mods.has("ult_charge"):
		var d: Dictionary = ClassDefs.DEFS[c]
		out.append([Loc.f("궁극기 「%s」 %s", [d.ult_name, ClassTip.ULT_LINE.get(str(d.ult), "")]), MG.lightened(0.2)])
	return out


func _show_altar() -> void:
	var sd: Dictionary = Meta.SANCT[_alt_cur]
	var rank := Save.sanct_rank(sd.id)
	var mx: int = sd.max
	var full := rank >= mx
	var cost := Meta.sanct_cost(sd.id, rank)
	var coins := int(Save.data.coins)
	var ac: Color = ST.ALTAR[sd.id][1]
	var d := {
		"icon": ST.ALTAR[sd.id][0], "col": ac, "name": sd.name,
		"sub": Loc.f("%d / %d 등급", [rank, mx]), "pips": [mx, rank, ac],
		"desc": (Loc.t("등급마다: ") if mx > 1 else "") + str(sd.desc), "effects": _altar_now(sd, rank),
	}
	if full:
		d.state = Loc.t("최대 등급")
		d.state_col = CY
		d.btn = Loc.t("최대 등급")
		d.btn_col = CY
	elif coins >= cost:
		d.state = Loc.t("올릴 수 있음")
		d.state_col = GD
		d.btn = Loc.f("올리기  %d 금화  [Enter]", cost)
		d.btn_on = true
	else:
		d.state = Loc.t("해골 금화 부족")
		d.state_col = BAD
		d.why = Loc.f("필요 %d, 가진 금화 %d", [cost, coins])
		d.btn = Loc.f("%d 금화 필요", cost)
		d.btn_col = BAD
	if not full:
		d.extra = [[Loc.f("다음 등급 값: %d 해골 금화", cost), GD.darkened(0.1)]]
	_info.show_data(d)


## 설명에 이미 나온 수치 줄은 뺀다 (같은 글이 두 번 보이지 않게). 시작 무기·궁극 줄은 남긴다
func _useful_effects(desc: String, rows: Array) -> Array:
	var out: Array = []
	var flat := desc.replace(" ", "")
	for r: Array in rows:
		var t := str(r[0])
		var num := t.get_slice(" ", t.get_slice_count(" ") - 1) # 맨 끝 수치 (+20% 등)
		if r[1] == IG.GOOD_MOD and (num.begins_with("+") or num.begins_with("-")) and flat.contains(num):
			continue
		if (t.ends_with("들고 시작") and desc.contains("들고 시작")) or (Loc.en() and t.contains(Loc.t("들고 시작")) and Loc.t(desc).contains(Loc.t("들고 시작"))):
			continue
		out.append(r)
	return out


## 제단의 지금 효과 (등급을 곱한 값)
func _altar_now(sd: Dictionary, rank: int) -> Array:
	if rank <= 0:
		return [[Loc.t("아직 올리지 않았습니다"), MUTE]]
	var out: Array = []
	match str(sd.id):
		"s_gold":
			out.append([Loc.f("지금: 받는 해골 금화 +%d%%", (10 * rank)), IG.GOOD_MOD])
		"s_revive":
			out.append([Loc.t("지금: 켜짐"), IG.GOOD_MOD])
		_:
			var m := {}
			for k: String in sd.mods:
				m[k] = float(sd.mods[k]) * rank
			for r: Array in IG.U.mod_rows(m):
				out.append([Loc.t("지금: ") + str(r[0]), IG.GOOD_MOD])
	return out


# ---------------------------------------------------------------- 동작

func _select(p: Vector2i) -> void:
	if p == _cur:
		return
	_cur = p
	_refresh()


func _select_altar(i: int) -> void:
	if i == _alt_cur:
		return
	_alt_cur = i
	_refresh()


## 노드 누르기: 마우스는 바로 배우기, 터치는 처음 누르면 고르기만
func _on_node_tap(b: int, i: int, touch: bool) -> void:
	var p := Vector2i(b, i)
	if touch and p != _cur:
		_select(p)
		Sfx.play("select")
		return
	_select(p)
	_act()


## 제단 누르기: 마우스·터치 모두 처음 누르면 고르기, 같은 제단을 한 번 더 누르면 올리기 (Enter·버튼은 바로)
func _on_altar_tap(i: int, _touch: bool) -> void:
	_select_altar(i)
	if _alt_armed != i:
		_alt_armed = i
		Sfx.play("select")
		var sd: Dictionary = Meta.SANCT[i]
		if Save.sanct_rank(sd.id) < int(sd.max):
			_msg.text = Loc.f("%s · 한 번 더 누르면 올립니다 (%d 금화)", [sd.name, Meta.sanct_cost(sd.id, Save.sanct_rank(sd.id))])
			_msg.label_settings.font_color = MUTE
		_refresh()
		return
	_buy()


func _act() -> void:
	if _cls() != "":
		_learn()
	else:
		_buy()


func _learn() -> void:
	var c := _cls()
	var bd: Dictionary = Meta.TREES[c][_cur.x]
	var nid := Meta.node_id(bd.id, _cur.y)
	var nm: String = bd.nodes[_cur.y][0]
	var data := Save.cls(c)
	if data.nodes.has(nid):
		_msg.text = Loc.t("이미 배운 노드입니다 · 내려놓기는 X 또는 오른쪽 누르기")
		_msg.label_settings.font_color = MUTE
		_refresh()
		return
	var st := ST.K.node_state(c, _cur.x, _cur.y)
	if st.st == "order" or st.st == "poor":
		_msg.text = str(st.why)
		_msg.label_settings.font_color = BAD
		_refresh()
		return
	var m := Save.learn(c, nid)
	if data.nodes.has(nid):
		Sfx.play("levelup")
		_tree.burst(_cur.x, _cur.y)
		_msg.text = (Loc.t("「%s」 궁극을 바꿨습니다") if st.st == "swap" else Loc.t("「%s」 배웠습니다")) % nm
		_msg.label_settings.font_color = bd.color.lightened(0.2)
	else:
		_msg.text = m
		_msg.label_settings.font_color = BAD
	_refresh()


func _unlearn() -> void:
	var c := _cls()
	if c == "":
		return
	var bd: Dictionary = Meta.TREES[c][_cur.x]
	var nid := Meta.node_id(bd.id, _cur.y)
	var nm: String = bd.nodes[_cur.y][0]
	if not Save.cls(c).nodes.has(nid):
		_msg.text = Loc.t("아직 배우지 않은 노드입니다")
		_msg.label_settings.font_color = MUTE
	elif Save.unlearn(c, nid):
		Sfx.play("select")
		_msg.text = Loc.f("「%s」 내려놓았습니다 (포인트 %d 돌려받음)", [nm, Meta.COST[_cur.y]])
		_msg.label_settings.font_color = MUTE
	else:
		_msg.text = Loc.t("갈래의 아래 노드부터 내려놓을 수 있습니다")
		_msg.label_settings.font_color = BAD
	_refresh()


func _buy() -> void:
	var sd: Dictionary = Meta.SANCT[_alt_cur]
	var r0 := Save.sanct_rank(sd.id)
	var m := Save.buy_sanct(sd.id)
	if Save.sanct_rank(sd.id) > r0:
		Sfx.play("coin")
		_altars.burst(_alt_cur)
		_msg.text = m + Loc.t("으로 올렸습니다")
		_msg.label_settings.font_color = GD
	else:
		_msg.text = m
		_msg.label_settings.font_color = BAD
	_refresh()


func _reset_armed() -> bool:
	return _reset_ms != 0 and Time.get_ticks_msec() - _reset_ms < RESET_MS


## 초기화 (무료): 두 번 눌러야 한다 (실수로 지우지 않게)
## 스킬 트리: 저장된 캐릭터로 게임 밖 캐릭터를 만들어 판 안과 같은 목록·규칙으로 찍고 바로 저장한다
func _open_skills() -> void:
	var c := _cls()
	if c == "" or not allow_skills:
		return
	if _skill_ui == null:
		_skill_ui = SkillTreeUi.new()
		add_child(_skill_ui)
		_skill_ui.layer = layer + 2
		_skill_ui.set_embed(TOP - 2.0)
		_skill_ui.spend.connect(_on_sk_spend)
		_skill_ui.closed.connect(_on_sk_closed)
		_skill_ui.reset.connect(_on_sk_reset)
		_skill_ui.unspend.connect(_on_sk_unspend)
	if _sk_p != null:
		_sk_p.free()
	_sk_p = Player.offline(c, Save.hero(c))
	_skill_ui.hero_lv = _sk_p.level
	_skill_ui.open(Upgrades.tree_nodes(_sk_p), _sk_p.pending_levels)


func _on_sk_spend(id: String) -> void:
	var p := _sk_p
	if p == null or p.pending_levels <= 0:
		return
	var ok := false
	var f := Meta.find_node(p.class_id, id)
	if not f.is_empty():
		if Upgrades.talent_lock(p, id) == "":
			p.pending_levels -= int(Meta.COST[f[1]])
			p.talents.append(id)
			p.give_start_weapons(Meta.mods_for(p.class_id, {"nodes": p.talents})) # '…을 들고 시작' 무기를 바로
			ok = true
	else:
		var o := Upgrades.spend_option(p, id)
		if not o.is_empty():
			p.apply_upgrade(o)
			p.pending_levels -= 1
			ok = true
	if ok:
		Save.put_hero(p.class_id, p.to_hero())
		Save.save()
		Sfx.play("levelup")
		print("[menu-tree] class=%s spend %s -> sp=%d" % [p.class_id, id, p.pending_levels])
	_skill_ui.refresh(Upgrades.tree_nodes(p), p.pending_levels)


## 스킬 초기화: 무기·패시브·단련·특성에 쓴 포인트를 모두 돌려받는다. 레벨·경험치는 그대로, 시작 스킬 1레벨만 남긴다 (각성도 풀린다)
func _on_sk_reset() -> void:
	var p := _sk_p
	if p == null:
		return
	var n := Upgrades.spent_points(p)
	var sk: Array = p.cdef.get("skills", [])
	var h := {"level": p.level, "xp": p.xp, "pending": p.pending_levels + n,
		"weapons": [[str(sk[0]), 1, false]] if not sk.is_empty() else [], "passives": {}, "train": {}, "talents": []}
	Save.put_hero(p.class_id, h)
	Save.cls(p.class_id).nodes = []
	Save.save()
	Sfx.play("select")
	print("[menu-tree] class=%s reset refund=%d -> sp=%d" % [p.class_id, n, int(h.pending)])
	p.free()
	_sk_p = Player.offline(_cls(), Save.hero(_cls()))
	_skill_ui.refresh(Upgrades.tree_nodes(_sk_p), _sk_p.pending_levels)


func _on_sk_unspend(id: String) -> void:
	var p := _sk_p
	if p == null:
		return
	var err := Upgrades.unspend(p, id)
	if err != "":
		_skill_ui.show_msg(err)
		return
	Save.put_hero(p.class_id, p.to_hero())
	Save.save()
	Sfx.play("select")
	print("[menu-tree] class=%s unspend %s -> sp=%d" % [p.class_id, id, p.pending_levels])
	_skill_ui.refresh(Upgrades.tree_nodes(p), p.pending_levels)


func _on_sk_closed() -> void:
	if _sk_p != null:
		_sk_p.free()
		_sk_p = null
	# 끼워 쓴 트리에서 Esc·닫기 = 성장 화면을 닫는다
	close_ui()


func _on_reset() -> void:
	var c := _cls()
	if c == "":
		return
	if not _reset_armed():
		_reset_ms = Time.get_ticks_msec()
		_msg.text = Loc.t("한 번 더 누르면 이 직업의 노드를 모두 내려놓습니다 (포인트는 모두 돌려받음)")
		_msg.label_settings.font_color = BAD
		_refresh()
		return
	_reset_ms = 0
	if Save.cls(c).nodes.is_empty():
		_msg.text = Loc.t("내려놓을 노드가 없습니다")
		_msg.label_settings.font_color = MUTE
	else:
		Save.reset_tree(c)
		Sfx.play("select")
		_msg.text = Loc.t("포인트를 모두 돌려받았습니다")
		_msg.label_settings.font_color = GD
	_refresh()


## 화살표: 나무는 갈래(좌우)·단계(위아래), 성소는 4열 카드
func _move(dx: int, dy: int) -> void:
	if _cls() != "":
		var p := Vector2i(clampi(_cur.x + dx, 0, Meta.TREES[_cls()].size() - 1), clampi(_cur.y + dy, 0, 4))
		if p != _cur:
			Sfx.play("select", -8.0)
			_select(p)
	else:
		var n := Meta.SANCT.size()
		var i := _alt_cur + dx + dy * ST.Altars.COLS
		if dy != 0 and (i < 0 or i >= n):
			return
		i = clampi(i, 0, n - 1)
		if i != _alt_cur:
			Sfx.play("select", -8.0)
			_select_altar(i)


func _cycle(d: int) -> void:
	_on_tab(posmod(_tab + d, _tabs.size()))


func _unhandled_input(ev: InputEvent) -> void:
	if not is_open():
		return
	# 스킬 트리가 떠 있으면 직업 바꾸기(Q/E)·가방(B)만 받는다
	if _skill_ui != null and _skill_ui.is_open():
		if not (ev is InputEventKey and (ev as InputEventKey).physical_keycode in [KEY_Q, KEY_E, KEY_B]):
			return
	var done := true
	if ev is InputEventKey:
		var k := ev as InputEventKey
		if not k.pressed:
			return
		match k.physical_keycode:
			KEY_ESCAPE:
				close_ui()
			KEY_TAB:
				_cycle(-1 if k.shift_pressed else 1)
			KEY_Q:
				_cycle(-1)
			KEY_E:
				_cycle(1)
			KEY_LEFT:
				_move(-1, 0)
			KEY_RIGHT:
				_move(1, 0)
			KEY_UP:
				_move(0, -1)
			KEY_DOWN:
				_move(0, 1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if not k.echo:
					_act()
			KEY_X, KEY_DELETE, KEY_BACKSPACE:
				if not k.echo:
					_unlearn()
			KEY_R:
				if not k.echo:
					_on_reset()
			KEY_B:
				if not k.echo and allow_bag:
					want_bag.emit()
			_:
				done = false
	elif ev is InputEventJoypadButton:
		var jb := ev as InputEventJoypadButton
		if not jb.pressed:
			return
		match jb.button_index:
			JOY_BUTTON_B, JOY_BUTTON_START:
				close_ui()
			JOY_BUTTON_LEFT_SHOULDER:
				_cycle(-1)
			JOY_BUTTON_RIGHT_SHOULDER:
				_cycle(1)
			JOY_BUTTON_DPAD_LEFT:
				_move(-1, 0)
			JOY_BUTTON_DPAD_RIGHT:
				_move(1, 0)
			JOY_BUTTON_DPAD_UP:
				_move(0, -1)
			JOY_BUTTON_DPAD_DOWN:
				_move(0, 1)
			JOY_BUTTON_A:
				_act()
			JOY_BUTTON_X:
				_unlearn()
			JOY_BUTTON_Y:
				_on_reset()
			_:
				done = false
	elif ev is InputEventJoypadMotion:
		# 왼쪽 막대: ui_* 동작으로 한 칸씩
		if ev.is_action_pressed("ui_left"):
			_move(-1, 0)
		elif ev.is_action_pressed("ui_right"):
			_move(1, 0)
		elif ev.is_action_pressed("ui_up"):
			_move(0, -1)
		elif ev.is_action_pressed("ui_down"):
			_move(0, 1)
		else:
			done = false
	else:
		done = false
	if done:
		get_viewport().set_input_as_handled()
