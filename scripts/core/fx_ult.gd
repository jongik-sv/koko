extends Node2D
## 궁극기 연출 (6직업). 시전마다 이벤트 하나(Fx.ult_cast)만 받아 각 화면이 따로
## 예고(빨려 듦) → 폭발(번쩍·충격파·카메라 펀치) → 여운(직업별 문양이 시전자를 따라감) 을 재생한다.
## 판정과 무관하다. 시전자는 peer 로 찾아 매 프레임 위치를 갱신한다 (사라졌으면 마지막 위치).
## 남의 궁극기는 화면 전체 연출(어둡게·번쩍·확대)을 약하게 한다.
##
## 전용 그림이 있으면 쓴다 (없으면 선·입자로 그린다): assets/sprites/fx2/ult2_<이름>_<번호>.png
##   ult2_citadel_dome, ult2_rune_circle, ult2_execution_x, ult2_chorus_wave(종말의 종소리), ult2_sanctuary_pillar(광휘 강림), ult2_legion_gate

const LEAD := 0.14 # 예고 뒤 폭발까지 (판정은 시전 순간에 이미 끝났으므로 짧게)
const DROP_TIME := 0.42 # 광휘 강림의 빛점이 떨어지는 시간
## 직업별: 폭발 반지름, 예전 궁극기 그림 [이름, 크기, 빛 더하기, 띄우기]
const SPEC := {
	"iron_citadel": [150.0, ["ult_citadel", 1.25, true, 22.0]],
	"rune_surge": [170.0, ["ult_rune", 1.15, true, 10.0]],
	"execution_dance": [120.0, ["ult_execution", 1.15, true, 10.0]],
	"doom_toll": [260.0, ["ult_chorus", 1.4, true, 10.0]],
	"radiant_fall": [200.0, []], # 예전 성역 바닥 그림은 쓰지 않는다
	"legion": [170.0, ["ult_legion", 1.4, false, 10.0]],
}
## 폭발 뒤 추가 박자 (초)
const BEATS := {
	"iron_citadel": [0.36],
	"rune_surge": [0.34],
	"execution_dance": [], # 마무리 X 베기는 total 에 맞춰 따로
	"doom_toll": [], # 종소리는 _process 에서 Player.doom_tolls 로 따로
	"radiant_fall": [0.45, 1.1],
	"legion": [0.3],
}

## 새 화풍 궁극기 그림 (art/추가 이미지 1·2번, tools/art/slice_m8.py): [이름, 크기, 땅 높이(칸 위에서 0~1), 칸 높이, 초당 프레임]
## 있으면 예전 그림(ult_*, ult2_*) 대신 쓴다.
const ULT3 := {
	"iron_citadel": ["ult3_citadel", 1.25, 0.66, 180.0, 9.0],
	"rune_surge": ["ult3_rune", 1.35, 0.69, 180.0, 10.0],
	"execution_dance": ["ult3_execution", 1.15, 0.5, 180.0, 11.0],
	"doom_toll": ["ult3_chorus", 1.25, 0.75, 240.0, 9.0],
	"radiant_fall": ["ult3_sanctuary", 1.1, 0.84, 240.0, 10.0],
	"legion": ["ult3_legion", 1.2, 0.79, 240.0, 9.0],
}
const UltCutin := preload("res://scripts/ui/ult_cutin.gd")

var fx: Node2D # Fx (부모)
var _shows: Array = []
var _cutin: Node2D


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 3 # HUD(1~2) 위
	add_child(layer)
	_cutin = UltCutin.new()
	layer.add_child(_cutin)


## 궁극기 띠의 설명 줄 (HUD 의 ult_banner 가 부른다). 띠가 있으면 true
func cutin_line(sub: String) -> bool:
	return _cutin != null and _cutin.set_line(sub)


func _has_ult3(kind: String) -> bool:
	return ULT3.has(kind) and fx.fx2_frames(ULT3[kind][0], ULT3[kind][4]) != null


## 새 화풍 궁극기 그림: 땅 높이가 시전자 발밑에 오게 놓는다
func _ult3(s: Show) -> void:
	if not _has_ult3(s.kind):
		return
	var u: Array = ULT3[s.kind]
	var f: SpriteFrames = fx.fx2_frames(u[0], u[4])
	var sc: float = u[1]
	var up: float = (float(u[2]) - 0.5) * float(u[3]) * sc
	fx._anim(f, s.at - Vector2(0, up), sc, Color(1.1, 1.1, 1.1), 0.0, true)


class Show:
	var kind := ""
	var pos := Vector2.ZERO # 시전 위치 (군단 문양은 여기 고정)
	var at := Vector2.ZERO # 시전자 현재 위치
	var col := Color.WHITE
	var peer := 0
	var total := 1.0
	var t := 0.0
	var m := 1.0 # 화면 연출 세기 (내 궁극기 1, 남의 것 약하게)
	var beat := -1 # -1: 폭발 전
	var tick := 0.0
	var tick2 := 0.0
	var finished := false # 처형 마무리
	var impact := false # 광휘 강림의 낙하 충돌 완료
	var tolls := 0 # 종말의 종소리: 울린 종 수
	var rot := 0.0


func start(pos: Vector2, kind: String, col: Color, peer: int, total: float) -> void:
	var s := Show.new()
	s.kind = kind
	s.pos = pos
	s.at = pos
	s.col = Color(col.r, col.g, col.b)
	s.peer = peer
	s.total = maxf(total, 0.5)
	s.m = 1.0 if _is_mine(peer) else 0.45
	s.rot = randf() * TAU
	# 같은 사람이 다시 쓰면 앞의 여운은 정리
	for o: Show in _shows:
		if o.peer == peer and o.kind == kind:
			o.total = minf(o.total, o.t)
	_shows.append(s)
	# 다른 사람(동료·AI) 궁극기는 예고·여운 없이 폭발 그림 한 번만 옅게 (화면이 너무 번쩍이지 않게)
	if s.m >= 1.0:
		_anticipate(s)
	if _cutin != null:
		var who := ""
		if not s.m >= 1.0 and Net.roster.has(peer):
			who = String(Net.roster[peer].get("name", ""))
		_cutin.show_cut(kind, who, s.m >= 1.0)


func dash(from: Vector2, to: Vector2, col: Color, peer: int) -> void:
	var c := Color(col.r, col.g, col.b)
	var h := _hdr(c, 2.4)
	var a := from + Vector2(0, -12)
	var b := to + Vector2(0, -12)
	var dir := (b - a).normalized() if a != b else Vector2.RIGHT
	fx.other = not _is_mine(peer)
	fx._bolt_l([a, b], h, 0.16, 1.4)
	fx._shape("slash", a, 4.0, c, 0.24, 0.0, b + dir * 10.0)
	var f: SpriteFrames = fx.fx2_frames("slash_magenta", 26.0)
	if f != null:
		fx._anim(f, b, 1.3, Color(1.3, 0.95, 1.3), dir.angle() + randf_range(-0.4, 0.4))
	fx._pop_l(b, 6.0, c.lerp(Color.WHITE, 0.4), 0.09, true)
	fx._emit(b, h, 6, 40.0, 120.0, 0.3, Vector2.ZERO, 1.0, 1.8, 0.0, 0.0, 120.0)
	# 잔상: 출발점에 그 순간 모습을 남긴다
	var p := _player(peer)
	if p != null:
		var spr: AnimatedSprite2D = p.get("_sprite")
		if spr != null and spr.sprite_frames != null:
			var tex := spr.sprite_frames.get_frame_texture(spr.animation, spr.frame)
			fx._ghost_l(tex, from + spr.position, spr.offset, spr.scale, spr.flip_h, Color(c.r * 1.6, c.g * 0.9, c.b * 1.6), 0.35)
	if _is_mine(peer):
		fx.punch(0.0, 1.6, dir * 2.5)
	fx.other = false


# ---------------------------------------------------------------- 박자

func _anticipate(s: Show) -> void:
	var c := s.col
	var h := _hdr(c, 1.6)
	var body := s.pos + Vector2(0, -12)
	var hunter := s.kind == "execution_dance"
	fx.dim(s.pos, (0.7 if hunter else 0.55) * s.m, (s.total if hunter else 0.75), 1.0,
		Color(c.r * 0.06, c.g * 0.05, c.b * 0.1 + 0.02), 44.0)
	fx._shape("implode", body, 95.0, c, LEAD + 0.02)
	fx._shape("implode", body, 60.0, Color.WHITE.lerp(c, 0.5), LEAD)
	fx._emit(body, h, 30, 0.0, 0.0, LEAD + 0.06, Vector2.ZERO, 1.0, 2.2, 90.0, -1600.0)
	fx._pop_l(body, 7.0, Color.WHITE, LEAD, true)
	if s.m >= 1.0:
		fx.punch(0.03)
	match s.kind:
		"iron_citadel":
			fx._shape("pillar", s.pos, 9.0, c, 0.45, 0.0, 300.0)
		"radiant_fall":
			# 하늘에서 금빛 빛기둥이 사제에게 내려온다
			fx._shape("pillar", s.pos, 16.0, Color(1.0, 0.95, 0.7), 0.7, 0.0, 420.0)
			fx._shape("pillar", s.pos, 7.0, Color(1.0, 0.85, 0.5), 0.9, 0.0, 420.0)
		"execution_dance":
			fx.screen.flash(c, 0.22 * s.m, 0.15)
			for sgn in [-1.0, 1.0]:
				fx._shape("slash", body + Vector2(-40, -30 * sgn), 3.0, c, 0.2, 0.0, body + Vector2(40, 30 * sgn))
		"legion":
			fx._emit(s.pos, Color(0.5, 2.2, 0.6), 24, 10.0, 40.0, 0.9, Vector2(0, -60), 1.0, 2.0, 50.0, -60.0)


func _burst(s: Show) -> void:
	var c := s.col
	var h := _hdr(c, 2.2)
	var spec: Array = SPEC.get(s.kind, [160.0, []])
	var r: float = spec[0]
	var body := s.at + Vector2(0, -12)
	var mine := s.m >= 1.0
	if s.kind != "radiant_fall":
		fx.screen.flash(Color(1, 1, 1).lerp(c, 0.45), 0.38 * s.m, 0.35)
		if fx._near_view(s.at, 400.0):
			fx.screen.shock(s.at, r * 1.1, 0.016 * s.m, 0.6)
		if mine:
			fx.screen.chroma(0.012, 0.35)
			fx.punch(0.065, 6.5)
		else:
			fx.punch(0.0, 2.5)
		fx._shape("shock", s.at, r, c, 0.6, 0.0, 12.0)
		fx._shape("shock", s.at, r * 0.6, Color.WHITE.lerp(c, 0.3), 0.4, 0.0, 6.0)
		fx._shape("rays", body, r * 0.75, c, 0.5, s.rot, 16)
		fx._pop_l(body, 14.0, Color.WHITE.lerp(c, 0.35), 0.18, true)
		fx._emit(body, _hdr(c, 1.6), 36, 90.0, 280.0, 0.7, Vector2(0, 80), 1.4, 3.2, 6.0, 0.0, 160.0)
	# 원래 궁극기 그림 (art 4. 궁극기 6종). 새 화풍 그림이 있으면 그것만
	var uf: Array = [] if _has_ult3(s.kind) else spec[1]
	_ult3(s)
	if not uf.is_empty():
		var f: SpriteFrames = fx.fx2_frames(uf[0], 9.0)
		if f != null:
			fx._anim(f, s.at - Vector2(0, uf[3]), uf[1], Color(1.15, 1.15, 1.15), 0.0, uf[2])
	if s.kind != "radiant_fall":
		_extra_art(s, "burst")
	match s.kind:
		"iron_citadel":
			var dust: SpriteFrames = fx.fx2_frames("dust", 14.0)
			for k in 8:
				var off := Vector2.RIGHT.rotated(TAU * k / 8.0 + s.rot) * 30.0
				if dust != null:
					fx._anim(dust, s.at + off, 1.4, Color(0.9, 0.95, 1.1), 0.0, false)
			var imp: SpriteFrames = fx.fx2_frames("impact", 16.0)
			if imp != null:
				fx._anim(imp, s.at, 2.0, Color(1.0, 1.15, 1.5), 0.0)
			if mine:
				fx.punch(0.0, 7.5, Vector2(0, 4))
		"rune_surge":
			for k in 8:
				var u := Vector2.RIGHT.rotated(TAU * k / 8.0 + s.rot)
				var n := u.orthogonal()
				var pts: Array[Vector2] = [body]
				for j in range(1, 4):
					pts.append(body + u * 50.0 * j + n * randf_range(-12, 12))
				fx._bolt_l(pts, Color(1.0, 2.0, 2.4), 0.3, 1.6)
				var wb: SpriteFrames = fx.fx2_frames("wp_bolt", 20.0)
				if wb != null:
					fx._anim(wb, pts[3], 0.8, Color(1.4, 2.0, 2.4))
		"execution_dance":
			var sl: SpriteFrames = fx.fx2_frames("slash_magenta", 20.0)
			for a in [PI * 0.25, -PI * 0.25]:
				if sl != null:
					fx._anim(sl, body, 2.4, Color(1.4, 1.0, 1.4), a)
			for sgn in [-1.0, 1.0]:
				fx._shape("slash", body + Vector2(-70, -55 * sgn), 6.0, c, 0.35, 0.0, body + Vector2(70, 55 * sgn))
		"doom_toll":
			# 머리 위로 큰 종이 내려앉는 빛 (종소리 자체는 _toll)
			fx._shape("pillar", s.at, 10.0, Color(1.0, 0.85, 0.45), 0.5, 0.0, 260.0)
		"radiant_fall":
			# 먼저 하늘의 빛점만 터뜨리고, 실제 충돌은 낙하가 끝난 뒤 재생한다.
			var gold := Color(1.0, 0.88, 0.5)
			var sky := s.at + Vector2(0, -250)
			fx._pop_l(sky, 16.0, Color(1.0, 0.96, 0.7), 0.18, true)
			fx._emit(sky, Color(2.4, 2.0, 1.0), 18, 20.0, 70.0, 0.5, Vector2(0, 30), 1.0, 2.0, 0.0, 0.0, 30.0)
		"legion":
			var dust: SpriteFrames = fx.fx2_frames("dust", 14.0)
			for k in 10:
				var at := s.pos + Vector2.RIGHT.rotated(TAU * k / 10.0) * 40.0
				fx._shape("pillar", at, 4.0, Color(0.5, 1.0, 0.4), 0.5 + k * 0.03, 0.0, 70.0)
				fx._pop_l(at + Vector2(0, -8), 5.0, Color(0.6, 1.0, 0.5), 0.2, true)
				if dust != null:
					fx._anim(dust, at, 1.0, Color(0.6, 0.9, 0.6), 0.0, false)
			fx._emit(s.pos, Color(0.6, 2.4, 0.7), 40, 20.0, 70.0, 1.2, Vector2(0, -110), 1.2, 2.6, 46.0, 0.0, 20.0)


## 광휘 강림: 하늘의 한 점이 커지며 내려와 바닥에 충돌한다.
func _drop_impact(s: Show) -> void:
	var gold := Color(1.0, 0.88, 0.5)
	var body := s.at + Vector2(0, -12)
	var mine := s.m >= 1.0
	Sfx.play("boom")
	fx.screen.flash(Color(1.0, 0.95, 0.75), 0.62 * s.m, 0.42)
	fx._shape("shock", s.at, 280.0, gold, 0.75, 0.0, 13.0)
	fx._shape("shock", s.at, 150.0, Color(1.0, 0.97, 0.8), 0.5, 0.0, 6.0)
	fx._shape("rays", body, 210.0, gold, 0.65, 0.0, 4)
	fx._shape("rays", body, 130.0, Color(1.0, 0.97, 0.8), 0.5, PI * 0.25, 4)
	fx._ring_l(s.at, 280.0, Color(1.0, 0.75, 0.3), 0.55, 3.0)
	fx._pop_l(body, 18.0, Color.WHITE, 0.2, true)
	fx._emit(body, Color(2.4, 2.0, 1.0), 46, 120.0, 320.0, 0.7, Vector2(0, 80), 1.3, 3.0, 6.0, 0.0, 160.0)
	_extra_art(s, "burst")
	var bt: Texture2D = fx._burst_tex
	if bt != null:
		var sp := Sprite2D.new()
		sp.texture = bt
		sp.material = fx._add
		sp.self_modulate = Color(1.8, 1.5, 0.8)
		sp.offset = Vector2(0, -bt.get_height() * 0.45)
		sp.position = s.at
		fx.add_child(sp)
		fx._sprite_live.append([sp, 0.8, 0.8, 1.35])
	fx.screen.shock(s.at, 300.0, 0.022 * s.m, 0.65)
	if mine:
		fx.screen.chroma(0.014, 0.45)
		fx.punch(0.08, 8.0, Vector2(0, 5))
	else:
		fx.punch(0.0, 3.0)


func _beat(s: Show, i: int) -> void:
	var c := s.col
	var mine := s.m >= 1.0
	match s.kind:
		"iron_citadel":
			# 두 번째 진동: 방패를 내려찍은 여진
			fx._shape("shock", s.at, 110.0, c, 0.45, 0.0, 7.0)
			fx._ring_l(s.at, 150.0, Color(1.0, 0.45, 0.4), 0.6, 2.5)
			if mine:
				fx.punch(0.02, 3.5)
		"rune_surge":
			fx._shape("shock", s.at, 120.0, Color(0.6, 1.0, 1.0), 0.4, 0.0, 5.0)
			fx._shape("rays", s.at + Vector2(0, -12), 90.0, c, 0.35, s.rot + 0.4, 8)
		"radiant_fall":
			fx._shape("shock", s.at, 280.0, Color(1.0, 0.85, 0.45), 0.5, 0.0, 4.0)
			fx._pop_l(s.at + Vector2(0, -12), 11.0, Color(1.0, 0.95, 0.75), 0.25, true)
			if mine:
				fx.punch(0.015, 2.5)
		"legion":
			fx._shape("shock", s.pos, 150.0, Color(0.4, 1.0, 0.35), 0.55, 0.0, 8.0)
			if mine:
				fx.punch(0.02, 4.0)


## 종말의 종소리 한 번: 판정 반경(Player.DOOM_R)까지 퍼지는 음파 고리 + 종 그림. 마지막 종은 더 크고 세다.
func _toll(s: Show, last: bool) -> void:
	var c := s.col
	var mine := s.m >= 1.0
	var r := Player.DOOM_R
	var body := s.at + Vector2(0, -12)
	Sfx.play("boom" if last else "stagger")
	fx._shape("shock", s.at, r, c, 0.5 if not last else 0.7, 0.0, 12.0 if last else 7.0)
	fx._shape("shock", s.at, r * 0.55, Color(1.0, 0.95, 0.75), 0.35, 0.0, 4.0)
	fx._ring_l(s.at, r, Color(1.0, 0.7, 0.3), 0.45, 2.5)
	fx._pop_l(body, 10.0 if not last else 16.0, Color(1.0, 0.95, 0.75), 0.14, true)
	var f: SpriteFrames = fx.fx2_frames("ult2_chorus_wave", 14.0)
	if f != null:
		fx._anim(f, s.at - Vector2(0, 14), 2.4 if last else 1.5, Color(1.25, 1.05, 0.7) if last else Color(1.5, 1.25, 0.8), 0.0, true)
	fx._emit(body, Color(2.4, 1.9, 0.8), 18 if last else 8, 120.0, 260.0, 0.45, Vector2.ZERO, 1.0, 2.2, 0.0, 0.0, 200.0)
	if fx._near_view(s.at, 400.0):
		fx.screen.shock(s.at, r, (0.02 if last else 0.01) * s.m, 0.5)
	if last:
		fx._shape("rays", body, r * 0.8, c, 0.5, s.rot, 12)
		fx.screen.flash(Color(1.0, 0.9, 0.6), 0.35 * s.m, 0.3)
		if mine:
			fx.screen.chroma(0.012, 0.3)
			fx.punch(0.05, 6.0)
		else:
			fx.punch(0.0, 2.5)
	elif mine:
		fx.punch(0.015, 3.0)


## 처형의 춤 마무리: 시전자 자리에 큰 X 베기
func _finisher(s: Show) -> void:
	var c := s.col
	var body := s.at + Vector2(0, -12)
	var mine := s.m >= 1.0
	Sfx.play("boom")
	for sgn in [-1.0, 1.0]:
		fx._shape("slash", body + Vector2(-110, -85 * sgn), 10.0, c, 0.45, 0.0, body + Vector2(110, 85 * sgn))
	var sl: SpriteFrames = fx.fx2_frames("slash_magenta", 18.0)
	if sl != null:
		for a in [0.66, -0.66]:
			fx._anim(sl, body, 3.0, Color(1.5, 1.1, 1.5), a)
	fx._shape("shock", s.at, 160.0, c, 0.55, 0.0, 10.0)
	fx._shape("rays", body, 130.0, Color.WHITE.lerp(c, 0.4), 0.45, s.rot, 12)
	fx._pop_l(body, 13.0, Color.WHITE, 0.18, true)
	fx._emit(body, _hdr(c, 1.7), 30, 100.0, 260.0, 0.5, Vector2.ZERO, 1.2, 2.6, 0.0, 0.0, 200.0)
	fx.screen.flash(Color(1.0, 0.85, 1.0), 0.42 * s.m, 0.3)
	_extra_art(s, "finish")
	if fx._near_view(s.at, 400.0):
		fx.screen.shock(s.at, 170.0, 0.016 * s.m, 0.5)
	if mine:
		fx.screen.chroma(0.014, 0.4)
		fx.punch(0.07, 7.5)
	else:
		fx.punch(0.0, 2.5)


## 여운: 일정 간격으로 되풀이되는 작은 연출
func _linger(s: Show, delta: float) -> void:
	s.tick -= delta
	s.tick2 -= delta
	match s.kind:
		"iron_citadel":
			if s.tick <= 0.0:
				s.tick = 0.9
				# 도발 맥동 (붉은 고리가 퍼져 적을 끌어당기는 느낌)
				fx._ring_l(s.at, 140.0, Color(1.0, 0.35, 0.3), 0.7, 2.0)
				fx._shape("implode", s.at + Vector2(0, -12), 40.0, s.col, 0.3)
		"rune_surge":
			if s.tick <= 0.0:
				s.tick = 0.22
				var k := randi() % 3
				var orb := _orb(s, k, 3, 22.0, 4.0)
				fx._anim(fx._spark, orb, 0.3, Color(0.6, 1.2, 1.4, 0.5)) # 여운 불꽃도 옅게 (캐릭터가 보이게)
		"doom_toll":
			if s.tick2 <= 0.0:
				s.tick2 = 0.25
				fx._emit(s.at + Vector2(0, -36), Color(2.2, 1.8, 0.7), 3, 10.0, 25.0, 0.8, Vector2(0, -40), 1.0, 1.8, 10.0, 0.0, 0.0)
		"radiant_fall":
			if s.tick <= 0.0:
				s.tick = 0.2
				fx._emit(s.at + Vector2(0, -30), Color(2.4, 2.1, 1.1), 4, 10.0, 30.0, 0.8, Vector2(0, -40), 1.0, 2.0, 16.0, 0.0, 0.0)
		"legion":
			if s.tick <= 0.0:
				s.tick = 0.35
				fx._emit(s.at + Vector2(0, -6), Color(0.6, 2.4, 0.7), 3, 8.0, 20.0, 1.0, Vector2(0, -70), 1.0, 2.0, 20.0, 0.0, 0.0)


# ---------------------------------------------------------------- 갱신·그리기

func _process(delta: float) -> void:
	if _shows.is_empty():
		return
	var i := 0
	while i < _shows.size():
		var s: Show = _shows[i]
		fx.other = s.m < 1.0
		s.t += delta
		var p := _player(s.peer)
		if p != null:
			s.at = p.position
		if s.beat < 0 and s.t >= LEAD:
			s.beat = 0
			if s.m >= 1.0:
				_burst(s)
			else:
				_ult3(s)
		if s.m < 1.0:
			# 남의 궁극기: 나머지 박자·여운은 그리지 않는다
			if s.t >= s.total + 0.6:
				_shows.remove_at(i)
			else:
				i += 1
			continue
		if s.kind == "radiant_fall" and not s.impact and s.t >= LEAD + DROP_TIME:
			s.impact = true
			_drop_impact(s)
		if s.beat >= 0:
			var bt: Array = BEATS.get(s.kind, [])
			while s.beat < bt.size() and s.t >= bt[s.beat]:
				_beat(s, s.beat)
				s.beat += 1
		if s.kind == "execution_dance" and not s.finished and s.t >= maxf(s.total - 0.1, LEAD + 0.2):
			s.finished = true
			_finisher(s)
		if s.kind == "doom_toll":
			var n := Player.doom_tolls(s.total)
			while s.tolls < n and s.t >= Player.DOOM_LEAD + s.tolls * Player.DOOM_GAP:
				s.tolls += 1
				_toll(s, s.tolls == n)
		if s.beat >= 0 and s.t < s.total:
			_linger(s, delta)
		if s.t < s.total + 0.2:
			fx.dim_follow(s.at)
		if s.t >= s.total + 0.6:
			_shows.remove_at(i)
		else:
			i += 1
	fx.other = false
	queue_redraw()


func _draw() -> void:
	for s: Show in _shows:
		var grow := clampf((s.t - LEAD) / 0.25, 0.0, 1.0)
		var fade := clampf((s.total + 0.4 - s.t) / 0.6, 0.0, 1.0)
		if s.m < 1.0:
			continue
		var a: float = fade * clampf(s.t / 0.1, 0.0, 1.0)
		if a <= 0.0:
			continue
		var c := s.col
		var h := _hdr(c, 1.8)
		var body := s.at + Vector2(0, -12)
		match s.kind:
			"iron_citadel":
				# 육각 방벽: 두 겹이 반대로 돌고, 꼭짓점에 빛
				var r := 28.0 + 10.0 * (1.0 - grow)
				_hex(body, r, s.t * 0.7, Color(h.r, h.g, h.b, 0.85 * a), 2.0, Color(c.r, c.g, c.b, 0.12 * a))
				_hex(body, r + 5.0, -s.t * 0.45, Color(h.r, h.g, h.b, 0.35 * a), 1.0, Color(0, 0, 0, 0))
				for k in 6:
					var v := body + Vector2.RIGHT.rotated(s.t * 0.7 + TAU * k / 6.0) * r
					draw_circle(v, 1.6 + 0.8 * sin(s.t * 6.0 + k), Color(2.4, 2.6, 3.0, a))
			"rune_surge":
				# 발밑 룬 마법진: 터질 때 크게 펼쳐졌다가 발밑으로 줄어든다
				var big := 1.0 + 1.6 * (1.0 - clampf((s.t - LEAD) / 0.5, 0.0, 1.0)) if s.t >= LEAD else 0.4 + 2.2 * s.t / LEAD
				# 2026-12-08 (사용자: "룬 폭주할때 캐릭터가 잘 안보인다"): 터진 뒤 8초 여운은 아주 옅게, 원은 발밑에 작게
				var dim := lerpf(0.8, 0.22, clampf((s.t - LEAD - 0.4) / 0.4, 0.0, 1.0))
				a *= dim / 0.8
				# 바닥에 눕힌 원 (세로 0.45배): 몸을 덮지 않게 발밑에만
				var flat := lerpf(1.0, 0.45, clampf((s.t - LEAD - 0.4) / 0.4, 0.0, 1.0))
				draw_set_transform(s.at, 0.0, Vector2(1.0, flat))
				if s.m >= 1.0: # 아군 궁극의 마법진은 숨긴다
					_rune_circle(Vector2.ZERO, 26.0 * big, s.t * 1.3, Color(h.r, h.g, h.b, 0.4 * a))
				draw_set_transform(Vector2.ZERO)
				for k in 3:
					var o := _orb(s, k, 3, 22.0, 4.0)
					var o2 := _orb(s, k, 3, 22.0, 4.0, -0.35)
					draw_line(o2, o, Color(h.r, h.g, h.b, 0.5 * a), 1.5)
					draw_circle(o, 2.4, Color(2.2, 3.0, 3.2, a))
			"execution_dance":
				# 시전자 둘레의 붉은 칼날 고리
				var rr := 18.0 + 4.0 * sin(s.t * 20.0)
				draw_arc(body, rr, s.t * 9.0, s.t * 9.0 + 4.2, 20, Color(h.r, h.g, h.b, 0.8 * a), 2.0)
			"doom_toll":
				# 종이 닿는 범위(점선 고리) + 머리 위에서 흔들리는 종 + 둘레를 도는 음표
				var g := Color(2.4, 1.8, 0.7)
				var r := Player.DOOM_R * (0.3 + 0.7 * grow)
				if s.m >= 1.0: # 아군 궁극의 마법진은 숨긴다
					Rune.circle(self, s.at, r, Color(g.r, g.g, g.b, 0.3 * a), 1.0, s.t * 0.6)
				var since := fmod(maxf(s.t - Player.DOOM_LEAD, 0.0), Player.DOOM_GAP) / Player.DOOM_GAP
				_bell(s.at + Vector2(0, -44), 7.0 * grow, sin(since * TAU) * 0.5 * (1.0 - since), Color(h.r * 1.3, h.g * 1.2, h.b, a))
				for k in 4:
					var ang := s.t * 2.2 + TAU * k / 4.0
					var p := body + Vector2(cos(ang) * 26.0, sin(ang) * 12.0 - 6.0 + sin(s.t * 5.0 + k) * 3.0)
					_note(p, Color(h.r * 1.2, h.g * 1.2, h.b, a))
			"radiant_fall":
				# 심판 범위: 시전자를 따라가는 금빛 점선 고리(빛기둥이 떨어지는 범위) + 머리 위 빛 십자
				var g := Color(2.4, 2.0, 1.0)
				var r := 280.0 * (0.3 + 0.7 * grow)
				if s.m >= 1.0: # 아군 궁극의 마법진은 숨긴다
					Rune.circle(self, s.at, r, Color(g.r, g.g, g.b, 0.32 * a), 1.0, -s.t * 0.5)
				if s.m >= 1.0: # 아군 궁극의 마법진은 숨긴다
					Rune.circle(self, s.at, 26.0 * grow, Color(g.r, g.g, g.b, 0.5 * a), 1.2, s.t * 1.2)
				var top := s.at + Vector2(0, -40)
				var cr := 7.0 * grow
				draw_line(top + Vector2(0, -cr * 1.5), top + Vector2(0, cr), Color(2.8, 2.5, 1.4, 0.8 * a), 2.0)
				draw_line(top + Vector2(-cr, -cr * 0.5), top + Vector2(cr, -cr * 0.5), Color(2.8, 2.5, 1.4, 0.8 * a), 2.0)
				# 한 점으로 모인 빛이 커지면서 시전자에게 급강하한다.
				var drop := clampf((s.t - LEAD) / DROP_TIME, 0.0, 1.0)
				if s.t < LEAD:
					drop = 0.0
				var eased := 1.0 - pow(1.0 - drop, 3.0)
				var orb := s.at + Vector2(0, -250.0 + 238.0 * eased)
				var orad := 5.0 + 18.0 * drop
				if not s.impact:
					draw_line(orb + Vector2(0, -orad * 3.0), orb + Vector2(0, -orad), Color(2.4, 2.0, 0.9, 0.65 * a), 3.0)
					draw_circle(orb, orad * 1.8, Color(1.0, 0.8, 0.25, 0.18 * a))
					draw_circle(orb, orad, Color(3.0, 2.7, 1.3, 0.95 * a))
			"legion":
				# 시전 자리의 무덤 문(검은 구덩이 + 초록 테두리)은 2초쯤 남고, 시전자 둘레엔 넋 세 개가 돈다
				var pit := clampf((2.2 - s.t) / 0.6, 0.0, 1.0) * grow
				if pit > 0.0:
					draw_circle(s.pos, 52.0 * grow, Color(0.01, 0.04, 0.01, 0.6 * pit))
					if s.m >= 1.0: # 아군 궁극의 마법진은 숨긴다
						Rune.circle(self, s.pos, 52.0 * grow, Color(0.8, 2.4, 0.7, 0.55 * pit), 1.2, -s.t * 0.8)
				for k in 3:
					var o := _orb(s, k, 3, 20.0, -2.6)
					var o2 := _orb(s, k, 3, 20.0, -2.6, 0.3)
					draw_line(o2 + Vector2(0, -3), o, Color(0.6, 2.0, 0.6, 0.45 * a), 2.0)
					draw_circle(o, 2.6, Color(0.9, 2.8, 0.9, a))


# ---------------------------------------------------------------- 도움 함수

func _orb(s: Show, k: int, n: int, r: float, speed: float, lag := 0.0) -> Vector2:
	var ang := (s.t - lag / maxf(absf(speed), 0.1)) * speed + TAU * k / n + s.rot
	return s.at + Vector2(cos(ang) * r, sin(ang) * r * 0.55 - 14.0)


func _hex(c: Vector2, r: float, rot: float, line: Color, w: float, fill: Color) -> void:
	var pts := PackedVector2Array()
	for k in 7:
		pts.append(c + Vector2.RIGHT.rotated(rot + TAU * k / 6.0) * r)
	if fill.a > 0.0:
		var poly := pts.slice(0, 6)
		draw_colored_polygon(poly, fill)
	draw_polyline(pts, line, w)


func _rune_circle(c: Vector2, r: float, rot: float, col: Color) -> void:
	draw_arc(c, r, 0.0, TAU, 48, col, 1.5)
	draw_arc(c, r * 0.8, 0.0, TAU, 40, Color(col.r, col.g, col.b, col.a * 0.7), 1.0)
	# 팔각 별 (한 칸씩 건너 이은 선)
	var pts := PackedVector2Array()
	for k in 9:
		pts.append(c + Vector2.RIGHT.rotated(rot + TAU * (k * 3 % 8) / 8.0) * r * 0.8)
	draw_polyline(pts, Color(col.r, col.g, col.b, col.a * 0.6), 1.0)
	# 바깥 눈금 (룬 글자 자리)
	for k in 12:
		var u := Vector2.RIGHT.rotated(-rot * 0.7 + TAU * k / 12.0)
		draw_line(c + u * r * 0.84, c + u * r * 0.96, col, 1.5)


## 작은 종 (꼭지에 매달려 rot 만큼 흔들린다)
func _bell(top: Vector2, r: float, rot: float, col: Color) -> void:
	if r <= 0.5:
		return
	var pts := PackedVector2Array()
	for v: Vector2 in [Vector2(-0.45, 0.0), Vector2(-0.55, 0.6), Vector2(-1.0, 1.3), Vector2(1.0, 1.3), Vector2(0.55, 0.6), Vector2(0.45, 0.0)]:
		pts.append(top + (v * r).rotated(rot))
	draw_colored_polygon(pts, Color(col.r, col.g, col.b, col.a * 0.85))
	draw_circle(top + (Vector2(0, 1.5) * r).rotated(rot), r * 0.22, Color(2.8, 2.4, 1.4, col.a))
	draw_line(top + Vector2(0, -r * 0.4), top, Color(col.r, col.g, col.b, col.a), 1.0)


func _note(p: Vector2, col: Color) -> void:
	draw_circle(p, 2.0, col)
	draw_line(p + Vector2(1.6, 0), p + Vector2(1.6, -7), col, 1.0)
	draw_line(p + Vector2(1.6, -7), p + Vector2(4.5, -5), col, 1.0)


## 새 그림이 있으면 덧붙인다 (assets/sprites/fx2/ult2_*). 없으면 아무것도 안 한다.
func _extra_art(s: Show, phase: String) -> void:
	if phase == "burst" and _has_ult3(s.kind):
		return
	var name := ""
	var sc := 1.0
	var lift := 10.0
	var add := true
	var tint := Color(1.3, 1.3, 1.3)
	match [s.kind, phase]:
		["iron_citadel", "burst"]:
			name = "ult2_citadel_dome"; sc = 1.0; lift = 14.0
		["rune_surge", "burst"]:
			name = "ult2_rune_circle"; sc = 1.4; lift = 0.0
		["execution_dance", "finish"]:
			name = "ult2_execution_x"; sc = 1.6; lift = 12.0
		["radiant_fall", "burst"]:
			name = "ult2_sanctuary_pillar"; sc = 1.2; lift = 50.0; tint = Color(2.1, 1.15, 0.45)
		["legion", "burst"]:
			name = "ult2_legion_gate"; sc = 1.3; lift = 0.0; add = false
	if name == "":
		return
	var f: SpriteFrames = fx.fx2_frames(name, 12.0)
	if f != null:
		fx._anim(f, s.at - Vector2(0, lift), sc, tint, 0.0, add)


func _hdr(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k)


func _player(peer: int) -> Node2D:
	var g := fx.get_parent()
	if g == null or not g.has_method("player_by_peer"):
		return null
	var p: Node2D = g.player_by_peer(peer)
	if p == null or not is_instance_valid(p) or p.is_queued_for_deletion():
		return null
	return p


func _is_mine(peer: int) -> bool:
	var g := fx.get_parent()
	if g == null:
		return true
	var lp: Node2D = g.get("local_player")
	if lp == null or not is_instance_valid(lp):
		return true
	return int(lp.get("peer_id")) == peer
