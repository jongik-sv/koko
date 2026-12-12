class_name TitleStats
extends Control
## 첫 화면 아래 기록 명판: 판 · 승리 · 최고 스테이지 · 최고 시간 · 레벨 높은 직업 (저장이 되는지 눈으로 볼 수 있게).
## 칸마다 작은 도형 아이콘 + 이름(흐리게) + 값(밝게). 너비가 모자라면 글자를 줄이고, 그래도 모자라면 뒤 칸부터 뺀다.
## set_parts([{icon, name, value, color}], note) — note 는 오른쪽 끝 경고 (웹 저장 안 됨)

var _parts: Array = []
var _note := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func set_parts(parts: Array, note := "") -> void:
	_parts = parts
	_note = note
	queue_redraw()


func _seg_w(font: Font, p: Dictionary, fs: int) -> float:
	var w := 14.0
	if String(p.name) != "":
		w += font.get_string_size(Loc.t(p.name), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 4.0
	return w + font.get_string_size(Loc.t(p.value), HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 1).x


func _draw() -> void:
	if _parts.is_empty():
		return
	var font := get_theme_font("font", "Label")
	var gap := 16.0
	var fs := 10
	var shown := _parts.size()
	var total := 0.0
	var note_w := 0.0
	# 들어갈 때까지: 글자 줄이기 → 뒤 칸 빼기
	while true:
		total = 0.0
		for i in shown:
			total += _seg_w(font, _parts[i], fs)
		total += gap * (shown - 1)
		note_w = font.get_string_size(Loc.t(_note), HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 1).x + gap if _note != "" else 0.0
		if total + note_w + 36.0 <= size.x:
			break
		if fs > 8:
			fs -= 1
		elif shown > 3:
			shown -= 1
		else:
			break
	var pw := minf(total + note_w + 36.0, size.x)
	var r := Rect2((size.x - pw) * 0.5, 0, pw, size.y)
	# 명판: 어두운 판 + 위아래 금선 + 양 끝 마름모 못
	draw_rect(r, Color(0.04, 0.03, 0.07, 0.82))
	draw_line(r.position, Vector2(r.end.x, r.position.y), Color(0.85, 0.62, 0.22, 0.55), 1.0)
	draw_line(Vector2(r.position.x, r.end.y), r.end, Color(0.85, 0.62, 0.22, 0.35), 1.0)
	for x in [r.position.x, r.end.x]:
		var c := Vector2(x, r.get_center().y)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -5), c + Vector2(5, 0), c + Vector2(0, 5), c + Vector2(-5, 0)]),
			Color(0.85, 0.62, 0.22, 0.9))
	var x := r.position.x + 18.0
	var by := size.y * 0.5 + fs * 0.4
	for i in shown:
		var p: Dictionary = _parts[i]
		var col: Color = p.get("color", Color(1.0, 0.86, 0.5))
		_icon(String(p.icon), Vector2(x + 5.0, size.y * 0.5), col)
		x += 14.0
		if String(p.name) != "":
			draw_string(font, Vector2(x, by), Loc.t(p.name), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.62, 0.59, 0.74))
			x += font.get_string_size(Loc.t(p.name), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 4.0
		draw_string(font, Vector2(x, by), Loc.t(p.value), HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 1, col)
		x += font.get_string_size(Loc.t(p.value), HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 1).x
		if i < shown - 1:
			draw_circle(Vector2(x + gap * 0.5, size.y * 0.5), 1.2, Color(0.5, 0.45, 0.6))
		x += gap
	if _note != "":
		draw_string(font, Vector2(x, by), Loc.t(_note), HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 1, Color(1.0, 0.5, 0.45))


func _icon(kind: String, c: Vector2, col: Color) -> void:
	match kind:
		"runs": # 엇갈린 두 칼
			for s in [-1.0, 1.0]:
				draw_line(c + Vector2(-4 * s, 4), c + Vector2(4 * s, -4), col, 1.5)
				draw_line(c + Vector2(-4 * s, 1.5) + Vector2(1.5 * s, 0), c + Vector2(-1.5 * s, 4) + Vector2(1.5 * s, 0), col, 1.0)
		"wins": # 왕관
			draw_colored_polygon(PackedVector2Array([c + Vector2(-5, 3), c + Vector2(-5, -3), c + Vector2(-2.5, 0),
				c + Vector2(0, -4), c + Vector2(2.5, 0), c + Vector2(5, -3), c + Vector2(5, 3)]), col)
		"stage": # 깃발
			draw_line(c + Vector2(-3, 5), c + Vector2(-3, -5), col, 1.2)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-3, -5), c + Vector2(4, -3), c + Vector2(-3, -0.5)]), col)
		"time": # 모래시계
			draw_colored_polygon(PackedVector2Array([c + Vector2(-4, -5), c + Vector2(4, -5), c + Vector2(0, 0)]), col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, 0), c + Vector2(4, 5), c + Vector2(-4, 5)]), col.darkened(0.25))
		_: # 직업: 직업 색 마름모
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -4.5), c + Vector2(4.5, 0), c + Vector2(0, 4.5), c + Vector2(-4.5, 0)]), col)
