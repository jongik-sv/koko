class_name Shrines
extends Node2D
## 맵 사당: 경기장 안 몇 곳에 서 있는 돌기둥. 위에 1.5초 서 있으면 켜져서 잠깐 이로운 효과를 준다.
## (메뉴의 영구 성장 '성소'(…의 제단)와 헷갈리지 않게 맵 물건은 '사당'이라 부른다.)
##
## 배치: 스테이지마다 (판 시드, 스테이지 번호) 로 정한다. 방장과 참가자가 같은 자리에 같은 종류를 놓으므로
##       위치는 보내지 않는다. 생명의 사당은 늘 하나, 나머지 둘은 질풍·힘·신속·자력 중에서 고른다.
## 판정: 방장만 (update). 참가자는 화면 묶음 머리에 실린 상태(재충전 초, 채움)만 받아 그린다 (net_state / apply_state).
## 효과: 근처(SHARE_R) 사람 모두에게. 버프는 Player.apply_buff 로 걸어서 전투 계산(방장)에 그대로 들어간다.

const KINDS := {
	"life": {"name": "생명의 사당", "color": Color(0.4, 1.0, 0.55), "icon": "res://assets/sprites/items/potion.png",
		"desc": "체력 50% 회복, 25초 동안 초당 2% 회복"},
	"gale": {"name": "질풍의 사당", "color": Color(0.35, 0.85, 1.0), "icon": "res://assets/sprites/icons/status_shock.png",
		"desc": "공격 속도 +30%", "buff": {"haste": 0.3}},
	"might": {"name": "용맹의 사당", "color": Color(1.0, 0.42, 0.3), "icon": "res://assets/sprites/icons/status_physical.png",
		"desc": "피해 +25%", "buff": {"might": 0.25}},
	"swift": {"name": "질주의 사당", "color": Color(1.0, 0.85, 0.3), "icon": "res://assets/sprites/icons/status_stagger.png",
		"desc": "이동 속도 +25%", "buff": {"speed": 0.25}},
	"magnet": {"name": "자력의 사당", "color": Color(0.78, 0.5, 1.0), "icon": "res://assets/sprites/items/magnet.png",
		"desc": "맵의 보석·금화를 모두 끌어옴"},
}
const ORDER := ["life", "gale", "might", "swift", "magnet"]
const COUNT := 3
const RADIUS := 22.0 # 이 안에 서 있어야 채워진다
const SHARE_R := 150.0 # 켜질 때 이 안에 있는 사람 모두 효과를 받는다
const HOLD := 1.5 # 채우는 데 걸리는 초 (떠나면 같은 빠르기로 빠진다)
const RECHARGE := 90.0 # 한 번 쓰면 다시 켜질 때까지 (스테이지 5분에 사당 하나당 3~4번)
const BUFF_T := 25.0
const PILLAR := "res://assets/sprites/props/pillar_rune.png" # 사당 그림이 없을 때 (물들여 쓰고 위에 아이콘을 띄운다)
const SHRINE_DIR := "res://assets/sprites/props/shrine_" # shrine_<종류>.png (켜짐) / shrine_<종류>_off.png (재충전)
const BASE_Y := 47 # 사당 그림에서 둥근 받침 가운데 줄 (발밑 = 이 줄)

var game: Node
## 사당 하나: {kind, pos, cd(남은 재충전 초), prog(0~1 채움), view}
var list: Array = []
var _stage := -1
var _clock := 0.0
var _pillar: Texture2D
var _icons := {}
var _tex := {} # 종류 -> [켜짐, 꺼짐] 사당 그림 (둘 다 있을 때만)
var _edge: Node2D # 화면 밖 사당을 가리키는 화살표 (화면 좌표)


func _ready() -> void:
	y_sort_enabled = true
	var layer := CanvasLayer.new()
	layer.layer = 1 # 월드 위, HUD 아래
	add_child(layer)
	_edge = Node2D.new()
	_edge.draw.connect(_draw_edge)
	layer.add_child(_edge)
	if ResourceLoader.exists(PILLAR):
		_pillar = load(PILLAR)
	for k: String in KINDS:
		var path: String = KINDS[k].icon
		if ResourceLoader.exists(path):
			_icons[k] = load(path)
		var on := SHRINE_DIR + k + ".png"
		var off := SHRINE_DIR + k + "_off.png"
		if ResourceLoader.exists(on) and ResourceLoader.exists(off):
			_tex[k] = [load(on), load(off)]


## 스테이지가 바뀌었으면 새로 놓는다 (방장·참가자 모두 game.stage_no 를 보고 따라온다)
func _ensure_stage() -> void:
	if game == null or game.stage_no == _stage:
		return
	_stage = game.stage_no
	for s: Dictionary in list:
		s.view.queue_free()
	list.clear()
	# 판의 난수(GameRng.rng)는 건드리지 않는다: 시드 재현과 참가자 쪽 배치가 어긋나지 않게
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(GameRng.run_seed, _stage, 7))
	var kinds: Array = ["life"]
	var rest: Array = ORDER.slice(1)
	for i in COUNT - 1:
		kinds.append(rest.pop_at(rng.randi() % rest.size()))
	var area: Rect2 = Game.ARENA.grow(-70.0)
	for kind: String in kinds:
		var best := Vector2.ZERO
		var best_d := -INF
		for tries in 30:
			var c := Vector2(area.position.x + rng.randf() * area.size.x, area.position.y + rng.randf() * area.size.y)
			# 시작 지점에서 떨어지고, 다른 사당과도 떨어지게 (가장 먼 후보)
			var d := c.length() - 160.0
			d = minf(d, game.props.clearance(c) - 40.0) # 맵 장애물과도 떨어지게
			for s: Dictionary in list:
				d = minf(d, c.distance_to(s.pos) - 300.0)
			if d >= 0.0:
				best = c
				break
			if d > best_d:
				best_d = d
				best = c
		list.append({"kind": kind, "pos": best, "cd": 0.0, "prog": 0.0, "view": _make_view(kind, best)})
	print("[shrine] stage=%d placed %s" % [_stage, str(list.map(func(e: Dictionary) -> String: return "%s(%d,%d)" % [e.kind, e.pos.x, e.pos.y]))])


# ---------------------------------------------------------------- 판정 (방장)

func update(delta: float) -> void:
	_ensure_stage()
	for s: Dictionary in list:
		if s.cd > 0.0:
			s.cd = maxf(s.cd - delta, 0.0)
			continue
		var who: Player = null
		for p: Player in game.players:
			if p.alive and not p.downed and p.position.distance_squared_to(s.pos) < RADIUS * RADIUS:
				who = p
				break
		if who != null:
			s.prog += delta / HOLD
			if s.prog >= 1.0:
				_activate(s, who)
		else:
			s.prog = maxf(s.prog - delta / HOLD, 0.0)


func _activate(s: Dictionary, who: Player) -> void:
	s.cd = RECHARGE
	s.prog = 0.0
	var k: Dictionary = KINDS[s.kind]
	var col: Color = k.color
	var got: Array[Player] = []
	for p: Player in game.players:
		if p.alive and not p.downed and p.position.distance_to(s.pos) <= SHARE_R:
			got.append(p)
	var text := "%s: %s" % [k.name, k.desc]
	match String(s.kind):
		"life":
			# 2026-12-12 (사용자: "생명의 사당 효과는 체력 회복 효과가 있으면 좋겠어"): 즉시 50% 에 더해
			# 다른 사당처럼 25초 버프로 초당 최대 체력 2% 회복 (가득 찬 채로 켜도 효과가 남는다)
			for p in got:
				p.heal(p.max_hp * 0.5)
				p.apply_buff("shrine_life", BUFF_T, {"regen": 0.02})
			text += Loc.f(" (%d초)", int(BUFF_T))
		"magnet":
			game.pickups.pull_all_loot(who)
			got.assign(game.players) # 맵 전체 효과라 모두에게 알린다
		_:
			for p in got:
				p.apply_buff("shrine_" + String(s.kind), BUFF_T, k.buff)
			text += Loc.f(" (%d초)", int(BUFF_T))
	for p in got:
		_toast_to(p, text)
	var bright := Color(col.r * 1.6, col.g * 1.6, col.b * 1.6)
	game.fx.play("cel_awaken", s.pos, 1.1, bright, 14.0, true, 0.0, 16.0)
	game.fx.ring(s.pos, SHARE_R, Color(col.r, col.g, col.b, 0.8), 0.5)
	game.fx.sfx(s.pos, "chest")
	print("[shrine] used kind=%s by peer=%d got=%d stage=%d t=%.0f" % [s.kind, who.peer_id, got.size(), _stage, game.time])


## 그 사람 화면에만 알림 (hud.toast 는 방장이 부르면 모두에게 가므로 잠깐 끊는다)
func _toast_to(p: Player, text: String) -> void:
	if p == game.local_player:
		var keep: Variant = game.sync
		game.sync = null
		game.hud.toast(text)
		game.sync = keep
	elif game.sync != null:
		game.sync.push_event("toast", [text], p.peer_id)


## 시험(--smoke): 다섯 종류를 그 자리에서 한 번씩 켜 보고, 상태 주고받기도 한 번 돌린다
func smoke_test(p: Player) -> void:
	_ensure_stage()
	for kind: String in ORDER:
		_activate({"kind": kind, "pos": p.position, "cd": 0.0, "prog": 1.0}, p)
	if not list.is_empty():
		p.position = list[0].pos
	apply_state(net_state())


# ---------------------------------------------------------------- 주고받기

## 방장 → 참가자: 사당마다 [재충전 남은 초(올림), 채움 0~255] 2바이트
func net_state() -> PackedByteArray:
	var b := PackedByteArray()
	for s: Dictionary in list:
		b.append(clampi(ceili(s.cd), 0, 255))
		b.append(clampi(int(s.prog * 255.0), 0, 255))
	return b


func apply_state(b: PackedByteArray) -> void:
	_ensure_stage()
	for i in mini(list.size(), b.size() / 2):
		if list[i].cd <= 0.0 and b[i * 2] > 0 and game.is_client():
			print("[shrine] client sees used kind=%s stage=%d" % [list[i].kind, _stage])
		list[i].cd = float(b[i * 2])
		list[i].prog = b[i * 2 + 1] / 255.0


# ---------------------------------------------------------------- 그리기 (방장·참가자 모두)

func _process(delta: float) -> void:
	_ensure_stage()
	_clock += delta
	for s: Dictionary in list:
		var v: Node2D = s.view
		var on: bool = s.cd <= 0.0
		var col: Color = KINDS[s.kind].color
		var pillar: Sprite2D = v.get_node("Pillar")
		var icon: Sprite2D = v.get_node("Icon")
		var label: Label = v.get_node("Label")
		var glow := 0.75 + 0.25 * sin(_clock * 3.0 + s.pos.x)
		if _tex.has(s.kind):
			# 사당 그림: 켜짐/꺼짐 그림을 바꿔 끼운다 (색은 그림에 있다)
			_set_shrine_tex(pillar, _tex[s.kind][0 if on else 1])
			pillar.self_modulate = Color.WHITE * (1.0 + 0.12 * glow) if on else Color(1.2, 1.2, 1.25) # 꺼짐 그림은 어두워 바닥에서 보이게
			if on:
				label.text = KINDS[s.kind].name
				label.modulate = Color(1, 1, 1, 1)
			else:
				label.text = Loc.f("%s · %d초", [KINDS[s.kind].name, ceili(s.cd)])
				label.modulate = Color(0.8, 0.8, 0.85, 0.85)
		elif on:
			pillar.self_modulate = Color.WHITE.lerp(col, 0.4) * (1.25 + 0.2 * glow)
			icon.self_modulate = Color(1.25, 1.25, 1.25) * (0.9 + 0.2 * glow)
			icon.position.y = -66.0 + sin(_clock * 2.4 + s.pos.y) * 2.5
			label.text = KINDS[s.kind].name
			label.modulate = Color(1, 1, 1, 1)
		else:
			pillar.self_modulate = Color(1.05, 1.05, 1.15) # 꺼져도 어두운 바닥에서 보이게
			icon.self_modulate = Color(0.85, 0.85, 0.9, 0.9)
			icon.position.y = -62.0
			label.text = Loc.f("%s · %d초", [KINDS[s.kind].name, ceili(s.cd)])
			label.modulate = Color(0.8, 0.8, 0.85, 0.85)
		v.get_node("Ground").queue_redraw()
	_edge.queue_redraw()


## 쓸 수 있는데 화면 밖에 있는 사당: 화면 가장자리에 그 방향으로 작은 아이콘과 화살표
func _draw_edge() -> void:
	if game == null or game.local_player == null or game.state != Game.State.RUNNING:
		return
	var xf := get_viewport().get_canvas_transform()
	var view := get_viewport().get_visible_rect().size
	var inner := Rect2(Vector2.ZERO, view).grow(-18.0)
	var mid := view * 0.5
	for s: Dictionary in list:
		if s.cd > 0.0:
			continue
		var at: Vector2 = xf * (s.pos + Vector2(0, -24))
		if Rect2(Vector2.ZERO, view).grow(-4.0).has_point(at):
			continue
		var dir := (at - mid).normalized()
		# 가운데에서 그 방향으로 쏜 선이 안쪽 사각형과 만나는 점
		var t := INF
		if absf(dir.x) > 0.001:
			t = minf(t, (inner.size.x * 0.5) / absf(dir.x))
		if absf(dir.y) > 0.001:
			t = minf(t, (inner.size.y * 0.5) / absf(dir.y))
		var p := mid + dir * t
		var col: Color = KINDS[s.kind].color
		var a := 0.65 + 0.25 * sin(_clock * 4.0)
		_edge.draw_circle(p, 8.0, Color(0.04, 0.03, 0.07, 0.75))
		_edge.draw_arc(p, 8.0, 0.0, TAU, 20, Color(col.r, col.g, col.b, a), 1.5)
		var tex: Texture2D = _icons.get(s.kind)
		if tex != null:
			_edge.draw_texture_rect(tex, Rect2(p - Vector2(6, 6), Vector2(12, 12)), false)
		var tip := p + dir * 13.0
		var side := dir.orthogonal() * 3.5
		_edge.draw_colored_polygon(PackedVector2Array([tip, p + dir * 9.0 + side, p + dir * 9.0 - side]), Color(col.r, col.g, col.b, a))


## 사당 그림 끼우기: 받침 가운데(BASE_Y 줄)가 발밑에 오게, 정수 칸에 맞춰 (켜짐·꺼짐 그림 너비가 달라서 매번)
func _set_shrine_tex(sp: Sprite2D, t: Texture2D) -> void:
	if sp.texture == t:
		return
	sp.texture = t
	sp.centered = false
	sp.offset = Vector2(-floori(t.get_width() / 2.0), -BASE_Y)


func _make_view(kind: String, pos: Vector2) -> Node2D:
	var v := Node2D.new()
	v.position = pos
	add_child(v)
	var col: Color = KINDS[kind].color
	# 바닥 빛과 채움 고리: 바닥 바로 위 (플레이어·적 아래)
	var g := Node2D.new()
	g.name = "Ground"
	g.z_index = -5
	g.draw.connect(_draw_ground.bind(g, kind))
	v.add_child(g)
	var whole := _tex.has(kind) # 사당 그림 (수정·문장까지 한 장)
	var p := Sprite2D.new()
	p.name = "Pillar"
	p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if whole:
		_set_shrine_tex(p, _tex[kind][0])
	else:
		p.texture = _pillar
		if _pillar != null:
			p.offset = Vector2(0, -_pillar.get_height() * 0.5 + 3.0)
	v.add_child(p)
	var ic := Sprite2D.new() # 옛 기둥일 때만 위에 띄우는 아이콘
	ic.name = "Icon"
	ic.texture = null if whole else _icons.get(kind)
	ic.visible = not whole
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if ic.texture != null:
		ic.scale = Vector2.ONE * (16.0 / ic.texture.get_width())
	ic.position = Vector2(0, -66)
	v.add_child(ic)
	var l := Label.new()
	l.name = "Label"
	var ls := LabelSettings.new()
	ls.font_size = 8
	ls.font_color = col.lerp(Color.WHITE, 0.45)
	ls.outline_size = 3
	ls.outline_color = Color(0.04, 0.03, 0.07)
	l.label_settings = ls
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(100, 12)
	l.position = Vector2(-50, -(BASE_Y + 16) if whole else -88)
	l.z_index = 6
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	return v


func _draw_ground(g: Node2D, kind: String) -> void:
	var s: Dictionary = {}
	for e: Dictionary in list:
		if e.view == g.get_parent():
			s = e
			break
	if s.is_empty():
		return
	var col: Color = KINDS[kind].color
	var on: bool = s.cd <= 0.0
	# 바닥은 비스듬히 본 원 (세로를 눌러서)
	g.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.55))
	var r := RADIUS + 4.0
	if on:
		var pulse := 0.5 + 0.5 * sin(_clock * 3.0 + s.pos.x)
		g.draw_circle(Vector2.ZERO, r + 6.0, Color(col.r, col.g, col.b, 0.10 + 0.06 * pulse))
		g.draw_circle(Vector2.ZERO, r, Color(col.r, col.g, col.b, 0.16))
		Rune.circle(g, Vector2.ZERO, r, Color(col.r * 1.3, col.g * 1.3, col.b * 1.3, 0.55 + 0.3 * pulse), 1.5, Time.get_ticks_msec() * 0.0003)
		if s.prog > 0.0:
			# 채움: 위에서부터 시계 방향, 밝게 (빛 번짐 문턱을 넘게)
			g.draw_arc(Vector2.ZERO, r + 3.0, -PI * 0.5, -PI * 0.5 + TAU * s.prog, 48,
				Color(col.r * 2.2, col.g * 2.2, col.b * 2.2), 4.0)
			g.draw_circle(Vector2.ZERO, r * s.prog, Color(col.r, col.g, col.b, 0.25))
	else:
		g.draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(0.5, 0.5, 0.55, 0.35), 1.0)
		# 다시 켜지기까지: 흐린 고리가 차오른다
		var k: float = 1.0 - s.cd / RECHARGE
		g.draw_arc(Vector2.ZERO, r, -PI * 0.5, -PI * 0.5 + TAU * k, 40, Color(col.r, col.g, col.b, 0.35), 1.5)
	g.draw_set_transform(Vector2.ZERO)
