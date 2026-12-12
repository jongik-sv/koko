class_name TitleBackdrop
extends Control
## 첫 화면 배경: 게임의 경기장 바닥·벽 그림과 장식물을 어둡게 깔고, 안쪽에 모닥불을 둘러싼 직업 영웅들.
## 멀리 어둠 속을 적 그림자가 천천히 서성이고, 안개가 흐르고, 불씨·먼지가 떠오르고, 가장자리는 어둡게(비네트).
## 가볍게: 바닥·벽·장식은 한 번만 그리고(크기가 바뀔 때만 다시), 움직이는 것만 매 프레임 그린다.
## 빛은 덧셈 섞기(CanvasItemMaterial ADD) 한 층에 둥근 그라디언트 그림을 늘려 찍는다 (웹·휴대폰 Compatibility 에서도 같다).
##
## menu.gd 가 정해 주는 값: wall_y (뒤 벽 위쪽 높이), camp (모닥불 바닥 가운데), camp_on (첫 화면에서만 영웅·모닥불),
## front_cls / front_tag (마지막에 한 직업: 모닥불 앞에 서고 이름표).

const FLOOR := "res://assets/sprites/floor_ruins.png"
const FLOOR_ALT := "res://assets/sprites/floor_placeholder.png"
const WALL_H := "res://assets/sprites/arena/wall_h.png"
const PROPS := "res://assets/sprites/props/"
const ENEMIES := ["skeleton", "ghost", "dark_knight", "gargoyle", "shadow_purple", "skeleton"]
const HERO_PX := 2.0
## 모닥불 둘레 자리 (모닥불 기준, 1배 화면 좌표). 앞줄 하나는 마지막에 한 직업 자리
const FRONT_SLOT := Vector2(-48, 12)
const BACK_SLOTS := [Vector2(-146, -6), Vector2(-98, -24), Vector2(48, -4), Vector2(98, -24), Vector2(146, -6)]

var wall_y := 104.0:
	set(v):
		wall_y = v
		_relayout()
var camp := Vector2(200, 300):
	set(v):
		camp = v
		_relayout()
var camp_on := true:
	set(v):
		camp_on = v
		if _embers != null:
			_embers.emitting = v
			_embers.visible = v
var front_cls := "mage"
var front_tag := ""

const LIFT_SHADER := """
shader_type canvas_item;
uniform float lift = 0.2;
void fragment() {
	COLOR.rgb = pow(max(COLOR.rgb, vec3(0.0)), vec3(1.0 - lift));
}
"""

var _static: Control
var _hero_layer: Control
var _actors: Control
var _light: Control
var _vig: TextureRect
var _embers: CPUParticles2D
var _dust: CPUParticles2D
var _soft: GradientTexture2D # 둥근 부드러운 빛 (흰 가운데 → 투명)
var _floor: Texture2D
var _wall: Texture2D
var _props := {} # 이름 -> Texture2D
var _placed: Array = [] # [이름, 바닥 가운데 위치, 배율, 밝기]
var _enemies: Array = [] # {tex, pos, dir, speed, tint, phase}
var _fog: Array = [] # {pos, size, speed, a}
var _heroes: Array = [] # {cls, frames, cx(그림 속 몸 가운데 x), slot, phase, color, tint}
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rng.seed = 7151
	_soft = GradientTexture2D.new()
	_soft.width = 64
	_soft.height = 64
	_soft.fill = GradientTexture2D.FILL_RADIAL
	_soft.fill_from = Vector2(0.5, 0.5)
	_soft.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.38))
	_soft.gradient = g
	_floor = load(FLOOR) if ResourceLoader.exists(FLOOR) else load(FLOOR_ALT)
	_wall = load(WALL_H) if ResourceLoader.exists(WALL_H) else null
	for n in ["pillar_rune", "brazier", "obelisk", "statue_head", "pillar_broken", "skull_pile", "rubble", "graves",
			"mushrooms", "dead_bush", "gravestone", "root_block"]:
		var p: String = PROPS + n + ".png"
		if ResourceLoader.exists(p):
			_props[n] = load(p)

	_static = _layer()
	_static.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_static.draw.connect(_draw_static)
	_actors = _layer()
	_actors.draw.connect(_draw_actors)
	# 영웅 층: 어두운 그림이 어둠에 묻히지 않게 어두운 쪽을 살짝 들어 올리는 셰이더 (HDR 2D 에서는 더 세게)
	_hero_layer = _layer()
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	sm.shader.code = LIFT_SHADER
	var hdr := RenderingServer.get_current_rendering_method() != "gl_compatibility" \
		and bool(ProjectSettings.get_setting("rendering/viewport/hdr_2d", false))
	sm.set_shader_parameter("lift", 0.32 if hdr else 0.12)
	_hero_layer.material = sm
	var sm2 := ShaderMaterial.new()
	sm2.shader = sm.shader
	sm2.set_shader_parameter("lift", 0.18 if hdr else 0.0)
	_static.material = sm2
	_hero_layer.draw.connect(_draw_heroes)
	_light = _layer()
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_light.material = add
	_light.draw.connect(_draw_light)
	_embers = _particles(add, 30, 2.6, Color(1.0, 0.62, 0.25), 1.2, 2.4)
	_embers.direction = Vector2(0, -1)
	_embers.spread = 22.0
	_embers.initial_velocity_min = 16.0
	_embers.initial_velocity_max = 34.0
	_embers.gravity = Vector2(4, -6)
	_embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_embers.emission_rect_extents = Vector2(9, 3)
	_dust = _particles(add, 26, 12.0, Color(0.45, 0.85, 1.0), 1.0, 1.6)
	_dust.direction = Vector2(0.3, -1)
	_dust.spread = 70.0
	_dust.initial_velocity_min = 2.0
	_dust.initial_velocity_max = 7.0
	_dust.gravity = Vector2.ZERO
	_dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_vig = TextureRect.new()
	var vt := GradientTexture2D.new()
	vt.width = 128
	vt.height = 72
	vt.fill = GradientTexture2D.FILL_RADIAL
	vt.fill_from = Vector2(0.45, 0.55)
	vt.fill_to = Vector2(1.12, 0.55)
	var vg := Gradient.new()
	vg.set_color(0, Color(0, 0, 0, 0))
	vg.set_color(1, Color(0.0, 0.0, 0.01, 0.8))
	vg.add_point(0.72, Color(0, 0, 0, 0.12))
	vt.gradient = vg
	_vig.texture = vt
	_vig.stretch_mode = TextureRect.STRETCH_SCALE
	_vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_vig)

	# 적 그림자: 멀리(벽 아래 띠)에서 천천히 서성인다
	for i in ENEMIES.size():
		var p: String = "res://assets/sprites/enemies/%s.png" % ENEMIES[i]
		if not ResourceLoader.exists(p):
			continue
		_enemies.append({"tex": load(p), "fx": _rng.randf(), "fy": _rng.randf(), "dir": 1.0 if i % 2 == 0 else -1.0,
			"speed": _rng.randf_range(5.0, 11.0), "phase": _rng.randf() * TAU, "ghost": ENEMIES[i] == "ghost", "x": -1.0})
	for i in 7:
		_fog.append({"fx": _rng.randf(), "fy": _rng.randf_range(0.25, 1.0), "w": _rng.randf_range(200.0, 340.0),
			"h": _rng.randf_range(40.0, 80.0), "speed": _rng.randf_range(3.0, 8.0) * (1.0 if i % 2 == 0 else -1.0),
			"a": _rng.randf_range(0.05, 0.09), "x": -1.0})
	set_front(front_cls, front_tag)
	# 데스크톱을 호환 렌더러로 돌리면 같은 색이 훨씬 밝게 나온다 (game.gd 바닥과 같은 보정). 웹은 그대로
	if RenderingServer.get_current_rendering_method() == "gl_compatibility" and OS.has_feature("pc"):
		_static.modulate = Color(0.62, 0.62, 0.62)
		_actors.modulate = Color(0.8, 0.8, 0.8)
		_hero_layer.modulate = Color(0.85, 0.85, 0.85)
	resized.connect(_relayout)
	_relayout()


func _layer() -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(c)
	return c


func _particles(mat: Material, n: int, life: float, col: Color, s0: float, s1: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = n
	p.lifetime = life
	p.preprocess = life
	p.material = mat
	p.scale_amount_min = s0
	p.scale_amount_max = s1
	var ramp := Gradient.new()
	ramp.set_color(0, Color(col.r, col.g, col.b, 0.0))
	ramp.set_color(1, Color(col.r, col.g, col.b, 0.0))
	ramp.add_point(0.15, Color(col.r, col.g, col.b, 0.9))
	ramp.add_point(0.6, Color(col.r * 0.9, col.g * 0.6, col.b * 0.6, 0.5))
	p.color_ramp = ramp
	add_child(p)
	return p


## 마지막에 한 직업을 모닥불 앞에 세운다. tag 는 그 아래 이름표 ("룬 마법사 · Lv3")
func set_front(cls: String, tag: String) -> void:
	if not ClassDefs.DEFS.has(cls):
		cls = ClassDefs.ORDER[0]
	front_cls = cls
	front_tag = tag
	_heroes.clear()
	var back := 0
	for c: String in ClassDefs.ORDER:
		var d: Dictionary = ClassDefs.DEFS[c]
		var frames: Array[Texture2D] = []
		for i in 8:
			var path := "%s%s_idle_%d.png" % [d.dir, d.prefix, i]
			if not ResourceLoader.exists(path):
				break
			frames.append(load(path))
		if frames.is_empty():
			continue
		var cx := 32.0
		var img := frames[0].get_image()
		if img != null:
			var used := img.get_used_rect()
			cx = used.position.x + used.size.x * 0.5
		var front := c == cls
		var slot: Vector2 = FRONT_SLOT if front else BACK_SLOTS[mini(back, BACK_SLOTS.size() - 1)]
		if not front:
			back += 1
		_heroes.append({"cls": c, "frames": frames, "cx": cx, "slot": slot, "front": front,
			"phase": _rng.randf() * 4.0, "color": d.color, "tint": d.get("tint", Color.WHITE)})
	# 뒤에 선 것부터 그린다
	_heroes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.slot.y < b.slot.y)


func _relayout() -> void:
	if _static == null:
		return
	# 장식물 자리: 뒤 벽 앞에 기둥·화로, 바닥에는 해골 더미·돌무더기 (같은 씨앗이라 매번 같은 자리)
	_placed.clear()
	var w := size.x
	var wb := wall_y + 24.0
	var row := [["pillar_rune", 0.03], ["brazier", 0.11], ["statue_head", 0.2], ["obelisk", 0.31], ["brazier", 0.4],
		["pillar_rune", 0.5], ["pillar_broken", 0.6], ["brazier", 0.7], ["obelisk", 0.8], ["brazier", 0.9], ["pillar_rune", 0.98]]
	for r: Array in row:
		_placed.append([r[0], Vector2(w * r[1], wb + 3.0), 1.0, 0.88])
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var scatter := ["skull_pile", "rubble", "graves", "mushrooms", "dead_bush", "gravestone", "skull_pile", "rubble", "mushrooms"]
	for i in scatter.size():
		var p := Vector2(rng.randf_range(0.02, 0.98) * w, rng.randf_range(wb + 40.0, size.y - 10.0))
		if p.distance_to(camp) < 150.0:
			p.x = fmod(p.x + w * 0.45, w)
		_placed.append([scatter[i], p, 1.0, 0.72])
	# 앞쪽 가장자리를 막는 큰 기둥 (2배, 반쯤 화면 밖)
	_placed.append(["pillar_broken", Vector2(-6, size.y + 8.0), 2.0, 0.3])
	_placed.append(["root_block", Vector2(w * 0.5, size.y + 26.0), 2.0, 0.26])
	_embers.position = camp + Vector2(0, -8)
	_dust.position = Vector2(w * 0.5, size.y * 0.6)
	_dust.emission_rect_extents = Vector2(w * 0.5, size.y * 0.4)
	_static.queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	var w := size.x
	for e: Dictionary in _enemies:
		if e.x < 0.0:
			e.x = e.fx * w
		e.x += e.dir * e.speed * delta
		if e.x > w + 40.0:
			e.dir = -1.0
		elif e.x < -40.0:
			e.dir = 1.0
	for f: Dictionary in _fog:
		if f.x < 0.0:
			f.x = f.fx * (w + 400.0) - 200.0
		f.x += f.speed * delta
		if f.x > w + 200.0:
			f.x = -200.0
		elif f.x < -200.0:
			f.x = w + 200.0
	_actors.queue_redraw()
	_hero_layer.queue_redraw()
	_light.queue_redraw()


func _flicker(k: float) -> float:
	return 0.85 + 0.08 * sin(_t * 9.0 + k) + 0.05 * sin(_t * 23.0 + k * 2.3) + 0.04 * sin(_t * 3.1 + k)


# ---------------------------------------------------------------- 그리기

func _draw_static() -> void:
	var w := size.x
	var h := size.y
	var c := _static
	# 경기장 밖 어둠
	c.draw_rect(Rect2(0, 0, w, h), Color(0.025, 0.018, 0.045))
	# 바닥: 실제 경기장 바닥 타일을 어둡게
	var top := wall_y + 24.0
	if _floor != null:
		c.draw_texture_rect(_floor, Rect2(0, top, w, h - top), true, Color(0.75, 0.7, 0.92))
	# 벽 위쪽 먼 어둠에 희미한 아치 기둥 줄 (먼 신전)
	for i in int(w / 46.0) + 2:
		var x := i * 46.0 - 10.0
		c.draw_rect(Rect2(x, wall_y - 46.0, 10, 46), Color(0.06, 0.05, 0.1))
		c.draw_rect(Rect2(x + 10, wall_y - 46.0, 36, 6), Color(0.05, 0.04, 0.085))
	if _wall != null:
		c.draw_texture_rect(_wall, Rect2(0, wall_y, w, 24), true, Color(0.8, 0.74, 0.95))
	# 벽 아래 바닥에 드리운 그림자
	for i in 8:
		c.draw_rect(Rect2(0, top + i * 3.0, w, 3.0), Color(0, 0, 0, 0.32 * (1.0 - i / 8.0)))
	for p: Array in _placed:
		var tex: Texture2D = _props.get(p[0])
		if tex == null:
			continue
		var s: float = p[2]
		var sz := tex.get_size() * s
		var foot: Vector2 = p[1]
		c.draw_set_transform(foot + Vector2(0, -2), 0.0, Vector2(1.0, 0.3))
		c.draw_circle(Vector2.ZERO, sz.x * 0.45, Color(0, 0, 0, 0.35))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var b: float = p[3]
		c.draw_texture_rect(tex, Rect2((foot - Vector2(sz.x * 0.5, sz.y)).round(), sz), false, Color(b, b * 0.95, b * 1.15))


func _draw_actors() -> void:
	var c := _actors
	var w := size.x
	var band0 := wall_y + 34.0
	var band1 := wall_y + 92.0
	# 안개 (적 뒤)
	for f: Dictionary in _fog:
		var y: float = lerpf(wall_y + 10.0, size.y, f.fy)
		c.draw_texture_rect(_soft, Rect2(f.x - f.w * 0.5, y - f.h * 0.5, f.w, f.h), false, Color(0.42, 0.38, 0.6, f.a))
	# 적 그림자: 어둡게, 보라 테두리만 살짝
	for e: Dictionary in _enemies:
		var tex: Texture2D = e.tex
		var y: float = lerpf(band0, band1, e.fy) + sin(_t * 2.0 + e.phase) * 1.5
		var sz := tex.get_size()
		var edge := clampf(minf(e.x + 40.0, w + 40.0 - e.x) / 80.0, 0.0, 1.0)
		var pos := Vector2(e.x, y)
		c.draw_set_transform(pos, 0.0, Vector2(-e.dir, 1.0))
		var r := Rect2(-sz * 0.5, sz)
		c.draw_texture_rect(tex, r.grow(1.0), false, Color(0.6, 0.32, 0.95, 0.3 * edge))
		if e.ghost:
			c.draw_texture_rect(tex, r, false, Color(0.35, 0.6, 0.75, 0.35 * edge))
		else:
			c.draw_texture_rect(tex, r, false, Color(0.2, 0.16, 0.27, 0.95 * edge))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if not camp_on:
		return
	# 모닥불 (영웅은 옆에 서므로 겹치지 않는다. 영웅은 다음 층에서)
	_draw_fire(c)


func _draw_heroes() -> void:
	if not camp_on:
		return
	var c := _hero_layer
	for hdef: Dictionary in _heroes:
		_draw_hero(c, hdef)
	# 바닥 안개 한 겹 (영웅 발목 위로 살짝)
	c.draw_texture_rect(_soft, Rect2(camp.x - 200.0, camp.y - 12.0, 400.0, 46.0), false, Color(0.35, 0.3, 0.5, 0.08))


func _draw_hero(c: Control, hd: Dictionary) -> void:
	var front: bool = hd.front
	var tex := _hero_frame(hd)
	var foot: Vector2 = camp + hd.slot
	# 그림자
	c.draw_set_transform(foot, 0.0, Vector2(1.0, 0.32))
	c.draw_circle(Vector2.ZERO, 15.0 * HERO_PX * 0.6, Color(0, 0, 0, 0.5))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 불빛 받는 정도: 모닥불에 가까울수록 따뜻하고 밝게
	var d: float = hd.slot.length()
	var lit := clampf(1.3 - d / 170.0, 0.7, 1.0) * _flicker(d)
	var col := Color(0.6, 0.58, 0.76).lerp(Color(1.0, 0.92, 0.84), lit)
	if front:
		col = Color(1.0, 0.95, 0.9)
	var tint: Color = hd.tint
	c.draw_texture_rect(tex, _hero_rect(hd, tex), false, tint * col)
	if front and front_tag != "":
		var font := get_theme_font("font", "Label")
		var fs := 10
		var tw := font.get_string_size(front_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var tp := Vector2(foot.x - tw * 0.5, foot.y + 14.0).round()
		var hc: Color = hd.color
		c.draw_rect(Rect2(tp.x - 6.0, tp.y - 10.0, tw + 12.0, 14.0), Color(0.03, 0.02, 0.06, 0.75))
		c.draw_rect(Rect2(tp.x - 6.0, tp.y - 10.0, tw + 12.0, 14.0), Color(hc.r, hc.g, hc.b, 0.5), false, 1.0)
		c.draw_string(c.get_theme_font("font", "Label"), tp, Loc.t(front_tag), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, hc.lerp(Color.WHITE, 0.2))


func _hero_frame(hd: Dictionary) -> Texture2D:
	# 첫 화면이 산만하지 않게: 모두 멈춘 자세. 앞에 선 한 명만 _hero_rect 에서 아주 살짝 숨쉰다
	var frames: Array[Texture2D] = hd.frames
	return frames[0]


func _hero_rect(hd: Dictionary, tex: Texture2D) -> Rect2:
	var foot: Vector2 = camp + hd.slot
	var pos := Vector2(foot.x - hd.cx * HERO_PX, foot.y - ClassPortrait.FOOT * HERO_PX).round()
	var sz := tex.get_size() * HERO_PX
	if hd.front:
		# 숨쉬기: 발은 그대로 두고 키만 1~2픽셀 오르내린다
		var dh := sz.y * 0.012 * (0.5 + 0.5 * sin(_t * 1.6))
		pos.y -= dh * (ClassPortrait.FOOT * HERO_PX / sz.y) # 발 위치가 그림 높이의 이 비율에 있으므로
		sz.y += dh
	return Rect2(pos, sz)


func _draw_fire(c: Control) -> void:
	var p := camp
	# 돌 둘레와 장작
	for i in 8:
		var ang := TAU * i / 8.0
		var sp := p + Vector2(cos(ang) * 16.0, sin(ang) * 6.0 + 1.0)
		c.draw_set_transform(sp, 0.0, Vector2(1.0, 0.7))
		c.draw_circle(Vector2.ZERO, 3.2, Color(0.22, 0.2, 0.26))
		c.draw_circle(Vector2(-0.6, -0.8), 2.0, Color(0.36, 0.33, 0.4))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	c.draw_line(p + Vector2(-13, 3), p + Vector2(12, -2), Color(0.28, 0.16, 0.1), 5.0)
	c.draw_line(p + Vector2(-12, -2), p + Vector2(13, 3), Color(0.36, 0.2, 0.12), 5.0)
	c.draw_circle(p + Vector2(0, 0.5), 5.0, Color(1.0, 0.45, 0.12, 0.8))
	# 불꽃: 바깥 → 안쪽, 혀마다 따로 흔들린다
	var layers := [[Color(0.95, 0.25, 0.12, 0.85), 1.0, 12.0], [Color(1.0, 0.58, 0.16, 0.95), 0.72, 8.5], [Color(1.0, 0.92, 0.6), 0.42, 5.0]]
	for L: Array in layers:
		for k in 3:
			var off := (k - 1) * 6.5 * float(L[1])
			var hgt: float = (30.0 - absf(k - 1) * 9.0) * float(L[1]) * (0.85 + 0.15 * sin(_t * 11.0 + k * 2.1)) \
				* (0.9 + 0.1 * sin(_t * 17.0 + k))
			var wid: float = L[2]
			var sway := sin(_t * 5.0 + k * 1.7) * 2.0
			var b := p + Vector2(off, 0)
			c.draw_colored_polygon(PackedVector2Array([b + Vector2(-wid * 0.5, 0), b + Vector2(-wid * 0.35, -hgt * 0.45),
				b + Vector2(sway, -hgt), b + Vector2(wid * 0.35, -hgt * 0.45), b + Vector2(wid * 0.5, 0)]), L[0])


func _draw_light() -> void:
	var c := _light
	var wb := wall_y + 24.0
	# 화로(분홍 불꽃)와 룬 기둥(청록) 불빛
	for p: Array in _placed:
		var n: String = p[0]
		var foot: Vector2 = p[1]
		if n == "brazier" and p[2] == 1.0:
			var f := _flicker(foot.x)
			_glow(c, foot + Vector2(0, -24), Vector2(90, 70) * f, Color(1.0, 0.3, 0.75, 0.22 * f))
			_glow(c, foot + Vector2(0, 2), Vector2(70, 20), Color(1.0, 0.3, 0.75, 0.12 * f))
		elif n == "pillar_rune" and foot.y < wb + 10.0:
			var k := 0.75 + 0.25 * sin(_t * 1.3 + foot.x)
			_glow(c, foot + Vector2(0, -26), Vector2(46, 60), Color(0.25, 0.85, 1.0, 0.12 * k))
	# 바닥을 조금 드러내는 차가운 달빛 (가운데 위에서)
	_glow(c, Vector2(size.x * 0.4, wb + 60.0), Vector2(size.x * 0.9, 220.0), Color(0.3, 0.4, 0.7, 0.07))
	if not camp_on:
		return
	var f := _flicker(0.0)
	_glow(c, camp + Vector2(0, -10), Vector2(440, 230) * f, Color(1.0, 0.42, 0.14, 0.26 * f))
	_glow(c, camp + Vector2(0, -6), Vector2(150, 80) * f, Color(1.0, 0.55, 0.2, 0.3 * f))
	_glow(c, camp + Vector2(0, -10), Vector2(40, 46), Color(1.0, 0.8, 0.4, 0.35 * f))
	# 영웅에 비친 불빛: 같은 그림을 따뜻한 색으로 한 번 더 더한다 (가까울수록 진하게)
	for hd: Dictionary in _heroes:
		var tex := _hero_frame(hd)
		var near := clampf(1.3 - hd.slot.length() / 150.0, 0.35, 1.0)
		_light.draw_texture_rect(tex, _hero_rect(hd, tex), false, Color(1.0, 0.55, 0.28, 0.42 * near * f))
	# 앞에 선 영웅 발밑 빛 (직업 색)
	for hd: Dictionary in _heroes:
		if hd.front:
			var hc: Color = hd.color
			var k := 0.75 + 0.25 * sin(_t * 3.0)
			# 직업 색 테두리 빛 (그림을 상하좌우로 한 칸씩 밀어 더한다)
			var tex := _hero_frame(hd)
			var r := _hero_rect(hd, tex)
			_light.draw_texture_rect(tex, r, false, Color(0.5, 0.5, 0.6, 0.15))
			for o: Vector2 in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
				_light.draw_texture_rect(tex, Rect2(r.position + o, r.size), false, Color(hc.r, hc.g, hc.b, 0.3 * k))
			_glow(c, camp + hd.slot, Vector2(70, 18), Color(hc.r, hc.g, hc.b, 0.3 * k))
			_glow(c, camp + hd.slot + Vector2(0, -36), Vector2(70, 90), Color(hc.r, hc.g, hc.b, 0.07 * k))


func _glow(c: Control, at: Vector2, sz: Vector2, col: Color) -> void:
	c.draw_texture_rect(_soft, Rect2(at - sz * 0.5, sz), false, col)
