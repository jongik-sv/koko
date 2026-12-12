class_name ShopUi
extends CanvasLayer
## 스테이지 사이 '정비' 화면: 왼쪽 정비(물약·능력치·파티 준비), 가운데 자세히 보기, 오른쪽 캐릭터 장착 칸 + 가방.
## 2026-12-10 사용자: "판 안의 상점은 필요 없다" → 상인 물건·다시 뽑기·팔기·물약 사기를 뺐다 (장비는 메뉴 상점에서 해골 금화로).
##   체력 물약은 스테이지를 깰 때마다 +1 (최대까지). 상인 칸(_vendor)은 조작 틀(Ctl)이 쓰므로 숨겨서 둔다
## 화면은 받은 state 를 그리고 신호만 보낸다. 게임 상태(금화·장비)는 절대 직접 바꾸지 않는다 (협동은 방장이 판정).
## 조작: 누르면 고르고 자세히 보기, 고른 것을 한 번 더 누르거나 오른쪽 누르기·버튼 = 입기·벗기. 끌어 놓기도 된다.
##   가방 장비를 고른 채 초록 칸(장착 칸)을 누르면 그 칸에 입는다 (반지 1·2 고르기).
##   키보드: E 입기·벗기, 화살표 고르기, K 스킬트리, I 큰 가방, Enter·Space 다음 스테이지, Esc 메뉴로(두 번).
## 가방 내용은 내 컴퓨터의 Save 에서 읽는다 (협동 참가자도 같은 길: 방장 상태가 오면 게임이 Save 에 먼저 맞춘다).
##
## state 키:
##   stage:int (방금 깬 스테이지)  next_stage:int
##   equip:{칸: 아이템}  (없는 칸은 키가 없거나 {})  stats_text:String (비어 있으면 숨김)
##   party:Array[{name, class_name, ready}] (1인은 빈 배열)  my_ready:bool  msg:String
##   potions:int (들고 있는 체력 물약)  potion_max:int (potions 가 없으면 물약 칸을 숨긴다)

signal open_tree()
signal bag_pressed() # 큰 가방 열기 (ArmoryUi.open_run 은 연결하는 쪽이 띄운다). 가방이 이 화면에도 보이므로 I 키로만
signal ready_pressed()
signal leave_pressed() # 메뉴로 나가기 (두 번 눌러 확인)
signal wear(item: Dictionary) # 가방의 이 장비를 입혀 달라 (item._to = 칸 이름, 비면 알아서)
signal unwear(slot: String) # 이 칸을 벗겨 달라

const IG := preload("res://scripts/ui/item_grid.gd")
const CY := Color(0.25, 0.89, 1.0)
const GD := Color(1.0, 0.79, 0.29)
const MG := Color(1.0, 0.31, 0.72)
const MUTE := Color(0.7, 0.68, 0.8)
const BAD := Color(1.0, 0.45, 0.45)
const OK := Color(0.45, 1.0, 0.55)
const POTION_COL := Color(0.4, 1.0, 0.55)
const POTION_ICON := "res://assets/sprites/items/potion.png"
## 화면 틀 (기준 해상도 640x360 가운데)
const FW := 624.0
const FH := 360.0
const COL_L := 170.0
const COL_M := 190.0
const TOP := 31.0
const BODY_H := 268.0
## 화면이 열린 직후 이 시간(ms) 동안은 Enter·Space 를 무시한다 (판 중에 누르던 손이 바로 넘기지 않게)
const READY_GUARD_MS := 400

## false 면 키 입력을 받지 않는다 (위에 스킬트리 같은 창을 띄울 때 연결하는 쪽이 끈다)
var input_enabled := true

var _root: Control
var _frame: Control
var _open := false
var _state := {}
var _open_ms := 0
var _title: Label
var _next: Label
var _gold: Label
var _vendor: IG.Vendor
var _inv: IG.Inv
var _info: IG.Info
var _ctl: IG.Ctl
var _side: VBoxContainer
var _msg: Label
var _local_msg := ""
var _local_msg_until := 0
var _reroll_btn: Button
var _tree_btn: Button
var _ready_btn: Button
var _leave_btn: Button
var _leave_armed_ms := 0 # 나가기를 한 번 누른 시각 (3초 안에 한 번 더 누르면 나간다)
var _potion_btn: Button # 상인 6번째 칸: 체력 물약
var _potion_count: Label
var _potion_price: Label


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


# ---------------------------------------------------------------- 공개 함수

func open(state: Dictionary) -> void:
	_build()
	_open = true
	_open_ms = Time.get_ticks_msec()
	_local_msg = ""
	_ctl.clear()
	_root.show()
	update_state(state)


func update_state(state: Dictionary) -> void:
	_build()
	_state = state
	_refresh()


func close() -> void:
	_open = false
	if _root != null:
		_root.hide()


func is_open() -> bool:
	return _open


# ---------------------------------------------------------------- 만들기 (한 번)

func _build() -> void:
	if _root != null:
		return
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.015, 0.03, 0.9)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_frame = Control.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.set_anchors_preset(Control.PRESET_CENTER)
	_frame.offset_left = -FW * 0.5
	_frame.offset_right = FW * 0.5
	_frame.offset_top = -FH * 0.5
	_frame.offset_bottom = FH * 0.5
	_root.add_child(_frame)

	# 위 줄: 나가기 · 제목 · 금화
	_leave_btn = IG.U.button(_frame, Loc.t("← 메뉴로 [Esc]"), MUTE, _on_leave, 9)
	IG.U.place(_leave_btn, Vector2(0, 4), Vector2(104, 20))
	_title = IG.U.label(_frame, 14, GD, 4)
	_title.label_settings.outline_color = Color(0.4, 0.05, 0.05)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	IG.U.place(_title, Vector2(112, 0), Vector2(400, 18))
	_next = IG.U.label(_frame, 8, MUTE)
	_next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	IG.U.place(_next, Vector2(112, 18), Vector2(400, 11))
	_gold = IG.U.label(_frame, 13, GD, 3)
	_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	IG.U.place(_gold, Vector2(FW - 170, 5), Vector2(166, 18))

	# 왼쪽: 상인
	var lp := IG.U.panel(_frame, Vector2(0, TOP), Vector2(COL_L, BODY_H))
	var vh := IG.U.label(lp, 10, GD)
	vh.text = Loc.t("정비")
	IG.U.place(vh, Vector2(8, 4), Vector2(60, 13))
	_vendor = IG.Vendor.new() # 상인은 없다: 조작 틀이 쓰므로 빈 채로 숨겨 둔다
	_vendor.visible = false
	IG.U.place(_vendor, Vector2(10, 21), Vector2(150, 112))
	lp.add_child(_vendor)
	# 체력 물약: 가진 수 (스테이지를 깨면 +1). 누르면 설명
	var vc := Vector2(10, 22)
	_potion_btn = IG.U.button(lp, "", POTION_COL, _show_potion_info, 8)
	IG.U.place(_potion_btn, vc, Vector2(IG.Vendor.CELL, IG.Vendor.CELL))
	_potion_btn.mouse_entered.connect(_show_potion_info)
	var pic := TextureRect.new()
	if ResourceLoader.exists(POTION_ICON):
		pic.texture = load(POTION_ICON)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	IG.U.place(pic, Vector2(6, 5), Vector2(28, 28))
	_potion_btn.add_child(pic)
	var pk := IG.U.label(_potion_btn, 8, GD, 2)
	pk.text = "H"
	IG.U.place(pk, Vector2(3, 1), Vector2(10, 10))
	_potion_count = IG.U.label(_potion_btn, 8, Color(0.9, 1.0, 0.92), 2)
	_potion_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	IG.U.place(_potion_count, Vector2(2, 28), Vector2(35, 10))
	_potion_price = IG.U.label(lp, 8, Color(0.86, 0.84, 0.92), 2)
	_potion_price.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	IG.U.place(_potion_price, Vector2(10 + IG.Vendor.CELL + 6, 22), Vector2(COL_L - IG.Vendor.CELL - 24, IG.Vendor.CELL))
	var sep := ColorRect.new()
	sep.color = IG.FRAME.darkened(0.2)
	IG.U.place(sep, Vector2(8, 22 + IG.Vendor.CELL + 6), Vector2(COL_L - 16, 1))
	lp.add_child(sep)
	_side = VBoxContainer.new()
	_side.add_theme_constant_override("separation", 0)
	_side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_side.clip_contents = true
	IG.U.place(_side, Vector2(8, 22 + IG.Vendor.CELL + 10), Vector2(COL_L - 16, BODY_H - IG.Vendor.CELL - 36))
	lp.add_child(_side)

	# 가운데: 자세히 보기 / 오른쪽: 장착 + 가방
	_info = IG.Info.new()
	_info.position = Vector2(COL_L + 6, TOP)
	_frame.add_child(_info)
	_info.build(Vector2(COL_M, BODY_H))
	_inv = IG.Inv.new()
	_inv.position = Vector2(COL_L + COL_M + 12, TOP)
	_frame.add_child(_inv)

	_ctl = IG.Ctl.new()
	_ctl.item_at = _item_at
	_ctl.opts_for = _opts_for
	_ctl.empty_info = _empty_info
	_ctl.act = _primary
	_ctl.act2 = _secondary
	_ctl.drop_ok = _drop_ok
	_ctl.drop_do = _drop_do
	_ctl.sfx = _sfx
	_ctl.enabled = func() -> bool: return _open and input_enabled
	_ctl.bind(_inv, _vendor, _info)

	_msg = IG.U.label(_frame, 9, GD)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg.clip_text = true
	_msg.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	IG.U.place(_msg, Vector2(0, TOP + BODY_H + 3), Vector2(FW, 13))

	# 아래 버튼 (세 칸 줄에 맞춘다. 터치용 28px)
	var by := TOP + BODY_H + 19
	_reroll_btn = IG.U.button(_frame, Loc.t("큰 가방 [I]"), CY, _on_bag, 10) # 예전 '다시 뽑기' 자리
	IG.U.place(_reroll_btn, Vector2(0, by), Vector2(COL_L, 28))
	_tree_btn = IG.U.button(_frame, Loc.t("스킬 트리 [K]"), MG, _on_tree, 10)
	IG.U.place(_tree_btn, Vector2(COL_L + 6, by), Vector2(COL_M, 28))
	_ready_btn = IG.U.button(_frame, "", GD, _on_ready, 12)
	IG.U.place(_ready_btn, Vector2(COL_L + COL_M + 12, by), Vector2(FW - COL_L - COL_M - 12, 28))
	var hint := IG.U.label(_frame, 8, MUTE.darkened(0.25))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.text = Loc.t("누르기: 보기 · 한 번 더·오른쪽 누르기: 입기/벗기 · 끌어 놓기 · 가방 장비를 고르고 초록 칸 누르기: 그 칸에 입기")
	IG.U.place(hint, Vector2(0, by + 30), Vector2(FW, 11))
	_root.hide()


# ---------------------------------------------------------------- 자료

func _equip() -> Dictionary:
	var e: Variant = _state.get("equip", {})
	return e if e is Dictionary else {}


## 가방에 보일 것: 저장된 가방에서 지금 입은 것을 뺀 것
func _bag_list() -> Array:
	var worn := {}
	for slot: String in Equipment.SLOTS:
		var it: Variant = _equip().get(slot)
		if it is Dictionary and not (it as Dictionary).is_empty():
			worn[str(it.get("id", ""))] = true
	var out: Array = []
	for it: Variant in Save.bag_items():
		if it is Dictionary and not worn.has(str(it.get("id", ""))):
			out.append(it)
	return out


func _worn_count() -> int:
	var n := 0
	for slot: String in Equipment.SLOTS:
		var it: Variant = _equip().get(slot)
		if it is Dictionary and not (it as Dictionary).is_empty():
			n += 1
	return n


func _item_at(src: String, key: String) -> Dictionary:
	match src:
		"slot":
			var it: Variant = _equip().get(key)
			if it is Dictionary:
				return it
		"bag":
			for it: Variant in _bag_list():
				if str(it.get("id", "")) == key:
					return it
	return {}


# ---------------------------------------------------------------- 다시 그리기

func _refresh() -> void:
	if _root == null:
		return
	var equip := _equip()
	_title.text = (Loc.f("스테이지 %d 시작 전 — 정비", int(_state.get("next_stage", 1)))) if bool(_state.get("pre", false)) else (Loc.f("스테이지 %d 클리어 — 정비", int(_state.get("stage", 0))))
	_next.text = Loc.f("다음: 스테이지 %d", int(_state.get("next_stage", int(_state.get("stage", 0)) + 1)))
	# 난이도 (2026-12-12 사용자: "시작 전 정비 화면에 보통, 어려움 등의 난이도가 안나온다")
	var dd: Dictionary = Game.DIFFS[clampi(Game.difficulty, 0, Game.DIFFS.size() - 1)]
	_title.text += "  ·  " + Loc.t(str(dd.name))
	_gold.text = "" # 판 금화는 쓸 곳이 없다 (판이 끝나면 해골 금화 보상에 들어간다)

	_vendor.set_offers([], func(_it: Dictionary) -> Array: return ["", MUTE], func(_it: Dictionary) -> bool: return false)
	var bag := _bag_list()
	var cap := Equipment.BAG_MAX
	var cells := Save.layout(bag, Save.cur(), cap)
	_inv.set_data(equip, cells, cells.size())
	_inv.refresh_char()
	_inv.head.text = Loc.f("가방 %d / %d칸   (입은 것 빼고)", [bag.size(), cap])
	_inv.head.label_settings.font_color = BAD if bag.size() >= cap else IG.MUTE
	_ctl.refresh()
	_fill_side()
	_refresh_potion()

	# 버튼
	var my_ready := bool(_state.get("my_ready", false))
	_ready_btn.text = Loc.t("기다리는 중… (다시 누르면 취소)") if my_ready else Loc.f("다음 스테이지 %d [Enter]", int(_state.get("next_stage", int(_state.get("stage", 0)) + 1)))
	IG.U.set_btn_color(_ready_btn, OK if my_ready else GD)

	# 알림 (화면이 바로 띄운 알림이 잠시 우선)
	var m := str(_state.get("msg", ""))
	if Time.get_ticks_msec() < _local_msg_until and m == "":
		m = _local_msg
	_set_msg(m)


## 체력 물약 칸: 가진 수 n/최대 (스테이지를 깨면 +1)
func _refresh_potion() -> void:
	var has := _state.has("potions")
	_potion_btn.visible = has
	_potion_price.visible = has
	if not has:
		return
	var n := int(_state.get("potions", 0))
	var mx := int(_state.get("potion_max", 3))
	_potion_count.text = "%d/%d" % [n, mx]
	_potion_price.text = Loc.f("체력 물약 %d/%d\n스테이지를 깨면 +1", [n, mx])


## 가운데 자세히 보기에 물약 설명
func _show_potion_info() -> void:
	if not _open or not _state.has("potions"):
		return
	var n := int(_state.get("potions", 0))
	var mx := int(_state.get("potion_max", 3))
	_info.show_text(Loc.t("체력 물약"), POTION_COL, [
		[Loc.t("전투 중에 마시면 최대 체력의 40% 회복"), Color(0.86, 0.84, 0.92), 9],
		[Loc.t("H 키 · 화면의 물약 버튼 (재사용 1초)"), MUTE, 8],
		[Loc.f("스테이지를 깰 때마다 하나 (%d개까지). 판이 끝나면 사라짐", mx), MUTE, 8],
		[],
		[Loc.f("가진 수 %d/%d", [n, mx]), GD if n < mx else MUTE, 9],
	])


## 상인 칸 아래: 내 능력치 한 줄 + 파티 준비 목록
func _fill_side() -> void:
	for c in _side.get_children():
		_side.remove_child(c)
		c.queue_free()
	var w := _side.size.x - 2
	var stats := str(_state.get("stats_text", "")).get_slice("\n", 0)
	if stats != "":
		var h := IG.U.label(_side, 8, IG.GD.darkened(0.15))
		h.text = Loc.t("내 능력치")
		for ln: String in IG.U.pack(Array(stats.split("  ")), 8, w):
			var l := IG.U.label(_side, 8, Color(0.86, 0.84, 0.92))
			l.text = ln
	var party: Array = _state.get("party", []) if _state.get("party", []) is Array else []
	if not party.is_empty():
		var g := Control.new()
		g.custom_minimum_size = Vector2(1, 5)
		_side.add_child(g)
		var ready_n := 0
		for p: Variant in party:
			if p is Dictionary and bool(p.get("ready", false)):
				ready_n += 1
		var hd := IG.U.label(_side, 8, CY)
		hd.text = Loc.f("파티 준비 %d / %d", [ready_n, party.size()])
		for p: Variant in party:
			if not p is Dictionary:
				continue
			var rdy := bool(p.get("ready", false))
			var l := IG.U.label(_side, 8, OK if rdy else MUTE)
			var cls := str(p.get("class_name", ""))
			l.text = "%s%s · %s" % [str(p.get("name", "?")), (" " + cls) if cls != "" else "", Loc.t("준비") if rdy else Loc.t("정비 중")]
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			l.custom_minimum_size = Vector2(w, 11)


## 알림이 없으면 안내 한 줄을 흐리게 보인다
func _set_msg(m: String) -> void:
	if m == "":
		_msg.text = Loc.t("가방 장비로 갈아입기 · 장비는 메뉴 상점에서 해골 금화로 삽니다")
		_msg.label_settings.font_color = MUTE.darkened(0.1)
	else:
		_msg.text = m
		_msg.label_settings.font_color = GD


# ---------------------------------------------------------------- 자세히 보기 내용

func _opts_for(src: String, key: String, item: Dictionary) -> Dictionary:
	var equip := _equip()
	var o := {}
	match src:
		"slot":
			o.state = Loc.f("입고 있음 · %s", Equipment.slot_name(key))
			o.primary = Loc.t("벗기 [E]")
			o.primary_col = MUTE
		"bag":
			var to := Equipment.target_slot(equip, item)
			o.state = Loc.t("가방에 있음")
			o.state_col = MUTE
			o.note = Loc.t("팔기는 메뉴의 장비 가방에서")
			o.note_col = MUTE.darkened(0.2)
			o.compare = _compare(item)
			o.primary = Loc.f("입기 [E] → %s", Equipment.slot_name(to))
			o.primary_col = CY
	return o


## 비교: 이 아이템이 들어갈 칸에 지금 입은 것 (반지는 둘 다)
func _compare(item: Dictionary) -> Array:
	var out: Array = []
	var slots := Equipment.slots_for(item)
	for s: String in slots:
		var cur: Variant = _equip().get(s)
		out.append({"label": Loc.t("입은 것") if slots.size() == 1 else Equipment.slot_name(s), "item": cur if cur is Dictionary else {}})
	return out


func _empty_info(src: String, key: String) -> void:
	if src == "slot" and key in Equipment.SLOTS:
		var kind := Equipment.slot_name(Equipment.kind_of(key))
		_info.show_text(Loc.f("%s 칸 · 비어 있음", Equipment.slot_name(key)), MUTE, [
			[Loc.f("가방에서 %s를 고른 뒤 이 칸을 누르거나 끌어다 놓으면 입습니다.", kind), MUTE, 8]])
		return
	var rows: Array = []
	var md := Equipment.mods_of(_equip())
	for r: Array in IG.U.mod_rows(md):
		rows.append([str(r[0]), IG.GOOD_MOD if bool(r[1]) else IG.BAD_MOD, 9])
	if rows.is_empty():
		rows.append([Loc.t("입은 장비가 없습니다"), MUTE, 9])
	rows.append([])
	rows.append([Loc.t("장비를 누르면 여기에 자세히 보입니다. 마우스를 올려도 보입니다."), MUTE.darkened(0.15), 8])
	_info.show_text(Loc.t("장비 효과 합계"), GD, rows)


# ---------------------------------------------------------------- 동작

func _primary(src: String, key: String) -> void:
	if not _open:
		return
	var it := _item_at(src, key)
	if it.is_empty():
		return
	match src:
		"slot":
			_sfx()
			unwear.emit(key)
		"bag":
			_sfx()
			var d := it.duplicate(true)
			d["_to"] = ""
			wear.emit(d)


func _secondary(_src: String, _key: String) -> void:
	pass


func _drop_ok(fs: String, fk: String, ts: String, tk: String) -> bool:
	var it := _item_at(fs, fk)
	if it.is_empty():
		return false
	match fs:
		"bag":
			# 가방 안에서 칸 옮기기 (2026-12-12, 사용자: "가방안에서 아이템을 여러칸에 이동해서 담을 수 있게")
			return (ts == "slot" and Equipment.fits(it, tk)) or (ts == "bag" and tk != fk)
		"slot":
			return (ts == "bag" and _item_at("bag", tk).is_empty()) or (ts == "slot" and tk != fk and Equipment.fits(it, tk))
	return false


## 가방 칸 key -> 칸 번호 (빈 칸 "#n", 장비가 있으면 그 장비 자리)
static func cell_pos(key: String) -> int:
	return int(key.substr(1)) if key.begins_with("#") else Save.pos_of(key)


func _drop_do(fs: String, fk: String, ts: String, tk: String) -> void:
	var it := _item_at(fs, fk)
	if fs == "bag" and ts == "bag":
		Save.move(str(it.get("id", "")), Save.cur(), cell_pos(tk))
		_sfx()
		_refresh()
		return
	match fs:
		"bag", "slot":
			if ts == "slot":
				_sfx()
				var d := it.duplicate(true)
				d["_to"] = tk
				wear.emit(d)
			else:
				_sfx()
				unwear.emit(fk)


## 메뉴로 나가기: 실수 방지로 3초 안에 두 번 눌러야 나간다
func _on_leave() -> void:
	if not _open:
		return
	_sfx()
	var now := Time.get_ticks_msec()
	if now - _leave_armed_ms <= 3000:
		_leave_armed_ms = 0
		leave_pressed.emit()
		return
	_leave_armed_ms = now
	_leave_btn.text = Loc.t("한 번 더 누르면 나감")
	_flash(Loc.t("판을 끝내고 메뉴로 갑니다. 지금까지 받은 보상은 남습니다"))
	get_tree().create_timer(3.0).timeout.connect(func() -> void:
		if is_instance_valid(_leave_btn) and Time.get_ticks_msec() - _leave_armed_ms >= 2900:
			_leave_btn.text = Loc.t("← 메뉴로 [Esc]"))


func _on_tree() -> void:
	if not _open:
		return
	_sfx()
	open_tree.emit()


func _on_bag() -> void:
	if not _open:
		return
	_sfx()
	bag_pressed.emit()


func _on_ready() -> void:
	if not _open:
		return
	_sfx()
	ready_pressed.emit()


## 효과음 (Sfx 자동 로드가 없을 때도 돌아가게 노드로 찾는다)
func _sfx() -> void:
	var s := get_node_or_null("/root/Sfx")
	if s != null and s.has_method("play"):
		s.call("play", "select")


## 화면에서 바로 띄우는 짧은 알림 (상태를 바꾸지 않는다)
func _flash(t: String) -> void:
	_local_msg = t
	_local_msg_until = Time.get_ticks_msec() + 2000
	if _msg != null:
		_set_msg(t)


func _input(ev: InputEvent) -> void:
	if not _open or not input_enabled or _root == null or not _root.visible:
		return
	var used := false
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var k: int = ev.physical_keycode
		if k == KEY_T or k == KEY_K:
			_on_tree()
			used = true
		elif k == KEY_I:
			_on_bag()
			used = true
		elif k == KEY_E:
			if not _item_at(_ctl.sel_src, _ctl.sel_key).is_empty():
				_primary(_ctl.sel_src, _ctl.sel_key)
			used = true
		elif k in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			_ctl.nav(int(k == KEY_RIGHT) - int(k == KEY_LEFT), int(k == KEY_DOWN) - int(k == KEY_UP))
			used = true
		elif k == KEY_ESCAPE:
			_on_leave()
			used = true
		elif k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE:
			if Time.get_ticks_msec() - _open_ms >= READY_GUARD_MS:
				_on_ready()
			used = true
	elif ev is InputEventJoypadButton and ev.is_action_pressed("confirm"):
		if Time.get_ticks_msec() - _open_ms >= READY_GUARD_MS:
			_on_ready()
		used = true
	if used:
		var vp := get_viewport()
		if vp != null:
			vp.set_input_as_handled()


# ---------------------------------------------------------------- 아이콘 (다른 화면에서도 쓴다)

## 아이템 아이콘. 그림 파일이 없으면 종류 모양(검·갑옷·목걸이·반지)을 등급 색으로 그린다
static func make_icon(item: Dictionary, sz: float) -> Control:
	return IG.U.make_icon(item, sz)
