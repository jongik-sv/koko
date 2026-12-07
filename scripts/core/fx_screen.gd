extends CanvasLayer
## 화면 전체 연출 (각 화면에서만 재생, 판정과 무관):
##   번쩍임(flash), 피격 붉은 테두리(hurt), 색 번짐(chroma), 충격파 일그러짐(shock).
## HUD(층 10) 아래 층에 그려 HUD 는 흔들리지 않는다. 쓰지 않을 때는 숨겨 비용이 없다.
## 웹·모바일(호환 렌더러, HDR 없음)에서도 같게 보이도록 색은 1.0 이하만 쓴다.

const OVERLAY_SHADER := """
shader_type canvas_item;
uniform vec4 flash_col : source_color = vec4(1.0);
uniform float flash = 0.0;
uniform vec4 edge_col : source_color = vec4(0.7, 0.02, 0.06, 1.0);
uniform float edge = 0.0;
uniform float aspect = 1.7778;

void fragment() {
	vec2 e = (SCREEN_UV - 0.5) * 2.0;
	e.x *= aspect / 1.7778;
	float v = smoothstep(0.8, 1.55, length(e));
	float ea = clamp(edge * v, 0.0, 1.0);
	float fa = clamp(flash, 0.0, 1.0);
	float a = fa + ea * (1.0 - fa);
	vec3 rgb = (flash_col.rgb * fa + edge_col.rgb * ea * (1.0 - fa)) / max(a, 0.0001);
	COLOR = vec4(rgb, a);
}
"""

const DISTORT_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float chroma = 0.0;
uniform vec2 shock_c = vec2(0.5);
uniform float shock_r = 0.0;
uniform float shock_w = 0.05;
uniform float shock_amt = 0.0;
uniform float aspect = 1.7778;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = uv - shock_c;
	d.x *= aspect;
	float l = length(d);
	float x = (l - shock_r) / shock_w;
	float ring = clamp(1.0 - abs(x), 0.0, 1.0);
	ring *= ring;
	vec2 dir = d / max(l, 0.0001);
	dir.x /= aspect;
	vec2 suv = uv - dir * ring * shock_amt;
	vec2 cd = (uv - 0.5) * chroma;
	float r = texture(screen_tex, suv + cd).r;
	float g = texture(screen_tex, suv).g;
	float b = texture(screen_tex, suv - cd).b;
	COLOR = vec4(r, g, b, 1.0);
}
"""

var _overlay := ColorRect.new()
var _distort := ColorRect.new()
var _om := ShaderMaterial.new()
var _dm := ShaderMaterial.new()

var _flash := 0.0
var _flash_t := 0.3
var _flash_col := Color.WHITE
var _edge := 0.0
var _chroma := 0.0
var _chroma_t := 0.3
# 충격파: [화면 uv 중심, 경과, 전체 시간, 최대 반지름(화면 높이 비율), 세기]
var _shock_c := Vector2(0.5, 0.5)
var _shock_k := 1.0
var _shock_total := 0.5
var _shock_max := 0.4
var _shock_amt := 0.0
var _distort_ok := true


func _ready() -> void:
	layer = 5
	var so := Shader.new()
	so.code = OVERLAY_SHADER
	_om.shader = so
	var sd := Shader.new()
	sd.code = DISTORT_SHADER
	_dm.shader = sd
	# 일그러짐을 먼저(아래), 번쩍임을 위에 그린다
	for r: ColorRect in [_distort, _overlay]:
		r.set_anchors_preset(Control.PRESET_FULL_RECT)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.color = Color.WHITE
		r.hide()
		add_child(r)
	_overlay.material = _om
	_distort.material = _dm
	# 웹·모바일(호환 렌더러)은 화면 복사 비용이 크고 색 공간이 달라 일그러짐(색 번짐·충격파)을 끈다
	_distort_ok = RenderingServer.get_current_rendering_method() != "gl_compatibility"


## 화면 번쩍임. a 는 처음 불투명도(0~1), t 초에 걸쳐 사라진다.
func _other() -> bool:
	return bool(get_parent().get("other"))


func flash(col: Color, a: float, t := 0.3) -> void:
	if _other():
		return
	if a >= _flash:
		_flash_col = Color(minf(col.r, 1.0), minf(col.g, 1.0), minf(col.b, 1.0))
		_flash_t = maxf(t, 0.05)
	_flash = clampf(maxf(_flash, a), 0.0, 1.0)


## 내 캐릭터 피격: 화면 가장자리가 붉게 번쩍
func hurt(a := 0.55) -> void:
	_edge = clampf(maxf(_edge, a), 0.0, 1.0)


## 색 번짐 (화면 가장자리로 갈수록 RGB 가 어긋난다). a 는 uv 비율(0.004~0.012 정도).
func chroma(a: float, t := 0.3) -> void:
	if _other():
		return
	if a >= _chroma:
		_chroma_t = maxf(t, 0.05)
	_chroma = maxf(_chroma, a)


## 월드 위치에서 퍼지는 충격파 일그러짐. r 은 월드 픽셀 반지름.
func shock(world_pos: Vector2, r: float, amt := 0.012, t := 0.5) -> void:
	if _other():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var size := vp.get_visible_rect().size
	if size.y <= 0.0:
		return
	var ct := vp.get_canvas_transform()
	var sp := ct * world_pos
	_shock_c = sp / size
	_shock_max = r * ct.get_scale().y / size.y
	_shock_k = 0.0
	_shock_total = maxf(t, 0.1)
	_shock_amt = amt


func _process(delta: float) -> void:
	var size := get_viewport().get_visible_rect().size
	var aspect := size.x / maxf(size.y, 1.0)
	# 번쩍임·피격 테두리
	_flash = maxf(_flash - delta / _flash_t, 0.0)
	_edge = maxf(_edge - delta * 2.8, 0.0)
	if _flash > 0.0 or _edge > 0.0:
		_overlay.show()
		_om.set_shader_parameter("flash", _flash * _flash)
		_om.set_shader_parameter("flash_col", _flash_col)
		_om.set_shader_parameter("edge", _edge)
		_om.set_shader_parameter("aspect", aspect)
	elif _overlay.visible:
		_overlay.hide()
	# 색 번짐·충격파
	_chroma = maxf(_chroma - delta * (0.012 / _chroma_t), 0.0)
	var shocking := _shock_k < 1.0
	if shocking:
		_shock_k = minf(_shock_k + delta / _shock_total, 1.0)
	if _distort_ok and (_chroma > 0.0 or shocking):
		_distort.show()
		var e := 1.0 - pow(1.0 - _shock_k, 3.0) # 빠르게 퍼지고 천천히 멈춘다
		_dm.set_shader_parameter("chroma", _chroma)
		_dm.set_shader_parameter("shock_c", _shock_c)
		_dm.set_shader_parameter("shock_r", _shock_max * e)
		_dm.set_shader_parameter("shock_w", 0.03 + 0.05 * e)
		_dm.set_shader_parameter("shock_amt", _shock_amt * (1.0 - _shock_k) if shocking else 0.0)
		_dm.set_shader_parameter("aspect", aspect)
	elif _distort.visible:
		_distort.hide()
