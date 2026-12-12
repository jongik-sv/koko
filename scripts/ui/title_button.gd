class_name TitleButton
extends Button
## 첫 화면의 큰 메뉴 버튼: 모서리를 깎은 돌 명판 + 왼쪽 둥근 휘장(아이콘) + 제목·작은 설명 + 오른쪽 표(금화 등).
## 마우스를 올리거나 키보드·패드로 고르면(포커스) 오른쪽으로 살짝 밀리며 테두리가 빛나고 왼쪽에 화살표가 뜬다.
## 마우스를 올리면 포커스도 옮겨서, 마우스와 키보드가 같은 '고른 버튼' 하나를 쓴다.
## 아이콘: sword(혼자) · tree(성장) · bag(상점·가방) · party(협동) · door(참가) · update(새 버전).
## 그림(icons/menu_*.png, 둥근 돌 휘장까지 그려짐)이 있으면 그것을, 없으면 도형으로 그린다

const CUT := 7.0 # 깎은 모서리
const SLIDE := 6.0 # 골랐을 때 밀리는 거리
## 아이콘 종류 -> 그림 (64×64, 가운데 둥근 휘장 지름 60)
const ICON_TEX := {
	"sword": "res://assets/sprites/icons/menu_solo.png", "tree": "res://assets/sprites/icons/menu_growth.png",
	"bag": "res://assets/sprites/icons/menu_bag.png", "party": "res://assets/sprites/icons/menu_room.png",
	"update": "res://assets/sprites/icons/menu_update.png",
}
static var _icon_tex := {}

var title := "":
	set(v):
		title = v
		queue_redraw()
var sub := "":
	set(v):
		sub = v
		queue_redraw()
var badge := "":
	set(v):
		badge = v
		queue_redraw()
var badge_coin := false # 표 앞에 금화 그림
var dot := false: # 빨간 알림 점 (성장: 배울 포인트·올릴 제단이 있다)
	set(v):
		dot = v
		queue_redraw()
var warn := false: # 빨간 경고 (가방 넘침)
	set(v):
		warn = v
		queue_redraw()
var accent := Color(0.25, 0.89, 1.0)
var icon_kind := ""
var title_size := 14
## 0 → 1: 처음 열릴 때 오른쪽에서 미끄러져 들어온다 (Tween 으로 올림)
var appear := 1.0:
	set(v):
		appear = v
		queue_redraw()

var _lit := 0.0 # 0 → 1: 고름 표시 (부드럽게)
var _t := 0.0
var _flash := 0.0 # 눌렀을 때 번쩍


func setup(t: String, s: String, kind: String, c: Color) -> TitleButton:
	title = t
	sub = s
	icon_kind = kind
	accent = c
	text = ""
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		add_theme_stylebox_override(st, empty)
	mouse_entered.connect(_on_hover)
	button_down.connect(func() -> void: _flash = 1.0)
	return self


## 마우스를 올리면 포커스를 가져온다. 단 주소 칸에 글을 쓰는 중이면 빼앗지 않는다.
func _on_hover() -> void:
	if disabled or has_focus():
		return
	var owner_now := get_viewport().gui_get_focus_owner()
	if owner_now is LineEdit:
		queue_redraw()
		return
	grab_focus()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var want := 1.0 if (has_focus() or is_hovered()) and not disabled else 0.0
	var busy := absf(_lit - want) > 0.001 or _flash > 0.0 or want > 0.0 or appear < 1.0 or dot
	_lit = move_toward(_lit, want, delta * 7.0)
	_flash = maxf(_flash - delta * 4.0, 0.0)
	_t += delta
	if busy:
		queue_redraw()


func _font() -> Font:
	return get_theme_font("font", "Label")


func _draw() -> void:
	var e := ease(_lit, -2.0)
	var a := clampf(appear, 0.0, 1.0)
	var ox := SLIDE * e + (1.0 - a) * 60.0
	var mod := a
	var w := size.x - SLIDE
	var h := size.y
	var col := Color(1.0, 0.38, 0.33) if warn else accent
	var o := Vector2(ox, 0)
	var shape := _plaque(o, w, h, CUT)
	# 빛 번짐 (고른 버튼)
	if e > 0.01:
		var pulse := 0.75 + 0.25 * sin(_t * 4.0)
		for i in 3:
			var g := float(i + 1) * 2.0
			draw_colored_polygon(_plaque(o - Vector2(g, g), w + g * 2.0, h + g * 2.0, CUT + g * 0.6),
				Color(col.r, col.g, col.b, 0.09 * e * pulse * mod))
	# 바탕: 어두운 돌, 위쪽이 조금 밝다
	var base := Color(0.075, 0.06, 0.11).lerp(Color(col.r * 0.2, col.g * 0.2, col.b * 0.24), 0.55 * e)
	base = base.lerp(Color(col.r * 0.45, col.g * 0.45, col.b * 0.45), _flash * 0.6)
	base.a = 0.93 * mod
	draw_colored_polygon(shape, base)
	var top := _plaque(o + Vector2(2, 2), w - 4, h * 0.45, CUT - 1.5)
	draw_colored_polygon(top, Color(1, 1, 1, (0.035 + 0.03 * e) * mod))
	# 테두리 두 겹: 바깥 금속선 + 안쪽 가는 선
	var edge := col.darkened(0.55).lerp(col, e)
	edge.a = mod
	draw_polyline(_closed(shape), edge, 1.5 if e > 0.5 else 1.0, true)
	var inner := _plaque(o + Vector2(3, 3), w - 6, h - 6, CUT - 2.0)
	draw_polyline(_closed(inner), Color(col.r, col.g, col.b, (0.12 + 0.25 * e) * mod), 1.0, true)
	# 지나가는 빛줄기 (고른 동안 천천히 반복)
	if e > 0.05:
		var span := w + 40.0
		var sx := fmod(_t * 140.0, span * 2.2) - 20.0
		if sx < span:
			var x0 := clampf(ox + sx, ox + CUT, ox + w - CUT)
			var x1 := clampf(ox + sx + 14.0, ox + CUT, ox + w - CUT)
			var x2 := clampf(ox + sx + 6.0, ox + CUT, ox + w - CUT)
			var x3 := clampf(ox + sx - 8.0, ox + CUT, ox + w - CUT)
			if x1 > x0 + 1.0 or x2 > x3 + 1.0:
				draw_colored_polygon(PackedVector2Array([Vector2(x0, 2), Vector2(x1, 2), Vector2(x2, h - 2), Vector2(x3, h - 2)]),
					Color(1, 1, 1, 0.07 * e * mod))
	# 왼쪽 화살표 (고른 버튼)
	if e > 0.05:
		var bob := sin(_t * 6.0) * 1.5
		var ax := ox - 7.0 + bob
		var ay := h * 0.5
		draw_colored_polygon(PackedVector2Array([Vector2(ax - 5, ay - 5), Vector2(ax + 1, ay), Vector2(ax - 5, ay + 5)]),
			Color(col.r, col.g, col.b, e * mod))
	var font := _font()
	var tx := ox + 12.0
	# 휘장 + 아이콘
	if icon_kind != "" and icon_kind != "door":
		var r := minf(h * 0.36, 14.0)
		var c := Vector2(ox + 8.0 + r, h * 0.5)
		var ic := col.lerp(Color.WHITE, 0.25 * e)
		ic.a = mod
		if icon_tex(icon_kind) != null:
			# 그림에 돌 휘장이 있다: 그림을 깔고 둘레에 버튼 색 테두리만
			var tc := col.lerp(Color.WHITE, 0.4 + 0.3 * e) # 그림은 어두운 칸이 많아 덜 물들인다
			tc.a = mod
			draw_icon(self, icon_kind, c, r + 1.5, tc)
			draw_arc(c, r + 1.0, 0.0, TAU, 28, Color(col.r, col.g, col.b, (0.35 + 0.55 * e) * mod), 1.5, true)
		else:
			draw_circle(c, r + 1.5, Color(0.02, 0.015, 0.04, 0.9 * mod))
			draw_circle(c, r, Color(col.r * 0.16, col.g * 0.16, col.b * 0.2, mod))
			draw_arc(c, r, 0.0, TAU, 28, Color(col.r, col.g, col.b, (0.55 + 0.45 * e) * mod), 1.5, true)
			draw_icon(self, icon_kind, c, r * 0.62, ic)
		if dot:
			# 알림 점: 휘장 오른쪽 위, 천천히 숨쉬듯
			var dp := c + Vector2(r * 0.75, -r * 0.75)
			var pl := 0.5 + 0.5 * sin(_t * 4.0)
			draw_circle(dp, 5.5 + pl, Color(1.0, 0.25, 0.3, 0.25 * mod))
			draw_circle(dp, 4.0, Color(0.05, 0.02, 0.03, mod))
			draw_circle(dp, 3.0, Color(1.0, 0.3, 0.35, mod))
		tx = c.x + r + 8.0
	# 글자
	var tcol := col.lerp(Color.WHITE, 0.35 + 0.4 * e)
	tcol.a = mod
	var scol := Color(0.72, 0.69, 0.82, 0.9 * mod)
	if warn:
		scol = Color(1.0, 0.45, 0.4, mod)
	var ts := title_size
	var bw := 0.0
	if badge != "":
		bw = font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + (14.0 if badge_coin else 0.0) + 12.0
	var avail := ox + w - tx - bw - 8.0
	if icon_kind == "door" or icon_kind == "":
		# 작은 버튼: 가운데 한 줄
		var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
		var cx := ox + (w - tw) * 0.5
		var by := (h + font.get_ascent(ts) - font.get_descent(ts)) * 0.5
		draw_string_outline(font, Vector2(cx, by), Loc.t(title), HORIZONTAL_ALIGNMENT_LEFT, -1, ts, 3, Color(0.02, 0.01, 0.04, mod))
		draw_string(font, Vector2(cx, by), Loc.t(title), HORIZONTAL_ALIGNMENT_LEFT, -1, ts, tcol)
		return
	if sub != "":
		var ty := h * 0.5 - 1.0
		draw_string_outline(font, Vector2(tx, ty), Loc.t(title), HORIZONTAL_ALIGNMENT_LEFT, avail, ts, 3, Color(0.02, 0.01, 0.04, mod))
		draw_string(font, Vector2(tx, ty), Loc.t(title), HORIZONTAL_ALIGNMENT_LEFT, avail, ts, tcol)
		draw_string(font, Vector2(tx, ty + 12.0), Loc.t(sub), HORIZONTAL_ALIGNMENT_LEFT, avail, 9, scol)
	else:
		var by := (h + font.get_ascent(ts) - font.get_descent(ts)) * 0.5
		draw_string_outline(font, Vector2(tx, by), Loc.t(title), HORIZONTAL_ALIGNMENT_LEFT, avail, ts, 3, Color(0.02, 0.01, 0.04, mod))
		draw_string(font, Vector2(tx, by), Loc.t(title), HORIZONTAL_ALIGNMENT_LEFT, avail, ts, tcol)
	# 오른쪽 표 (금화 120 / 가방 3 / 24)
	if badge != "":
		var bx := ox + w - bw - 4.0
		var brect := Rect2(bx, h * 0.5 - 9.0, bw, 18.0)
		draw_rect(brect, Color(0.0, 0.0, 0.0, 0.35 * mod))
		draw_rect(brect, Color(col.r, col.g, col.b, 0.3 * mod), false, 1.0)
		var bcol := Color(1.0, 0.45, 0.4, mod) if warn else Color(1.0, 0.86, 0.5, mod)
		var x := bx + 6.0
		if badge_coin:
			coin(self, Vector2(x + 5.0, h * 0.5), 5.0, mod)
			x += 14.0
		draw_string(font, Vector2(x, h * 0.5 + 4.0), Loc.t(badge), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, bcol)


## 모서리를 깎은 명판 모양
static func _plaque(o: Vector2, w: float, h: float, cut: float) -> PackedVector2Array:
	cut = minf(cut, h * 0.45)
	return PackedVector2Array([
		o + Vector2(cut, 0), o + Vector2(w - cut, 0), o + Vector2(w, cut), o + Vector2(w, h - cut),
		o + Vector2(w - cut, h), o + Vector2(cut, h), o + Vector2(0, h - cut), o + Vector2(0, cut)])


static func _closed(p: PackedVector2Array) -> PackedVector2Array:
	var q := p.duplicate()
	q.append(p[0])
	return q


static func coin(ci: CanvasItem, c: Vector2, r: float, a := 1.0) -> void:
	ci.draw_circle(c, r, Color(0.55, 0.36, 0.08, a))
	ci.draw_circle(c, r - 1.0, Color(1.0, 0.8, 0.3, a))
	ci.draw_circle(c + Vector2(-0.5, -0.5), r - 2.5, Color(1.0, 0.92, 0.6, a))
	ci.draw_rect(Rect2(c.x - 0.5, c.y - r + 2.0, 1.0, r * 2.0 - 4.0), Color(0.7, 0.48, 0.1, a))


## 아이콘 그림 (없으면 null). 한 번 읽어 둔다
static func icon_tex(kind: String) -> Texture2D:
	if not _icon_tex.has(kind):
		var p: String = ICON_TEX.get(kind, "")
		_icon_tex[kind] = load(p) if p != "" and ResourceLoader.exists(p) else null
	return _icon_tex[kind]


## 아이콘. c 가운데, s 반지름쯤. 그림이 있으면 휘장 반지름이 s 가 되게 깔고(색은 col 로 물들임), 없으면 도형
static func draw_icon(ci: CanvasItem, kind: String, c: Vector2, s: float, col: Color) -> void:
	var t := icon_tex(kind)
	if t != null:
		var d := roundf(s * 2.0 * t.get_width() / 60.0)
		if absf(d - t.get_width() * 0.5) <= 3.0:
			d = t.get_width() * 0.5 # 반 크기에 가까우면 딱 반으로 (점이 고르게)
		var sz := Vector2(d, d)
		ci.draw_texture_rect(t, Rect2((c - sz * 0.5).round(), sz), false, col)
		return
	var dark := Color(0.02, 0.015, 0.04, col.a)
	match kind:
		"sword":
			# 비스듬한 검: 날 + 가드 + 손잡이 + 머리
			ci.draw_set_transform(c, -PI * 0.25, Vector2.ONE)
			var k := s / 9.0
			ci.draw_colored_polygon(PackedVector2Array([Vector2(0, -11) * k, Vector2(2.2, -7) * k, Vector2(2.2, 4) * k,
				Vector2(-2.2, 4) * k, Vector2(-2.2, -7) * k]), col)
			ci.draw_line(Vector2(0, -8) * k, Vector2(0, 3) * k, dark, 1.0)
			ci.draw_rect(Rect2(Vector2(-6, 4) * k, Vector2(12, 2.4) * k), col)
			ci.draw_rect(Rect2(Vector2(-1.3, 6.4) * k, Vector2(2.6, 4) * k), col.darkened(0.3))
			ci.draw_circle(Vector2(0, 11.6) * k, 1.9 * k, col)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"tree":
			# 스킬트리: 뿌리에서 갈라지는 마디들, 꼭대기는 별
			var k := s / 9.0
			var root := c + Vector2(0, 9) * k
			var mid := c + Vector2(0, 1.5) * k
			var l := c + Vector2(-6.5, -3) * k
			var r := c + Vector2(6.5, -3) * k
			var tp := c + Vector2(0, -7.5) * k
			for seg: Array in [[root, mid], [mid, l], [mid, r], [mid, tp]]:
				ci.draw_line(seg[0], seg[1], col, maxf(1.5 * k, 1.0), true)
			ci.draw_circle(root, 2.0 * k, col)
			ci.draw_circle(mid, 2.2 * k, col)
			ci.draw_circle(l, 2.4 * k, col)
			ci.draw_circle(r, 2.4 * k, col)
			_star(ci, tp, 3.6 * k, col)
		"bag":
			# 자루 + 묶은 끈 + 금화
			var k := s / 9.0
			ci.draw_circle(c + Vector2(-1.5, 2.5) * k, 6.2 * k, col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -1) * k, c + Vector2(-3.5, -6) * k,
				c + Vector2(0.5, -6) * k, c + Vector2(2, -1) * k]), col)
			ci.draw_line(c + Vector2(-4.5, -3.5) * k, c + Vector2(1.5, -3.5) * k, dark, maxf(1.2 * k, 1.0))
			coin(ci, c + Vector2(5, 5) * k, 3.6 * k, col.a)
		"party":
			# 두 사람 (뒤에 깃발)
			var k := s / 9.0
			ci.draw_line(c + Vector2(6.5, 5) * k, c + Vector2(6.5, -9.5) * k, col.darkened(0.25), maxf(1.2 * k, 1.0))
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(6.5, -9.5) * k, c + Vector2(11, -7.5) * k,
				c + Vector2(6.5, -5.5) * k]), col.darkened(0.1))
			for p: Array in [[Vector2(-4.5, -2.5), 2.9], [Vector2(2.5, -1.0), 2.6]]:
				var hp: Vector2 = c + p[0] * k
				ci.draw_circle(hp, p[1] * k, col)
				var pts := PackedVector2Array()
				for i in 9:
					var ang := PI + PI * i / 8.0
					pts.append(hp + Vector2(cos(ang) * 4.6, 9.0 + sin(ang) * 5.0) * k)
				ci.draw_colored_polygon(pts, col)
		"update":
			# 새 버전 받기: 아래로 향한 화살표 + 받침
			var k := s / 9.0
			ci.draw_rect(Rect2(c + Vector2(-1.8, -9) * k, Vector2(3.6, 9) * k), col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -1) * k, c + Vector2(6, -1) * k,
				c + Vector2(0, 6) * k]), col)
			ci.draw_rect(Rect2(c + Vector2(-8, 7.5) * k, Vector2(16, 2.4) * k), col.darkened(0.15))


static func _star(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var ang := -PI * 0.5 + PI * i / 5.0
		var rr := r if i % 2 == 0 else r * 0.45
		pts.append(c + Vector2(cos(ang), sin(ang)) * rr)
	ci.draw_colored_polygon(pts, col)
