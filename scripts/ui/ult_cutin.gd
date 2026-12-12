extends Node2D
## 궁극기 띠 연출: 궁극기를 쓰면 화면 가운데 위쪽으로 비스듬한 띠가 휙 지나가며
## 직업 그림, 궁극기 이름, 한 줄 설명을 보여 준다. 그림만 그리고 판정과 무관하다.
## 내 궁극기는 크게(1.1초), 동료의 궁극기는 위쪽에 얇게(0.9초) 보인다.
## FxUlt.start 에서 부른다 (방장·참가자 모두 같은 ult_cast 이벤트로 온다).

const FONT := "res://assets/fonts/NanumGothic-Bold.ttf"
const FONT_R := "res://assets/fonts/NanumGothic-Regular.ttf"
const IN := 0.14 # 들어오는 시간
const OUT := 0.2 # 나가는 시간

var _font: Font
var _font_r: Font
var _cuts: Array = [] # Cut


class Cut:
	var mine := true
	var t := 0.0
	var total := 1.1
	var col := Color.WHITE
	var name := ""
	var line := ""
	var who := ""
	var tex: Texture2D
	var streaks: Array = [] # [y(0~1), 길이, 속도, 위상]


func _ready() -> void:
	_font = load(FONT)
	_font_r = load(FONT_R)


func show_cut(kind: String, peer_name: String, mine: bool) -> void:
	var cls := ""
	for c: String in ClassDefs.ORDER:
		if String(ClassDefs.DEFS[c].ult) == kind:
			cls = c
			break
	if cls == "":
		return
	var d: Dictionary = ClassDefs.DEFS[cls]
	# 같은 쪽(내 것/남의 것) 띠가 이미 있으면 바꿔 끼운다 (겹쳐 쌓이지 않게)
	for o: Cut in _cuts:
		if o.mine == mine:
			o.t = maxf(o.t, o.total - OUT)
	var k := Cut.new()
	k.mine = mine
	k.total = 1.1 if mine else 0.9
	k.col = d.color
	k.name = d.ult_name
	k.line = "%s · %s" % [d.name, ClassTip.ULT_LINE.get(kind, "")]
	k.who = peer_name
	var path := "%s%s_idle_0.png" % [d.dir, d.prefix]
	if ResourceLoader.exists(path):
		k.tex = load(path)
	for i in (16 if mine else 8):
		k.streaks.append([randf(), randf_range(30.0, 120.0), randf_range(700.0, 1300.0), randf()])
	_cuts.append(k)
	print("[ult] cut-in %s mine=%s" % [kind, str(mine)])
	var g: Node = get_tree().current_scene
	if g != null and g.has_method("test_shot") and String(g.get("shot_dir")) != "":
		get_tree().create_timer(0.35).timeout.connect(func() -> void: if is_instance_valid(g): g.test_shot("ult_" + kind))
		get_tree().create_timer(0.9).timeout.connect(func() -> void: if is_instance_valid(g): g.test_shot("ult_" + kind + "_b"))
		get_tree().create_timer(2.5).timeout.connect(func() -> void: if is_instance_valid(g): g.test_shot("ult_" + kind + "_c"))
		get_tree().create_timer(5.0).timeout.connect(func() -> void: if is_instance_valid(g): g.test_shot("ult_" + kind + "_d"))


## 시전자가 보낸 정확한 한 줄(성장으로 바뀐 수치 포함)로 내 띠의 설명을 바꾼다. 내 띠가 없으면 false
func set_line(sub: String) -> bool:
	for i in range(_cuts.size() - 1, -1, -1):
		var k: Cut = _cuts[i]
		if k.mine:
			k.line = "%s · %s" % [k.line.get_slice(" · ", 0), sub]
			return true
	return false


func _process(delta: float) -> void:
	if _cuts.is_empty():
		return
	var i := 0
	while i < _cuts.size():
		var k: Cut = _cuts[i]
		k.t += delta
		if k.t >= k.total:
			_cuts.remove_at(i)
		else:
			i += 1
	queue_redraw()


func _draw() -> void:
	var view := get_viewport_rect().size
	for k: Cut in _cuts:
		_draw_cut(k, view)


func _draw_cut(k: Cut, view: Vector2) -> void:
	# 내 것은 주인공(화면 가운데) 아래, 남의 것은 위쪽 시간 표시 아래
	var cy := view.y * (0.72 if k.mine else 0.2)
	var h := 66.0 if k.mine else 28.0
	var skew := h * 0.35
	# 들어올 때는 왼쪽에서 빠르게, 머무는 동안 조금 흐르고, 나갈 때 오른쪽으로 빠진다
	var x := 0.0
	var a := 1.0
	if k.t < IN:
		var u := 1.0 - k.t / IN
		x = -view.x * u * u
	elif k.t > k.total - OUT:
		var u := (k.t - (k.total - OUT)) / OUT
		x = view.x * u * u
		a = 1.0 - u
	x += (k.t - IN) * 14.0
	var c := k.col
	var top := cy - h * 0.5
	var bot := cy + h * 0.5
	var l := -40.0 + x
	var r := view.x + 40.0 + x
	# 띠 바탕: 어두운 면 + 왼쪽에서 직업 색이 번지는 빛
	var band := PackedVector2Array([Vector2(l + skew, top), Vector2(r + skew, top), Vector2(r - skew, bot), Vector2(l - skew, bot)])
	draw_colored_polygon(band, Color(0.03, 0.025, 0.06, 0.86 * a))
	var glow := PackedColorArray([Color(c.r, c.g, c.b, 0.45 * a), Color(c.r, c.g, c.b, 0.0), Color(c.r, c.g, c.b, 0.0), Color(c.r, c.g, c.b, 0.45 * a)])
	var mid_x := l + (r - l) * 0.55
	draw_polygon(PackedVector2Array([Vector2(l + skew, top), Vector2(mid_x + skew, top), Vector2(mid_x - skew, bot), Vector2(l - skew, bot)]), glow)
	# 위아래 테두리 (밝은 선 + 옅은 두 번째 선)
	var edge := Color(c.r * 1.5, c.g * 1.5, c.b * 1.5, a)
	draw_line(Vector2(l + skew, top), Vector2(r + skew, top), edge, 2.0)
	draw_line(Vector2(l - skew, bot), Vector2(r - skew, bot), edge, 2.0)
	draw_line(Vector2(l + skew, top - 4.0), Vector2(r + skew, top - 4.0), Color(c.r, c.g, c.b, 0.35 * a), 1.0)
	draw_line(Vector2(l - skew, bot + 4.0), Vector2(r - skew, bot + 4.0), Color(c.r, c.g, c.b, 0.35 * a), 1.0)
	# 속도선: 띠 안에서 오른쪽에서 왼쪽으로 휙휙
	for s: Array in k.streaks:
		var sy: float = top + 4.0 + float(s[0]) * (h - 8.0)
		var sx: float = fposmod(view.x * 1.2 - (k.t * float(s[2]) + float(s[3]) * view.x * 1.4), view.x * 1.4) - view.x * 0.1
		var tilt: float = (sy - cy) / h * -skew * 2.0
		draw_line(Vector2(sx + tilt, sy), Vector2(sx + float(s[1]) + tilt, sy), Color(1.0, 1.0, 1.0, 0.22 * a), 1.0)
	# 직업 그림: 띠보다 커서 위로 튀어나온다. 들어올 때 하얗게 번쩍
	var px := view.x * (0.2 if k.mine else 0.08) + x
	if k.tex != null:
		var sc := 2.6 if k.mine else 0.95
		var ts := k.tex.get_size() * sc
		var flash := clampf(1.0 - (k.t - IN) / 0.18, 0.0, 1.0)
		var mod := Color(1.0 + flash * 2.0, 1.0 + flash * 2.0, 1.0 + flash * 2.0, a)
		# 뒤에 직업 색 그림자
		draw_texture_rect(k.tex, Rect2(Vector2(px - ts.x * 0.5 + 5.0, bot - ts.y + 2.0), ts), false, Color(c.r, c.g, c.b, 0.45 * a))
		draw_texture_rect(k.tex, Rect2(Vector2(px - ts.x * 0.5, bot - ts.y), ts), false, mod)
	# 글씨
	var tx := px + (70.0 if k.mine else 24.0)
	if k.mine:
		_text(Vector2(tx, cy + 4.0), k.name, 26, Color(c.r * 1.2, c.g * 1.2, c.b * 1.2, a), _font, 5)
		_text(Vector2(tx + 2.0, cy + 22.0), k.line, 11, Color(0.92, 0.9, 1.0, a), _font_r, 3)
	else:
		var head := ("%s · %s" % [k.who, k.name]) if k.who != "" else k.name
		_text(Vector2(tx, cy + 5.0), head, 13, Color(c.r * 1.2, c.g * 1.2, c.b * 1.2, a), _font, 3)


func _text(pos: Vector2, s: String, size: int, col: Color, f: Font, outline: int) -> void:
	if f == null:
		return
	draw_string_outline(f, pos, Loc.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, Color(0.02, 0.01, 0.04, col.a))
	draw_string(f, pos, Loc.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
