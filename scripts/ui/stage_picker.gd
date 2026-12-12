class_name StagePicker
extends Control
## 시작 스테이지 지도: 1~10 스테이지 노드를 길처럼 잇고, 고른 노드 아래에 정보 패널을 둔다.
## 혼자 하기(직업을 고른 다음 화면)와 협동 로비(방장만 고르고 참가자는 보기만)에서 같이 쓴다.
##  - 깬 스테이지: 금빛 테두리 + 별 (깬 가장 높은 난이도: 별 1 쉬움 · 2 보통 · 3 어려움 · 4 매우 어려움), 다음 도전 스테이지: 푸른 맥동, 잠긴 스테이지: 어둡게 + 자물쇠
##  - 5·10 스테이지는 큰 보스 노드(해골). 10 은 최종 보스
## 조작: ←→(키보드·패드 방향), 노드 클릭·터치. 확인(Enter·패드)은 이 위젯을 쓰는 화면이 받는다.

signal changed(n: int)
signal locked_pick(n: int) # 잠긴 스테이지를 눌렀다 (고르는 쪽이 안내를 띄운다)

const GOLD := Color(1.0, 0.79, 0.29)
const CYAN := Color(0.25, 0.89, 1.0)
const DIM := Color(0.34, 0.32, 0.44)
const RED := Color(1.0, 0.35, 0.5)
const TEXT := Color(0.88, 0.86, 0.95)
const SUB := Color(0.66, 0.64, 0.76)
const BOSS_NODES := [5, 10]

var selected := 1
var max_open := 1 # 고를 수 있는 끝 (깬 스테이지 + 1)
var cleared := 0 # 깬 스테이지 (이 번호까지 금빛)
var read_only := false # 협동 참가자: 보기만
var compact := false # 협동 로비: 낮은 길 + 한 줄 정보
var keys := true # 키보드·패드 입력을 받는가 (위에 다른 창이 열리면 끈다)
var party := 1 # 금화 보정 계산용 인원
var show_record := true # 최고 기록 (이 컴퓨터 저장 기준)
var hero_lv := 999 # 고른 캐릭터 레벨 (등급별 레벨 제한 안내용. 협동 로비는 방장 레벨)
var stars: Array = [] # 스테이지별 별 수 [1스테이지, ...] (협동 로비: 방장 저장 기준)

var _font: Font
var _panel: PanelContainer
var _portrait: TextureRect
var _title: Label
var _tag: Label
var _boss: Label
var _bonus: Label
var _record: Label
var _line: Label # 한 줄 정보 (compact)
var _bump := 0.0 # 고른 노드가 살짝 커졌다 돌아오는 연출


## 협동 로비처럼 낮게 쓸 때 길 높이와 한 줄 정보를 합친 높이
func path_h() -> float:
	return 46.0 if compact else 100.0


func setup(cleared_n: int, open_n: int, sel: int, compact_mode := false, read_only_mode := false) -> void:
	compact = compact_mode
	read_only = read_only_mode
	cleared = clampi(cleared_n, 0, Game.MAX_STAGE)
	max_open = clampi(open_n, 1, Game.MAX_STAGE)
	selected = clampi(sel, 1, max_open)
	if _title == null and _line == null:
		_build()
	_refresh_info()
	queue_redraw()


func set_state(cleared_n: int, open_n: int, sel: int) -> void:
	cleared = clampi(cleared_n, 0, Game.MAX_STAGE)
	max_open = clampi(open_n, 1, Game.MAX_STAGE)
	var s := clampi(sel, 1, max_open)
	if s != selected:
		_bump = 1.0
	selected = s
	_refresh_info()
	queue_redraw()


func _ready() -> void:
	_font = ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(queue_redraw)


func _build() -> void:
	if compact:
		_line = _label(self, 10, TEXT)
		_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_line.clip_text = true
		_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_line.set_anchors_preset(Control.PRESET_TOP_WIDE)
		_line.offset_top = path_h()
		_line.offset_bottom = path_h() + 14.0
		return
	# 정보 패널 (고른 노드 아래)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.06, 0.12, 0.96)
	sb.border_color = Color(0.3, 0.28, 0.42)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 12
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 6
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_panel.offset_left = 36
	_panel.offset_right = -36
	_panel.offset_top = path_h() + 10.0
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(h)
	# 보스 얼굴
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fs := StyleBoxFlat.new()
	fs.bg_color = Color(0.12, 0.1, 0.18)
	fs.border_color = Color(0.3, 0.28, 0.42)
	fs.set_border_width_all(1)
	fs.set_corner_radius_all(5)
	frame.add_theme_stylebox_override("panel", fs)
	frame.custom_minimum_size = Vector2(76, 76)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(frame)
	_portrait = TextureRect.new()
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait.custom_minimum_size = Vector2(74, 74)
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_portrait)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	_title = _label(top, 16, GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tag = _label(top, 11, CYAN)
	_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_boss = _label(v, 11, TEXT)
	_bonus = _label(v, 11, TEXT)
	_record = _label(v, 10, SUB)


func _label(parent: Node, sz: int, c: Color) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = sz
	ls.font_color = c
	ls.outline_size = 2
	ls.outline_color = Color(0.03, 0.02, 0.06)
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


static func boss_id(n: int) -> String:
	return Game.BOSS_ORDER[(n - 1) % Game.BOSS_ORDER.size()]


## 이 스테이지부터 시작할 때 보정: [레벨, 금화(한 사람)]
func bonus_of(n: int) -> Array:
	var g := 0
	for k in range(1, n):
		g += Equipment.stage_clear_gold(k, party)
	return [Game.CATCHUP_LEVEL[n - 1], g]


func _refresh_info() -> void:
	var n := selected
	var bid := boss_id(n)
	var bd: Dictionary = EnemyDefs.DEFS[bid]
	var map_name: String = StageDefs.STAGES["ruins"].name
	var b := bonus_of(n)
	# 2026-12-10: 레벨 보정 없이 키운 캐릭터 그대로 (b 는 예전 보정 값, 쓰지 않음)
	var bonus_txt := Loc.t("키운 그대로") if b.size() >= 0 else ""
	var boss_txt := (Loc.t("최종 보스 ") if n >= Game.MAX_STAGE else Loc.t("보스 ")) + Loc.t(String(bd.name))
	if compact:
		_line.text = Loc.f("%d스테이지 · %s · %s · %s", [n, map_name, boss_txt, bonus_txt])
		_line.label_settings.font_color = GOLD if n <= cleared else CYAN
		return
	var st := _state(n)
	var sc := star_count(n)
	_title.text = Loc.f("스테이지 %d  ·  %s", [n, map_name])
	_title.label_settings.font_color = GOLD if st == "clear" else (CYAN if st == "next" else SUB)
	_tag.text = {"clear": Loc.f("%s %s 깸", ["★".repeat(sc), Game.DIFFS[sc - 1].name]) if sc > 0 else Loc.t("★ 깬 스테이지"), "next": Loc.t("다음 도전"), "locked": Loc.t("잠김")}[st]
	_tag.label_settings.font_color = (Game.DIFFS[sc - 1].color if sc > 0 else GOLD) if st == "clear" else (CYAN if st == "next" else DIM)
	_boss.text = boss_txt + (Loc.t("  (보스 체력 +25%)") if n >= Game.MAX_STAGE else "")
	_boss.label_settings.font_color = RED if n in BOSS_NODES else TEXT
	_bonus.text = Loc.t("캐릭터  ") + bonus_txt + Loc.t(" (레벨 보정 없음)")
	var bt := Save.stage_best_time(n) if show_record else 0.0
	if n <= cleared:
		_record.text = (Loc.f("최고 기록 %d:%02d  (보스 처치까지)", [int(bt) / 60, int(bt) % 60]) if bt > 0.0 else Loc.t("깬 스테이지 (기록 없음)")) + "  ·  " + unlock_text(stars, n, hero_lv)
	else:
		_record.text = (Loc.t("아직 깨지 못한 스테이지 · 깨면 다음 스테이지가 열립니다") if n < Game.MAX_STAGE else Loc.t("깨면 완주! · 보통으로 깨면 어려움 1스테이지가 열립니다"))
	var tex_path: String = bd.get("art", bd.tex)
	_portrait.texture = load(tex_path)
	_portrait.modulate = Color.WHITE if st != "locked" else Color(0.15, 0.13, 0.2)


## 별 수: stars 가 있으면 그것, 없으면 깬 스테이지는 1개 (그리기만)
func star_count(n: int) -> int:
	if n > cleared:
		return 0
	if n - 1 < stars.size():
		return clampi(int(stars[n - 1]), 1, Game.DIFFS.size())
	return 1


## 사다리 (Save.max_diff_in): 이 스테이지에서 지금 고를 수 있는 가장 높은 난이도
static func unlock_text(st: Array, n: int, lv := 999) -> String:
	var mx := Save.max_diff_lv(st, n, lv)
	if mx >= Game.DIFFS.size() - 1:
		return Loc.t("매우 어려움 도전 가능")
	if mx >= 2:
		return Loc.t("어려움 도전 가능 · 매우 어려움: ") + Save.diff_reason(st, mx + 1, n, lv)
	return Loc.t("어려움: ") + Save.diff_reason(st, 2, n, lv)


func _state(n: int) -> String:
	if n <= cleared:
		return "clear"
	if n <= max_open:
		return "next"
	return "locked"


# ---------------------------------------------------------------- 그리기

func _node_pos(n: int) -> Vector2:
	var m := 22.0
	var w := size.x - m * 2.0
	var x := m + w * (n - 1) / float(Game.MAX_STAGE - 1)
	# 지도 길처럼 위아래로 굽이친다
	var amp := 5.0 if compact else 13.0
	var y := path_h() * (0.5 if compact else 0.52) + sin((n - 1) * 1.15) * amp
	return Vector2(x, y)


func _radius(n: int) -> float:
	var big: bool = n in BOSS_NODES
	if compact:
		return 11.0 if big else 8.0
	return 19.0 if big else 13.0


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_bump = maxf(_bump - delta * 4.0, 0.0)
		queue_redraw()


func _draw() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	# 길: 넓고 흐린 바탕 + 구간마다 상태 색
	var pts := PackedVector2Array()
	for n in range(1, Game.MAX_STAGE + 1):
		pts.append(_node_pos(n))
	draw_polyline(pts, Color(0.2, 0.17, 0.3, 0.6), 9.0 if not compact else 5.0, true)
	for n in range(1, Game.MAX_STAGE):
		var a := pts[n - 1]
		var b := pts[n]
		if n + 1 <= cleared:
			draw_line(a, b, GOLD, 2.5 if compact else 3.5, true)
		elif n + 1 <= max_open:
			draw_line(a, b, CYAN.lerp(GOLD, 0.25), 2.0, true)
		else:
			draw_dashed_line(a, b, DIM, 1.5, 4.0)
	# 노드
	for n in range(1, Game.MAX_STAGE + 1):
		_draw_node(n, pts[n - 1], t)
	# 고른 노드에서 정보 패널로 내려가는 꼭지
	if not compact and _panel != null:
		var p := pts[selected - 1]
		var top := path_h() + 10.0
		var c := GOLD if selected <= cleared else CYAN
		var x := clampf(p.x, 50.0, size.x - 50.0)
		draw_colored_polygon(PackedVector2Array([Vector2(x - 7, top + 1), Vector2(x + 7, top + 1), Vector2(x, top - 6)]), Color(0.07, 0.06, 0.12))
		draw_polyline(PackedVector2Array([Vector2(x - 7, top), Vector2(x, top - 6), Vector2(x + 7, top)]), c, 1.5, true)


func _draw_node(n: int, p: Vector2, t: float) -> void:
	var st := _state(n)
	var big: bool = n in BOSS_NODES
	var r := _radius(n)
	var sel := n == selected
	if sel:
		r *= 1.12 + 0.12 * _bump
	var col: Color = GOLD if st == "clear" else (CYAN if st == "next" else DIM)
	if big and st != "locked" and st != "clear":
		col = RED.lerp(CYAN, 0.35)
	# 다음 도전: 맥동하는 빛
	if st == "next":
		var k := 0.5 + 0.5 * sin(t * 4.0)
		draw_circle(p, r + 4.0 + 4.0 * k, Color(CYAN.r, CYAN.g, CYAN.b, 0.10 + 0.14 * (1.0 - k)))
		draw_arc(p, r + 3.0 + 4.0 * k, 0, TAU, 32, Color(CYAN.r, CYAN.g, CYAN.b, 0.55 * (1.0 - k)), 1.5, true)
	if sel:
		draw_circle(p, r + 5.0, Color(1, 1, 1, 0.08))
		draw_arc(p, r + 4.0, 0, TAU, 36, Color(1, 1, 1, 0.9), 1.5, true)
	var fill: Color
	match st:
		"clear":
			fill = Color(0.28, 0.19, 0.05)
		"next":
			fill = Color(0.06, 0.2, 0.26)
		_:
			fill = Color(0.07, 0.06, 0.11)
	if big and st != "locked":
		fill = fill.lerp(Color(0.3, 0.05, 0.12), 0.45)
	draw_circle(p, r, fill)
	draw_arc(p, r, 0, TAU, 36, col, 2.5 if st != "locked" else 1.5, true)
	if big:
		# 보스 노드: 해골 (10 은 왕관을 얹는다)
		_skull(p + Vector2(0, -0.5), r * 0.95, col if st != "locked" else DIM.lightened(0.15), fill)
		if n >= Game.MAX_STAGE:
			_crown(p + Vector2(0, -r - 4.0), r * 0.55, col if st != "locked" else DIM)
		var fs := 8 if compact else 11
		_text(str(n), p + Vector2(0, r + fs + 1.0), fs, col if st != "locked" else DIM)
	elif st == "locked":
		_lock(p, r * 0.9, DIM.lightened(0.2))
	else:
		_text(str(n), p + Vector2(0, (9 if compact else 14) * 0.36), 9 if compact else 14, Color.WHITE if st == "next" else GOLD)
	# 깬 스테이지: 별 (깬 난이도만큼, 노드 위에 한 줄). 10 은 왕관 위에
	if st == "clear":
		var sc := star_count(n)
		var ss := 4.2 if not compact else 2.8
		var gapx := ss * 2.1
		var y := p.y - r - ss - (2.0 if not compact else 1.0)
		if big and n >= Game.MAX_STAGE:
			y -= r * 0.55 + 4.0
		var c0: Color = Game.DIFFS[sc - 1].color if sc >= 3 else GOLD
		for k in sc:
			_star(Vector2(p.x + (k - (sc - 1) / 2.0) * gapx, y), ss, c0)


func _text(s: String, at: Vector2, fs: int, c: Color) -> void:
	var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string_outline(_font, Vector2(at.x - w / 2.0, at.y), Loc.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0.03, 0.02, 0.06))
	draw_string(_font, Vector2(at.x - w / 2.0, at.y), Loc.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)


func _skull(c: Vector2, s: float, col: Color, bg: Color) -> void:
	draw_circle(c + Vector2(0, -s * 0.12), s * 0.5, col)
	draw_rect(Rect2(c.x - s * 0.28, c.y + s * 0.18, s * 0.56, s * 0.3), col)
	draw_circle(c + Vector2(-s * 0.2, -s * 0.08), s * 0.14, bg)
	draw_circle(c + Vector2(s * 0.2, -s * 0.08), s * 0.14, bg)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, s * 0.06), c + Vector2(-s * 0.07, s * 0.18), c + Vector2(s * 0.07, s * 0.18)]), bg)
	for k in [-1, 0, 1]:
		var x: float = c.x + k * s * 0.13
		draw_line(Vector2(x, c.y + s * 0.3), Vector2(x, c.y + s * 0.48), bg, 1.0)


func _crown(c: Vector2, s: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-s, s * 0.4), c + Vector2(-s, -s * 0.3), c + Vector2(-s * 0.5, s * 0.05), c + Vector2(0, -s * 0.5),
		c + Vector2(s * 0.5, s * 0.05), c + Vector2(s, -s * 0.3), c + Vector2(s, s * 0.4)]), col)


func _lock(c: Vector2, s: float, col: Color) -> void:
	draw_arc(c + Vector2(0, -s * 0.12), s * 0.3, PI, TAU, 10, col, 1.5, true)
	draw_rect(Rect2(c.x - s * 0.42, c.y - s * 0.12, s * 0.84, s * 0.6), col)
	draw_circle(c + Vector2(0, s * 0.14), s * 0.1, Color(0.07, 0.06, 0.11))


func _star(c: Vector2, s: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		var a := -PI / 2.0 + k * PI / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * (s if k % 2 == 0 else s * 0.45))
	draw_colored_polygon(pts, col)
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.03, 0.02, 0.06), 1.0, true)


# ---------------------------------------------------------------- 입력

func step(d: int) -> void:
	if d > 0 and selected >= max_open and max_open < Game.MAX_STAGE:
		locked_pick.emit(max_open + 1)
		return
	var n := clampi(selected + d, 1, max_open)
	if n != selected:
		_pick(n)


func _pick(n: int) -> void:
	selected = n
	_bump = 1.0
	_refresh_info()
	queue_redraw()
	Sfx.play("select")
	changed.emit(n)


func _gui_input(ev: InputEvent) -> void:
	if read_only:
		return
	var pressed: bool = (ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed)
	if not pressed:
		return
	var at: Vector2 = ev.position
	for n in range(1, Game.MAX_STAGE + 1):
		if at.distance_to(_node_pos(n)) <= _radius(n) + 9.0:
			if n <= max_open and n != selected:
				_pick(n)
			elif n > max_open:
				locked_pick.emit(n)
			accept_event()
			return


func _unhandled_input(ev: InputEvent) -> void:
	if read_only or not keys or not is_visible_in_tree():
		return
	if ev.is_action_pressed("move_left", true) or ev.is_action_pressed("ui_left", true):
		step(-1)
		get_viewport().set_input_as_handled()
	elif ev.is_action_pressed("move_right", true) or ev.is_action_pressed("ui_right", true):
		step(1)
		get_viewport().set_input_as_handled()
