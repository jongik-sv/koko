class_name TitleLogo
extends Control
## 첫 화면 제목: 큰 "KOKO" (글자마다 따로 둥실, 겹친 빛 번짐 + 어두운 테두리 + 위 밝은 / 아래 어두운 턱),
## 뒤에서 천천히 도는 마법진, 아래에 빛나는 검 장식과 한 줄 부제.
## 그림 파일 없이 글꼴과 도형만 쓴다. 크기는 size 에 맞춰 글자 크기를 정한다.

const WORD := "KOKO"
const SUBTITLE := "어 둠  속  협 동  생 존"
const GOLD := Color(1.0, 0.8, 0.32)
const GLOW := Color(1.0, 0.31, 0.72)
const RUNE := Color(0.25, 0.89, 1.0)

var appear := 0.0:
	set(v):
		appear = v
		queue_redraw()
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	queue_redraw()


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	var a := clampf(appear, 0.0, 1.0)
	var fs := int(clampf(size.y * 0.5, 40.0, 72.0))
	var cx := size.x * 0.5
	var base_y := size.y * 0.56
	# 마법진: 제목 뒤에서 천천히 돈다
	var mc := Vector2(cx, base_y - fs * 0.34)
	var mr := fs * 0.78
	var ra := 0.1 * a
	draw_arc(mc, mr, 0.0, TAU, 64, Color(RUNE.r, RUNE.g, RUNE.b, ra), 1.0, true)
	draw_arc(mc, mr * 0.82, 0.0, TAU, 64, Color(RUNE.r, RUNE.g, RUNE.b, ra * 0.8), 1.0, true)
	for i in 12:
		var ang := _t * 0.12 + TAU * i / 12.0
		var d := Vector2(cos(ang), sin(ang))
		draw_line(mc + d * mr * 0.84, mc + d * mr * 0.98, Color(RUNE.r, RUNE.g, RUNE.b, ra * 1.4), 1.0)
		if i % 3 == 0:
			var p := mc + d * mr * 0.91
			draw_rect(Rect2(p - Vector2(1.5, 1.5), Vector2(3, 3)), Color(RUNE.r, RUNE.g, RUNE.b, ra * 2.0))
	var tri := PackedVector2Array()
	for i in 4:
		var ang := -_t * 0.08 + TAU * i / 3.0
		tri.append(mc + Vector2(cos(ang), sin(ang)) * mr * 0.8)
	draw_polyline(tri, Color(GLOW.r, GLOW.g, GLOW.b, ra * 0.7), 1.0, true)
	# 글자: 하나씩 둥실 (위상 차이)
	var widths: Array[float] = []
	var total := 0.0
	var gap := fs * 0.04
	for ch in WORD:
		var w := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		widths.append(w)
		total += w + gap
	total -= gap
	var x := cx - total * 0.5
	var pulse := 0.5 + 0.5 * sin(_t * 1.8)
	var rise := (1.0 - a) * 14.0
	for i in WORD.length():
		var ch := WORD[i]
		var p := Vector2(x, base_y + sin(_t * 1.6 + i * 0.9) * 2.0 + rise).round()
		# 빛 번짐 (겹)
		draw_string_outline(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(fs * 0.42),
			Color(GLOW.r, GLOW.g, GLOW.b, (0.05 + 0.03 * pulse) * a))
		draw_string_outline(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(fs * 0.24),
			Color(GLOW.r, GLOW.g, GLOW.b, (0.12 + 0.06 * pulse) * a))
		# 어두운 테두리 + 아래로 깊은 그림자
		draw_string_outline(font, p + Vector2(0, 4), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0.04, 0.0, 0.05, 0.9 * a))
		draw_string_outline(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 7, Color(0.13, 0.02, 0.12, a))
		draw_string(font, p + Vector2(0, 4), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.3, 0.06, 0.12, a))
		# 턱: 위 밝은 선, 아래 짙은 금, 가운데 금
		draw_string(font, p + Vector2(0, -1.5), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.97, 0.82, a))
		draw_string(font, p + Vector2(0, 2), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.85, 0.38, 0.1, a))
		draw_string(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GOLD.lerp(Color(1.0, 0.9, 0.55), 0.3 * pulse) * Color(1, 1, 1, a))
		x += widths[i] + gap
	# 검 장식 (제목 아래 가로로): 칼날에 푸른 룬 빛이 흐른다
	var sy := base_y + fs * 0.32
	var half := maxf(total * 0.72, 90.0)
	var sx0 := cx - half
	var sx1 := cx + half
	var guard := sx1 - 26.0
	var ba := a
	draw_colored_polygon(PackedVector2Array([Vector2(sx0, sy), Vector2(sx0 + 10, sy - 2.5), Vector2(guard, sy - 2.5),
		Vector2(guard, sy + 2.5), Vector2(sx0 + 10, sy + 2.5)]), Color(0.55, 0.58, 0.68, ba))
	draw_line(Vector2(sx0 + 8, sy - 1.0), Vector2(guard - 2, sy - 1.0), Color(0.85, 0.88, 0.95, ba), 1.0)
	var run := fmod(_t * 0.35, 1.0)
	var rx := lerpf(sx0 + 12.0, guard - 8.0, run)
	draw_line(Vector2(maxf(rx - 30.0, sx0 + 10.0), sy + 0.5), Vector2(rx, sy + 0.5), Color(RUNE.r, RUNE.g, RUNE.b, 0.8 * ba), 1.0)
	draw_circle(Vector2(rx, sy + 0.5), 1.6, Color(0.8, 1.0, 1.0, ba))
	draw_rect(Rect2(guard, sy - 8.0, 4.0, 16.0), Color(0.85, 0.62, 0.22, ba))
	draw_rect(Rect2(guard + 0.5, sy - 7.0, 1.0, 14.0), Color(1.0, 0.88, 0.5, ba))
	draw_rect(Rect2(guard + 4.0, sy - 2.0, 16.0, 4.0), Color(0.32, 0.18, 0.12, ba))
	for k in 4:
		draw_line(Vector2(guard + 6.0 + k * 4.0, sy - 2.0), Vector2(guard + 6.0 + k * 4.0, sy + 2.0), Color(0.18, 0.1, 0.07, ba), 1.0)
	draw_circle(Vector2(guard + 22.0, sy), 3.5, Color(0.85, 0.62, 0.22, ba))
	draw_circle(Vector2(guard + 22.0, sy), 1.6, Color(GLOW.r, GLOW.g, GLOW.b, ba))
	# 부제
	var ss := int(clampf(fs * 0.2, 10.0, 14.0))
	var sw := font.get_string_size(SUBTITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, ss).x
	var spos := Vector2(cx - sw * 0.5, sy + 8.0 + ss).round()
	draw_string_outline(font, spos, Loc.t(SUBTITLE), HORIZONTAL_ALIGNMENT_LEFT, -1, ss, 4, Color(0.03, 0.02, 0.06, a))
	draw_string(font, spos, Loc.t(SUBTITLE), HORIZONTAL_ALIGNMENT_LEFT, -1, ss, Color(0.78, 0.74, 0.92, a))
	for side in [-1.0, 1.0]:
		var dx: float = cx + side * (sw * 0.5 + 12.0)
		var dy := spos.y - ss * 0.35
		_diamond(Vector2(dx, dy), 3.0, Color(GLOW.r, GLOW.g, GLOW.b, a))
		draw_line(Vector2(dx + side * 5.0, dy), Vector2(dx + side * 30.0, dy), Color(GLOW.r, GLOW.g, GLOW.b, 0.45 * a), 1.0)


func _diamond(c: Vector2, r: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), col)
