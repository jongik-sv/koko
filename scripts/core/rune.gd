class_name Rune
## 룬 문양 원 (2026-12-08, 사용자: "스킬이나 효과의 단순한 원은 룬문자 문양으로 바꿔줘",
## "룬 글자와 복잡한 마법 문양이 더 추가 되면 좋겠다").
## 크기에 따라 겹이 늘어난다:
##   ~14     고리 하나 + 눈금
##   14~34   두 겹 고리 사이를 도는 룬 글자
##   34~70   + 안쪽에 거꾸로 도는 별 마법진(5·6·7·8각), 꼭짓점마다 작은 원
##   70~     + 세 번째 고리(작은 룬 글자), 바퀴살, 가운데 문장(삼각·원·점)
## 모든 효과 고리(Fx 의 ring·shock·tele, 오라, 궁극 범위, 성소)가 이것으로 그린다.

## 룬 글자: 선 조각 목록. 좌표는 글자 칸 (-1..1), 위 = -y (바깥쪽). 24자
const GLYPHS := [
	[[Vector2(0, -1), Vector2(0, 1)], [Vector2(0, -0.4), Vector2(0.7, -1)]],
	[[Vector2(-0.5, -1), Vector2(-0.5, 1)], [Vector2(-0.5, -1), Vector2(0.5, -0.2)], [Vector2(0.5, -0.2), Vector2(0.5, 1)]],
	[[Vector2(0, -1), Vector2(0, 1)], [Vector2(0, -1), Vector2(0.6, -0.5)], [Vector2(0.6, -0.5), Vector2(0, 0)]],
	[[Vector2(-0.6, -1), Vector2(0.6, 1)], [Vector2(0.6, -1), Vector2(-0.6, 1)]],
	[[Vector2(0, -1), Vector2(0.6, 0)], [Vector2(0.6, 0), Vector2(0, 1)], [Vector2(0, 1), Vector2(-0.6, 0)], [Vector2(-0.6, 0), Vector2(0, -1)]],
	[[Vector2(-0.6, -1), Vector2(0, 0)], [Vector2(0.6, -1), Vector2(0, 0)], [Vector2(0, 0), Vector2(0, 1)]],
	[[Vector2(0, -1), Vector2(0, 1)], [Vector2(-0.6, -0.4), Vector2(0.6, 0.4)]],
	[[Vector2(-0.5, -1), Vector2(-0.5, 1)], [Vector2(0.5, -1), Vector2(0.5, 1)], [Vector2(-0.5, -0.5), Vector2(0.5, 0.5)]],
	[[Vector2(0, -1), Vector2(0, 1)], [Vector2(0, -1), Vector2(0.6, -0.4)], [Vector2(0, -0.2), Vector2(0.6, 0.4)]],
	[[Vector2(0, -1), Vector2(0, 1)], [Vector2(0, 0), Vector2(-0.6, -0.6)], [Vector2(0, 0), Vector2(0.6, -0.6)]],
	[[Vector2(0, -1), Vector2(0, 1)], [Vector2(0, 0), Vector2(-0.6, 0.6)], [Vector2(0, 0), Vector2(0.6, 0.6)]],
	[[Vector2(-0.6, -1), Vector2(0.6, -1)], [Vector2(0, -1), Vector2(0, 1)], [Vector2(-0.6, 1), Vector2(0.6, 1)]],
	[[Vector2(-0.6, 1), Vector2(0, -1)], [Vector2(0, -1), Vector2(0.6, 1)], [Vector2(-0.3, 0.2), Vector2(0.3, 0.2)]],
	[[Vector2(-0.6, -1), Vector2(-0.6, 1)], [Vector2(-0.6, -1), Vector2(0.4, -0.6)], [Vector2(0.4, -0.6), Vector2(-0.6, 0)], [Vector2(-0.6, 0), Vector2(0.4, 0.5)], [Vector2(0.4, 0.5), Vector2(-0.6, 1)]],
	[[Vector2(-0.6, -1), Vector2(0.6, -1)], [Vector2(0.6, -1), Vector2(-0.6, 1)], [Vector2(-0.6, 1), Vector2(0.6, 1)]],
	[[Vector2(0, -1), Vector2(-0.6, 0)], [Vector2(-0.6, 0), Vector2(0.6, 0)], [Vector2(0.6, 0), Vector2(0, -1)], [Vector2(0, 0), Vector2(0, 1)]],
	[[Vector2(-0.6, -0.6), Vector2(0.6, -0.6)], [Vector2(-0.6, 0.6), Vector2(0.6, 0.6)], [Vector2(0, -1), Vector2(0, 1)]],
	[[Vector2(-0.5, -1), Vector2(0.5, 0)], [Vector2(0.5, 0), Vector2(-0.5, 1)]],
	[[Vector2(0.5, -1), Vector2(-0.5, 0)], [Vector2(-0.5, 0), Vector2(0.5, 1)], [Vector2(-0.5, 0), Vector2(0.6, 0)]],
	[[Vector2(0, -1), Vector2(0, 1)], [Vector2(-0.6, -0.8), Vector2(0.6, -0.8)], [Vector2(-0.4, 0.2), Vector2(0.4, 0.2)]],
	[[Vector2(-0.6, -1), Vector2(0.6, 0)], [Vector2(0.6, 0), Vector2(-0.6, 1)], [Vector2(-0.6, -1), Vector2(-0.6, 1)]],
	[[Vector2(0, -1), Vector2(0.55, -0.3)], [Vector2(0.55, -0.3), Vector2(0.35, 0.8)], [Vector2(0.35, 0.8), Vector2(-0.35, 0.8)], [Vector2(-0.35, 0.8), Vector2(-0.55, -0.3)], [Vector2(-0.55, -0.3), Vector2(0, -1)]],
	[[Vector2(-0.6, 0), Vector2(0.6, 0)], [Vector2(0, -1), Vector2(0, 1)], [Vector2(-0.4, -0.7), Vector2(0.4, -0.7)]],
	[[Vector2(0, -1), Vector2(0, 0.3)], [Vector2(-0.6, 0.3), Vector2(0.6, 0.3)], [Vector2(-0.4, 1), Vector2(0.4, 1)]],
]


## 가운데 큰 문장 (참고 그림의 가운데 룬처럼 굵고 복잡한 것): 마름모+다리, 겹마름모, 갈래+원, 눈
const SIGILS := [
	[[Vector2(0, -1), Vector2(0.5, -0.35)], [Vector2(0.5, -0.35), Vector2(-0.45, 0.45)], [Vector2(0, -1), Vector2(-0.5, -0.35)], [Vector2(-0.5, -0.35), Vector2(0.45, 0.45)], [Vector2(-0.45, 0.45), Vector2(-0.7, 1)], [Vector2(0.45, 0.45), Vector2(0.7, 1)]],
	[[Vector2(0, -1), Vector2(0.7, 0)], [Vector2(0.7, 0), Vector2(0, 1)], [Vector2(0, 1), Vector2(-0.7, 0)], [Vector2(-0.7, 0), Vector2(0, -1)], [Vector2(0, -0.5), Vector2(0.35, 0)], [Vector2(0.35, 0), Vector2(0, 0.5)], [Vector2(0, 0.5), Vector2(-0.35, 0)], [Vector2(-0.35, 0), Vector2(0, -0.5)]],
	[[Vector2(0, 1), Vector2(0, -0.2)], [Vector2(0, -0.2), Vector2(-0.6, -0.9)], [Vector2(0, -0.2), Vector2(0.6, -0.9)], [Vector2(0, -0.2), Vector2(0, -1)], [Vector2(-0.4, 0.55), Vector2(0.4, 0.55)]],
	[[Vector2(-0.8, 0), Vector2(0, -0.5)], [Vector2(0, -0.5), Vector2(0.8, 0)], [Vector2(0.8, 0), Vector2(0, 0.5)], [Vector2(0, 0.5), Vector2(-0.8, 0)], [Vector2(0, -1), Vector2(0, -0.65)], [Vector2(0, 0.65), Vector2(0, 1)], [Vector2(-0.12, 0), Vector2(0.12, 0)]],
]


## ci: 그릴 CanvasItem, w: 바깥 고리 굵기, rot: 회전(시간에 따라 돌리면 살아 보인다)
## flat: 세로 납작함 (1 = 원, 0.5 = 바닥에 누운 타원), fill: 안쪽을 옅게 칠할 진하기
static func circle(ci: CanvasItem, pos: Vector2, r: float, col: Color, w := 1.5, rot := 0.0, flat := 1.0, fill := 0.0, dim := 0.22) -> void:
	# 은은하게 (2026-12-08, 사용자: "룬 마법진이 너무 또렷하게 보이네", "스킬 원이 너무 과하다"): 전체 진하기를 낮춘다
	# 적 공격 예고는 dim = 1 로 불러 또렷하게 둔다 (피해야 하므로)
	col = Color(col.r, col.g, col.b, col.a * dim)
	# 스킬 원은 눈에 거슬리지 않게 (2026-12-08, 사용자: "눈에 거슬리지 않게 해야해"):
	# 1 넘는 밝은 색은 번쩍이는 빛 번짐이 생기므로 1 안으로 눌러 둔다 (적 예고 dim = 1 은 그대로)
	if dim < 1.0:
		var top := maxf(col.r, maxf(col.g, col.b))
		if top > 1.0:
			col = Color(col.r / top, col.g / top, col.b / top, col.a)
	if r < 2.0 or col.a <= 0.01:
		return
	if flat != 1.0:
		ci.draw_set_transform(pos, 0.0, Vector2(1.0, flat))
		pos = Vector2.ZERO
	# 반지름으로 모양을 정한다 (같은 효과는 같은 문양, 다른 크기는 다른 문양)
	var seed := int(r * 7.3)
	var seg := clampi(int(r * 0.9), 16, 96)
	if fill > 0.0:
		ci.draw_circle(pos, r, Color(col.r, col.g, col.b, col.a * fill))
	ci.draw_arc(pos, r, 0.0, TAU, seg, col, w)
	var soft := Color(col.r, col.g, col.b, col.a * 0.45)
	var faint := Color(col.r, col.g, col.b, col.a * 0.25)
	var thin := maxf(w * 0.6, 1.0)
	# 두 번째 색 (가시 별·연결선): 색상을 조금 돌린 것 (참고: 보라 문양에 붉은 별)
	var hc := Color(col.r / maxf(col.r, maxf(col.g, maxf(col.b, 1.0))), col.g / maxf(col.r, maxf(col.g, maxf(col.b, 1.0))), col.b / maxf(col.r, maxf(col.g, maxf(col.b, 1.0))))
	var acc := Color.from_hsv(fposmod(hc.h - 0.1, 1.0), clampf(hc.s + 0.2, 0.0, 1.0), hc.v)
	acc = Color(acc.r * maxf(col.r, maxf(col.g, col.b)), acc.g * maxf(col.r, maxf(col.g, col.b)), acc.b * maxf(col.r, maxf(col.g, col.b)), col.a * 0.32)
	if r < 14.0:
		# 작은 고리: 고리 하나 + 바깥으로 짧은 눈금 넷
		for k in 4:
			var u := Vector2.RIGHT.rotated(rot + TAU * k / 4.0)
			ci.draw_line(pos + u * r, pos + u * (r + 2.5), soft, 1.0)
	elif r < 34.0:
		var band := clampf(r * 0.16, 4.0, 10.0)
		ci.draw_arc(pos, r - band, 0.0, TAU, seg, soft, thin)
		_glyph_ring(ci, pos, r - band * 0.5, band * 0.36, rot, col, thin, seed)
	else:
		# 바깥 겹고리 + 은은한 번짐
		if dim >= 1.0:
			ci.draw_arc(pos, r, 0.0, TAU, seg, Color(col.r, col.g, col.b, col.a * 0.12), w * 4.0)
		ci.draw_arc(pos, r - 2.5, 0.0, TAU, seg, soft, thin)
		var band := clampf(r * 0.11, 5.0, 10.0)
		var r1 := r - 2.5 - band
		ci.draw_arc(pos, r1, 0.0, TAU, seg, soft, thin)
		_glyph_ring(ci, pos, r - 2.5 - band * 0.5, band * 0.34, rot, col, thin, seed)
		# 점 달린 다각형 (거꾸로 돈다) + 한 칸 건너 잇는 선
		var n: int = [5, 6, 7, 8, 9][seed % 5]
		var pr := r1 - clampf(r * 0.07, 3.0, 8.0)
		var sa := -rot * 0.8
		var pts: Array[Vector2] = []
		for k in n:
			pts.append(pos + Vector2.RIGHT.rotated(sa + TAU * k / n) * pr)
		var dr := clampf(r * 0.035, 1.5, 3.5)
		for k in n:
			ci.draw_line(pts[k], pts[(k + 1) % n], acc, 1.0)
			ci.draw_line(pts[k], pts[(k + 2) % n], Color(acc.r, acc.g, acc.b, acc.a * 0.6), 1.0)
			ci.draw_arc(pts[k], dr, 0.0, TAU, 8, col, 1.0)
			ci.draw_circle(pts[k], dr * 0.45, col)
		# 안쪽 글자 띠 (작은 글자, 빽빽하게)
		var r2 := pr * 0.78
		var b2 := clampf(r2 * 0.14, 3.5, 8.0)
		ci.draw_arc(pos, r2, 0.0, TAU, seg, faint, thin)
		ci.draw_arc(pos, r2 - b2, 0.0, TAU, seg, faint, thin)
		_glyph_ring(ci, pos, r2 - b2 * 0.5, b2 * 0.33, -rot * 1.4, soft, 1.0, seed + 5)
		# 가시 별: 긴 가시와 짧은 홈이 번갈아 (두 번째 색)
		var m := clampi(int(r / 7.0), 8, 16)
		var so := pr * 0.96
		var si := (r2 - b2) * 0.72
		var star := PackedVector2Array()
		for k in m * 2 + 1:
			var rr := so if k % 2 == 0 else si
			star.append(pos + Vector2.RIGHT.rotated(rot * 0.5 + PI * k / m) * rr)
		ci.draw_polyline(star, acc, 1.0)
		if r >= 70.0:
			# 두 번째 가시 별 (반 칸 어긋나게, 더 짧게) + 가장 안쪽 글자 띠
			var star2 := PackedVector2Array()
			for k in m * 2 + 1:
				var rr := so * 0.82 if k % 2 == 0 else si * 0.9
				star2.append(pos + Vector2.RIGHT.rotated(rot * 0.5 + PI / m + PI * k / m) * rr)
			ci.draw_polyline(star2, Color(acc.r, acc.g, acc.b, acc.a * 0.7), 1.0)
			var r3 := si * 0.95
			var b3 := clampf(r3 * 0.2, 3.0, 6.0)
			ci.draw_arc(pos, r3, 0.0, TAU, seg, faint, 1.0)
			ci.draw_arc(pos, r3 - b3, 0.0, TAU, seg, faint, 1.0)
			_glyph_ring(ci, pos, r3 - b3 * 0.5, b3 * 0.32, rot * 2.0, soft, 1.0, seed + 9)
			# 가운데 큰 룬 하나 (번짐 + 본선)
			var g: Array = SIGILS[seed % SIGILS.size()]
			var gs2 := (r3 - b3) * 0.42
			for ln: Array in g:
				var a: Vector2 = ln[0]
				var b: Vector2 = ln[1]
				ci.draw_line(pos + a * gs2, pos + b * gs2, Color(col.r, col.g, col.b, col.a * 0.25), w * 3.0)
				ci.draw_line(pos + a * gs2, pos + b * gs2, col, w * 1.2)
		else:
			# 중간 크기: 가운데 작은 원과 점
			ci.draw_arc(pos, si * 0.55, 0.0, TAU, 20, faint, 1.0)
			ci.draw_circle(pos, maxf(si * 0.12, 1.5), soft)
	if flat != 1.0:
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 고리 위에 룬 글자를 빙 둘러 쓴다. rr: 글자 중심 반지름, gs: 글자 반 크기
static func _glyph_ring(ci: CanvasItem, pos: Vector2, rr: float, gs: float, rot: float, col: Color, gw: float, seed: int) -> void:
	var n := clampi(int(TAU * rr / (gs * 5.2)), 6, 32)
	for k in n:
		var ang := rot + TAU * k / float(n)
		var u := Vector2.RIGHT.rotated(ang)
		var c := pos + u * rr
		# 글자 칸의 위(-y)가 바깥을 보게: 접선 = x, 바깥 = -y
		var tx := u.rotated(PI * 0.5)
		var g: Array = GLYPHS[(k * 7 + seed * 3) % GLYPHS.size()]
		for ln: Array in g:
			var a: Vector2 = ln[0]
			var b: Vector2 = ln[1]
			ci.draw_line(c + (tx * a.x - u * a.y) * gs, c + (tx * b.x - u * b.y) * gs, col, gw)
