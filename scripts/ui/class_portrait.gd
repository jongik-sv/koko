class_name ClassPortrait
extends Control
## 직업 캐릭터 그림 (직업 고르기 카드: 혼자 하기 직업 화면, 협동 로비, 로비의 '자세히 보고 고르기').
## 캐릭터 그림(64×48)을 픽셀 그대로(NEAREST) 정수 배로 키워 영역 아래쪽에 발을 맞춘다.
## active(고른 카드)면 걷기 애니메이션과 발밑 빛, 아니면 첫 프레임을 조금 어둡게.
## 큰 초상화(assets/sprites/portraits/<직업>.png, 256×256, M13)가 있으면 그것을 부드럽게(LINEAR) 줄여 그린다:
## 64×48 도트를 8배로 키우면 깍두기처럼 보여서 (2026-12-09 사용자: "캐릭터 해상도 올려야 하지 않을까?")

const FOOT := 45.0 # 그림 안에서 발이 닿는 높이 (64×48 그림 기준)
const PORTRAIT_DIR := "res://assets/sprites/portraits/"
const PORTRAIT_H := 37.0 # 초상화 캐릭터 키 (px 배). 지팡이·투구까지 들어가 도트보다 커 보여서 조금 작게 (위 역할 글자를 가리지 않게)

var cls := ""
var px := 2 # 확대 배율 (정수)
var active := false:
	set(v):
		if active != v:
			active = v
			_t = 0.0
			queue_redraw()
var dim := Color(0.82, 0.8, 0.9) # 안 고른 카드의 그림 색
var _idle: Array[Texture2D] = []
var _walk: Array[Texture2D] = []
var _color := Color.WHITE
var _tint := Color.WHITE
var _t := 0.0
var _portrait: Texture2D = null
var _pbox := Rect2() # 초상화 안 캐릭터가 차지하는 칸 (투명 빼고)


func setup(c: String, scale_px := 2) -> void:
	cls = c
	px = scale_px
	var d: Dictionary = ClassDefs.DEFS[c]
	_color = d.color
	_tint = d.get("tint", Color.WHITE)
	_idle = _load(d, "idle")
	_walk = _load(d, "walk_down")
	if _walk.is_empty():
		_walk = _idle
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait = null
	var pp := PORTRAIT_DIR + c + ".png"
	if ResourceLoader.exists(pp):
		_portrait = load(pp)
		var img := _portrait.get_image()
		if img != null:
			if img.is_compressed():
				img.decompress()
			_pbox = Rect2(img.get_used_rect())
		if _pbox.size.y <= 0.0:
			_pbox = Rect2(Vector2.ZERO, _portrait.get_size())
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func _load(d: Dictionary, anim: String) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	for i in 8:
		var path := "%s%s_%s_%d.png" % [d.dir, d.prefix, anim, i]
		if not ResourceLoader.exists(path):
			break
		out.append(load(path))
	return out


func _process(delta: float) -> void:
	if active and is_visible_in_tree():
		_t += delta
		queue_redraw()


func _draw() -> void:
	if _idle.is_empty():
		return
	var tex: Texture2D = _idle[0]
	if active:
		# 고른 카드: 제자리 숨쉬기 1.6초, 걷기 1.6초를 번갈아
		var walking := fmod(_t, 3.2) >= 1.6
		var fr: Array[Texture2D] = _walk if walking else _idle
		tex = fr[int(_t * (8.0 if walking else 5.0)) % fr.size()]
	var sz := tex.get_size() * px
	var foot := Vector2(size.x / 2.0, size.y - 3.0)
	if active:
		# 발밑 빛 (납작한 타원)
		var k := 0.5 + 0.5 * sin(_t * 3.0)
		draw_set_transform(foot, 0.0, Vector2(1.0, 0.32))
		draw_circle(Vector2.ZERO, 15.0 * px, Color(_color.r, _color.g, _color.b, 0.16 + 0.08 * k))
		draw_circle(Vector2.ZERO, 9.0 * px, Color(_color.r, _color.g, _color.b, 0.28 + 0.1 * k))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_set_transform(foot, 0.0, Vector2(1.0, 0.3))
		draw_circle(Vector2.ZERO, 10.0 * px, Color(0, 0, 0, 0.35))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _portrait != null:
		# 큰 초상화: 캐릭터 키를 PORTRAIT_H×px 로 맞춰 발을 바닥에. 고른 카드는 숨쉬듯 살짝 커졌다 작아진다
		var k := minf(PORTRAIT_H * px / _pbox.size.y, (size.x - 6.0) / _pbox.size.x)
		var breathe := (1.0 + 0.018 * sin(_t * 2.6)) if active else 1.0
		var dsz := _pbox.size * k * Vector2(1.0 / sqrt(breathe), breathe)
		var dpos := Vector2(foot.x - dsz.x / 2.0, foot.y + 2.0 - dsz.y)
		draw_texture_rect_region(_portrait, Rect2(dpos, dsz), _pbox, Color.WHITE if active else dim)
		return
	var pos := Vector2(foot.x - sz.x / 2.0, foot.y - FOOT * px).round()
	draw_texture_rect(tex, Rect2(pos, sz), false, _tint if active else _tint * dim)
