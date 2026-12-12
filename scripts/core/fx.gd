class_name Fx
extends Node2D
## 화면에만 보이는 연출. 판정과 무관하므로 각 클라이언트가 따로 재생해도 된다.
## 모든 노드는 풀에서 재사용한다.
##
## 공개 함수(ring, play, death_burst ...)는 온라인 방장일 때 참가자에게도 이벤트를 보낸다.
## 그 안에서 덧붙이는 연출(번쩍임, 고리, 입자, 화면 흔들림)은 모두 _로 시작하는 "이 화면 전용" 함수로만 그린다.
## 그래야 이벤트 수가 늘지 않고, 참가자도 같은 이벤트 하나로 같은 연출을 본다.

const FX := "res://assets/sprites/fx/"
## M4 이펙트 묶음 (art/추가로 생성할 이미지 프롬프트 (M4 이펙트 묶음) 을 자른 프레임): <이름>_<번호>.png
const FX2 := "res://assets/sprites/fx2/"
const MAX_NUMBERS := 60
const MAX_SHAPES := 120
## 한 프레임에 새로 그리는 작은 번쩍임 수 (많이 죽거나 맞을 때 그리기 비용 제한)
const POPS_PER_FRAME := 8
const FxScreen := preload("res://scripts/core/fx_screen.gd")
const FxUlt := preload("res://scripts/core/fx_ult.gd")

## 궁극기 동안 월드를 어둡게 (이펙트 층(z 8) 바로 아래 z 7 에 그린다 → 이펙트만 밝게 남는다)
const DIM_SHADER := """
shader_type canvas_item;
uniform float dark = 0.0;
uniform float radius = 40.0;
uniform vec4 tint : source_color = vec4(0.02, 0.0, 0.06, 1.0);
varying vec2 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float l = length(lp * vec2(1.0, 1.3));
	float s = smoothstep(radius, radius * 4.0, l);
	COLOR = vec4(tint.rgb, dark * (0.3 + 0.7 * s));
}
"""

var camera: Camera2D
## 온라인 방장일 때만 설정된다. 이펙트 호출을 참가자에게도 보낸다.
var sync: NetSync = null
var screen: FxScreen
var ult: FxUlt
var _add := CanvasItemMaterial.new()
var _explosion: SpriteFrames
var _spark: SpriteFrames
var _burst_tex: Texture2D
var _num_pool: Array[Label] = []
var _num_live: Array = [] # [label, 남은 시간, 속도, 전체 시간, 처음 크기, 중력]
var _anim_pool: Array[AnimatedSprite2D] = []
var _anim_made := 0
var _bolt_pool: Array[Line2D] = []
var _bolt_live: Array = [] # [line, t]
var _part_pool: Array[CPUParticles2D] = []
var _sprite_live: Array = [] # [sprite, t, total, grow]
var _ghost_pool: Array[Sprite2D] = []
var _ghost_live: Array = [] # [sprite, t, total]
var _fx2 := {} # 이름 -> SpriteFrames
## 지금 만드는 이펙트가 다른 사람(동료·AI) 것인가. Player.tick / FxUlt 가 켜고 끈다.
## 켜져 있으면 내 화면에서만 옅고 작게 그리고, 화면 전체 연출(번쩍·흔들림·어둡게)은 하지 않는다.
## 참가자에게 보내는 이벤트는 그대로 (참가자 화면에서는 그 사람이 판단한다).
var other := false
var src_peer := -1 # 지금 이펙트를 낸 사람 (협동: 참가자 화면에서 남의 것을 옅게). -1 = 주인 없음
var _last_play := {} # 이름 -> 마지막 재생 시각(ms), 같은 이펙트가 너무 몰리면 건너뛴다
var _shake := 0.0
var _kick := Vector2.ZERO # 한 방향으로 밀리는 카메라 (베기 방향 등)
var _zoom := 0.0 # 확대 펀치 (0 이면 원래 배율)
var _zooming := false
var _base_zoom := Vector2.ONE
var _dim: Node2D
var _dim_mat := ShaderMaterial.new()
var _dim_a := 0.0
var _dim_target := 0.0
var _dim_hold := 0.0
var _dim_rate := 1.0
var _pops := 0
var _ls_norm := LabelSettings.new()
var _ls_crit := LabelSettings.new()
var _ls_dot := LabelSettings.new()
var _ls_heal := LabelSettings.new()
var numbers_enabled := true
var _ls_elem := {} # 속성 -> LabelSettings (피해 숫자 색)
var _ls_react := LabelSettings.new()
## 선으로 그리는 도형 연출: [종류, 위치, 반지름, 색, 남은 시간, 전체 시간, 방향, 덧값]
## 종류: "ring" 퍼지는 고리(덧값=굵기), "arc" 반원 베기, "tele" 공격 예고 원(안이 차오름),
##       "shock" 굵은 충격파(덧값=굵기), "pop" 번쩍 원판, "implode" 빨려 드는 고리,
##       "rays" 빛살(덧값=갈래 수), "slash" 베기 자국(덧값=끝 위치), "pillar" 하늘 빛기둥(덧값=높이)
var _shapes: Array = []


## 가벼운 모드(Perf.lite) 상한
var _max_numbers := MAX_NUMBERS
var _max_pops := POPS_PER_FRAME
var _max_parts := 64
var _max_anims := 100000


func _ready() -> void:
	z_index = 8
	if Perf.lite():
		_max_numbers = Perf.NUMBERS
		_max_pops = Perf.POPS
		_max_parts = Perf.PARTICLES
		_max_anims = Perf.ANIMS
	_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_explosion = _frames("explosion_", 5, 18.0)
	_spark = fx2_frames("spark", 22.0)
	if _spark == null:
		_spark = _frames("hit_spark_", 4, 24.0)
	_burst_tex = load(FX + "level_up_burst.png")
	for pair in [[_ls_norm, 9, Color(1, 1, 1)], [_ls_crit, 13, Color(1.0, 0.85, 0.3)], [_ls_dot, 8, Color(1.0, 0.6, 0.35)], [_ls_heal, 9, Color(0.5, 1.0, 0.7)]]:
		var ls: LabelSettings = pair[0]
		ls.font_size = pair[1]
		ls.font_color = pair[2]
		ls.outline_size = 3
		ls.outline_color = Color(0.05, 0.03, 0.08)
	_ls_crit.outline_size = 4
	_ls_crit.outline_color = Color(0.25, 0.05, 0.02)
	for k: String in Elem.COLOR:
		if k == Elem.PHYS:
			continue
		var ls := LabelSettings.new()
		ls.font_size = 9
		ls.font_color = Elem.COLOR[k]
		ls.outline_size = 3
		ls.outline_color = Color(0.05, 0.03, 0.08)
		_ls_elem[k] = ls
	_ls_react.font_size = 10
	_ls_react.outline_size = 4
	_ls_react.outline_color = Color(0.05, 0.03, 0.08)
	# 월드 어둡게
	var sh := Shader.new()
	sh.code = DIM_SHADER
	_dim_mat.shader = sh
	_dim = Node2D.new()
	_dim.z_as_relative = false
	_dim.z_index = 7
	_dim.material = _dim_mat
	_dim.draw.connect(func() -> void: _dim.draw_rect(Rect2(-3000, -3000, 6000, 6000), Color.WHITE))
	_dim.hide()
	add_child(_dim)
	screen = FxScreen.new()
	add_child(screen)
	ult = FxUlt.new()
	ult.fx = self
	add_child(ult)


func _frames(prefix: String, n: int, fps: float) -> SpriteFrames:
	var f := SpriteFrames.new()
	f.set_animation_loop("default", false)
	f.set_animation_speed("default", fps)
	for i in n:
		f.add_frame("default", load(FX + prefix + str(i) + ".png"))
	return f


var perf_us := 0 # 진단 (hud._perf_line)


func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_process_body(delta)
	perf_us += Time.get_ticks_usec() - t0


func _process_body(delta: float) -> void:
	_pops = 0
	# 피해 숫자: 크게 튀어나왔다가(팝) 작아지며 포물선으로 떨어진다
	var i := 0
	while i < _num_live.size():
		var it: Array = _num_live[i]
		var l: Label = it[0]
		it[1] -= delta
		l.position += it[2] * delta
		it[2].y += it[5] * delta
		var age: float = it[3] - it[1]
		var k := clampf(age / 0.12, 0.0, 1.0)
		var s: float = 1.0 + (it[4] - 1.0) * (1.0 - k) * (1.0 - k)
		if it[1] < 0.15:
			s *= 0.55 + 0.45 * it[1] / 0.15
		l.scale = Vector2(s, s)
		l.modulate.a = clampf(it[1] / 0.2, 0.0, 1.0)
		if it[1] <= 0.0:
			l.hide()
			_num_pool.append(l)
			_num_live.remove_at(i)
		else:
			i += 1
	# 번개
	i = 0
	while i < _bolt_live.size():
		var b: Array = _bolt_live[i]
		b[1] -= delta
		var ln: Line2D = b[0]
		ln.modulate.a = clampf(b[1] / 0.15, 0.0, 1.0)
		if b[1] <= 0.0:
			ln.hide()
			_bolt_pool.append(ln)
			_bolt_live.remove_at(i)
		else:
			i += 1
	# 단발 스프라이트(빛기둥)
	i = 0
	while i < _sprite_live.size():
		var s: Array = _sprite_live[i]
		s[1] -= delta
		var sp: Sprite2D = s[0]
		var k: float = 1.0 - s[1] / s[2]
		sp.scale = Vector2.ONE * (s[3] * (0.6 + k * 0.6))
		sp.modulate.a = 1.0 - k
		if s[1] <= 0.0:
			sp.queue_free()
			_sprite_live.remove_at(i)
		else:
			i += 1
	# 잔상
	i = 0
	while i < _ghost_live.size():
		var g: Array = _ghost_live[i]
		g[1] -= delta
		var gs: Sprite2D = g[0]
		gs.modulate.a = clampf(g[1] / g[2], 0.0, 1.0)
		if g[1] <= 0.0:
			gs.hide()
			_ghost_pool.append(gs)
			_ghost_live.remove_at(i)
		else:
			i += 1
	# 도형
	if not _shapes.is_empty():
		i = 0
		while i < _shapes.size():
			_shapes[i][4] -= delta
			if _shapes[i][4] <= 0.0:
				_shapes.remove_at(i)
			else:
				i += 1
		queue_redraw()
	elif _drawn:
		_drawn = false
		queue_redraw()
	# 월드 어둡게
	if _dim_hold > 0.0:
		_dim_hold -= delta
		_dim_a = move_toward(_dim_a, _dim_target, delta * 5.0)
	elif _dim_a > 0.0:
		_dim_a = move_toward(_dim_a, 0.0, delta * _dim_rate)
	if _dim_a > 0.001:
		if not _dim.visible:
			_dim.show()
			_dim.queue_redraw()
		_dim_mat.set_shader_parameter("dark", _dim_a)
	elif _dim.visible:
		_dim.hide()
	# 카메라: 흔들림 + 밀림 + 확대 펀치 (이 함수만 camera.offset / zoom 을 바꾼다)
	if camera != null:
		var off := Vector2.ZERO
		if _shake > 0.0:
			_shake = maxf(_shake - delta * 18.0, 0.0)
			off = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
		if _kick != Vector2.ZERO:
			off += _kick
			_kick *= exp(-delta * 16.0)
			if _kick.length_squared() < 0.01:
				_kick = Vector2.ZERO
		camera.offset = off
		if _zoom > 0.0:
			if not _zooming:
				_base_zoom = camera.zoom
				_zooming = true
			_zoom *= exp(-delta * 7.0)
			if _zoom < 0.001:
				_zoom = 0.0
			camera.zoom = _base_zoom * (1.0 + _zoom)
		elif _zooming:
			camera.zoom = _base_zoom
			_zooming = false


var _drawn := false


func _draw() -> void:
	_drawn = not _shapes.is_empty()
	for sh: Array in _shapes:
		var kind: String = sh[0]
		var pos: Vector2 = sh[1]
		var r: float = sh[2]
		var c: Color = sh[3]
		var k: float = 1.0 - sh[4] / sh[5] # 0 -> 1
		var e := 1.0 - (1.0 - k) * (1.0 - k) * (1.0 - k) # 빠르게 퍼지고 천천히 멈춤
		match kind:
			"ring":
				# 룬 마법진: 커지며 퍼지지 않고 제자리에서 살짝 펼쳐진 뒤 돌며 사라진다
				# (2026-12-08, 사용자: "그냥 동심원이 커지는것은 별로 보기 좋지 않다")
				var rr := r * (0.88 + 0.12 * e)
				var w: float = sh[7]
				var fa := minf(k / 0.12, 1.0) * (1.0 - k * k)
				Rune.circle(self, pos, rr, Color(c.r, c.g, c.b, fa * 0.7), minf(w, 1.2) * (1.0 - k * 0.4), k * 1.2 + pos.x * 0.013)
			"arc":
				var d: float = sh[6]
				draw_arc(pos, r, d - 1.4, d + 1.4, 24, Color(c.r * 2.2, c.g * 2.2, c.b * 2.2, 1.0 - k), 4.0 * (1.0 - k) + 1.0)
				draw_arc(pos, r * 0.7, d - 1.1, d + 1.1, 18, Color(c.r * 1.5, c.g * 1.5, c.b * 1.5, (1.0 - k) * 0.6), 2.0)
			"tele":
				Rune.circle(self, pos, r, Color(2.2, 0.4, 0.5, 0.9), 1.5, k * 0.8, 1.0, 0.0, 1.0)
				draw_circle(pos, r * k, Color(1.0, 0.15, 0.25, 0.22))
			"shock":
				# 충격: 마법진이 한 번 번쩍 새겨지고 돌며 흐려진다 (퍼지는 동심원 대신)
				var a := minf(k / 0.1, 1.0) * (1.0 - k) * (1.0 - k)
				var w: float = sh[7] * 0.25 + 1.0
				draw_circle(pos, r, Color(c.r, c.g, c.b, 0.03 * (1.0 - k)))
				Rune.circle(self, pos, r * (0.94 + 0.06 * e), Color(c.r, c.g, c.b, a * 0.55), minf(w, 1.3), k * 0.9 + r * 0.01)
			"tele_soft":
				draw_set_transform(pos, 0.0, Vector2(1.0, 0.6))
				draw_circle(Vector2.ZERO, r * k, Color(c.r, c.g, c.b, 0.12 + 0.1 * k))
				draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(c.r, c.g, c.b, 0.35 + 0.3 * k), 1.2)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"splat":
				# 고름 웅덩이: 처음 0.06초에 퍼지고, 마지막 40% 동안 옅어진다. 모양은 seed 로 정해진다
				var seed: float = sh[6]
				var grow := minf(k / 0.015, 1.0)
				var a := 1.0 - maxf((k - 0.6) / 0.4, 0.0)
				for j in 11:
					var h1 := fposmod(sin(j * 12.9898 + seed * 78.233) * 43758.5453, 1.0)
					var h2 := fposmod(sin(j * 39.3468 + seed * 11.135) * 24634.6345, 1.0)
					var off := Vector2.from_angle(TAU * h1) * r * (0.15 + 0.85 * h2) * grow if j > 0 else Vector2.ZERO
					var rad := r * (0.34 if j == 0 else 0.07 + 0.13 * (1.0 - h2)) * grow
					draw_set_transform(pos + off, 0.0, Vector2(1.0, 0.55))
					draw_circle(Vector2.ZERO, rad, Color(c.r, c.g, c.b, 0.7 * a))
					draw_circle(Vector2(-rad * 0.2, -rad * 0.25), rad * 0.45, Color(c.r * 2.0, c.g * 1.9, c.b * 2.4, 0.35 * a))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"pop":
				var a := (1.0 - k)
				draw_circle(pos, r * (0.5 + 0.7 * e), Color(c.r * 1.5, c.g * 1.5, c.b * 1.5, a * a * 0.85))
			"implode":
				var rr := r * (1.0 - e) + 3.0
				draw_arc(pos, rr, 0.0, TAU, _seg(rr), Color(c.r * 1.7, c.g * 1.7, c.b * 1.7, 0.3 + 0.7 * k), 1.0 + 2.0 * k)
			"rays":
				var n := int(sh[7])
				var base: float = sh[6]
				var a := 1.0 - k
				var col := Color(c.r * 1.6, c.g * 1.6, c.b * 1.6, a * 0.85)
				for j in n:
					var h := fposmod(sin(j * 12.9898 + base * 78.233) * 43758.5453, 1.0)
					var ang := base + TAU * j / n + (h - 0.5) * 0.25
					var u := Vector2.RIGHT.rotated(ang)
					var ln := r * (0.35 + 0.65 * e) * (0.55 + 0.45 * h)
					var p0 := pos + u * ln * 0.18
					var p1 := pos + u * ln
					var pw := u.orthogonal() * (2.6 * a + 0.4) * (0.6 + h * 0.6)
					draw_colored_polygon(PackedVector2Array([p0 + pw, p1, p0 - pw]), col)
			"slash":
				var to: Vector2 = sh[7]
				var a := 1.0 - k
				var mid := pos.lerp(to, 0.5)
				var perp := (to - pos).orthogonal().normalized()
				var w := r * (1.0 - k * 0.7)
				var ext := (to - pos) * 0.12 * e # 살짝 길어지며 사라진다
				draw_colored_polygon(PackedVector2Array([pos - ext, mid + perp * w, to + ext, mid - perp * w]), Color(c.r * 1.6, c.g * 1.6, c.b * 1.6, a))
				draw_colored_polygon(PackedVector2Array([pos - ext, mid + perp * w * 0.35, to + ext, mid - perp * w * 0.35]), Color(1.6, 1.6, 1.6, a))
			"pillar":
				var hgt: float = sh[7]
				var a := 1.0 - k
				var w := r * (1.0 - k * 0.75)
				var top := pos + Vector2(0, -hgt)
				var cb := Color(c.r * 1.3, c.g * 1.3, c.b * 1.3, a * 0.8)
				var ct := Color(cb.r, cb.g, cb.b, 0.0)
				draw_polygon(PackedVector2Array([top + Vector2(-w * 0.6, 0), top + Vector2(w * 0.6, 0), pos + Vector2(w, 0), pos + Vector2(-w, 0)]),
					PackedColorArray([ct, ct, cb, cb]))
				var cw := Color(1.5, 1.5, 1.5, a * 0.9)
				var cw0 := Color(1.5, 1.5, 1.5, 0.0)
				draw_polygon(PackedVector2Array([top + Vector2(-w * 0.15, 0), top + Vector2(w * 0.15, 0), pos + Vector2(w * 0.3, 0), pos + Vector2(-w * 0.3, 0)]),
					PackedColorArray([cw0, cw0, cw, cw]))
				draw_circle(pos, w * 1.2, Color(c.r, c.g, c.b, a * 0.25))


static func _seg(r: float) -> int:
	return clampi(int(r * 0.35) + 10, 12, 64)


# ---------------------------------------------------------------- 이 화면 전용 (이벤트를 보내지 않는다)

func _shape(kind: String, pos: Vector2, r: float, color: Color, t: float, dir := 0.0, extra: Variant = 2.0) -> void:
	if other:
		if kind == "pop" or kind == "rays" or kind == "shock" or kind == "implode" or kind == "ring":
			return
		color *= Player.OTHER_TINT
	if _shapes.size() >= MAX_SHAPES:
		# 2026-12-12 사용자: "보스의 바닥 장판이 나왔는데 작동을 끝까지 않하고 사라지는 이유" → 칸이 차면 가장 오래된 것을 지웠는데,
		# 오래 가는 보스 예고 원이 늘 맨 앞이라 스킬 번쩍임(pop·ring)에 밀려 먼저 지워졌다. 예고 원은 지우지 않고 그다음 오래된 것을 지운다
		var drop := 0
		while drop < _shapes.size() and str(_shapes[drop][0]).begins_with("tele"):
			drop += 1
		if drop >= _shapes.size():
			if kind.begins_with("tele"):
				_shapes.remove_at(0)
			else:
				return
		else:
			_shapes.remove_at(drop)
	_shapes.append([kind, pos, r, color, t, t, dir, extra])


func _ring_l(pos: Vector2, r: float, color: Color, t := 0.4, width := 2.0) -> void:
	_shape("ring", pos, r, color, t, 0.0, width)


## 작은 번쩍임 (한 프레임에 POPS_PER_FRAME 개까지)
func _pop_l(pos: Vector2, r: float, color: Color, t := 0.1, force := false) -> void:
	if not force:
		if _pops >= _max_pops:
			return
		_pops += 1
	_shape("pop", pos, r, color, t)


## 월드 어둡게. a 는 진하기(0~1), hold 초 동안 유지한 뒤 fade 초에 걸쳐 밝아진다.
func dim(pos: Vector2, a: float, hold: float, fade := 1.0, tint := Color(0.02, 0.0, 0.06), radius := 40.0) -> void:
	if other:
		return
	if _dim_hold > 0.0 and a < _dim_target:
		return # 더 진한 어둠이 이미 걸려 있다 (내 궁극기 중 동료 궁극기)
	_dim.position = pos
	_dim_target = clampf(a, 0.0, 1.0)
	_dim_hold = hold
	_dim_rate = _dim_target / maxf(fade, 0.05)
	_dim_mat.set_shader_parameter("tint", tint)
	_dim_mat.set_shader_parameter("radius", radius)


## 어둠의 밝은 중심을 시전자 위치로 옮긴다 (궁극기 동안 따라감)
func dim_follow(pos: Vector2) -> void:
	if _dim_a > 0.0:
		_dim.position = pos


## 카메라 펀치: 확대(최대 8%), 흔들림, 한 방향 밀림
func punch(zoom: float, shake_amt := 0.0, kick := Vector2.ZERO) -> void:
	if other:
		return
	_zoom = minf(maxf(_zoom, zoom), 0.08)
	_shake = minf(maxf(_shake, shake_amt), 8.0)
	_kick += kick


## 입자 한 번 터뜨리기. sphere 가 0 보다 크면 그 반지름 둘레에서 나오고, radial 이 음수면 가운데로 빨려 든다.
func _emit(pos: Vector2, color: Color, n: int, vmin: float, vmax: float, life: float, grav := Vector2(0, 120),
		smin := 1.0, smax := 2.0, sphere := 0.0, radial := 0.0, damp := 0.0) -> void:
	if other:
		n = n / 6
		if n <= 0:
			return
		color *= Player.OTHER_TINT
	if _max_parts < 64:
		n = maxi(1, n / 2) # 가벼운 모드: 입자 절반
	var p: CPUParticles2D = null
	for c in _part_pool:
		if not c.emitting:
			p = c
			break
	if p == null:
		if _part_pool.size() >= _max_parts:
			return
		p = CPUParticles2D.new()
		p.one_shot = true
		p.explosiveness = 1.0
		p.spread = 180.0
		p.material = _add
		p.local_coords = false
		add_child(p)
		_part_pool.append(p)
	p.amount = n
	p.lifetime = life
	p.gravity = grav
	p.initial_velocity_min = vmin
	p.initial_velocity_max = vmax
	p.scale_amount_min = smin
	p.scale_amount_max = smax
	p.damping_min = damp
	p.damping_max = damp
	p.radial_accel_min = radial
	p.radial_accel_max = radial
	if sphere > 0.0:
		p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
		p.emission_sphere_radius = sphere
	else:
		p.emission_shape = CPUParticles2D.EMISSION_SHAPE_POINT
	p.color = color
	p.position = pos
	p.restart()
	p.emitting = true


func _bolt_l(points: Array, color: Color, life := 0.18, width := 1.6) -> void:
	if other:
		color *= Player.OTHER_TINT
		width *= 0.7
	var ln: Line2D = _bolt_pool.pop_back() if not _bolt_pool.is_empty() else null
	if ln == null:
		ln = Line2D.new()
		ln.material = _add
		ln.joint_mode = Line2D.LINE_JOINT_SHARP
		add_child(ln)
	ln.width = width
	var pts := PackedVector2Array()
	for k in points.size() - 1:
		var a: Vector2 = points[k]
		var b: Vector2 = points[k + 1]
		var n := (b - a).orthogonal().normalized()
		pts.append(a)
		for s in range(1, 4):
			pts.append(a.lerp(b, s / 4.0) + n * randf_range(-5, 5))
	pts.append(points[points.size() - 1])
	ln.points = pts
	ln.default_color = color
	ln.modulate.a = 1.0
	ln.show()
	_bolt_live.append([ln, life])


## 잔상 (처형의 춤 등): 그 순간의 캐릭터 그림을 빛 더하기로 남겨 서서히 지운다
func _ghost_l(tex: Texture2D, pos: Vector2, offset: Vector2, sc: Vector2, flip: bool, color: Color, t := 0.3) -> void:
	if tex == null:
		return
	var g: Sprite2D = _ghost_pool.pop_back() if not _ghost_pool.is_empty() else null
	if g == null:
		g = Sprite2D.new()
		g.material = _add
		g.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(g)
	g.texture = tex
	g.position = pos
	g.offset = offset
	g.scale = sc
	g.flip_h = flip
	g.self_modulate = color
	g.modulate.a = 1.0
	g.show()
	_ghost_live.append([g, t, t])


## 화면 가운데(내 캐릭터) 근처인가: 화면 전체 연출은 내 근처 일에만
func _near_view(pos: Vector2, r := 60.0) -> bool:
	if camera == null:
		return true
	return pos.distance_squared_to(camera.position) < r * r


# ---------------------------------------------------------------- 공개 (방장이면 참가자에게도 보낸다)

## 퍼지는 고리 (오라 발동, 궁극기)
func ring(pos: Vector2, r: float, color: Color, t := 0.4) -> void:
	if sync: sync.push_event("ring", [pos, r, color, t])
	_ring_l(pos, r, color, t, 2.0 if r < 100.0 else 3.0)


## 버프·치유 범위 고리: 동료·AI 것이어도 내 화면에 그대로 보인다 (공격 고리는 other 일 때 숨는다)
## 2026-12-08 (사용자: "아군의 스킬원은 안보이게"): 이제 동료·AI 것은 다른 고리처럼 숨는다
func ring_buff(pos: Vector2, r: float, color: Color, t := 0.4) -> void:
	ring(pos, r, color, t)


## 반원 베기 (사슬 닻)
func arc_slash(pos: Vector2, dir: Vector2, r: float, color: Color) -> void:
	if sync: sync.push_event("arc_slash", [pos, dir, r, color])
	_shape("arc", pos, r, color, 0.22, dir.angle())
	var f := fx2_frames("slash_cyan", 22.0)
	if f != null:
		# 작은 그림(48px)을 크게 늘리면 픽셀이 뭉개진다 (2026-12-08, 사용자: "기사의 평타가 해상도 문제").
		# 배율은 2 까지만, 범위가 넓으면 호를 따라 여러 장을 나눠 붙인다
		var want := r * 1.6 / 48.0
		var tint := Color(color.r * 1.4, color.g * 1.4, color.b * 1.4)
		var d := dir.normalized()
		if want <= 2.0:
			_anim(f, pos + d * r * 0.35, want, tint, dir.angle())
		else:
			var n := clampi(ceili(want / 1.6), 2, 4)
			for k in n:
				var a := (k - (n - 1) * 0.5) * (2.2 / n)
				var u := d.rotated(a)
				_anim(f, pos + u * r * 0.62, 1.9, tint, u.angle())


## 공격 예고 원. t 초 동안 안이 차오른다. 판정은 호출한 쪽에서 t 뒤에 한다.
## 부푼 시체 경고: 부푸는 몸이 주인공이라 바닥에 옅은 독빛 원만 (안쪽이 차오르면 터진다)
func telegraph_soft(pos: Vector2, r: float, t: float) -> void:
	if sync: sync.push_event("telegraph_soft", [pos, r, t])
	_shape("tele_soft", pos, r, Color(0.55, 1.0, 0.25), t)


func telegraph(pos: Vector2, r: float, t: float) -> void:
	if sync: sync.push_event("telegraph", [pos, r, t])
	_shape("tele", pos, r, Color.RED, t)


## broadcast 가 false 면 이 화면만 흔든다 (내 캐릭터가 맞았을 때 등).
## 참가자에게는 [세기, true] 로 보낸다: 받은 쪽에서 false 는 "내가 맞음"(방장 player.take_damage 가 그 참가자에게만 보냄)이다.
func shake(amount: float, broadcast := true) -> void:
	if sync and broadcast: sync.push_event("shake", [amount, true])
	if other:
		return
	_shake = minf(maxf(_shake, amount), 8.0)
	# 내 캐릭터 피격 (take_damage 의 shake(1.2, false)). 천둥 구름 0.8 같은 약한 흔들림은 빼고.
	if not broadcast and amount >= 1.0:
		screen.hurt(0.4)
		_kick += Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized() * 1.5


func _number(pos: Vector2, text: String, ls: LabelSettings, life := 0.55, pop := 1.4, vel := Vector2.INF, grav := 200.0) -> void:
	if _num_live.size() >= _max_numbers:
		return
	var l: Label = _num_pool.pop_back() if not _num_pool.is_empty() else null
	if l == null:
		l = Label.new()
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(l)
	l.size = Vector2(40, 14)
	l.pivot_offset = l.size * 0.5
	l.label_settings = ls
	l.text = text
	l.position = pos - Vector2(20, 7) + Vector2(randf_range(-4, 4), 0)
	l.modulate.a = 1.0
	# 동료가 낸 숫자·반응 글자는 어둡고 옅게
	l.self_modulate = Color(0.6, 0.6, 0.65, 0.4) if other else Color.WHITE
	l.scale = Vector2(pop, pop)
	l.show()
	if vel == Vector2.INF:
		vel = Vector2(randf_range(-18, 18), randf_range(-75, -60))
	_num_live.append([l, life, vel, life, pop, grav])


func damage_number(pos: Vector2, amount: float, crit: bool, dot := false, elem := "") -> void:
	if sync: sync.push_event("damage_number_e", [pos, int(round(amount)), crit, dot, Elem.CODE.find(elem)])
	# 다른 사람이 낸 보통 피해 숫자는 띄우지 않는다 (치명타 숫자만, 별 터짐 없이)
	if other and not crit:
		return
	# 치명타: 금빛 별 터짐 + 번쩍 + 아주 작은 흔들림 (네트워크로는 피해 숫자만 보내고 각자 재생)
	if crit and not other:
		Sfx.play("crit")
		var now := Time.get_ticks_msec()
		if now - int(_last_play.get("crit", -1000)) > 60:
			_last_play["crit"] = now
			var f := fx2_frames("crit", 20.0)
			if f != null:
				_anim(f, pos + Vector2(0, 8), 0.8, Color(1.8, 1.5, 1.1), 0.0)
			_pop_l(pos + Vector2(0, 8), 7.0, Color(1.0, 0.85, 0.45), 0.1)
		if now - int(_last_play.get("crit_shake", -1000)) > 200:
			_last_play["crit_shake"] = now
			_shake = maxf(_shake, 0.7)
	if not numbers_enabled:
		return
	var ls: LabelSettings = _ls_crit if crit else _ls_elem.get(elem, _ls_dot if dot else _ls_norm)
	if crit:
		_number(pos, str(int(round(amount))) + "!", ls, 0.8, 2.1, Vector2(randf_range(-20, 20), -90.0), 230.0)
	elif dot:
		_number(pos, str(int(round(amount))), ls, 0.45, 1.15, Vector2(randf_range(-8, 8), -40.0), 60.0)
	else:
		_number(pos, str(int(round(amount))), ls, 0.55, 1.5)


## 네트워크로 받은 피해 숫자 (속성은 번호로 받는다)
func damage_number_e(pos: Vector2, amount: int, crit: bool, dot: bool, ei: int) -> void:
	damage_number(pos, amount, crit, dot, Elem.CODE[ei] if ei >= 0 and ei < Elem.CODE.size() else "")


## 반응 이름 (증기 폭발, 파쇄 ...). 같은 글자가 너무 자주 뜨지 않게 0.3초에 한 번.
func react_text(pos: Vector2, text: String, color: Color) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_last_play.get("t:" + text, -1000)) < 300:
		return
	_last_play["t:" + text] = now
	if sync: sync.push_event("react_text", [pos, text, color])
	if _num_live.size() >= _max_numbers:
		return
	var ls := LabelSettings.new()
	ls.font_size = _ls_react.font_size
	ls.outline_size = _ls_react.outline_size
	ls.outline_color = _ls_react.outline_color
	ls.font_color = color
	_number(pos, text, ls, 0.8, 1.7, Vector2(0, -30.0), 0.0)
	var l: Label = _num_live[_num_live.size() - 1][0]
	l.size = Vector2(80, 14)
	l.pivot_offset = l.size * 0.5
	l.position.x -= 20.0


func heal_text(pos: Vector2, amount: float) -> void:
	if sync: sync.push_event("heal_text", [pos, amount])
	_number(pos, "+" + str(int(round(amount))), _ls_heal, 0.8, 1.4, Vector2(randf_range(-6, 6), -40.0), 0.0)


## fx2 프레임 묶음. 없으면 null.
func fx2_frames(name: String, fps: float) -> SpriteFrames:
	if _fx2.has(name):
		return _fx2[name]
	var f: SpriteFrames = null
	for i in 16:
		var path := "%s%s_%d.png" % [FX2, name, i]
		if not ResourceLoader.exists(path):
			break
		if f == null:
			f = SpriteFrames.new()
			f.set_animation_loop("default", false)
			f.set_animation_speed("default", fps)
		f.add_frame("default", load(path))
	_fx2[name] = f
	return f


## 프레임 애니메이션 한 번 재생 (궁극기, 처치, 상자 등). add 는 빛 더하기 합성, rot 은 회전(라디안).
## lift 는 위로 띄우는 픽셀(바닥 기준 이펙트는 0, 몸 가운데는 12 정도).
func play(name: String, pos: Vector2, sc := 1.0, color := Color.WHITE, fps := 12.0, add := true, rot := 0.0, lift := 0.0) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_last_play.get(name, -1000)) < 25:
		return
	_last_play[name] = now
	# 참가자에게는 같은 이펙트를 80ms 에 한 번만 보낸다 (전송량)
	if sync and now - int(_last_play.get("n:" + name, -1000)) >= 80:
		_last_play["n:" + name] = now
		sync.push_event("play_p", [pos, name, snappedf(sc, 0.05), color, fps, add, snappedf(rot, 0.05), lift])
	_sound_for(name)
	var f := fx2_frames(name, fps)
	if f == null:
		return
	f.set_animation_speed("default", fps)
	_anim(f, pos - Vector2(0, lift), sc, color, rot, add)
	# 반응·무력화 같은 큰 사건은 번쩍임을 곁들인다
	if name.begins_with("rx_") or name == "en_stagger":
		_pop_l(pos - Vector2(0, lift), 12.0 * sc, Color(color.r, color.g, color.b).lerp(Color.WHITE, 0.4), 0.12)


## 네트워크로 받은 play (첫 인자가 위치여야 화면 밖 참가자에게 보내지 않는다)
func play_p(pos: Vector2, name: String, sc := 1.0, color := Color.WHITE, fps := 12.0, add := true, rot := 0.0, lift := 0.0) -> void:
	play(name, pos, sc, color, fps, add, rot, lift)


## 이펙트 이름에 맞는 효과음
func _sound_for(name: String) -> void:
	if name.begins_with("ult_"):
		Sfx.play("ult")
	elif name.begins_with("rx_"):
		Sfx.play("react")
	else:
		var s: String = {
			"cel_chest": "chest", "cel_coin": "coin", "cel_awaken": "awaken", "cel_revive": "revive",
			"cel_portal": "portal", "en_stagger": "stagger", "wp_bolt": "zap", "dust": "blink",
			"en_frost_hit": "freeze_hit", "en_lightning": "zap",
		}.get(name, "")
		if s != "":
			Sfx.play(s)


## 효과음만 (위치 근처의 참가자에게도). peer 를 주면 그 참가자에게만. pos 가 INF 면 모두에게.
func sfx(pos: Vector2, name: String, peer := 0) -> void:
	# 보석을 한꺼번에 주울 때 이벤트가 몰려 중요한 이벤트가 밀리지 않게 40ms 에 한 번
	var now := Time.get_ticks_msec()
	if now - int(_last_play.get("s:%s:%d" % [name, peer], -1000)) < 40:
		return
	_last_play["s:%s:%d" % [name, peer]] = now
	if sync:
		if pos == Vector2.INF:
			sync.push_event("sfx_g", [name], peer)
		else:
			sync.push_event("sfx", [pos, name], peer)
	if peer == 0 or sync == null:
		Sfx.play(name)
		# 보석 줍기: 작은 반짝임
		if name == "gem" and pos != Vector2.INF:
			_anim(_spark, pos + Vector2(0, -6), 0.45, Color(1.0, 1.9, 2.4))
			_pop_l(pos + Vector2(0, -6), 4.0, Color(0.6, 0.95, 1.0), 0.1)


func sfx_g(name: String) -> void:
	Sfx.play(name)


func _anim(frames: SpriteFrames, pos: Vector2, sc: float, color: Color, rot := INF, add := true) -> void:
	if other:
		color *= Player.OTHER_TINT
		sc *= 0.85
	var a: AnimatedSprite2D = _anim_pool.pop_back() if not _anim_pool.is_empty() else null
	if a == null:
		if _anim_made >= _max_anims:
			return
		_anim_made += 1
		a = AnimatedSprite2D.new()
		a.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(a)
		a.animation_finished.connect(func() -> void:
			a.hide()
			_anim_pool.append(a))
	a.material = _add if add else null
	a.sprite_frames = frames
	a.position = pos
	a.scale = Vector2.ONE * sc
	a.self_modulate = color
	a.rotation = randf() * TAU if rot == INF else rot
	a.show()
	a.frame = 0
	a.play("default")


func explosion(pos: Vector2, r: float) -> void:
	if sync: sync.push_event("explosion", [pos, r])
	Sfx.play("boom")
	_anim(_explosion, pos, r / 18.0, Color(1.8, 1.5, 1.2))
	_pop_l(pos, r * 0.45, Color(1.0, 0.75, 0.4), 0.14)
	if r >= 40.0:
		_shape("shock", pos, r * 1.15, Color(1.0, 0.6, 0.3), 0.32, 0.0, 4.0)


func hit_spark(pos: Vector2) -> void:
	if sync: sync.push_event("hit_spark", [pos])
	Sfx.play("hit")
	if _anim_pool.is_empty() and get_child_count() > 400:
		return
	_anim(_spark, pos, (1.0 if _fx2.get("spark") != null else 0.5) * randf_range(0.85, 1.2), Color(1.8, 1.6, 1.2))
	_pop_l(pos, 5.0, Color(1.0, 0.95, 0.8), 0.07)


## 네트워크로 받은 번개 (첫 인자는 거리 거르기용 위치)
func lightning_p(_at: Vector2, pts: PackedVector2Array, color: Color) -> void:
	var a: Array[Vector2] = []
	for v in pts:
		a.append(v)
	lightning(a, color)


func lightning(points: Array[Vector2], color := Color(1.6, 2.6, 3.2)) -> void:
	if sync: sync.push_event("lightning_p", [points[0], PackedVector2Array(points), color])
	Sfx.play("zap")
	_bolt_l(points, color)
	# 맞은 끝에 작은 번쩍
	_pop_l(points[points.size() - 1], 5.0, Color(color.r * 0.4, color.g * 0.4, color.b * 0.4), 0.08)


## 부푼 시체가 터짐: 초록 고름·살점이 튀어 바닥에 흩뿌려지고(몇 초 남음), 독 가스가 천천히 피어오른다
func gore_burst(pos: Vector2, r: float) -> void:
	if sync: sync.push_event("gore_burst", [pos, r])
	Sfx.play("kill_big")
	var at := pos + Vector2(0, -8)
	_pop_l(at, 14.0, Color(0.8, 1.2, 0.4), 0.12, true)
	# 바닥에 흩뿌려진 고름 (4초, 마지막 40% 동안 마름)
	_shape("splat", pos, r * 0.85, Color(0.3, 0.45, 0.08), 4.0, randf() * 100.0)
	# 고름 방울: 사방으로 튀어 떨어진다
	_emit(at, Color(0.6, 1.0, 0.2), 30, 70.0, 210.0, 0.75, Vector2(0, 300), 1.4, 3.0, 4.0, 0.0, 20.0)
	# 살점 (어두운 붉은 갈색)
	_emit(at, Color(0.55, 0.22, 0.18), 12, 50.0, 160.0, 0.7, Vector2(0, 320), 1.6, 2.8, 3.0, 0.0, 15.0)
	# 독 가스: 크고 느리게 위로
	_emit(at, Color(0.45, 0.8, 0.25, 0.45), 14, 8.0, 38.0, 1.4, Vector2(0, -18), 4.0, 7.5, r * 0.3, 0.0, 10.0)
	if _near_view(pos, 260.0):
		_shake = maxf(_shake, 1.2)


func death_burst(pos: Vector2, color: Color, big := false) -> void:
	if sync: sync.push_event("death_burst", [pos, color, big])
	Sfx.play("kill_big" if big else "kill")
	var at := pos + Vector2(0, -6)
	var light := Color(color.r, color.g, color.b).lerp(Color.WHITE, 0.55)
	# 처치 팝: 하얗게 번쩍이는 원판 + 작은 고리 (많이 죽을 때는 프레임당 수 제한)
	_pop_l(at, 16.0 if big else 7.0, light, 0.16 if big else 0.09, big)
	if big or _pops < _max_pops:
		_ring_l(at, 46.0 if big else 16.0, color, 0.4 if big else 0.22, 3.0 if big else 1.5)
	# 보라 연기로 흩어지는 처치 연출 (적 색을 살짝 섞음). 많이 죽을 때는 덜 그린다.
	var df := fx2_frames("death_burst", 16.0)
	if df != null and (big or _anim_pool.size() > 0 or get_child_count() < 300):
		var tint := Color(1.0, 1.0, 1.0).lerp(color, 0.35)
		_anim(df, at, 1.4 if big else 0.7, tint, 0.0, false)
	var c2 := Color(color.r * 2.0, color.g * 2.0, color.b * 2.0)
	if big:
		_emit(at, c2, 30, 60.0, 170.0, 0.6, Vector2(0, 140), 1.2, 2.6, 0.0, 0.0, 60.0)
		_shape("shock", at, 70.0, color, 0.4, 0.0, 6.0)
		_shape("rays", at, 60.0, light, 0.3, randf() * TAU, 9)
		var sw := fx2_frames("shockwave", 18.0)
		if sw != null:
			_anim(sw, at, 1.6, Color(1.4, 1.4, 1.4).lerp(color, 0.3))
		if _near_view(pos, 260.0):
			screen.shock(at, 80.0, 0.008, 0.4)
	else:
		_emit(at, c2, 9, 40.0, 110.0, 0.42, Vector2(0, 150), 1.0, 2.0, 0.0, 0.0, 30.0)


func level_up_burst(pos: Vector2) -> void:
	if sync: sync.push_event("level_up_burst", [pos])
	Sfx.play("levelup")
	var s := Sprite2D.new()
	s.texture = _burst_tex
	s.material = _add
	s.self_modulate = Color(2.0, 1.8, 1.2)
	s.offset = Vector2(0, -_burst_tex.get_height() * 0.45)
	s.position = pos
	add_child(s)
	_sprite_live.append([s, 0.7, 0.7, 0.9])
	var gold := Color(1.0, 0.82, 0.35)
	_ring_l(pos + Vector2(0, -4), 52.0, gold, 0.5, 2.5)
	_pop_l(pos + Vector2(0, -14), 14.0, Color(1.0, 0.95, 0.7), 0.18, true)
	_emit(pos + Vector2(0, -6), Color(2.2, 1.8, 0.8), 22, 30.0, 80.0, 0.8, Vector2(0, -90), 1.0, 2.0, 10.0, 0.0, 20.0)
	if _near_view(pos):
		screen.flash(Color(1.0, 0.9, 0.55), 0.18, 0.3)


# ---------------------------------------------------------------- 궁극기 (시전마다 이벤트 하나)

## 궁극기 연출 전체 (예고 → 폭발 → 여운). kind 는 ClassDefs 의 ult, peer 는 시전자 (여운이 따라간다),
## total 은 궁극기 지속 시간.
func ult_cast(pos: Vector2, kind: String, color: Color, peer := 0, total := 1.0) -> void:
	if sync: sync.push_event("ult_cast", [pos, kind, color, peer, total])
	Sfx.play("ult")
	ult.start(pos, kind, color, peer, total)


## 처형의 춤 한 번 베기 (from 에서 to 로 순간 이동하며 벤다). 예전 번개 이벤트 한 개를 대신한다.
func ult_dash(from: Vector2, to: Vector2, color: Color, peer := 0) -> void:
	if sync: sync.push_event("ult_dash", [from, to, color, peer])
	Sfx.play("zap")
	ult.dash(from, to, color, peer)
