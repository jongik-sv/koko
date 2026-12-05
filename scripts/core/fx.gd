class_name Fx
extends Node2D
## 화면에만 보이는 연출. 판정과 무관하므로 각 클라이언트가 따로 재생해도 된다.
## 모든 노드는 풀에서 재사용한다.

const FX := "res://assets/sprites/fx/"
const MAX_NUMBERS := 60

var camera: Camera2D
var _add := CanvasItemMaterial.new()
var _explosion: SpriteFrames
var _spark: SpriteFrames
var _burst_tex: Texture2D
var _num_pool: Array[Label] = []
var _num_live: Array = [] # [label, t, vel]
var _anim_pool: Array[AnimatedSprite2D] = []
var _bolt_pool: Array[Line2D] = []
var _bolt_live: Array = [] # [line, t]
var _part_pool: Array[CPUParticles2D] = []
var _sprite_live: Array = [] # [sprite, t, total, grow]
var _shake := 0.0
var _ls_norm := LabelSettings.new()
var _ls_crit := LabelSettings.new()
var _ls_dot := LabelSettings.new()
var _ls_heal := LabelSettings.new()
var numbers_enabled := true
## 선으로 그리는 도형 연출: [종류, 위치, 반지름, 색, 남은 시간, 전체 시간, 방향]
## 종류: "ring" 퍼지는 고리, "arc" 반원 베기, "tele" 공격 예고 원(안이 차오름)
var _shapes: Array = []


func _ready() -> void:
	z_index = 8
	_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_explosion = _frames("explosion_", 5, 18.0)
	_spark = _frames("hit_spark_", 4, 24.0)
	_burst_tex = load(FX + "level_up_burst.png")
	for pair in [[_ls_norm, 9, Color(1, 1, 1)], [_ls_crit, 12, Color(1.0, 0.85, 0.3)], [_ls_dot, 8, Color(1.0, 0.6, 0.35)], [_ls_heal, 9, Color(0.5, 1.0, 0.7)]]:
		var ls: LabelSettings = pair[0]
		ls.font_size = pair[1]
		ls.font_color = pair[2]
		ls.outline_size = 3
		ls.outline_color = Color(0.05, 0.03, 0.08)


func _frames(prefix: String, n: int, fps: float) -> SpriteFrames:
	var f := SpriteFrames.new()
	f.set_animation_loop("default", false)
	f.set_animation_speed("default", fps)
	for i in n:
		f.add_frame("default", load(FX + prefix + str(i) + ".png"))
	return f


func _process(delta: float) -> void:
	# 피해 숫자
	var i := 0
	while i < _num_live.size():
		var it: Array = _num_live[i]
		var l: Label = it[0]
		it[1] -= delta
		l.position += it[2] * delta
		it[2].y += 60.0 * delta
		l.modulate.a = clampf(it[1] / 0.25, 0.0, 1.0)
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
	# 화면 흔들림
	if camera != null:
		if _shake > 0.0:
			_shake = maxf(_shake - delta * 18.0, 0.0)
			camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
		else:
			camera.offset = Vector2.ZERO


var _drawn := false


func _draw() -> void:
	_drawn = not _shapes.is_empty()
	for sh: Array in _shapes:
		var kind: String = sh[0]
		var pos: Vector2 = sh[1]
		var r: float = sh[2]
		var c: Color = sh[3]
		var k: float = 1.0 - sh[4] / sh[5] # 0 -> 1
		match kind:
			"ring":
				var rr := r * (0.3 + 0.7 * k)
				draw_arc(pos, rr, 0.0, TAU, 64, Color(c.r * 2.0, c.g * 2.0, c.b * 2.0, 1.0 - k), 2.0)
			"arc":
				var d: float = sh[6]
				draw_arc(pos, r, d - 1.4, d + 1.4, 24, Color(c.r * 2.2, c.g * 2.2, c.b * 2.2, 1.0 - k), 4.0 * (1.0 - k) + 1.0)
				draw_arc(pos, r * 0.7, d - 1.1, d + 1.1, 18, Color(c.r * 1.5, c.g * 1.5, c.b * 1.5, (1.0 - k) * 0.6), 2.0)
			"tele":
				draw_arc(pos, r, 0.0, TAU, 48, Color(2.2, 0.4, 0.5, 0.9), 1.5)
				draw_circle(pos, r * k, Color(1.0, 0.15, 0.25, 0.22))


## 퍼지는 고리 (오라 발동, 궁극기)
func ring(pos: Vector2, r: float, color: Color, t := 0.4) -> void:
	_shapes.append(["ring", pos, r, color, t, t, 0.0])


## 반원 베기 (사슬 닻)
func arc_slash(pos: Vector2, dir: Vector2, r: float, color: Color) -> void:
	_shapes.append(["arc", pos, r, color, 0.22, 0.22, dir.angle()])


## 공격 예고 원. t 초 동안 안이 차오른다. 판정은 호출한 쪽에서 t 뒤에 한다.
func telegraph(pos: Vector2, r: float, t: float) -> void:
	_shapes.append(["tele", pos, r, Color.RED, t, t, 0.0])


func shake(amount: float) -> void:
	_shake = minf(maxf(_shake, amount), 6.0)


func _number(pos: Vector2, text: String, ls: LabelSettings, life := 0.55) -> void:
	if _num_live.size() >= MAX_NUMBERS:
		return
	var l: Label = _num_pool.pop_back() if not _num_pool.is_empty() else null
	if l == null:
		l = Label.new()
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.size = Vector2(40, 14)
		add_child(l)
	l.label_settings = ls
	l.text = text
	l.position = pos - Vector2(20, 7) + Vector2(randf_range(-4, 4), 0)
	l.modulate.a = 1.0
	l.show()
	_num_live.append([l, life, Vector2(randf_range(-10, 10), -45.0)])


func damage_number(pos: Vector2, amount: float, crit: bool, dot := false) -> void:
	if not numbers_enabled:
		return
	_number(pos, str(int(round(amount))) + ("!" if crit else ""), _ls_crit if crit else (_ls_dot if dot else _ls_norm), 0.7 if crit else 0.5)


func heal_text(pos: Vector2, amount: float) -> void:
	_number(pos, "+" + str(int(round(amount))), _ls_heal, 0.8)


func _anim(frames: SpriteFrames, pos: Vector2, sc: float, color: Color) -> void:
	var a: AnimatedSprite2D = _anim_pool.pop_back() if not _anim_pool.is_empty() else null
	if a == null:
		a = AnimatedSprite2D.new()
		a.material = _add
		add_child(a)
		a.animation_finished.connect(func() -> void:
			a.hide()
			_anim_pool.append(a))
	a.sprite_frames = frames
	a.position = pos
	a.scale = Vector2.ONE * sc
	a.self_modulate = color
	a.rotation = randf() * TAU
	a.show()
	a.frame = 0
	a.play("default")


func explosion(pos: Vector2, r: float) -> void:
	_anim(_explosion, pos, r / 18.0, Color(1.8, 1.5, 1.2))


func hit_spark(pos: Vector2) -> void:
	if _anim_pool.is_empty() and get_child_count() > 400:
		return
	_anim(_spark, pos, 0.5, Color(2.0, 1.9, 1.4))


func lightning(points: Array[Vector2], color := Color(1.6, 2.6, 3.2)) -> void:
	var ln: Line2D = _bolt_pool.pop_back() if not _bolt_pool.is_empty() else null
	if ln == null:
		ln = Line2D.new()
		ln.width = 1.6
		ln.default_color = Color(1.6, 2.6, 3.2)
		ln.material = _add
		ln.joint_mode = Line2D.LINE_JOINT_SHARP
		add_child(ln)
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
	_bolt_live.append([ln, 0.18])


func death_burst(pos: Vector2, color: Color, big := false) -> void:
	var p: CPUParticles2D = null
	for c in _part_pool:
		if not c.emitting:
			p = c
			break
	if p == null:
		if _part_pool.size() >= 48:
			return
		p = CPUParticles2D.new()
		p.one_shot = true
		p.explosiveness = 1.0
		p.lifetime = 0.45
		p.spread = 180.0
		p.gravity = Vector2(0, 120)
		p.initial_velocity_min = 30.0
		p.initial_velocity_max = 80.0
		p.scale_amount_min = 1.0
		p.scale_amount_max = 2.0
		p.material = _add
		add_child(p)
		_part_pool.append(p)
	p.amount = 24 if big else 8
	p.color = Color(color.r * 2.0, color.g * 2.0, color.b * 2.0)
	p.position = pos + Vector2(0, -6)
	p.restart()
	p.emitting = true


func level_up_burst(pos: Vector2) -> void:
	var s := Sprite2D.new()
	s.texture = _burst_tex
	s.material = _add
	s.self_modulate = Color(2.0, 1.8, 1.2)
	s.offset = Vector2(0, -_burst_tex.get_height() * 0.45)
	s.position = pos
	add_child(s)
	_sprite_live.append([s, 0.7, 0.7, 0.9])
