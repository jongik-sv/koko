class_name ArmoryUi
extends CanvasLayer
## 장비 화면 (디아블로식): 오른쪽에 캐릭터 장착 칸(인형) + 가방 칸, 가운데 자세히 보기, 왼쪽은 탭에 따라 다르다.
##   메뉴 모드 (open_menu): '가방' 탭(왼쪽 = 장비 효과 합계) + '상점' 탭(왼쪽 = 해골 금화 상인). Save 를 바로 바꾼다.
##   판 모드 (open_run): 정비 화면 위에 뜨는 가방. 판 장비는 방장이 판정하므로 화면은 신호(wear, unwear)만 보낸다.
## 조작: 누르면 고르고 자세히 보기, 고른 것을 한 번 더 누르거나 오른쪽 누르기·버튼 = 장착·벗기·사기. 끌어 놓기도 된다.
##   가방 장비를 고른 채 초록 칸(장착 칸)을 누르면 그 칸에 입는다 (반지 1·2 고르기). 입은 장비를 고른 채 빈 가방 칸을 누르면 벗는다.
##   키보드는 Esc 닫기, Tab 탭 바꾸기, 1-6 사기, R 다시 뽑기, E 장착·벗기, X 팔기, 화살표 고르기 (판 모드는 I 로도 닫는다).

signal closed
signal wear(item: Dictionary) # 판 모드: 가방의 이 장비를 입혀 달라 (item._to = 칸 이름, 비면 알아서)
signal unwear(slot: String) # 판 모드: 이 칸을 벗겨 달라

const IG := preload("res://scripts/ui/item_grid.gd")
const CY := Color(0.25, 0.89, 1.0)
const GD := Color(1.0, 0.79, 0.29)
const MG := Color(1.0, 0.31, 0.72)
const MUTE := Color(0.7, 0.68, 0.8)
const BAD := Color(1.0, 0.45, 0.45)
const OK := Color(0.45, 1.0, 0.55)
const FW := 624.0
const FH := 360.0
const COL_L := 170.0
const COL_M := 190.0
const TOP := 31.0
## 2026-12-12 다시 뽑기를 상인 칸 안으로 옮기고 세 칸을 아래까지 늘림 (사용자 요청). 아래는 알림 줄·안내 줄만
const BODY_H := 297.0
const MSG_Y := TOP + BODY_H + 2
const NOTE_Y := MSG_Y + 14
## 장착한 장비를 팔 때 두 번째 누름을 기다리는 시간(ms)
const SELL_CONFIRM_MS := 3000

var _root: Control
var _bg: ColorRect
var _frame: Control
var _open := false
var _run := false
var _run_equip := {}
var _tab := 0 # 0 = 가방, 1 = 상점, 2 = 우편함 (가방이 가득 찼을 때 받은 보스 전리품), 3 = 창고 (모든 직업이 같이 씀)
const TABS := 4
const MAIL_VIEW := 9 # 우편함 칸 (3×3)
var _vendor_head: Label
var _vendor_sep: ColorRect
var _title: Label
var _coins: Label
var _tabs: Array[Button] = []
var _left_bag: Control # 왼쪽 (가방 탭): 장비 효과 합계
var _left_shop: Control # 왼쪽 (상점 탭): 상인
var _left_stash: Control # 왼쪽 (창고 탭)
var _stash: IG.Grid
var _cls_btns: Array[Button] = [] # 직업 바꾸기 ◀ ▶ (메뉴 모드)
var _sum: VBoxContainer
var _vendor: IG.Vendor
var _shop_info: Label
var _inv: IG.Inv
var _info: IG.Info
var _ctl: IG.Ctl
var _reroll_btn: Button
var _msg: Label
var _note: Label
var _sell_armed_id := ""
var _sell_armed_ms := 0
## 한꺼번에 팔기 (2026-12-08): 버튼 둘 = [일반·희귀, 영웅까지]. 첫 누름은 개수·값을 보여 주고 3초 안에 한 번 더 누르면 판다
const BULK_TIER := [1, 2]
var _bulk_btns: Array[Button] = []
var _bulk_armed := -1
var _bulk_ms := 0
var _sellbox: SellBox


## 판매대: 가방·장착 장비를 끌어다 놓으면 판다 (메뉴 상점 탭)
class SellBox extends Control:
	var ok_fn: Callable # (src, key) -> bool
	var do_fn: Callable # (src, key) -> void
	var _hot := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		var ok := data is Dictionary and (data as Dictionary).has("ig_src") and ok_fn.is_valid() and bool(ok_fn.call(str(data.ig_src), str(data.ig_key)))
		if ok != _hot:
			_hot = ok
			queue_redraw()
		return ok

	func _drop_data(_at: Vector2, data: Variant) -> void:
		_hot = false
		queue_redraw()
		do_fn.call(str(data.ig_src), str(data.ig_key))

	func _notification(what: int) -> void:
		if what == NOTIFICATION_DRAG_END or what == NOTIFICATION_MOUSE_EXIT:
			if _hot:
				_hot = false
				queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.35, 0.22, 0.05, 0.35 if _hot else 0.15))
		var c := Color(1.0, 0.79, 0.29, 0.95 if _hot else 0.45)
		# 점선 테두리
		var step := 6.0
		var x := 0.0
		while x < size.x:
			draw_line(Vector2(x, 0.5), Vector2(minf(x + 3.0, size.x), 0.5), c, 1.0)
			draw_line(Vector2(x, size.y - 0.5), Vector2(minf(x + 3.0, size.x), size.y - 0.5), c, 1.0)
			x += step
		var y := 0.0
		while y < size.y:
			draw_line(Vector2(0.5, y), Vector2(0.5, minf(y + 3.0, size.y)), c, 1.0)
			draw_line(Vector2(size.x - 0.5, y), Vector2(size.x - 0.5, minf(y + 3.0, size.y)), c, 1.0)
			y += step
		var f := IG.U.font()
		var t := Loc.t("여기로 끌어 놓으면 팔기")
		draw_string_outline(f, Vector2(0, size.y * 0.5 + 4), Loc.t(t), HORIZONTAL_ALIGNMENT_CENTER, size.x, 9, 2, Color(0.03, 0.02, 0.05))
		draw_string(f, Vector2(0, size.y * 0.5 + 4), Loc.t(t), HORIZONTAL_ALIGNMENT_CENTER, size.x, 9, c)


func _ready() -> void:
	layer = 42
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


# ---------------------------------------------------------------- 공개 함수

## 메뉴의 '상점 · 가방'. tab 0 = 가방, 1 = 상점
func open_menu(tab := 0) -> void:
	_build()
	_run = false
	_run_equip = {}
	Save.stock() # 비어 있으면 새로 뽑아 둔다
	Save.ensure_kit(Save.cur())
	_show_open()
	_set_tab(clampi(tab, 0, TABS - 1))
	_msg.text = Save.take_kit_msg()


## 판 안 정비 화면의 가방. equip = 이번 판의 지금 장착 (칸 -> 아이템, 방장 기준)
func open_run(equip: Dictionary) -> void:
	_build()
	_run = true
	_run_equip = equip.duplicate(true) if equip != null else {}
	_show_open()
	_set_tab(0)


## 판 모드: 방장 답을 받은 뒤 지금 장착으로 다시 그린다
func update_run(equip: Dictionary) -> void:
	_run_equip = equip.duplicate(true) if equip != null else {}
	if _open and _run:
		_redraw()


func close_ui() -> void:
	if not _open:
		return
	_open = false
	if _root != null:
		_root.hide()
	closed.emit()


func is_open() -> bool:
	return _open


func _show_open() -> void:
	_open = true
	_sell_armed_id = ""
	_msg.text = ""
	_ctl.clear()
	_root.show()


# ---------------------------------------------------------------- 만들기 (한 번)

func _build() -> void:
	if _root != null:
		return
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	_bg = ColorRect.new()
	_bg.color = Color(0.03, 0.025, 0.04, 1.0)
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_bg)
	_frame = Control.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.set_anchors_preset(Control.PRESET_CENTER)
	_frame.offset_left = -FW * 0.5
	_frame.offset_right = FW * 0.5
	_frame.offset_top = -FH * 0.5
	_frame.offset_bottom = FH * 0.5
	_root.add_child(_frame)

	# 위 줄: 닫기 · 제목(판 모드) 또는 탭(메뉴) · 해골 금화
	var close := IG.U.button(_frame, Loc.t("← 닫기 [Esc]"), MUTE, close_ui, 9)
	IG.U.place(close, Vector2(0, 4), Vector2(96, 20))
	_title = IG.U.label(_frame, 14, GD, 4)
	_title.label_settings.outline_color = Color(0.4, 0.05, 0.05)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	IG.U.place(_title, Vector2(162, 3), Vector2(300, 20))
	for i in TABS:
		var b := IG.U.button(_frame, "", [CY, GD, MG, OK][i], _on_tab.bind(i), 9)
		IG.U.place(b, Vector2(112 + i * 86, 4), Vector2(82, 21))
		_tabs.append(b)
	_coins = IG.U.label(_frame, 12, GD, 3)
	_coins.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	IG.U.place(_coins, Vector2(FW - 160, 6), Vector2(158, 16))

	# 왼쪽 (가방 탭): 장비 효과 합계
	_left_bag = IG.U.panel(_frame, Vector2(0, TOP), Vector2(COL_L, BODY_H))
	var sh := IG.U.label(_left_bag, 10, GD)
	sh.text = Loc.t("장비 효과 합계")
	IG.U.place(sh, Vector2(8, 4), Vector2(COL_L - 16, 13))
	# 자동 장착 (2026-12-12, 사용자: "아이템 자동 장착하면 알아서 가장 좋은 아이템을 입도록 하는 기능을 넣어줘")
	var ab := IG.U.button(_left_bag, Loc.t("자동 장착 [Q]"), CY, _on_auto, 8)
	ab.tooltip_text = Loc.t("전투력이 가장 높아지게 가방의 장비를 골라 입습니다")
	IG.U.place(ab, Vector2(COL_L - 76, 3), Vector2(70, 15))
	_sum = VBoxContainer.new()
	_sum.add_theme_constant_override("separation", 0)
	_sum.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sum.clip_contents = true
	IG.U.place(_sum, Vector2(8, 22), Vector2(COL_L - 16, BODY_H - 28))
	_left_bag.add_child(_sum)

	# 왼쪽 (상점 탭): 상인
	_left_shop = IG.U.panel(_frame, Vector2(0, TOP), Vector2(COL_L, BODY_H))
	var vh := IG.U.label(_left_shop, 10, GD)
	vh.text = Loc.t("상인 (해골 금화)")
	IG.U.place(vh, Vector2(8, 4), Vector2(COL_L - 16, 13))
	_vendor_head = vh
	_vendor = IG.Vendor.new()
	IG.U.place(_vendor, Vector2(10, 21), Vector2(150, 112))
	_left_shop.add_child(_vendor)
	var sep := ColorRect.new()
	sep.color = IG.FRAME.darkened(0.2)
	_reroll_btn = IG.U.button(_left_shop, "", CY, _on_reroll, 9)
	IG.U.place(_reroll_btn, Vector2(8, 137), Vector2(COL_L - 16, 22))
	IG.U.place(sep, Vector2(8, 164), Vector2(COL_L - 16, 1))
	_left_shop.add_child(sep)
	_vendor_sep = sep
	_shop_info = IG.U.label(_left_shop, 8, MUTE)
	_shop_info.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	IG.U.place(_shop_info, Vector2(8, 168), Vector2(COL_L - 16, 34))
	# 판매대 + 한꺼번에 팔기
	_sellbox = SellBox.new()
	_sellbox.ok_fn = func(s: String, k: String) -> bool: return _drop_ok(s, k, "sell", "")
	_sellbox.do_fn = func(s: String, k: String) -> void: _drop_do(s, k, "sell", "")
	IG.U.place(_sellbox, Vector2(8, 204), Vector2(COL_L - 16, 28))
	_left_shop.add_child(_sellbox)
	for i in BULK_TIER.size():
		var bb := IG.U.button(_left_shop, "", GD, _on_bulk.bind(i), 8)
		IG.U.place(bb, Vector2(8, 238 + i * 27), Vector2(COL_L - 16, 24))
		_bulk_btns.append(bb)

	# 왼쪽 (창고 탭): 모든 직업이 같이 쓰는 칸 (2026-12-12, 사용자: "캐릭터별 장비 이동은 창고가 필요하겠다")
	_left_stash = IG.U.panel(_frame, Vector2(0, TOP), Vector2(COL_L, BODY_H))
	_stash = IG.Grid.new()
	_left_stash.add_child(_stash)
	_stash.position = Vector2(6, 4)
	_stash.fit(COL_L - 12, BODY_H - 8)

	# 가운데 / 오른쪽
	_info = IG.Info.new()
	_info.position = Vector2(COL_L + 6, TOP)
	_frame.add_child(_info)
	_info.build(Vector2(COL_M, BODY_H))
	_inv = IG.Inv.new()
	_inv.position = Vector2(COL_L + COL_M + 12, TOP)
	_frame.add_child(_inv)
	_inv.set_height(BODY_H)

	_ctl = IG.Ctl.new()
	_ctl.item_at = _item_at
	_ctl.opts_for = _opts_for
	_ctl.empty_info = _empty_info
	_ctl.act = _primary
	_ctl.act2 = _secondary
	_ctl.drop_ok = _drop_ok
	_ctl.drop_do = _drop_do
	_ctl.sfx = _sfx
	_ctl.quick = func(s: String, k: String) -> void:
		if s in ["bag", "slot"] and not _run:
			_sell(str(_item_at(s, k).get("id", "")))
	_ctl.enabled = func() -> bool: return _open
	_ctl.bind(_inv, _vendor, _info)
	_ctl.bind_grid(_stash)
	# 직업 바꾸기 (메뉴 모드): 가방·장착이 직업마다 따로라 여기서 바로 넘겨 본다
	for d in [-1, 1]:
		var cb := IG.U.button(_inv, "◀" if d < 0 else "▶", GD, _on_cls.bind(d), 9)
		cb.tooltip_text = Loc.t("다른 직업의 가방 보기 (판에 들고 갈 직업도 바뀝니다)")
		IG.U.place(cb, Vector2(IG.Inv.W - (60 if d < 0 else 32), 4), Vector2(26, 15))
		_cls_btns.append(cb)

	_msg = IG.U.label(_frame, 9, GD)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg.clip_text = true
	_msg.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	IG.U.place(_msg, Vector2(0, MSG_Y), Vector2(FW, 13))
	_note = IG.U.label(_frame, 8, MUTE.darkened(0.15))
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_note.clip_text = true
	_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_root.hide()


# ---------------------------------------------------------------- 자료

## 지금 입은 것 (칸 -> 아이템)
func _worn() -> Dictionary:
	if not _run:
		return Save.equipped_items()
	var out := {}
	for slot: String in Equipment.SLOTS:
		var it: Variant = _run_equip.get(slot)
		if it is Dictionary and not (it as Dictionary).is_empty():
			out[slot] = it
	return out


func _worn_slot(id: String) -> String:
	var w := _worn()
	for slot: String in w:
		if str(w[slot].get("id", "")) == id:
			return slot
	return ""


## 가방 칸에 보일 것: 안 입은 것만 (입은 것은 인형 칸에 보인다)
func _bag_list() -> Array:
	var w := _worn()
	var ids := {}
	for slot: String in w:
		ids[str(w[slot].get("id", ""))] = true
	var out: Array = []
	for it: Variant in Save.bag_items():
		if it is Dictionary and not ids.has(str(it.get("id", ""))):
			out.append(it)
	return out


func _item_at(src: String, key: String) -> Dictionary:
	match src:
		"shop":
			if _run or _tab == 0:
				return {}
			var st := Save.stock() if _tab == 1 else Save.mail_items().slice(0, MAIL_VIEW)
			var i := int(key)
			if key.is_valid_int() and i >= 0 and i < st.size() and st[i] is Dictionary:
				var it: Dictionary = st[i]
				if not it.is_empty() and not bool(it.get("sold", false)):
					return it
		"slot":
			var it: Variant = _worn().get(key)
			if it is Dictionary:
				return it
		"bag":
			for it: Variant in _bag_list():
				if str(it.get("id", "")) == key:
					return it
		"stash":
			if not _run and Save.owner_of(key) == Save.WH:
				return Save.item(key)
	return {}


## 칸 key -> 칸 번호 (빈 칸 "#n", 장비가 있으면 그 장비 자리)
func _cell_pos(key: String) -> int:
	return int(key.substr(1)) if key.begins_with("#") else Save.pos_of(key)


func _can_buy(item: Dictionary) -> bool:
	return int(Save.data.coins) >= Equipment.coin_price(item) and not Save.bag_full()


# ---------------------------------------------------------------- 다시 그리기

func _on_tab(i: int) -> void:
	_sfx()
	_set_tab(i)


func _set_tab(i: int) -> void:
	_tab = 0 if _run else i
	_msg.text = ""
	_sell_armed_id = ""
	if _ctl.sel_src == "shop":
		_ctl.clear()
	_redraw()


func _redraw() -> void:
	if _root == null:
		return
	var worn := _worn()
	_title.visible = _run
	_title.text = Loc.t("가방")
	_coins.visible = not _run
	_coins.text = Loc.f("해골 금화 %d", int(Save.data.coins))
	var n := Save.bag_used()
	for i in _tabs.size():
		_tabs[i].visible = not _run
		_tabs[i].modulate = Color.WHITE if i == _tab else Color(0.55, 0.55, 0.62)
	_tabs[0].text = Loc.f("가방 %d/%d", [n, Equipment.BAG_MAX])
	_tabs[3].text = Loc.f("창고 %d/%d", [Save.stash_items().size(), Save.STASH_MAX])
	for cb in _cls_btns:
		cb.visible = not _run
	_tabs[1].text = Loc.t("상점")
	var mn := Save.mail_items().size()
	_tabs[2].text = Loc.f("우편함 %d", mn) if mn > 0 else Loc.t("우편함")
	if mn > 0 and _tab != 2:
		_tabs[2].modulate = Color(1.0, 0.75, 0.9)
	_left_bag.visible = _tab == 0
	_left_shop.visible = _tab == 1 or _tab == 2
	_left_stash.visible = _tab == 3
	_reroll_btn.visible = _tab == 1
	_vendor_head.text = Loc.t("우편함 (가방이 가득 찼을 때 받은 것)") if _tab == 2 else Loc.t("상인 (해골 금화)")
	_vendor_sep.visible = _tab == 1
	_sellbox.visible = _tab == 1
	for bb in _bulk_btns:
		bb.visible = _tab == 1

	var bag := _bag_list()
	var cap := Equipment.BAG_MAX
	var cells := Save.layout(bag, Save.cur(), cap)
	_inv.set_data(worn, cells, cells.size())
	_inv.refresh_char()
	_inv.head.text = Loc.f("가방 %d / %d칸   (입은 것 %d개 빼고)", [bag.size(), cap, worn.size()])
	_inv.head.label_settings.font_color = BAD if bag.size() >= cap else MUTE

	if _tab == 1:
		var st := Save.stock()
		_vendor.set_offers(st,
			func(it: Dictionary) -> Array: return ["%d" % Equipment.coin_price(it), GD if int(Save.data.coins) >= Equipment.coin_price(it) else BAD],
			_can_buy)
		var rc := Save.stock_reroll_cost()
		_reroll_btn.text = Loc.f("다시 뽑기 %d 해골 금화 [R]", rc)
		_reroll_btn.modulate = Color.WHITE if int(Save.data.coins) >= rc else Color(0.6, 0.6, 0.66)
		var full := Save.bag_full()
		_shop_info.text = "\n".join(IG.U.fit_lines(Loc.f("가방 %d / %d%s", [n, Equipment.BAG_MAX,
			Loc.t(" · 가득 참. 아래에서 팔아 비우세요.") if full else ""]), 8, COL_L - 18)
			+ IG.U.fit_lines(Loc.f("1-%d 키로 삽니다 · 가방 장비 Shift+누르기 = 바로 팔기", st.size()), 8, COL_L - 18))
		_fill_bulk()
		_shop_info.label_settings.font_color = BAD if full else MUTE
		_note.text = Loc.t("해골 금화는 판이 끝날 때 받습니다 · 물건을 가방이나 장착 칸으로 끌어 놓아도 삽니다")
		IG.U.place(_shop_info, Vector2(8, 168), Vector2(COL_L - 16, 34))
		IG.U.place(_note, Vector2(0, NOTE_Y), Vector2(FW, 13))
	elif _tab == 3:
		var st := Save.stash_items()
		_stash.head.text = Loc.t("창고 (모든 직업)")
		_stash.set_items(Save.layout(st, Save.WH, Save.STASH_MAX))
		_note.text = Loc.t("창고는 모든 직업이 같이 씁니다 · 끌어 놓거나 E 로 가방 ↔ 창고 · 위 ◀ ▶ 로 직업을 바꿔 꺼내세요")
		IG.U.place(_note, Vector2(0, NOTE_Y), Vector2(FW, 13))
	elif _tab == 2:
		var mail := Save.mail_items()
		var full := Save.bag_full()
		_vendor.set_offers(mail.slice(0, MAIL_VIEW),
			func(_it: Dictionary) -> Array: return [Loc.t("받기"), BAD if full else OK],
			func(_it: Dictionary) -> bool: return not full)
		var lines: Array = []
		if mail.is_empty():
			lines = IG.U.fit_lines(Loc.t("비어 있습니다. 보스 전리품을 받을 때 가방이 가득 차 있으면 여기로 옵니다."), 8, COL_L - 18)
		else:
			if mail.size() > MAIL_VIEW:
				lines += IG.U.fit_lines(Loc.f("외 %d개 더 (받으면 다음 것이 보입니다)", (mail.size() - MAIL_VIEW)), 8, COL_L - 18)
			lines += IG.U.fit_lines(Loc.t("가방이 가득 찼습니다. 상점 탭에서 팔아 비운 뒤 받으세요.") if full
				else Loc.t("누르거나 숫자 키, 가방·장착 칸으로 끌어 놓으면 받습니다"), 8, COL_L - 18)
		_shop_info.text = "\n".join(lines)
		_shop_info.label_settings.font_color = BAD if full and not mail.is_empty() else MUTE
		IG.U.place(_shop_info, Vector2(8, 140), Vector2(COL_L - 16, 66))
		_note.text = Loc.t("우편함 장비는 사라지지 않습니다 · 받은 장비는 가방으로 들어가고 빈 장착 칸이 있으면 바로 입습니다")
		IG.U.place(_note, Vector2(0, NOTE_Y), Vector2(FW, 13))
	else:
		_fill_sum(worn)
		_note.text = (Loc.t("판 안에서 산 장비도 판이 끝나면 가방에 남습니다 · 팔기는 정비 화면의 입은 장비에서") if _run
			else Loc.t("가방은 직업마다 따로입니다 (24칸씩 4쪽, 쪽 단추 1-4) · 끌어서 아무 칸에나 놓기 · 다른 직업과 나누려면 창고 탭"))
		IG.U.place(_note, Vector2(0, NOTE_Y), Vector2(FW, 13))
	if _sell_armed_id != "" and Save.item(_sell_armed_id).is_empty():
		_sell_armed_id = ""
	_ctl.refresh()


## 왼쪽 위: 입은 장비 효과 합계, 아래: 조작 안내
func _fill_sum(worn: Dictionary) -> void:
	for c in _sum.get_children():
		_sum.remove_child(c)
		c.queue_free()
	var w := _sum.size.x - 2
	# 전투력 · 공격력 · 방어력 (2026-12-12, 사용자: "사람들이 이런거 비교하기 좋아하잖아"). 마지막에 고른 직업 기준
	var cls := Save.cur()
	var pw := Power.of_class(cls, worn)
	var ph := IG.U.label(_sum, 8, MUTE)
	ph.text = Loc.f("%s 전투력", Loc.t(str(ClassDefs.DEFS.get(cls, {}).get("name", ""))))
	var pn := IG.U.label(_sum, 16, GD)
	pn.text = Power.fmt(int(pw.power))
	var pa := IG.U.label(_sum, 9, Color(1.0, 0.62, 0.45))
	pa.text = Loc.f("공격력 %s   방어력 %s", [Power.fmt(int(pw.atk)), Power.fmt(int(pw.def))])
	var pb := IG.U.label(_sum, 9, Color(0.6, 0.95, 0.65))
	pb.text = Loc.f("체력 %s   치명타 %d%%", [Power.fmt(int(pw.hp)), roundi(float(pw.crit) * 100.0)])
	# 받는 피해 감소와 상한 (2026-12-12 사용자: 굳건함을 끝없이 찍어도 80% 까지만 드니 "그럼 표시가 되어야 겠네")
	var pr := IG.U.label(_sum, 9, Color(0.55, 0.85, 1.0))
	# 전투력(Power)은 장비·특성만 보므로, 여기는 캐릭터에 남은 갑주 패시브(레벨마다 4%)와 단련(굳건함)도 더한다 (Player.armor 와 같게, 버프 빼고)
	var hr := Save.hero(cls)
	var ar := float(ClassDefs.DEFS.get(cls, ClassDefs.DEFS["mage"]).armor) + float(Equipment.merge(Meta.mods_for(cls, Save.loadout(cls)), Equipment.mods_of(worn)).get("armor", 0.0))
	ar += 0.04 * int((hr.get("passives", {}) as Dictionary).get("armor", 0)) + float(Upgrades.train_mods(hr.get("train", {})).get("armor", 0.0))
	ar = clampf(ar, 0.0, Player.ARMOR_CAP)
	var capped := ar >= Player.ARMOR_CAP - 0.0001
	pr.text = Loc.f("받는 피해 -%d%%  (상한 %d%%)", [roundi(ar * 100.0), roundi(Player.ARMOR_CAP * 100.0)]) + (Loc.t(" · 상한 도달") if capped else "")
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(1, 5)
	_sum.add_child(gap)
	var rows := IG.U.mod_rows(Equipment.mods_of(worn))
	if rows.is_empty():
		var l := IG.U.label(_sum, 9, MUTE)
		l.text = Loc.t("입은 장비가 없습니다")
	for r: Array in rows:
		var l := IG.U.label(_sum, 9, IG.GOOD_MOD if bool(r[1]) else IG.BAD_MOD)
		l.text = str(r[0])
	_sum.clip_contents = true
	# 효과 줄이 많으면 조작 안내는 뺀다 (칸 밖으로 넘쳐 아래 안내와 겹치지 않게)
	if rows.size() > 9:
		return
	var g := Control.new()
	g.custom_minimum_size = Vector2(1, 8)
	_sum.add_child(g)
	var hd := IG.U.label(_sum, 8, GD.darkened(0.15))
	hd.text = Loc.t("조작")
	var help := [Loc.t("누르기: 자세히 보기"),
		Loc.t("한 번 더·오른쪽 누르기: 장착 / 벗기"),
		Loc.t("끌어서 칸에 놓기: 그 칸에 장착"),
		Loc.t("반지: 고른 뒤 초록 칸 누르기"),
		Loc.t("E 장착·벗기") + ("" if _run else Loc.t("   X 팔기")),
		"" if _run else Loc.t("Shift+누르기: 바로 팔기 (상점 탭에서 한꺼번에)"),
		Loc.t("화살표: 고르기")]
	for t: String in help:
		if t == "":
			continue
		for ln: String in IG.U.fit_lines(t, 8, w):
			var l := IG.U.label(_sum, 8, MUTE.darkened(0.1))
			l.text = ln


# ---------------------------------------------------------------- 자세히 보기 내용

func _opts_for(src: String, key: String, item: Dictionary) -> Dictionary:
	var o := {}
	var worn := _worn()
	match src:
		"shop" when _tab == 2:
			var i := int(key)
			o.state = Loc.f("우편함 [%d]", (i + 1))
			o.state_col = MG
			if Save.bag_full():
				o.note = Loc.t("가방이 가득 찼습니다 (팔아서 비운 뒤 받기)")
				o.note_col = BAD
			o.compare = _compare(item, worn)
			o.primary = Loc.f("가방으로 받기 [%d]", (i + 1))
			o.primary_col = MUTE if Save.bag_full() else OK
			o.primary_off = Save.bag_full()
		"shop":
			var i := int(key)
			var price := Equipment.coin_price(item)
			var ok := _can_buy(item)
			o.state = Loc.f("상점 물건 [%d]", (i + 1))
			o.state_col = GD.darkened(0.1)
			o.value = Loc.f("값 %d 해골 금화", price)
			o.value_col = GD if int(Save.data.coins) >= price else BAD
			if Save.bag_full():
				o.note = Loc.t("가방이 가득 찼습니다")
				o.note_col = BAD
			o.compare = _compare(item, worn)
			o.primary = Loc.f("사기 %d [%d]", [price, i + 1])
			o.primary_col = GD if ok else MUTE
			o.primary_off = not ok
		"slot":
			o.state = Loc.f("장착 중 · %s", Equipment.slot_name(key))
			o.primary = Loc.t("벗기 [E]")
			o.primary_col = MUTE
			if not _run:
				_sell_opts(o, item)
		"bag" when _tab == 3:
			o.state = Loc.t("가방에 있음")
			o.state_col = MUTE
			o.compare = _compare(item, worn)
			o.primary = Loc.t("창고에 넣기 [E]")
			o.primary_col = OK
			o.primary_off = Save.stash_full()
			_sell_opts(o, item)
		"bag":
			o.state = Loc.t("가방에 있음")
			o.state_col = MUTE
			o.compare = _compare(item, worn)
			o.primary = Loc.f("장착 [E] → %s", Equipment.slot_name(Equipment.target_slot(worn, item)))
			o.primary_col = CY
			if not _run:
				_sell_opts(o, item)
		"stash":
			o.state = Loc.t("창고에 있음 (모든 직업)")
			o.state_col = OK
			o.compare = _compare(item, worn)
			o.primary = Loc.f("%s 가방에 넣기 [E]", Loc.t(str(ClassDefs.DEFS[Save.cur()].name)))
			o.primary_col = CY if not Save.bag_full() else MUTE
			o.primary_off = Save.bag_full()
			_sell_opts(o, item)
	return o


func _sell_opts(o: Dictionary, item: Dictionary) -> void:
	var v := Equipment.coin_sell(item)
	var id := str(item.get("id", ""))
	o.value = Loc.f("상점 값 %d · 팔면 +%d 해골 금화", [Equipment.coin_price(item), v])
	o.value_col = GD.darkened(0.15)
	var armed := _sell_armed_id == id and Time.get_ticks_msec() - _sell_armed_ms <= SELL_CONFIRM_MS
	o.secondary = Loc.t("한 번 더 누르면 팔기 [X]") if armed else Loc.f("팔기 +%d 해골 금화 [X]", v)
	o.secondary_col = BAD if armed else GD


## 비교: 이 아이템이 들어갈 칸에 지금 입은 것 (반지는 둘 다)
func _compare(item: Dictionary, worn: Dictionary) -> Array:
	var out: Array = []
	var slots := Equipment.slots_for(item)
	for s: String in slots:
		var cur: Variant = worn.get(s)
		out.append({"label": Loc.t("입은 것") if slots.size() == 1 else Equipment.slot_name(s), "item": cur if cur is Dictionary else {}})
	return out


func _empty_info(src: String, key: String) -> void:
	if src == "slot" and key in Equipment.SLOTS:
		var kind := Equipment.slot_name(Equipment.kind_of(key))
		_info.show_text(Loc.f("%s 칸 · 비어 있음", Equipment.slot_name(key)), MUTE, [
			[Loc.f("가방에서 %s를 고른 뒤 이 칸을 누르거나 끌어다 놓으면 장착합니다.", kind), MUTE, 8]])
		return
	var rows: Array = [[Loc.t("장비를 누르면 여기에 자세히 보입니다. 마우스를 올려도 보입니다."), MUTE, 8], [],
		[Loc.t("같은 장비를 한 번 더 누르면 장착하거나 벗습니다."), MUTE, 8]]
	if _tab == 2:
		rows = [[Loc.t("우편함 장비를 누르면 효과와 지금 입은 것과의 비교가 보입니다."), MUTE, 8], [],
			[Loc.t("한 번 더 누르거나 [받기] 버튼, 숫자 키로 가방에 받습니다."), MUTE, 8]]
	elif _tab == 1:
		rows = [[Loc.t("상인 물건을 누르면 값과 효과, 지금 입은 것과의 비교가 보입니다."), MUTE, 8], [],
			[Loc.t("한 번 더 누르거나 [사기] 버튼, 숫자 키로 삽니다."), MUTE, 8]]
	elif _tab == 3:
		rows = [[Loc.t("창고는 모든 직업이 같이 쓰는 칸입니다."), MUTE, 8], [],
			[Loc.t("가방 장비를 창고로 옮긴 뒤 ◀ ▶ 로 직업을 바꾸고 꺼내면 다른 직업에게 줄 수 있습니다."), MUTE, 8], [],
			[Loc.t("창고 장비를 장착 칸에 끌어 놓으면 바로 입습니다."), MUTE, 8]]
	elif not _run and Save.bag_items().is_empty():
		rows.append([])
		rows.append([Loc.t("가방이 비었으면 '상점' 탭에서 사 오세요."), GD.darkened(0.1), 8])
	_info.show_text(Loc.t("자세히 보기"), MUTE, rows)


# ---------------------------------------------------------------- 동작

func _primary(src: String, key: String) -> void:
	if not _open:
		return
	var it := _item_at(src, key)
	if it.is_empty():
		return
	_sell_armed_id = ""
	match src:
		"shop":
			_on_card(int(key))
			return
		"slot":
			if _run:
				unwear.emit(key)
				_msg.text = Loc.f("%s 벗기 요청", str(it.get("name", "")))
			else:
				_msg.text = Save.unequip(key)
		"bag" when _tab == 3 and not _run:
			_msg.text = Save.move(key, Save.WH, Save.free_pos(Save.WH)) if not Save.stash_full() else Loc.t("창고가 가득 찼습니다")
		"stash":
			_msg.text = Save.move(key, Save.cur(), Save.free_pos(Save.cur())) if not Save.bag_full() else Loc.t("가방이 가득 찼습니다 (팔아서 비우세요)")
		"bag":
			if _run:
				var d := it.duplicate(true)
				d["_to"] = ""
				wear.emit(d)
				_msg.text = Loc.f("%s 입기 요청", str(it.get("name", "")))
			else:
				_msg.text = Save.equip(key)
	_sfx()
	_redraw_keep_msg()


func _secondary(src: String, key: String) -> void:
	if src in ["slot", "bag", "stash"]:
		var it := _item_at(src, key)
		if not it.is_empty():
			_sell(str(it.get("id", "")))


func _drop_ok(fs: String, fk: String, ts: String, tk: String) -> bool:
	var it := _item_at(fs, fk)
	if it.is_empty():
		return false
	if ts == "sell":
		return not _run and fs in ["bag", "slot"]
	match fs:
		"bag":
			# 가방 안 칸 옮기기·바꾸기 (2026-12-12, 사용자: "가방안에서 아이템을 여러칸에 이동해서 담을 수 있게"), 창고로
			return (ts == "slot" and Equipment.fits(it, tk)) or (ts == "bag" and tk != fk) or (ts == "stash" and not _run)
		"slot":
			return (ts == "bag" and _item_at("bag", tk).is_empty()) or (ts == "slot" and tk != fk and Equipment.fits(it, tk)) \
				or (ts == "stash" and not _run and _item_at("stash", tk).is_empty())
		"stash":
			return not _run and ((ts == "stash" and tk != fk) or ts == "bag" or (ts == "slot" and Equipment.fits(it, tk)))
		"shop":
			var ok := not Save.bag_full() if _tab == 2 else _can_buy(it)
			return ok and (ts == "bag" or (ts == "slot" and Equipment.fits(it, tk)))
	return false


func _drop_do(fs: String, fk: String, ts: String, tk: String) -> void:
	var it := _item_at(fs, fk)
	if it.is_empty():
		return
	var id := str(it.get("id", ""))
	if ts == "sell":
		_sell(id)
		return
	_sell_armed_id = ""
	if fs == "shop":
		_on_card(int(fk))
		if ts == "slot" and not Save.bag_item(id).is_empty() and _worn_slot(id) != tk:
			_msg.text = Save.equip(id, tk)
			_redraw_keep_msg()
		return
	if ts == "bag" and fs == "bag":
		Save.move(id, Save.cur(), _cell_pos(tk))
		_sfx()
		_redraw_keep_msg()
		return
	if ts in ["bag", "stash"] and (fs == "stash" or ts == "stash"):
		_msg.text = Save.move(id, Save.WH if ts == "stash" else Save.cur(), _cell_pos(tk))
		_sfx()
		_redraw_keep_msg()
		return
	if ts == "slot":
		if _run:
			var d := it.duplicate(true)
			d["_to"] = tk
			wear.emit(d)
			_msg.text = Loc.f("%s 입기 요청 (%s)", [str(it.get("name", "")), Equipment.slot_name(tk)])
		else:
			_msg.text = Save.equip(id, tk)
	else:
		if _run:
			unwear.emit(fk)
			_msg.text = Loc.f("%s 벗기 요청", str(it.get("name", "")))
		else:
			_msg.text = Save.unequip(fk, _cell_pos(tk))
	_sfx()
	_redraw_keep_msg()


## 고른 장비를 해골 금화로 판다 (장착 중이면 3초 안에 한 번 더 눌러야 한다)
func _sell(id: String) -> void:
	if not _open or _run or id == "":
		return
	var item := Save.item(id)
	if item.is_empty():
		return
	var now := Time.get_ticks_msec()
	if Save.is_equipped(id) and not (_sell_armed_id == id and now - _sell_armed_ms <= SELL_CONFIRM_MS):
		_sfx()
		_sell_armed_id = id
		_sell_armed_ms = now
		_msg.text = Loc.t("장착 중인 장비입니다. 3초 안에 한 번 더 누르면 팝니다")
		_redraw_keep_msg()
		get_tree().create_timer(SELL_CONFIRM_MS / 1000.0 + 0.05).timeout.connect(func() -> void:
			if _open and _sell_armed_id == id and Time.get_ticks_msec() - _sell_armed_ms >= SELL_CONFIRM_MS:
				_sell_armed_id = ""
				_redraw_keep_msg())
		return
	_sell_armed_id = ""
	var before := int(Save.data.coins)
	_msg.text = Save.sell_bag(id)
	if int(Save.data.coins) > before:
		_sfx("coin")
	_ctl.clear()
	_redraw_keep_msg()


## 한꺼번에 팔기 버튼 글 (개수·값, 확인 대기 중이면 빨갛게)
func _fill_bulk() -> void:
	var names := [Loc.t("일반·희귀"), Loc.t("영웅까지")]
	for i in _bulk_btns.size():
		var pv: Array = Save.bulk_sell_preview(BULK_TIER[i])
		var b := _bulk_btns[i]
		var armed := _bulk_armed == i and Time.get_ticks_msec() - _bulk_ms <= SELL_CONFIRM_MS
		if armed:
			b.text = Loc.f("한 번 더: %d개 팔기 +%d", [pv[0], pv[1]])
			b.modulate = Color(1.0, 0.6, 0.6)
		else:
			b.text = Loc.f("%s 모두 팔기 (%d개 +%d)", [names[i], pv[0], pv[1]])
			b.modulate = Color.WHITE if int(pv[0]) > 0 else Color(0.55, 0.55, 0.62)


## 입지 않은 장비를 등급별로 한꺼번에 판다. 3초 안에 같은 버튼을 한 번 더 눌러야 판다
func _on_bulk(i: int) -> void:
	if not _open or _run:
		return
	var pv: Array = Save.bulk_sell_preview(BULK_TIER[i])
	if int(pv[0]) == 0:
		_msg.text = Loc.t("팔 장비가 없습니다 (입은 장비·전설·신화는 한꺼번에 팔지 않습니다)")
		_redraw_keep_msg()
		return
	var now := Time.get_ticks_msec()
	if not (_bulk_armed == i and now - _bulk_ms <= SELL_CONFIRM_MS):
		_bulk_armed = i
		_bulk_ms = now
		_sfx()
		_msg.text = Loc.f("입지 않은 %s 장비 %d개를 팝니다. 3초 안에 한 번 더 누르세요", [[Loc.t("일반·희귀"), Loc.t("영웅 이하")][i], pv[0]])
		_redraw_keep_msg()
		get_tree().create_timer(SELL_CONFIRM_MS / 1000.0 + 0.05).timeout.connect(func() -> void:
			if _open and _bulk_armed == i and Time.get_ticks_msec() - _bulk_ms >= SELL_CONFIRM_MS:
				_bulk_armed = -1
				_redraw_keep_msg())
		return
	_bulk_armed = -1
	_msg.text = Save.bulk_sell(BULK_TIER[i])
	_sfx("coin")
	_ctl.clear()
	_redraw_keep_msg()


func _on_card(i: int) -> void:
	if not _open or _run or _tab == 0:
		return
	if _tab == 2:
		var m := Save.take_mail(i)
		if m == "":
			return
		_msg.text = m
		_sfx("chest" if m.contains(Loc.t("받았")) else "select")
		_ctl.clear()
		_redraw_keep_msg()
		return
	var before := int(Save.data.coins)
	var m := Save.buy_stock(i)
	if m == "":
		return
	_msg.text = m
	_sfx("coin" if int(Save.data.coins) < before else "select")
	_redraw_keep_msg()


func _on_reroll() -> void:
	if not _open or _run or _tab != 1:
		return
	var before := int(Save.data.coins)
	_msg.text = Save.reroll_stock()
	_sfx("coin" if int(Save.data.coins) < before else "select")
	if _ctl.sel_src == "shop":
		_ctl.clear()
	_redraw_keep_msg()


## 자동 장착: 전투력이 가장 오르는 조합으로. 판 안에서는 바뀌는 칸마다 방장에게 입혀 달라고 보낸다
## 직업 바꾸기 ◀ ▶ (메뉴 모드). 방에 있으면 방장에게도 알린다 (Net.choose_class 가 Save.set_class 도 부른다)
func _on_cls(d: int) -> void:
	if _run or not _open:
		return
	var order: Array = ClassDefs.ORDER
	var c: String = order[posmod(order.find(Save.cur()) + d, order.size())]
	var net := get_node_or_null("/root/Net")
	if net != null and net.has_method("is_online") and bool(net.call("is_online")):
		net.call("choose_class", c)
	else:
		Save.set_class(c)
	_ctl.clear()
	var km := Save.take_kit_msg()
	_msg.text = km if km != "" else Loc.f("%s 가방", Loc.t(str(ClassDefs.DEFS[c].name)))
	_sfx()
	_redraw_keep_msg()


func _on_auto() -> void:
	var cls := Save.cur()
	if not _run:
		_msg.text = Save.auto_equip(cls)
	else:
		var worn := _worn()
		var p0 := int(Power.of_class(cls, worn).power)
		var best := Power.best(cls, worn, Save.bag_items())
		var n := 0
		for slot: String in best:
			var it: Dictionary = best[slot]
			if worn.has(slot) and str(worn[slot].get("id", "")) == str(it.get("id", "")):
				continue
			var d := it.duplicate(true)
			d["_to"] = slot
			wear.emit(d)
			n += 1
		_msg.text = Loc.t("이미 가장 좋은 장비를 입고 있습니다") if n == 0 else Loc.f("자동 장착: %d칸 바꿈 · 전투력 %s → %s",
			[n, Power.fmt(p0), Power.fmt(int(Power.of_class(cls, best).power))])
	_sfx()
	_redraw_keep_msg()


func _redraw_keep_msg() -> void:
	var m := _msg.text
	_redraw()
	_msg.text = m


## 효과음 (Sfx 자동 로드가 없을 때도 돌아가게 노드로 찾는다)
func _sfx(name := "select") -> void:
	var s := get_node_or_null("/root/Sfx")
	if s != null and s.has_method("play"):
		s.call("play", name)


# ---------------------------------------------------------------- 입력

## 열려 있으면 키를 모두 먹는다 (아래 정비 화면이 같은 키를 받지 않게)
func _input(ev: InputEvent) -> void:
	if not _open:
		return
	if ev is InputEventKey and ev.pressed:
		if not ev.echo:
			var k: int = ev.physical_keycode
			if k == KEY_ESCAPE or (_run and k == KEY_I):
				close_ui()
			elif k == KEY_TAB and not _run:
				_sfx()
				_set_tab((_tab + 1) % TABS)
			elif k >= KEY_1 and k <= KEY_9 and (_tab == 2 or (_tab == 1 and k <= KEY_6)):
				_on_card(k - KEY_1)
			elif k >= KEY_KP_1 and k <= KEY_KP_9 and (_tab == 2 or (_tab == 1 and k <= KEY_KP_6)):
				_on_card(k - KEY_KP_1)
			elif k == KEY_R and _tab == 1:
				_on_reroll()
			elif k == KEY_Q and _tab == 0:
				_on_auto()
			elif k == KEY_E:
				if not _item_at(_ctl.sel_src, _ctl.sel_key).is_empty():
					_primary(_ctl.sel_src, _ctl.sel_key)
			elif k == KEY_X:
				_secondary(_ctl.sel_src, _ctl.sel_key)
			elif k in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
				_ctl.nav(int(k == KEY_RIGHT) - int(k == KEY_LEFT), int(k == KEY_DOWN) - int(k == KEY_UP))
		get_viewport().set_input_as_handled()
	elif ev.is_action_pressed("pause"):
		close_ui()
		get_viewport().set_input_as_handled()


## 안드로이드 뒤로 버튼: 열려 있으면 닫는다 (알림은 막을 수 없으니 부모 쪽도 is_open 을 먼저 본다)
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _open:
		close_ui()
