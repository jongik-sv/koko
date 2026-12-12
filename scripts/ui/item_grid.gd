extends RefCounted
## 디아블로식 장비 화면 조각들 (판 안 정비 화면 ShopUi 와 메뉴 상점·가방 ArmoryUi 가 같이 쓴다).
## class_name 없이 preload 로 쓴다:  const IG := preload("res://scripts/ui/item_grid.gd")
##   IG.Inv    : 캐릭터 장착 칸 5개(인형 모양) + 가방 칸(6열). 칸은 아이콘과 등급 색 테두리만 보인다
##   IG.Vendor : 상인 물건 칸 (아이콘 + 아래 값)
##   IG.Info   : 고른·가리킨 아이템 자세히 (이름, 등급·종류, 효과 한 줄씩, 설명, 값, 착용 중 비교, 버튼 두 개)
##   IG.Cell   : 네모 칸 하나. 누르기(손 떼는 순간)·오른쪽 누르기·가리키기·끌어 놓기를 신호로 알린다
##   IG.U      : 글자·버튼·아이콘 도우미 (static)
## 화면 조각은 그리기와 신호만 맡는다. 무엇을 살지·입을지는 쓰는 쪽이 정한다.
## 칸을 가리키는 이름: src = "slot"(장착 칸, key = 칸 이름) / "bag"(가방, key = 아이템 id) / "shop"(상인, key = 번호 문자열)
## 툴팁(tooltip_text)은 쓰지 않는다 (자세한 내용은 Info 칸에만).

const CY := Color(0.25, 0.89, 1.0)
const GD := Color(1.0, 0.79, 0.29)
const MG := Color(1.0, 0.31, 0.72)
const MUTE := Color(0.7, 0.68, 0.8)
const BAD := Color(1.0, 0.45, 0.45)
const OK := Color(0.45, 1.0, 0.55)
const GOOD_MOD := Color(0.62, 0.9, 1.0)
const BAD_MOD := Color(1.0, 0.5, 0.45)
const DESC_COL := Color(0.78, 0.72, 0.6)
const FRAME := Color(0.42, 0.36, 0.28) # 패널 테두리 (어두운 놋쇠)
const PANEL_BG := Color(0.06, 0.05, 0.08, 0.96)
const FONT_B := "res://assets/fonts/NanumGothic-Bold.ttf"
const FONT_R := "res://assets/fonts/NanumGothic-Regular.ttf"


# ================================================================ 도우미

class U:
	static var _fonts := {}

	static func font(regular := false) -> Font:
		var p: String = FONT_R if regular else FONT_B
		if not _fonts.has(p):
			_fonts[p] = load(p) if ResourceLoader.exists(p) else ThemeDB.fallback_font
		return _fonts[p]

	## 글줄 너비 (외곽선 포함)
	static func text_w(t: String, sz: int, regular := false, outline := 2) -> float:
		return font(regular).get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x + outline

	## 한국어 자동 줄바꿈은 글자 사이 아무 데서나 끊겨 '다' 한 글자만 남기도 한다.
	## 그래서 줄바꿈은 직접 한다: 너비를 넘으면 띄어쓰기(마침표 뒤 먼저)에서 나눈다. 한 줄에 한 글자만 남지 않는다
	static func fit_lines(t: String, sz: int, w: float, regular := false) -> Array[String]:
		var out: Array[String] = []
		var rest := Loc.t(t).strip_edges()
		var guard := 0
		while rest != "" and guard < 8:
			guard += 1
			if text_w(rest, sz, regular) <= w:
				out.append(rest)
				break
			# 들어가는 가장 긴 앞부분을 띄어쓰기에서 자른다 (". " 를 먼저 찾는다)
			var cut := -1
			var dot := rest.find(". ")
			if dot > 0 and text_w(rest.substr(0, dot + 1), sz, regular) <= w:
				cut = dot + 1
			if cut < 0:
				var i := rest.rfind(" ")
				while i > 0:
					if text_w(rest.substr(0, i), sz, regular) <= w:
						cut = i
						break
					i = rest.rfind(" ", i - 1)
			if cut <= 0:
				out.append(rest) # 띄어쓰기가 없으면 그대로 (Label 이 잘라 보인다)
				break
			out.append(rest.substr(0, cut).strip_edges())
			rest = rest.substr(cut).strip_edges()
		return out

	## 낱말 묶음(예: "체력 164")을 끊지 않고 줄에 채운다. 묶음 사이는 sep
	static func pack(tokens: Array, sz: int, w: float, sep := " · ") -> Array[String]:
		var out: Array[String] = []
		var cur := ""
		for t: Variant in tokens:
			var ts := Loc.t(str(t)).strip_edges()
			if ts == "":
				continue
			var nxt := ts if cur == "" else cur + sep + ts
			if cur != "" and text_w(nxt, sz) > w:
				out.append(cur)
				cur = ts
			else:
				cur = nxt
		if cur != "":
			out.append(cur)
		return out

	## 효과 -> [[글, 좋은 효과인가], ...] 한 효과에 한 줄 (Equipment.MOD_NAME 순서)
	static func mod_rows(mods: Variant) -> Array:
		var out: Array = []
		if not mods is Dictionary:
			return out
		var md: Dictionary = mods
		var keys: Array = []
		for k: String in Equipment.MOD_NAME:
			if md.has(k):
				keys.append(k)
		for k: Variant in md:
			if not Equipment.MOD_NAME.has(str(k)):
				keys.append(str(k))
		for k: String in keys:
			var v: Variant = md[k]
			if not (v is int or v is float):
				continue
			var s := Equipment._describe_one(k, v)
			if s != "":
				out.append([s, float(v) > 0.0])
		return out

	static func label(parent: Node, sz: int, c: Color, outline := 2, regular := false) -> Label:
		var l := Label.new()
		var ls := LabelSettings.new()
		ls.font_size = sz
		ls.font_color = c
		ls.outline_size = outline
		ls.outline_color = Color(0.02, 0.015, 0.04)
		if regular:
			ls.font = font(true)
		l.label_settings = ls
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if parent != null:
			parent.add_child(l)
		return l

	static func button(parent: Node, text: String, c: Color, cb: Callable, fsz := 11) -> Button:
		var b := Button.new()
		b.text = text
		b.focus_mode = Control.FOCUS_NONE
		b.clip_text = true
		b.add_theme_font_size_override("font_size", fsz)
		b.add_theme_color_override("font_color", c)
		b.add_theme_color_override("font_hover_color", c.lightened(0.25))
		b.add_theme_color_override("font_pressed_color", c.lightened(0.4))
		b.add_theme_color_override("font_disabled_color", Color(0.42, 0.4, 0.48))
		for st in ["normal", "hover", "pressed", "disabled"]:
			var sb := StyleBoxFlat.new()
			var on: bool = st == "hover" or st == "pressed"
			sb.bg_color = Color(0.14, 0.1, 0.09, 0.97) if on else Color(0.09, 0.07, 0.08, 0.96)
			sb.border_color = c if on else c.darkened(0.55)
			sb.set_border_width_all(2 if on else 1)
			sb.set_corner_radius_all(3)
			b.add_theme_stylebox_override(st, sb)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.pressed.connect(cb)
		if parent != null:
			parent.add_child(b)
		return b

	static func set_btn_color(b: Button, c: Color) -> void:
		b.add_theme_color_override("font_color", c)
		b.add_theme_color_override("font_hover_color", c.lightened(0.25))
		for st in ["normal", "hover", "pressed"]:
			var sb: StyleBoxFlat = b.get_theme_stylebox(st)
			if sb != null:
				sb.border_color = c if st != "normal" else c.darkened(0.55)

	## 디아블로풍 패널 (어두운 바탕 + 놋쇠 테두리 두 겹)
	static func panel_box(c := FRAME) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new()
		sb.bg_color = PANEL_BG
		sb.border_color = c
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(2)
		sb.shadow_color = Color(0, 0, 0, 0.5)
		sb.shadow_size = 3
		return sb

	static func panel(parent: Node, pos: Vector2, sz: Vector2, c := FRAME) -> Panel:
		var p := Panel.new()
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_theme_stylebox_override("panel", panel_box(c))
		p.position = pos
		p.size = sz
		if parent != null:
			parent.add_child(p)
		return p

	static func place(c: Control, pos: Vector2, sz: Vector2) -> void:
		c.position = pos
		c.size = sz

	## 아이템 아이콘. 그림 파일이 없으면 종류 모양(검·갑옷·목걸이·반지)을 그린다
	static func make_icon(item: Dictionary, sz: float) -> Control:
		var path := str(item.get("icon", ""))
		if path != "" and not bool(item.get("empty", false)) and ResourceLoader.exists(path):
			var tex := TextureRect.new()
			tex.texture = load(path)
			tex.custom_minimum_size = Vector2(sz, sz)
			tex.size = Vector2(sz, sz)
			tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
			return tex
		# 빈 장착 칸: 종류별 자리 표시 그림 (2026-12-09, 사용자: "아이템 칸 모양도 이미지로"). 없으면 도형
		if bool(item.get("empty", false)):
			var sp := Equipment.ICON_DIR + "slot_%s.png" % Equipment.kind_of(str(item.get("slot", "weapon")))
			if ResourceLoader.exists(sp):
				var st := TextureRect.new()
				st.texture = load(sp)
				st.custom_minimum_size = Vector2(sz, sz)
				st.size = Vector2(sz, sz)
				st.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				st.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				st.mouse_filter = Control.MOUSE_FILTER_IGNORE
				st.modulate = Color(1, 1, 1, 0.55)
				return st
		var g := Glyph.new()
		g.kind = Equipment.kind_of(str(item.get("slot", "weapon")))
		g.tier = Equipment.tier_of(item)
		g.base = str(item.get("base", ""))
		g.empty = bool(item.get("empty", false))
		g.custom_minimum_size = Vector2(sz, sz)
		g.size = Vector2(sz, sz)
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return g


# ================================================================ 그림 없는 아이콘

## 그림 파일이 없는 장비 (또는 빈 칸 자리 표시): 종류마다 도형 하나. 피를 빠는 장비는 핏방울
class Glyph extends Control:
	var kind := "weapon"
	var tier := 0
	var base := ""
	var empty := false

	func _draw() -> void:
		var s := minf(size.x, size.y)
		var o := (size - Vector2(s, s)) * 0.5
		var c := o + Vector2(s, s) * 0.5
		var h := float(abs(hash(base)) % 1000) / 1000.0
		var tc: Color = Equipment.tier_color(tier)
		var acc := Color.from_hsv(h, 0.5, 1.0) if not empty else Color(0.32, 0.3, 0.36, 0.8)
		var metal := Color(0.85, 0.82, 0.72) if not empty else acc
		var blood := base in ["n_blood_pendant", "r_vampire_ring", "w_blood_axe"]
		if blood and not empty:
			acc = Color(0.85, 0.1, 0.16)
		match kind:
			"weapon":
				draw_set_transform(c, -PI * 0.25)
				var bl := Color(0.85, 0.88, 0.95) if not empty else acc
				draw_rect(Rect2(-s * 0.06, -s * 0.36, s * 0.12, s * 0.42), bl)
				draw_colored_polygon(PackedVector2Array([Vector2(-s * 0.06, -s * 0.36), Vector2(s * 0.06, -s * 0.36), Vector2(0, -s * 0.44)]), bl)
				draw_rect(Rect2(-s * 0.18, s * 0.06, s * 0.36, s * 0.06), acc)
				draw_rect(Rect2(-s * 0.04, s * 0.12, s * 0.08, s * 0.16), Color(0.5, 0.33, 0.2) if not empty else acc)
				draw_circle(Vector2(0, s * 0.31), s * 0.05, acc)
				draw_set_transform(Vector2.ZERO)
			"armor":
				var pts := PackedVector2Array()
				for p: Vector2 in [Vector2(-0.3, -0.26), Vector2(-0.12, -0.32), Vector2(0, -0.22), Vector2(0.12, -0.32), Vector2(0.3, -0.26),
						Vector2(0.24, 0.0), Vector2(0.22, 0.32), Vector2(-0.22, 0.32), Vector2(-0.24, 0.0)]:
					pts.append(c + p * s)
				draw_colored_polygon(pts, acc.darkened(0.55) if not empty else Color(0.12, 0.11, 0.14))
				var outline := pts.duplicate()
				outline.append(pts[0])
				draw_polyline(outline, acc, 1.2)
				draw_line(c + Vector2(0, -0.2) * s, c + Vector2(0, 0.3) * s, acc, 1.0)
			"legs":
				# 바지: 허리띠 + 두 다리 (그림이 없거나 빈 칸일 때)
				var lp := PackedVector2Array()
				for p: Vector2 in [Vector2(-0.24, -0.3), Vector2(0.24, -0.3), Vector2(0.26, 0.34), Vector2(0.06, 0.34),
						Vector2(0, -0.02), Vector2(-0.06, 0.34), Vector2(-0.26, 0.34)]:
					lp.append(c + p * s)
				draw_colored_polygon(lp, acc.darkened(0.55) if not empty else Color(0.12, 0.11, 0.14))
				var lo := lp.duplicate()
				lo.append(lp[0])
				draw_polyline(lo, acc, 1.2)
				draw_line(c + Vector2(-0.24, -0.2) * s, c + Vector2(0.24, -0.2) * s, acc, 1.0)
			"hands":
				# 장갑: 손바닥 + 손가락 넷 + 엄지
				var hc := acc.darkened(0.55) if not empty else Color(0.12, 0.11, 0.14)
				draw_rect(Rect2(c + Vector2(-0.2, -0.06) * s, Vector2(0.38, 0.34) * s), hc)
				for k in 4:
					draw_rect(Rect2(c + Vector2(-0.2 + k * 0.095, -0.3) * s, Vector2(0.08, 0.26) * s), hc)
				draw_rect(Rect2(c + Vector2(0.18, -0.02) * s, Vector2(0.12, 0.08) * s), hc)
				draw_rect(Rect2(c + Vector2(-0.22, 0.22) * s, Vector2(0.42, 0.08) * s), acc)
			"feet":
				# 신발: 장화 한 짝
				var bp := PackedVector2Array()
				for p: Vector2 in [Vector2(-0.18, -0.32), Vector2(0.06, -0.32), Vector2(0.06, 0.1), Vector2(0.3, 0.16),
						Vector2(0.3, 0.3), Vector2(-0.2, 0.3)]:
					bp.append(c + p * s)
				draw_colored_polygon(bp, acc.darkened(0.55) if not empty else Color(0.12, 0.11, 0.14))
				var bo := bp.duplicate()
				bo.append(bp[0])
				draw_polyline(bo, acc, 1.2)
			"ring":
				var r := s * 0.22
				draw_arc(c + Vector2(0, 0.08) * s, r, 0.0, TAU, 20, metal, maxf(1.5, s * 0.07))
				var gem := PackedVector2Array()
				for p: Vector2 in [Vector2(0, -0.32), Vector2(0.1, -0.2), Vector2(0, -0.08), Vector2(-0.1, -0.2)]:
					gem.append(c + p * s)
				draw_colored_polygon(gem, acc)
				if not empty:
					draw_circle(c + Vector2(-0.03, -0.24) * s, s * 0.025, Color(1, 1, 1, 0.8))
			_: # amulet
				draw_arc(c + Vector2(0, -0.14) * s, s * 0.22, PI * 1.05, PI * 1.95, 12, metal, 1.2)
				draw_arc(c + Vector2(0, -0.14) * s, s * 0.22, PI * 0.05, PI * 0.95, 12, metal, 1.2)
				if blood and not empty:
					# 핏방울: 위가 뾰족한 물방울
					var drop := PackedVector2Array()
					for i in 13:
						var a := PI * float(i) / 12.0
						drop.append(c + Vector2(cos(a) * 0.14, 0.14 + sin(a) * 0.14) * s)
					drop.append(c + Vector2(0, -0.16) * s)
					draw_colored_polygon(drop, acc)
					draw_circle(c + Vector2(-0.05, 0.12) * s, s * 0.03, Color(1, 0.8, 0.8, 0.8))
				else:
					var gem := PackedVector2Array()
					for p: Vector2 in [Vector2(0, -0.1), Vector2(0.15, 0.08), Vector2(0, 0.3), Vector2(-0.15, 0.08)]:
						gem.append(c + p * s)
					draw_colored_polygon(gem, acc)
					if not empty:
						draw_circle(c + Vector2(-0.04, 0.04) * s, s * 0.03, Color(1, 1, 1, 0.8))
		if not empty and tier >= 3:
			draw_rect(Rect2(o + Vector2(1, 1), Vector2(s - 2, s - 2)), Color(tc.r, tc.g, tc.b, 0.18), false, 1.0)


# ================================================================ 칸 하나

class Cell extends Control:
	signal clicked(cell: Control) ## 왼쪽 누르기 (손 뗄 때. 끌기로 바뀌면 보내지 않는다)
	signal alt(cell: Control) ## 오른쪽 누르기
	signal hovered(cell: Control, on: bool)
	signal dropped(data: Dictionary, cell: Control)
	signal quick(cell: Control) ## Shift + 왼쪽 누르기 (바로 팔기)

	var src := ""
	var key := ""
	var item: Dictionary = {}
	var empty_kind := "" # 빈 장착 칸에 흐리게 그릴 종류 (weapon/armor/amulet/ring)
	var selected := false
	var locked := false # 가방 칸 수를 넘는 칸 (못 씀)
	var dim := false # 살 수 없음 등
	var marked := false # 강조 (끌어 놓을 수 있는 칸 등)
	var can_drop: Callable # (data, cell) -> bool
	var _hover := false
	var _press := false
	var _icon: Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true
		mouse_entered.connect(func() -> void:
			_hover = true
			queue_redraw()
			hovered.emit(self, true))
		mouse_exited.connect(func() -> void:
			_hover = false
			queue_redraw()
			hovered.emit(self, false))
		resized.connect(_layout_icon)

	## 아이템 바꾸기 (같은 것이면 아이콘을 다시 만들지 않는다)
	func set_item(it: Dictionary, ek := "") -> void:
		var same := str(it.get("id", "")) == str(item.get("id", "")) and str(it.get("base", "")) == str(item.get("base", "")) \
			and int(it.get("tier", -1)) == int(item.get("tier", -1)) and ek == empty_kind and _icon != null
		item = it
		empty_kind = ek
		if not same:
			if _icon != null:
				_icon.queue_free()
				_icon = null
			if not it.is_empty():
				_icon = U.make_icon(it, 10.0)
			elif ek != "":
				_icon = U.make_icon({"slot": ek, "tier": 0, "empty": true}, 10.0)
			if _icon != null:
				add_child(_icon)
				_layout_icon()
		queue_redraw()

	func _layout_icon() -> void:
		if _icon == null:
			return
		var pad := maxf(3.0, size.x * 0.1)
		_icon.position = Vector2(pad, pad)
		_icon.size = size - Vector2(pad, pad) * 2.0
		_icon.custom_minimum_size = Vector2.ZERO
		_icon.modulate = Color(1, 1, 1, 0.45) if (dim and not item.is_empty()) else Color.WHITE

	func refresh() -> void:
		_layout_icon()
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var has := not item.is_empty()
		var tc: Color = Equipment.tier_color(Equipment.tier_of(item)) if has else Color(0.3, 0.27, 0.25)
		var bg := Color(0.05, 0.04, 0.06, 0.95)
		# 2026-12-10 (사용자: "아이템의 등급에 따라 배경색을 지정해줘. 지금은 테두리만 되어 있어서 어떤 등급인지 잘 모르겠어"):
		# 칸 배경을 등급 색으로 채우고(일반 회색·희귀 파랑·영웅 보라·전설 주황·신화 빨강), 가운데를 조금 밝게
		var glow := Color(0, 0, 0, 0)
		if has:
			var k := 0.2 if Equipment.tier_of(item) == 0 else 0.34
			bg = Color(tc.r * k, tc.g * k, tc.b * k, 0.97)
			glow = Color(tc.r, tc.g, tc.b, 0.16 if Equipment.tier_of(item) == 0 else 0.26)
		if locked:
			bg = Color(0.02, 0.02, 0.03, 0.9)
			glow.a = 0.0
		if _hover and not locked:
			bg = bg.lightened(0.1)
		draw_rect(r, bg)
		if glow.a > 0.0:
			draw_rect(r.grow(-minf(size.x, size.y) * 0.16), glow)
			draw_rect(r.grow(-minf(size.x, size.y) * 0.3), Color(glow.r, glow.g, glow.b, glow.a * 0.8))
		if locked:
			for i in 3:
				var x := size.x * (0.25 + 0.25 * i)
				draw_line(Vector2(x - size.x * 0.2, size.y), Vector2(x + size.x * 0.2, 0), Color(0.16, 0.14, 0.16), 1.0)
		# 테두리: 안쪽 어두운 줄 + 등급 색
		var bc := tc if has else Color(0.26, 0.23, 0.21)
		if dim and has:
			bc = bc.darkened(0.45)
		if marked:
			bc = OK
		var bw := 2.0 if (has and Equipment.tier_of(item) >= 1) else 1.0
		draw_rect(r.grow(-bw * 0.5), bc, false, bw)
		if selected or _hover:
			var hc := Color(1.0, 0.95, 0.75) if selected else Color(1, 1, 1, 0.35)
			draw_rect(r.grow(-1.0), hc, false, 2.0 if selected else 1.0)
			if selected:
				# 네 귀퉁이 꺾쇠
				var k := minf(size.x, size.y) * 0.28
				for cx: float in [0.0, size.x]:
					for cy: float in [0.0, size.y]:
						var sx := 1.0 if cx == 0.0 else -1.0
						var sy := 1.0 if cy == 0.0 else -1.0
						draw_line(Vector2(cx, cy), Vector2(cx + sx * k, cy), GD, 2.0)
						draw_line(Vector2(cx, cy), Vector2(cx, cy + sy * k), GD, 2.0)

	func _gui_input(ev: InputEvent) -> void:
		if locked:
			return
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_press = true
				elif _press:
					_press = false
					if Rect2(Vector2.ZERO, size).has_point(mb.position):
						if mb.shift_pressed and not item.is_empty():
							quick.emit(self)
						else:
							clicked.emit(self)
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
				alt.emit(self)
				accept_event()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_DRAG_BEGIN:
			_press = false # 끌기가 시작되면 손을 떼도 누르기가 아니다

	func _get_drag_data(_at: Vector2) -> Variant:
		if item.is_empty() or locked or dim:
			return null
		_press = false
		var pv := U.make_icon(item, size.x)
		pv.modulate = Color(1, 1, 1, 0.8)
		var holder := Control.new()
		holder.add_child(pv)
		pv.position = -size * 0.5
		set_drag_preview(holder)
		return {"ig_src": src, "ig_key": key}

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		if not data is Dictionary or not (data as Dictionary).has("ig_src") or not can_drop.is_valid():
			return false
		return bool(can_drop.call(data, self))

	func _drop_data(_at: Vector2, data: Variant) -> void:
		dropped.emit(data, self)


# ================================================================ 캐릭터 인형 + 가방

## 인형 뒤 실루엣 (어둡게)
class DollBg extends Control:
	func _draw() -> void:
		var w := size.x
		var c := Color(0.16, 0.13, 0.13)
		var l := Color(0.24, 0.2, 0.17)
		var cx := w * 0.5
		# 머리·몸·팔·다리
		draw_circle(Vector2(cx, 14), 9, c)
		var body := PackedVector2Array([Vector2(cx - 26, 32), Vector2(cx + 26, 32), Vector2(cx + 20, 86), Vector2(cx - 20, 86)])
		draw_colored_polygon(body, c)
		draw_line(Vector2(cx - 26, 34), Vector2(cx - 58, 64), c, 8.0)
		draw_line(Vector2(cx + 26, 34), Vector2(cx + 58, 64), c, 8.0)
		draw_line(Vector2(cx - 12, 86), Vector2(cx - 16, 112), c, 9.0)
		draw_line(Vector2(cx + 12, 86), Vector2(cx + 16, 112), c, 9.0)
		# 장식선
		draw_line(Vector2(8, 2), Vector2(w - 8, 2), l, 1.0)
		draw_line(Vector2(8, size.y - 1), Vector2(w - 8, size.y - 1), l, 1.0)


class Inv extends Control:
	signal cell_clicked(src: String, key: String)
	signal cell_alt(src: String, key: String)
	signal cell_hover(src: String, key: String, on: bool)
	signal cell_drop(from_src: String, from_key: String, to_src: String, to_key: String)
	signal cell_quick(src: String, key: String)

	const W := 252.0
	const H := 268.0
	const BAG_COLS := 6
	const BAG_ROWS := 4
	const BAG_CELL := 32.0
	const BAG_GAP := 3.0
	## 장착 칸 자리 (인형 영역 252x112 안): 목걸이 위, 무기 왼손, 갑옷 몸, 반지 아래 양쪽
	const SLOT_RECT := {
		"amulet": Rect2(111, 4, 30, 30),
		"weapon": Rect2(46, 36, 40, 40),
		"armor": Rect2(106, 36, 40, 40),
		"hands": Rect2(168, 40, 34, 34),
		"legs": Rect2(94, 80, 30, 30),
		"feet": Rect2(128, 80, 30, 30),
		"ring1": Rect2(46, 82, 28, 28),
		"ring2": Rect2(178, 82, 28, 28),
	}

	var char_name: Label
	var char_lv: Label
	var run_lv: Label

	## 직업 이름·직업 레벨(성장 화면의 레벨), 판 안이면 이번 판 레벨도
	func refresh_char() -> void:
		var cid: String = str(Save.data.get("last_class", "mage"))
		var rl := -1
		var tree := Engine.get_main_loop() as SceneTree
		var g: Node = tree.current_scene if tree != null else null
		if g != null and g.get("local_player") != null:
			var p: Node = g.get("local_player")
			cid = str(p.get("class_id"))
			rl = int(p.get("level"))
		if not ClassDefs.DEFS.has(cid):
			return
		char_name.text = str(ClassDefs.DEFS[cid].name)
		# 판 안에서는 지금 캐릭터 레벨 (캐릭터가 판이 끝나도 남으므로 「이번 판 Lv」 따로 두지 않는다)
		char_lv.text = "Lv %d" % (rl if rl > 0 else Save.hero_level(cid))
		run_lv.text = ""

	## (from_src, from_key, to_src, to_key) -> bool. 쓰는 쪽이 정한다 (없으면 끌어 놓기 없음)
	var can_drop_fn: Callable
	var slot_cells := {} # 칸 -> Cell
	var bag_cells: Array = [] # Cell
	var head: Label
	var _scroll: ScrollContainer
	var _grid: GridContainer
	## 가방 쪽 (24칸씩). 쪽 단추로 넘긴다
	const PAGE := 24
	var page := 0
	var _bag_all: Array = []
	var _cap := 0
	var _page_btns: Array = [] # Button
	var bag_cell := BAG_CELL

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(W, H)
		custom_minimum_size = Vector2(W, H)
		var bgp := U.panel(self, Vector2.ZERO, Vector2(W, H))
		bgp.name = "Bg"
		# 캐릭터: 직업 이름과 레벨 (2026-12-09, 사용자: "캐릭터 창에 캐릭터 Lv 이 나와야해")
		char_name = U.label(self, 10, Color(0.88, 0.86, 0.95))
		U.place(char_name, Vector2(8, 4), Vector2(100, 13))
		char_lv = U.label(self, 13, GD)
		U.place(char_lv, Vector2(8, 16), Vector2(100, 16))
		run_lv = U.label(self, 9, Color(0.45, 0.88, 1.0))
		run_lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		U.place(run_lv, Vector2(W - 108, 6), Vector2(100, 12))
		refresh_char()
		var doll := DollBg.new()
		doll.mouse_filter = Control.MOUSE_FILTER_IGNORE
		U.place(doll, Vector2(0, 2), Vector2(W, 112))
		add_child(doll)
		for slot: String in Equipment.SLOTS:
			var c := _new_cell("slot", slot)
			var r: Rect2 = SLOT_RECT[slot]
			U.place(c, r.position + Vector2(0, 2), r.size)
			add_child(c)
			slot_cells[slot] = c
		head = U.label(self, 8, MUTE)
		U.place(head, Vector2(10, 116), Vector2(W - 20 - 4 * 22, 11))
		_scroll = ScrollContainer.new()
		_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
		add_child(_scroll)
		_place_grid()
		_grid = GridContainer.new()
		_grid.columns = BAG_COLS
		_grid.add_theme_constant_override("h_separation", int(BAG_GAP))
		_grid.add_theme_constant_override("v_separation", int(BAG_GAP))
		_grid.mouse_filter = Control.MOUSE_FILTER_PASS
		_scroll.add_child(_grid)

	func _place_grid() -> void:
		var gw := BAG_COLS * bag_cell + (BAG_COLS - 1) * BAG_GAP
		var gh := BAG_ROWS * bag_cell + (BAG_ROWS - 1) * BAG_GAP
		U.place(_scroll, Vector2((W - gw) * 0.5, 128), Vector2(gw + 8, gh))

	## 높이를 바꾼다 (장비 화면은 아래까지 쓴다). 남는 높이만큼 가방 칸을 키운다
	func set_height(h: float) -> void:
		size = Vector2(W, h)
		custom_minimum_size = size
		(get_node("Bg") as Control).size = size
		bag_cell = floorf(minf((h - 128.0 - 6.0 - (BAG_ROWS - 1) * BAG_GAP) / BAG_ROWS, (W - 20.0 - (BAG_COLS - 1) * BAG_GAP) / BAG_COLS))
		bag_cell = maxf(bag_cell, BAG_CELL)
		_place_grid()
		for c in _grid.get_children():
			(c as Control).custom_minimum_size = Vector2(bag_cell, bag_cell)

	func _new_cell(src: String, key: String) -> Cell:
		var c := Cell.new()
		c.src = src
		c.key = key
		c.clicked.connect(func(cc: Control) -> void: cell_clicked.emit(cc.src, cc.key))
		c.alt.connect(func(cc: Control) -> void: cell_alt.emit(cc.src, cc.key))
		c.quick.connect(func(cc: Control) -> void: cell_quick.emit(cc.src, cc.key))
		c.hovered.connect(func(cc: Control, on: bool) -> void: cell_hover.emit(cc.src, cc.key, on))
		c.dropped.connect(func(d: Dictionary, cc: Control) -> void: cell_drop.emit(str(d.ig_src), str(d.ig_key), cc.src, cc.key))
		c.can_drop = func(d: Dictionary, cc: Control) -> bool:
			return can_drop_fn.is_valid() and bool(can_drop_fn.call(str(d.ig_src), str(d.ig_key), cc.src, cc.key))
		return c

	## worn: 칸 -> 아이템, bag: 가방에 보일 아이템들 (안 입은 것), cap: 쓸 수 있는 가방 칸 수
	func set_data(worn: Dictionary, bag: Array, cap: int) -> void:
		for slot: String in Equipment.SLOTS:
			var it: Variant = worn.get(slot)
			var c: Cell = slot_cells[slot]
			c.set_item(it if it is Dictionary else {}, Equipment.kind_of(slot))
		_bag_all = bag
		_cap = cap
		_render_page()

	func pages() -> int:
		return maxi(int(ceil(float(maxi(Equipment.BAG_MAX, _bag_all.size())) / PAGE)), 1)

	func set_page(k: int) -> void:
		k = clampi(k, 0, pages() - 1)
		if k != page:
			page = k
			_render_page()

	## 쪽 단추 (1·2·3·4): 오른쪽 위 '가방' 글 줄. 쪽마다 든 수가 있으면 밝게
	func _refresh_page_btns() -> void:
		var n := pages()
		while _page_btns.size() < n:
			var k := _page_btns.size()
			var b := U.button(self, str(k + 1), CY, func() -> void: set_page(k), 8)
			_page_btns.append(b)
		for k in _page_btns.size():
			var b: Button = _page_btns[k]
			b.visible = k < n
			U.place(b, Vector2(W - 10 - (n - k) * 22, 114), Vector2(20, 14))
			var has := _bag_all.slice(k * PAGE, k * PAGE + PAGE).any(func(it: Variant) -> bool: return it is Dictionary and not (it as Dictionary).is_empty())
			U.set_btn_color(b, GD if k == page else (CY if has else MUTE))

	func _render_page() -> void:
		page = clampi(page, 0, pages() - 1)
		_refresh_page_btns()
		var bag: Array = _bag_all.slice(page * PAGE, page * PAGE + PAGE)
		var base := page * PAGE
		var cells := PAGE
		while bag_cells.size() < cells:
			var c := _new_cell("bag", "")
			c.custom_minimum_size = Vector2(bag_cell, bag_cell)
			_grid.add_child(c)
			bag_cells.append(c)
		while bag_cells.size() > cells:
			var c: Cell = bag_cells.pop_back()
			c.queue_free()
		for i in bag_cells.size():
			var c: Cell = bag_cells[i]
			var it: Dictionary = bag[i] if i < bag.size() and bag[i] is Dictionary else {}
			c.key = str(it.get("id", "")) if not it.is_empty() else "#%d" % (base + i)
			c.locked = it.is_empty() and base + i >= _cap
			c.selected = false # 쪽이 바뀌면 고른 표시는 Ctl 이 다시 그린다
			c.set_item(it)
			c.refresh()

	## 고른 칸 표시 (src·key 가 같은 칸만)
	func set_sel(src: String, key: String) -> void:
		for c: Cell in slot_cells.values() + bag_cells:
			var s := c.src == src and c.key == key and key != ""
			if s != c.selected:
				c.selected = s
				c.queue_redraw()

	## 고른 아이템을 끼울 수 있는 장착 칸을 초록 테두리로
	func set_marks(slots: Array) -> void:
		for slot: String in slot_cells:
			var c: Cell = slot_cells[slot]
			var m := slot in slots
			if m != c.marked:
				c.marked = m
				c.queue_redraw()

	## 가방 칸 번호 i 의 아이템 id ("" = 빈 칸)
	func bag_key(i: int) -> String:
		if i < 0 or i >= bag_cells.size():
			return ""
		var c: Cell = bag_cells[i]
		return "" if c.item.is_empty() else c.key

	func bag_index(id: String) -> int:
		for i in bag_cells.size():
			var c: Cell = bag_cells[i]
			if c.key == id and not c.item.is_empty():
				return i
		return -1

	func ensure_visible(id: String) -> void:
		for k in _bag_all.size():
			if _bag_all[k] is Dictionary and str(_bag_all[k].get("id", "")) == id:
				set_page(k / PAGE)
				break
		var i := bag_index(id)
		if i >= 0:
			_scroll.ensure_control_visible(bag_cells[i])


# ================================================================ 창고 (쪽 넘기는 칸 묶음)

## 창고 (2026-12-12, 사용자: "캐릭터별 장비 이동은 창고가 필요하겠다"): 모든 직업이 같이 쓰는 칸.
## 칸 i = 창고 칸 번호 i (빈 칸 key = "#i"). Inv 와 같은 신호를 보낸다 (Ctl.bind_grid)
class Grid extends Control:
	signal cell_clicked(src: String, key: String)
	signal cell_alt(src: String, key: String)
	signal cell_hover(src: String, key: String, on: bool)
	signal cell_drop(from_src: String, from_key: String, to_src: String, to_key: String)
	signal cell_quick(src: String, key: String)

	var src := "stash"
	var cols := 4
	var rows := 6
	var cell := 34.0
	const GAP := 3.0
	var can_drop_fn: Callable
	var cells: Array = [] # Cell
	var head: Label
	var page := 0
	var _all: Array = []
	var _page_btns: Array = []
	var _box: Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		head = U.label(self, 9, GD)
		U.place(head, Vector2(0, 0), Vector2(100, 13))
		_box = Control.new()
		_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_box)

	func per_page() -> int:
		return cols * rows

	## 칸 크기를 넓이에 맞춘다
	func fit(w: float, h: float) -> void:
		size = Vector2(w, h)
		cell = floorf(minf((w - (cols - 1) * GAP) / cols, (h - 18.0 - (rows - 1) * GAP) / rows))
		var gw := cols * cell + (cols - 1) * GAP
		U.place(_box, Vector2((w - gw) * 0.5, 18), Vector2(gw, rows * cell + (rows - 1) * GAP))
		for i in cells.size():
			_place_cell(cells[i], i)

	func _place_cell(c: Cell, i: int) -> void:
		U.place(c, Vector2((i % cols) * (cell + GAP), floori(i / float(cols)) * (cell + GAP)), Vector2(cell, cell))

	func pages() -> int:
		return maxi(int(ceil(float(_all.size()) / per_page())), 1)

	## items: 칸 번호 = 배열 번호 ({} = 빈 칸)
	func set_items(items: Array) -> void:
		_all = items
		_render()

	func set_page(k: int) -> void:
		k = clampi(k, 0, pages() - 1)
		if k != page:
			page = k
			_render()

	func _render() -> void:
		page = clampi(page, 0, pages() - 1)
		var n := pages()
		while _page_btns.size() < n:
			var k := _page_btns.size()
			_page_btns.append(U.button(self, str(k + 1), CY, func() -> void: set_page(k), 8))
		for k in _page_btns.size():
			var b: Button = _page_btns[k]
			b.visible = k < n
			U.place(b, Vector2(size.x - (n - k) * 22, 0), Vector2(20, 14))
			var has := _all.slice(k * per_page(), k * per_page() + per_page()).any(func(it: Variant) -> bool: return it is Dictionary and not (it as Dictionary).is_empty())
			U.set_btn_color(b, GD if k == page else (CY if has else MUTE))
		while cells.size() < per_page():
			var c := Cell.new()
			c.src = src
			c.clicked.connect(func(cc: Control) -> void: cell_clicked.emit(cc.src, cc.key))
			c.alt.connect(func(cc: Control) -> void: cell_alt.emit(cc.src, cc.key))
			c.quick.connect(func(cc: Control) -> void: cell_quick.emit(cc.src, cc.key))
			c.hovered.connect(func(cc: Control, on: bool) -> void: cell_hover.emit(cc.src, cc.key, on))
			c.dropped.connect(func(d: Dictionary, cc: Control) -> void: cell_drop.emit(str(d.ig_src), str(d.ig_key), cc.src, cc.key))
			c.can_drop = func(d: Dictionary, cc: Control) -> bool:
				return can_drop_fn.is_valid() and bool(can_drop_fn.call(str(d.ig_src), str(d.ig_key), cc.src, cc.key))
			_place_cell(c, cells.size())
			_box.add_child(c)
			cells.append(c)
		var base := page * per_page()
		for i in cells.size():
			var c: Cell = cells[i]
			var it: Dictionary = _all[base + i] if base + i < _all.size() and _all[base + i] is Dictionary else {}
			c.key = str(it.get("id", "")) if not it.is_empty() else "#%d" % (base + i)
			c.selected = false
			c.set_item(it)
			c.refresh()

	func set_sel(s: String, key: String) -> void:
		for c: Cell in cells:
			var on := s == src and c.key == key and key != ""
			if on != c.selected:
				c.selected = on
				c.queue_redraw()

	func ensure_visible(id: String) -> void:
		for k in _all.size():
			if _all[k] is Dictionary and str(_all[k].get("id", "")) == id:
				set_page(k / per_page())
				return


# ================================================================ 상인 물건 칸

class Vendor extends Control:
	signal cell_clicked(src: String, key: String)
	signal cell_alt(src: String, key: String)
	signal cell_hover(src: String, key: String, on: bool)

	const CELL := 40.0
	const COLS := 3
	const COL_W := 50.0
	const ROW_H := 56.0

	var cells: Array = [] # Cell
	var prices: Array = [] # Label
	var keys: Array = [] # Label

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## offers: 아이템 배열 (빈 {} 또는 sold = 판매됨), price_of(item) -> [글, 색], buyable(item) -> bool
	func set_offers(offers: Array, price_of: Callable, buyable: Callable) -> void:
		while cells.size() < offers.size():
			var i := cells.size()
			var c := Cell.new()
			c.src = "shop"
			c.key = str(i)
			c.clicked.connect(func(cc: Control) -> void: cell_clicked.emit(cc.src, cc.key))
			c.alt.connect(func(cc: Control) -> void: cell_alt.emit(cc.src, cc.key))
			c.hovered.connect(func(cc: Control, on: bool) -> void: cell_hover.emit(cc.src, cc.key, on))
			var col := i % COLS
			var row := floori(i / float(COLS))
			var x := col * COL_W + (COL_W - CELL) * 0.5
			U.place(c, Vector2(x, row * ROW_H), Vector2(CELL, CELL))
			add_child(c)
			var k := U.label(c, 8, GD, 2)
			k.text = str(i + 1)
			U.place(k, Vector2(3, 1), Vector2(10, 10))
			var p := U.label(self, 8, GD, 2)
			p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			U.place(p, Vector2(col * COL_W - 4, row * ROW_H + CELL + 2), Vector2(COL_W + 8, 11))
			cells.append(c)
			prices.append(p)
			keys.append(k)
		for i in cells.size():
			var c: Cell = cells[i]
			var p: Label = prices[i]
			var has := i < offers.size()
			c.visible = has
			p.visible = has
			if not has:
				continue
			var it: Dictionary = offers[i] if offers[i] is Dictionary else {}
			var sold := it.is_empty() or bool(it.get("sold", false))
			if sold:
				c.set_item({})
				c.dim = false
				p.text = Loc.t("판매됨")
				p.label_settings.font_color = MUTE.darkened(0.3)
			else:
				var pr: Array = price_of.call(it)
				c.dim = not bool(buyable.call(it))
				c.set_item(it)
				p.text = str(pr[0])
				p.label_settings.font_color = pr[1]
			c.refresh()

	func set_sel(src: String, key: String) -> void:
		for c: Cell in cells:
			var s := src == "shop" and c.key == key
			if s != c.selected:
				c.selected = s
				c.queue_redraw()


# ================================================================ 자세히 보기

class Info extends Control:
	signal primary_pressed
	signal secondary_pressed

	const PAD := 7.0
	const MOD_SZ := 9
	const DESC_SZ := 9
	const SMALL := 8

	var bg: Panel
	var _icon_box: Control
	var _name: Label
	var _tier: Label
	var _state: Label
	var _body: VBoxContainer
	var _body_avail := 0.0 # 본문에 쓸 수 있는 높이 (VBox 는 내용만큼 늘어나 size 로는 넘침을 못 본다)
	var _sep: ColorRect
	var primary: Button
	var secondary: Button

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## 크기를 정한 뒤 한 번 부른다
	func build(sz: Vector2) -> void:
		size = sz
		custom_minimum_size = sz
		bg = U.panel(self, Vector2.ZERO, sz)
		_icon_box = Control.new()
		_icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		U.place(_icon_box, Vector2(PAD, PAD), Vector2(32, 32))
		add_child(_icon_box)
		_name = U.label(self, 11, Color.WHITE)
		_name.clip_text = true
		_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		U.place(_name, Vector2(PAD + 38, PAD - 1), Vector2(sz.x - PAD * 2 - 38, 14))
		_tier = U.label(self, SMALL, MUTE)
		U.place(_tier, Vector2(PAD + 38, PAD + 14), Vector2(sz.x - PAD * 2 - 38, 10))
		_state = U.label(self, SMALL, OK)
		U.place(_state, Vector2(PAD + 38, PAD + 24), Vector2(sz.x - PAD * 2 - 38, 10))
		_sep = ColorRect.new()
		_sep.color = FRAME.darkened(0.2)
		_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
		U.place(_sep, Vector2(PAD, PAD + 37), Vector2(sz.x - PAD * 2, 1))
		add_child(_sep)
		_body = VBoxContainer.new()
		_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_body.add_theme_constant_override("separation", 0)
		_body.clip_contents = true
		add_child(_body)
		primary = U.button(self, "", CY, func() -> void: primary_pressed.emit(), 10)
		U.place(primary, Vector2(PAD - 2, sz.y - 52), Vector2(sz.x - PAD * 2 + 4, 23))
		secondary = U.button(self, "", GD, func() -> void: secondary_pressed.emit(), 9)
		U.place(secondary, Vector2(PAD - 2, sz.y - 26), Vector2(sz.x - PAD * 2 + 4, 20))

	func _clear_body() -> void:
		for c in _body.get_children():
			_body.remove_child(c)
			c.queue_free()
		for c in _icon_box.get_children():
			_icon_box.remove_child(c)
			c.queue_free()

	func _body_w() -> float:
		return size.x - PAD * 2

	func _line(t: String, sz: int, c: Color, regular := false) -> Label:
		var l := U.label(_body, sz, c, 2, regular)
		l.text = t
		l.clip_text = true
		l.custom_minimum_size = Vector2(_body_w(), sz + 3)
		return l

	func _gap(h: float) -> void:
		var g := Control.new()
		g.custom_minimum_size = Vector2(1, h)
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_body.add_child(g)

	## 효과 한 줄씩 (좋은 것 하늘색, 나쁜 것 붉은색)
	func _mods(mods: Variant, sz: int, indent := "") -> void:
		var rows := U.mod_rows(mods)
		if rows.is_empty():
			_line(indent + Loc.t("효과 없음"), sz, MUTE)
		for r: Array in rows:
			_line(indent + str(r[0]), sz, GOOD_MOD if bool(r[1]) else BAD_MOD)

	## 효과를 줄마다 하나씩이 아니라 " · " 로 이어 몇 줄로 (본문이 넘칠 때. 반지 두 개 비교 등)
	func _mods_packed(mods: Variant, sz: int, indent := "") -> void:
		var rows := U.mod_rows(mods)
		if rows.is_empty():
			_line(indent + Loc.t("효과 없음"), sz, MUTE)
		var good: Array = []
		var bad: Array = []
		for r: Array in rows:
			(good if bool(r[1]) else bad).append(str(r[0]))
		for grp: Array in [[good, GOOD_MOD], [bad, BAD_MOD]]:
			if (grp[0] as Array).is_empty():
				continue
			for ln: String in U.pack(grp[0], sz, _body_w() - 2 - U.text_w(indent, sz)):
				_line(indent + ln, sz, grp[1])

	## 본문 내용 높이 (줄·틈 최소 높이 합)
	func _body_need() -> float:
		var h := 0.0
		for c in _body.get_children():
			if c is Control:
				h += (c as Control).get_combined_minimum_size().y
		return h

	## 버튼 줄 수에 맞춰 버튼 자리와 본문 높이를 정한다. top = 본문 시작 y
	func _layout_body(top: float) -> void:
		var bottom := size.y - PAD
		var bw := size.x - PAD * 2 + 4
		if primary.visible and secondary.visible:
			U.place(primary, Vector2(PAD - 2, size.y - 52), Vector2(bw, 23))
			U.place(secondary, Vector2(PAD - 2, size.y - 26), Vector2(bw, 20))
			bottom = size.y - 56.0
		elif primary.visible:
			U.place(primary, Vector2(PAD - 2, size.y - 30), Vector2(bw, 23))
			bottom = size.y - 34.0
		elif secondary.visible:
			U.place(secondary, Vector2(PAD - 2, size.y - 26), Vector2(bw, 20))
			bottom = size.y - 30.0
		_body_avail = maxf(10.0, bottom - top)
		U.place(_body, Vector2(PAD, top), Vector2(_body_w(), _body_avail))

	## 아이템 자세히.
	## o: state(글), state_col, value(글), value_col, compare: [{"label": 글, "item": 아이템}], note(글), note_col,
	##    primary(글, 비면 숨김), primary_col, primary_off(bool), secondary(글), secondary_col
	## compact: 0 = 보통, 1 = 비교 효과를 이어 쓰기, 2 = 이 아이템 효과도 이어 쓰기 (본문이 넘치면 한 단계씩 올려 다시 그린다)
	func show_item(item: Dictionary, o: Dictionary, compact := 0) -> void:
		_clear_body()
		var t := Equipment.tier_of(item)
		var tc := Equipment.tier_color(t)
		bg.add_theme_stylebox_override("panel", U.panel_box(tc.darkened(0.45)))
		var ic := U.make_icon(item, 32.0)
		_icon_box.add_child(ic)
		ic.position = Vector2.ZERO
		ic.size = Vector2(32, 32)
		for n: Control in [_name, _tier, _state, _sep]:
			n.visible = true
		U.place(_name, Vector2(PAD + 38, PAD - 1), Vector2(size.x - PAD * 2 - 38, 14))
		_sep.position = Vector2(PAD, PAD + 37)
		_name.text = Loc.t(str(item.get("name", "?")))
		_name.label_settings.font_color = tc
		_tier.text = Loc.f("%s · %s · 아이템 Lv %d", [Equipment.tier_name(t), Equipment.slot_name(str(item.get("slot", ""))), int(item.get("ilvl", 1))])
		_tier.label_settings.font_color = tc.lerp(MUTE, 0.4)
		_state.text = str(o.get("state", ""))
		_state.label_settings.font_color = o.get("state_col", OK)
		if compact >= 2:
			_mods_packed(item.get("mods", {}), MOD_SZ)
		else:
			_mods(item.get("mods", {}), MOD_SZ)
		var desc := str(item.get("desc", ""))
		if desc != "":
			_gap(3)
			for ln: String in U.fit_lines(desc, DESC_SZ, _body_w() - 2, true):
				_line(ln, DESC_SZ, DESC_COL, true)
		var v := str(o.get("value", ""))
		if v != "":
			_gap(3)
			_line(v, SMALL, o.get("value_col", GD))
		var note := str(o.get("note", ""))
		if note != "":
			for ln: String in U.fit_lines(note, SMALL, _body_w() - 2):
				_line(ln, SMALL, o.get("note_col", MUTE))
		var cmp: Array = o.get("compare", [])
		for cpi: Variant in cmp:
			if not cpi is Dictionary:
				continue
			var cd: Dictionary = cpi
			_gap(4)
			var sep := ColorRect.new()
			sep.color = Color(0.25, 0.22, 0.2)
			sep.custom_minimum_size = Vector2(_body_w(), 1)
			sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_body.add_child(sep)
			_gap(2)
			var ci: Dictionary = cd.get("item", {})
			if ci.is_empty():
				_line(Loc.f("%s: 비어 있음", str(cd.get("label", ""))), SMALL, MUTE)
				continue
			var hl := _line("%s: %s" % [str(cd.get("label", "")), Loc.t(str(ci.get("name", "?")))], SMALL, Equipment.tier_color(Equipment.tier_of(ci)))
			hl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			if compact >= 1:
				_mods_packed(ci.get("mods", {}), SMALL, "  ")
			else:
				_mods(ci.get("mods", {}), SMALL, "  ")
		_buttons(o)
		_layout_body(PAD + 41.0)
		# 2026-12-12 반지는 입은 것 둘을 비교해 본문이 넘쳐 잘렸다 (사용자 제보) → 넘치면 이어 쓰기로 다시
		if compact < 2 and _body_need() > _body_avail + 0.5:
			show_item(item, o, compact + 1)

	## 아이템이 아닌 글 (안내, 장비 효과 합계 등). rows: [[글, 색, 크기?], ...]
	func show_text(title: String, title_col: Color, rows: Array, o := {}) -> void:
		_clear_body()
		bg.add_theme_stylebox_override("panel", U.panel_box())
		for n: Control in [_tier, _state]:
			n.visible = false
		_name.visible = title != ""
		_sep.visible = title != ""
		_name.text = title
		_name.label_settings.font_color = title_col
		U.place(_name, Vector2(PAD, PAD - 1), Vector2(size.x - PAD * 2, 14))
		for r: Variant in rows:
			if not r is Array or (r as Array).is_empty():
				_gap(5)
				continue
			var sz: int = r[2] if r.size() > 2 else MOD_SZ
			var lines := U.fit_lines(str(r[0]), sz, _body_w() - 2)
			for ln: String in lines:
				_line(ln, sz, r[1] if r.size() > 1 else MUTE)
		_buttons(o)
		_sep.position = Vector2(PAD, PAD + 15)
		_layout_body(PAD + 19.0 if title != "" else PAD)

	func _buttons(o: Dictionary) -> void:
		var p := str(o.get("primary", ""))
		primary.visible = p != ""
		primary.text = p
		U.set_btn_color(primary, o.get("primary_col", CY))
		primary.disabled = bool(o.get("primary_off", false))
		var s := str(o.get("secondary", ""))
		secondary.visible = s != ""
		secondary.text = s
		U.set_btn_color(secondary, o.get("secondary_col", GD))


# ================================================================ 고르기·가리키기·끌어 놓기 흐름 (두 화면이 같이 쓴다)

## 화면 조각(Inv·Vendor·Info)을 묶어 고르기 상태를 맡는다. 무엇을 할지는 쓰는 쪽 Callable 이 정한다.
##   한 번 누르기 = 고르기 (Info 에 자세히 + 버튼). 고른 것을 한 번 더 누르기·오른쪽 누르기 = 주 동작 (사기·입기·벗기)
##   가방 장비를 고른 채 초록 테두리 장착 칸을 누르면 그 칸에 입는다 (반지 1·2 고르기). 입은 장비를 고른 채 빈 가방 칸을 누르면 벗는다
##   끌어 놓기도 같은 규칙 (drop_ok / drop_do). 마우스를 올리면 그 아이템을 미리 보인다 (버튼 없이)
class Ctl extends RefCounted:
	var inv: Inv
	var vendor: Vendor
	var info: Info
	var sel_src := ""
	var sel_key := ""
	var sel_id := "" # 고른 아이템 id (입기·벗기로 자리가 바뀌어도 따라간다)
	var hov_src := ""
	var hov_key := ""
	var item_at: Callable # (src, key) -> Dictionary  ({} = 없음)
	var opts_for: Callable # (src, key, item) -> Dictionary  (Info.show_item 의 o)
	var empty_info: Callable # (src, key) -> void  (고른 것이 없거나 빈 칸: 쓰는 쪽이 info.show_text)
	var act: Callable # (src, key) -> void  주 동작
	var act2: Callable # (src, key) -> void  두 번째 동작 (팔기)
	var drop_ok: Callable # (from_src, from_key, to_src, to_key) -> bool
	var drop_do: Callable # (from_src, from_key, to_src, to_key) -> void
	var sfx: Callable # () -> void
	var quick: Callable # (src, key) -> void  Shift+누르기 (바로 팔기)
	var enabled: Callable # () -> bool  (화면이 열려 있고 입력을 받는가)
	var grid: Grid # 창고 (없을 수 있다)

	func bind(i: Inv, v: Vendor, f: Info) -> void:
		inv = i
		vendor = v
		info = f
		if vendor != null:
			vendor.cell_clicked.connect(click)
			vendor.cell_alt.connect(alt)
			vendor.cell_hover.connect(hover)
		_bind_cells(inv)
		info.primary_pressed.connect(func() -> void:
			if _on() and not _it(sel_src, sel_key).is_empty():
				act.call(sel_src, sel_key))
		info.secondary_pressed.connect(func() -> void:
			if _on() and not _it(sel_src, sel_key).is_empty() and act2.is_valid():
				act2.call(sel_src, sel_key))

	## 가방·창고 칸 묶음의 신호를 잇는다 (Inv 와 Grid 는 같은 신호를 낸다)
	func _bind_cells(g: Control) -> void:
		g.cell_clicked.connect(click)
		g.cell_alt.connect(alt)
		g.cell_hover.connect(hover)
		g.cell_quick.connect(func(s: String, k: String) -> void:
			_no_hover()
			if _on() and quick.is_valid():
				quick.call(s, k))
		g.cell_drop.connect(func(fs: String, fk: String, ts: String, tk: String) -> void:
			_no_hover()
			if _on() and drop_ok.call(fs, fk, ts, tk):
				drop_do.call(fs, fk, ts, tk))
		g.set("can_drop_fn", func(fs: String, fk: String, ts: String, tk: String) -> bool:
			return _on() and drop_ok.is_valid() and bool(drop_ok.call(fs, fk, ts, tk)))

	func bind_grid(g: Grid) -> void:
		grid = g
		_bind_cells(g)

	func _on() -> bool:
		return not enabled.is_valid() or bool(enabled.call())

	func _it(src: String, key: String) -> Dictionary:
		if src == "" or key == "":
			return {}
		var it: Variant = item_at.call(src, key)
		return it if it is Dictionary else {}

	## 터치는 손을 떼도 '나가기'가 안 올 수 있다: 누르거나 놓을 때 가리키기를 지운다 (누른 칸이 곧 고른 칸)
	func _no_hover() -> void:
		hov_src = ""
		hov_key = ""

	func click(src: String, key: String) -> void:
		_no_hover()
		if not _on():
			return
		var it := _it(src, key)
		var cur := _it(sel_src, sel_key)
		# 고른 장비를 다른 칸으로 옮기기 (가방 -> 맞는 장착 칸, 장착 -> 빈 가방 칸·다른 반지 칸). 상인 물건은 버튼·끌기로만 산다
		if not cur.is_empty() and sel_src != "shop" and not (src == sel_src and key == sel_key):
			var to_ok: bool = (src == "slot" and Equipment.fits(cur, key)) or (src in ["bag", "stash"] and it.is_empty())
			if to_ok and drop_ok.is_valid() and bool(drop_ok.call(sel_src, sel_key, src, key)):
				drop_do.call(sel_src, sel_key, src, key)
				return
		if src == sel_src and key == sel_key and not it.is_empty():
			act.call(src, key)
			return
		select(src, key)
		if sfx.is_valid():
			sfx.call()

	func alt(src: String, key: String) -> void:
		_no_hover()
		if not _on() or _it(src, key).is_empty():
			return
		select(src, key)
		act.call(src, key)

	func hover(src: String, key: String, on: bool) -> void:
		if on:
			hov_src = src
			hov_key = key
		else: # 나가기 다음에 들어가기가 온다. 칸 key 가 그새 바뀌었을 수 있으니 늘 지운다
			hov_src = ""
			hov_key = ""
		refresh_info()

	func select(src: String, key: String) -> void:
		sel_src = src
		sel_key = key
		sel_id = str(_it(src, key).get("id", ""))
		_marks()
		refresh_info()

	func clear() -> void:
		sel_src = ""
		sel_key = ""
		sel_id = ""
		hov_src = ""
		hov_key = ""
		_marks()

	## 자료가 바뀐 뒤: 고른 아이템을 id 로 다시 찾는다 (입으면 장착 칸으로, 벗으면 가방으로 따라간다)
	func refresh() -> void:
		if sel_id != "" and str(_it(sel_src, sel_key).get("id", "")) != sel_id:
			var found := false
			for s: String in Equipment.SLOTS:
				if str(_it("slot", s).get("id", "")) == sel_id:
					sel_src = "slot"
					sel_key = s
					found = true
					break
			for g: String in ["bag", "stash"]:
				if not found and not _it(g, sel_id).is_empty():
					sel_src = g
					sel_key = sel_id
					found = true
			if not found:
				if sel_src == "slot":
					sel_id = "" # 칸은 그대로 고른 채 (비었음)
				else:
					clear()
		_marks()
		refresh_info()

	func _marks() -> void:
		if inv != null:
			inv.set_sel(sel_src, sel_key)
			var cur := _it(sel_src, sel_key)
			inv.set_marks(Equipment.slots_for(cur) if (sel_src in ["bag", "stash"] and not cur.is_empty()) else [])
		if vendor != null:
			vendor.set_sel(sel_src, sel_key)
		if grid != null:
			grid.set_sel(sel_src, sel_key)

	func refresh_info() -> void:
		if info == null:
			return
		var src := sel_src
		var key := sel_key
		var preview := false
		if hov_src != "" and not (hov_src == sel_src and hov_key == sel_key) and not _it(hov_src, hov_key).is_empty():
			src = hov_src
			key = hov_key
			preview = true
		var it := _it(src, key)
		if it.is_empty():
			empty_info.call(src, key)
			return
		var o: Dictionary = opts_for.call(src, key, it)
		if preview:
			o.primary = ""
			o.secondary = ""
		info.show_item(it, o)

	## 화살표 키: 지금 고른 무리(가방·상인·장착) 안에서 옮긴다
	func nav(dx: int, dy: int) -> void:
		if not _on():
			return
		if sel_src == "shop" and vendor != null:
			var n := 0
			for c: Cell in vendor.cells:
				if c.visible:
					n += 1
			if n > 0:
				select("shop", str(clampi(int(sel_key) + dx + dy * Vendor.COLS, 0, n - 1)))
			return
		if sel_src == "stash" and grid != null:
			var gi := -1
			for i in grid.cells.size():
				if (grid.cells[i] as Cell).key == sel_key:
					gi = i
			var gn := 0 if gi < 0 else clampi(gi + dx + dy * grid.cols, 0, grid.cells.size() - 1)
			select("stash", (grid.cells[gn] as Cell).key)
			return
		if sel_src == "slot":
			var i := Equipment.SLOTS.find(sel_key)
			select("slot", Equipment.SLOTS[posmod(i + dx + dy, Equipment.SLOTS.size())])
			return
		var cur := -1
		for i in inv.bag_cells.size():
			if (inv.bag_cells[i] as Cell).key == sel_key and sel_src == "bag":
				cur = i
		var nxt := 0 if cur < 0 else clampi(cur + dx + dy * Inv.BAG_COLS, 0, inv.bag_cells.size() - 1)
		select("bag", (inv.bag_cells[nxt] as Cell).key)
		inv._scroll.ensure_control_visible(inv.bag_cells[nxt])
