class_name ClassPortrait
extends Control
## 직업 캐릭터 그림 (직업 고르기 카드: 혼자 하기 직업 화면, 협동 로비, 로비의 '자세히 보고 고르기').
## 캐릭터 그림(64×48)을 픽셀 그대로(NEAREST) 정수 배로 키워 영역 아래쪽에 발을 맞춘다.
## active(고른 카드)면 걷기 애니메이션과 발밑 빛, 아니면 첫 프레임을 조금 어둡게.

const FOOT := 45.0 # 그림 안에서 발이 닿는 높이 (64×48 그림 기준)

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
	var pos := Vector2(foot.x - sz.x / 2.0, foot.y - FOOT * px).round()
	draw_texture_rect(tex, Rect2(pos, sz), false, _tint if active else _tint * dim)
