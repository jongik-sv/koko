class_name StageResultUi
extends CanvasLayer
## 스테이지 결과 화면: 보스를 쓰러뜨린 뒤, 정비(ShopUi) 앞에 띄운다.
## 숫자가 0 부터 차오르고, 다 보이면 [정비로] 를 눌러 닫는다. 닫히면 done 을 한 번만 보낸다.
## 화면은 받은 res 를 그리기만 한다 (게임 상태를 바꾸지 않는다).
## 조작: Enter·Space·Esc·누르기. 집계 중에 누르면 끝까지 건너뛰고, 다 보인 뒤 누르면 닫는다. 안드로이드 뒤로 = 닫기.
## 열린 직후 0.6초는 누르기를 무시한다 (싸우며 누르던 손이 바로 넘기지 않게).
## close_ui() 는 done 을 보내지 않고 숨기기만 한다.
## 열려 있는 동안 입력을 모두 먹는다 (아래 정비 화면이 같은 키를 받지 않게). 정비는 done 을 받은 뒤 여는 것이 안전하다.
##
## res 키 (모두 없어도 된다. 숫자는 float 로 와도 된다):
##   stage stage_time(초) boss_name boss_ttk(초) kills gold bonus_gold level levels_gained dmg_taken downs
##   coins coins_total xp class_name class_lv class_xp class_need class_lv_from best_stage_new
##   party:Array[{name, class_name, level, downs, me}] (1인은 빈 배열)

signal done

const CY := Color(0.25, 0.89, 1.0)
const GD := Color(1.0, 0.79, 0.29)
const MG := Color(1.0, 0.31, 0.72)
const MUTE := Color(0.7, 0.68, 0.8)
const BAD := Color(1.0, 0.45, 0.45)
const OK := Color(0.45, 1.0, 0.55)
## 열린 직후 이 시간(ms) 동안은 누르기를 무시한다
const GUARD_MS := 600
const CARD_W := 560.0
const COL_W := 250.0
const ROW_H := 20.0
const ROW_Y := 82.0
const TALLY_DELAY := 0.3 # 카드가 뜬 뒤 첫 줄이 시작할 때까지
const TALLY_STEP := 0.13 # 줄마다 이만큼 늦게 시작
const TALLY_DUR := 0.6 # 한 줄이 차오르는 시간
const BAR_DUR := 0.8 # 직업 숙련 막대가 차오르는 시간

var _root: Control
var _card: Panel
var _btn: Button
var _hint: Label
var _stamp: Control
var _class_lab: Label
var _class_num: Label
var _bar_bg: ColorRect
var _bar_fill: ColorRect
var _open := false
var _done_sent := false
var _finished := false # 집계 연출이 끝났나
var _open_ms := 0
var _t := 0.0
var _tally_end := 0.0
var _bar_start := 0.0
var _res := {}
## 줄마다 {row: Control, val: Label, kind: String, target: float, extra: float, start: float, shown: String}
var _rows: Array = []
var _tick_ms := 0


func _init() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_build()
	set_process(_open)


# ---------------------------------------------------------------- 공개 함수

func open(res: Dictionary) -> void:
	_build()
	_res = res
	_open = true
	_done_sent = false
	_finished = false
	_open_ms = Time.get_ticks_msec()
	_t = 0.0
	_tick_ms = 0
	_fill()
	_root.show()
	_apply()
	set_process(true)


## done 을 보내지 않고 닫는다
func close_ui() -> void:
	_open = false
	set_process(false)
	if _root != null:
		_root.hide()


func is_open() -> bool:
	return _open


# ---------------------------------------------------------------- 만들기

func _build() -> void:
	if _root != null:
		return
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.07, 0.8)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	_card = Panel.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.06, 0.12, 0.97)
	sb.border_color = GD.darkened(0.35)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.shadow_color = Color(1.0, 0.7, 0.2, 0.18)
	sb.shadow_size = 10
	_card.add_theme_stylebox_override("panel", sb)
	_root.add_child(_card)
	_root.hide()


## 받은 res 로 카드 속을 새로 만든다 (스테이지마다 같은 노드를 다시 쓴다)
func _fill() -> void:
	for c in _card.get_children():
		_card.remove_child(c)
		c.queue_free()
	_rows.clear()
	var party: Array = _res.get("party", []) if _res.get("party", []) is Array else []
	var coop := not party.is_empty()
	var btn_y := 262.0 if coop else 206.0
	var card_h := btn_y + 32.0 + 20.0
	_place(_card, Control.PRESET_CENTER, Vector2(-CARD_W * 0.5, -card_h * 0.5), Vector2(CARD_W, card_h))
	_card.pivot_offset = Vector2(CARD_W, card_h) * 0.5

	# 제목과 보스 줄
	var title := _label(_card, 20, GD, 5, Color(0.55, 0.05, 0.4))
	title.text = Loc.f("스테이지 %d 결과", int(_res.get("stage", 0)))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 8)
	title.size = Vector2(CARD_W, 28)
	var boss := str(_res.get("boss_name", ""))
	var bl := ""
	if boss != "":
		bl = Loc.f("%s 처치", boss)
	if _res.has("boss_ttk"):
		bl += (" · " if bl != "" else Loc.t("보스 처치 ")) + Loc.f("%.1f초 만에", float(_res.get("boss_ttk", 0.0)))
	var bline := _label(_card, 10, Color(0.92, 0.88, 1.0))
	# 자르기는 크기보다 먼저 켠다 (안 그러면 글자 폭이 최소 크기가 되어 넘친다)
	bline.clip_text = true
	bline.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bline.text = bl
	bline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bline.position = Vector2(20, 37)
	bline.size = Vector2(CARD_W - 40, 14)
	_line(Vector2(16, 56), Vector2(CARD_W - 32, 1), GD.darkened(0.55))

	# 왼쪽 '전투', 오른쪽 '보상'
	var lx := 22.0
	var rx := CARD_W * 0.5 + 8.0
	_head(lx, Loc.t("전투"), CY)
	_head(rx, Loc.t("보상"), GD)
	_line(Vector2(CARD_W * 0.5 - 1, 64), Vector2(1, 124), Color(0.3, 0.28, 0.42))
	var i := 0
	_row(lx, i, Loc.t("걸린 시간"), "time", float(_res.get("stage_time", 0.0))); i += 1
	_row(lx, i, Loc.t("처치"), "int", float(_res.get("kills", 0))); i += 1
	_row(lx, i, Loc.t("받은 피해"), "dmg", float(_res.get("dmg_taken", 0))); i += 1
	_row(lx, i, Loc.t("쓰러짐"), "downs", float(_res.get("downs", 0))); i += 1
	_row(lx, i, Loc.t("레벨"), "lv", float(_res.get("levels_gained", 0)), float(_res.get("level", 0)))
	# 오른쪽 줄은 왼쪽과 번갈아 시작하게 반 칸 늦춘다
	var j := 0
	_row(rx, j, Loc.t("주운 금화"), "plus", float(_res.get("gold", 0)), 0.0, 0.5); j += 1
	_row(rx, j, Loc.t("클리어 보상"), "plus", float(_res.get("bonus_gold", 0)), 0.0, 0.5); j += 1
	_row(rx, j, Loc.t("해골 금화"), "coins", float(_res.get("coins", 0)), float(_res.get("coins_total", -1)), 0.5); j += 1
	var last_start := 0.0
	for r: Dictionary in _rows:
		last_start = maxf(last_start, r.start)
	_tally_end = last_start + TALLY_DUR

	# 캐릭터 경험치 막대
	var cls := str(_res.get("class_name", ""))
	_class_lab = null
	_class_num = null
	_bar_bg = null
	_bar_fill = null
	if cls != "" and int(_res.get("class_need", 0)) > 0:
		var cy := ROW_Y + j * ROW_H + 2.0
		_class_lab = _label(_card, 10, Color(0.9, 0.87, 1.0))
		_class_lab.position = Vector2(rx, cy)
		_class_lab.size = Vector2(COL_W - 60, 14)
		_class_num = _label(_card, 9, MUTE)
		_class_num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_class_num.position = Vector2(rx + COL_W - 90, cy + 1)
		_class_num.size = Vector2(90, 14)
		_bar_bg = _line(Vector2(rx, cy + 17), Vector2(COL_W, 7), Color(0.16, 0.13, 0.26))
		_bar_fill = _line(Vector2(1, 1), Vector2(0, 5), MG, _bar_bg)
		_bar_start = _rows[_rows.size() - 1].start + 0.15
		var leveled := int(_res.get("class_lv_from", _res.get("class_lv", 0))) < int(_res.get("class_lv", 0))
		_tally_end = maxf(_tally_end, _bar_start + BAR_DUR * (1.6 if leveled else 1.0))
	_line(Vector2(16, 196), Vector2(CARD_W - 32, 1), GD.darkened(0.55))

	# 파티 (협동)
	if coop:
		var ph := _label(_card, 10, CY)
		ph.text = Loc.t("파티")
		ph.position = Vector2(lx, 201)
		ph.size = Vector2(80, 14)
		var n := party.size()
		var gap := 6.0
		var cw := (CARD_W - 32.0 - gap * (n - 1)) / n
		for k in n:
			var p: Dictionary = party[k] if party[k] is Dictionary else {}
			_party_chip(Vector2(16.0 + k * (cw + gap), 217), cw, p)

	# 최고 기록 도장 (집계가 끝나면 찍힌다)
	_stamp = Control.new()
	_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamp.position = Vector2(CARD_W - 132, 10)
	_stamp.size = Vector2(112, 30)
	_stamp.pivot_offset = _stamp.size * 0.5
	_stamp.rotation = deg_to_rad(-9.0)
	_stamp.visible = false
	_card.add_child(_stamp)
	var spn := Panel.new()
	spn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(0.35, 0.05, 0.15, 0.85)
	ssb.border_color = Color(1.0, 0.4, 0.5)
	ssb.set_border_width_all(2)
	ssb.set_corner_radius_all(4)
	spn.add_theme_stylebox_override("panel", ssb)
	_stamp.add_child(spn)
	var sl := _label(_stamp, 14, Color(1.0, 0.9, 0.55), 4, Color(0.4, 0.02, 0.1))
	sl.text = Loc.t("최고 기록!")
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# 계속 버튼 (터치용 32px). 누르기는 _input 이 받는다 — 버튼은 보이는 과녁
	_btn = _button(_card, Loc.t("정비로 [Enter]"), GD)
	_btn.position = Vector2(CARD_W * 0.5 - 100, btn_y)
	_btn.size = Vector2(200, 32)
	_hint = _label(_card, 8, MUTE)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.position = Vector2(0, btn_y + 35)
	_hint.size = Vector2(CARD_W, 12)


func _head(x: float, text: String, c: Color) -> void:
	var h := _label(_card, 12, c, 3)
	h.text = text
	h.position = Vector2(x, 61)
	h.size = Vector2(COL_W, 16)


## 한 줄: 왼쪽 이름, 오른쪽 숫자. kind 는 숫자 모양 (time, int, plus, dmg, downs, lv, coins)
func _row(x: float, i: int, title: String, kind: String, target: float, extra := 0.0, lag := 0.0) -> void:
	var row := Control.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.position = Vector2(x, ROW_Y + i * ROW_H)
	row.size = Vector2(COL_W, ROW_H)
	_card.add_child(row)
	var nl := _label(row, 11, MUTE)
	nl.text = title
	nl.position = Vector2(0, 2)
	nl.size = Vector2(90, 16)
	var vl := _label(row, 13, Color.WHITE, 3)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vl.clip_text = true
	vl.position = Vector2(80, 0)
	vl.size = Vector2(COL_W - 80, 18)
	var c := Color.WHITE
	match kind:
		"plus", "coins":
			c = GD
		"dmg":
			c = BAD.lerp(Color.WHITE, 0.35) if target > 0.0 else OK
		"downs":
			c = BAD if target > 0.0 else OK
		"lv":
			c = CY
	vl.label_settings.font_color = c
	var dot := ColorRect.new() # 줄 아래 옅은 점선 대신 얇은 선
	dot.color = Color(0.25, 0.23, 0.35, 0.5)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.position = Vector2(0, ROW_H - 1)
	dot.size = Vector2(COL_W, 1)
	row.add_child(dot)
	_rows.append({"row": row, "val": vl, "kind": kind, "target": maxf(target, 0.0), "extra": extra,
		"start": TALLY_DELAY + (i + lag) * TALLY_STEP, "shown": ""})


func _party_chip(pos: Vector2, w: float, p: Dictionary) -> void:
	var me := bool(p.get("me", false))
	var pn := Panel.new()
	pn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pn.position = pos
	pn.size = Vector2(w, 34)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.09, 0.17, 0.95)
	sb.border_color = CY if me else Color(0.35, 0.33, 0.48)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	pn.add_theme_stylebox_override("panel", sb)
	_card.add_child(pn)
	var nm := _label(pn, 11, CY if me else Color.WHITE)
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.text = str(p.get("name", "?")) + (Loc.t(" (나)") if me else "")
	nm.position = Vector2(6, 2)
	nm.size = Vector2(w - 12, 15)
	var downs := int(p.get("downs", 0))
	var info := _label(pn, 9, BAD.lerp(MUTE, 0.3) if downs > 0 else MUTE)
	var cls := str(p.get("class_name", ""))
	info.clip_text = true
	info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.text = Loc.f("%sLv %d · 쓰러짐 %d", [(cls + " · ") if cls != "" else "", int(p.get("level", 0)), downs])
	info.position = Vector2(6, 18)
	info.size = Vector2(w - 12, 13)


# ---------------------------------------------------------------- 연출

func _process(delta: float) -> void:
	if not _open:
		return
	_t += delta
	_apply()
	if not _finished and _t >= _tally_end:
		_end_tally()


## 지금 시간(_t)에 맞춰 모든 것을 그린다
func _apply() -> void:
	# 카드가 살짝 커지며 나타난다
	var ka := clampf(_t / 0.2, 0.0, 1.0)
	_card.modulate.a = ka
	_card.scale = Vector2.ONE * lerpf(0.92, 1.0, _ease_out(ka))
	var ticked := false
	for r: Dictionary in _rows:
		var k := clampf((_t - float(r.start)) / TALLY_DUR, 0.0, 1.0)
		var appear := clampf((_t - float(r.start) + 0.12) / 0.15, 0.0, 1.0)
		var row: Control = r.row
		row.modulate.a = appear
		var vl: Label = r.val
		var s := _fmt(r.kind, r.target, r.extra, _ease_out(k))
		if s != r.shown:
			if r.shown != "" and k < 1.0:
				ticked = true
			r.shown = s
			vl.text = s
		# 다 찬 순간 숫자가 톡 튄다
		var pop := clampf((_t - float(r.start) - TALLY_DUR) / 0.18, 0.0, 1.0)
		vl.pivot_offset = Vector2(vl.size.x, vl.size.y * 0.5)
		vl.scale = Vector2.ONE * (1.0 + 0.18 * sin(pop * PI)) if k >= 1.0 else Vector2.ONE
	if ticked and Time.get_ticks_msec() - _tick_ms >= 70:
		_tick_ms = Time.get_ticks_msec()
		_sfx("coin", -6.0)
	_apply_class_bar()
	# 도장과 버튼
	if _finished:
		var ks := clampf((_t - _tally_end) / 0.22, 0.0, 1.0)
		_stamp.scale = Vector2.ONE * lerpf(2.4, 1.0, _ease_out(ks))
		_stamp.modulate.a = ks
		_btn.modulate = Color(1, 1, 1, 1).lerp(Color(1.25, 1.15, 0.9), 0.5 + 0.5 * sin(_t * 4.0))
	else:
		_btn.modulate = Color(1, 1, 1, 0.45)
	_hint.text = Loc.t("누르면 정비로 갑니다") if _finished else Loc.t("누르면 건너뜁니다")


func _apply_class_bar() -> void:
	if _bar_fill == null:
		return
	var lv := int(_res.get("class_lv", 0))
	var lv_from := int(_res.get("class_lv_from", lv))
	var need := maxf(float(_res.get("class_need", 1)), 1.0)
	var cur := float(_res.get("class_xp", 0))
	var gain := float(_res.get("xp", 0))
	var cls := str(_res.get("class_name", ""))
	var leveled := lv_from < lv
	var w := _bar_bg.size.x - 2.0
	var k := clampf((_t - _bar_start) / (BAR_DUR * (1.6 if leveled else 1.0)), 0.0, 1.0)
	var ratio := 0.0
	var shown_lv := lv
	var hit := false
	if not leveled:
		var from := maxf(cur - gain, 0.0)
		ratio = lerpf(from, cur, _ease_out(k)) / need
	else:
		# 앞 0.55 는 이전 레벨 막대를 끝까지, 뒤는 새 레벨에서 지금까지
		if k < 0.55:
			ratio = lerpf(0.5, 1.0, k / 0.55)
			shown_lv = lv_from
		else:
			ratio = lerpf(0.0, cur / need, _ease_out((k - 0.55) / 0.45))
			hit = true
	_bar_fill.size.x = w * clampf(ratio, 0.0, 1.0)
	_class_num.text = "%d / %d" % [int(roundf(clampf(ratio, 0.0, 1.0) * need)), int(need)]
	if hit:
		_class_lab.text = "%s  Lv %d → %d!" % [cls, lv_from, lv]
		var pulse := 0.5 + 0.5 * sin(_t * 6.0)
		_class_lab.label_settings.font_color = GD.lerp(Color(1.0, 1.0, 0.8), pulse)
		_class_lab.label_settings.outline_color = Color(0.5, 0.05, 0.35)
		_bar_fill.color = GD
	else:
		_class_lab.text = "%s  Lv %d" % [cls, shown_lv]
		_class_lab.label_settings.font_color = Color(0.9, 0.87, 1.0)
		_bar_fill.color = MG
	_class_lab.modulate.a = clampf((_t - _bar_start + 0.2) / 0.2, 0.0, 1.0)
	_class_num.modulate.a = _class_lab.modulate.a
	_bar_bg.modulate.a = _class_lab.modulate.a


## k: 0..1 차오른 정도
func _fmt(kind: String, target: float, extra: float, k: float) -> String:
	var v := int(roundf(target * k))
	match kind:
		"time":
			return "%d:%02d" % [v / 60, v % 60]
		"plus":
			return "+%d" % v
		"lv":
			# extra = 지금 레벨, target = 이번에 오른 레벨 수
			var now := int(extra)
			return "Lv %d  (+%d)" % [now - int(target) + v, v] if now > 0 else "+%d" % v
		"coins":
			# extra = 보유 (없으면 -1)
			if extra < 0.0:
				return "+%d" % v
			return Loc.f("+%d  (보유 %d)", [v, int(extra) - int(target) + v])
	return "%d" % v


func _ease_out(k: float) -> float:
	return 1.0 - pow(1.0 - clampf(k, 0.0, 1.0), 3.0)


func _end_tally() -> void:
	_finished = true
	_t = maxf(_t, _tally_end)
	var lv := int(_res.get("class_lv", 0))
	var leveled := int(_res.get("class_lv_from", lv)) < lv
	var best := bool(_res.get("best_stage_new", false))
	_stamp.visible = best
	_apply()
	_sfx("levelup" if leveled or best else "chest", -4.0)


# ---------------------------------------------------------------- 입력

## 누르기 한 번: 집계 중이면 끝까지 건너뛰고, 끝났으면 닫는다
func _advance() -> void:
	if not _finished:
		_t = maxf(_t, _tally_end)
		_end_tally()
	else:
		_finish()


func _finish() -> void:
	if _done_sent:
		return
	_done_sent = true
	_sfx("select")
	close_ui()
	done.emit()


func _input(ev: InputEvent) -> void:
	if not _open:
		return
	if ev is InputEventMouseMotion:
		return # 커서 움직임은 그대로 둔다 (버튼 강조)
	var vp := get_viewport()
	if vp != null:
		vp.set_input_as_handled()
	var hit := false
	if ev is InputEventKey:
		var k: int = ev.physical_keycode
		hit = ev.pressed and not ev.echo and (k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE or k == KEY_ESCAPE)
	elif ev is InputEventMouseButton:
		# 터치는 마우스로 흉내 낸 이벤트로 온다 (ScreenTouch 까지 받으면 한 번 누르기가 두 번이 된다)
		hit = ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT
	elif ev is InputEventJoypadButton:
		hit = ev.is_action_pressed("confirm")
	if hit and Time.get_ticks_msec() - _open_ms >= GUARD_MS:
		_advance()


## 안드로이드 뒤로 버튼: 정비로 넘어간다 (부모 쪽 뒤로 처리도 is_open 을 먼저 봐야 한다)
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _open:
		_finish()


# ---------------------------------------------------------------- 도우미

## 효과음 (Sfx 자동 로드가 없을 때도 돌아가게 노드로 찾는다)
func _sfx(id: String, vol := 0.0) -> void:
	var s := get_node_or_null("/root/Sfx")
	if s != null and s.has_method("play"):
		s.call("play", id, vol)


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


func _line(pos: Vector2, sz: Vector2, c: Color, parent: Node = null) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.position = pos
	r.size = sz
	(parent if parent != null else _card).add_child(r)
	return r


func _button(parent: Node, text: String, c: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", c)
	b.add_theme_color_override("font_hover_color", c.lightened(0.25))
	b.add_theme_color_override("font_pressed_color", c.lightened(0.4))
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.09, 0.18, 0.98)
		sb.border_color = c if st == "hover" or st == "pressed" else c.darkened(0.35)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(6)
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	parent.add_child(b)
	return b


## 앵커 기준 위치(off)와 크기(sz)로 배치한다
func _place(c: Control, preset: int, off: Vector2, sz: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = off.x
	c.offset_top = off.y
	c.offset_right = off.x + sz.x
	c.offset_bottom = off.y + sz.y
