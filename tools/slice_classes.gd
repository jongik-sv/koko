extends SceneTree
## art/추가생성 이미지.png (직업 4종 캐릭터 시트 + 바닥 타일) 를 게임용 스프라이트로 자른다.
##
## 실행: godot --headless --path . -s tools/slice_classes.gd
##
## - art/ 원본은 건드리지 않는다. 결과는 assets/sprites/{knight,hunter,bell,priest}/ 와
##   assets/sprites/floor_ruins.png 에 쓴다.
## - 마법사(assets/sprites/player/)와 같은 규격: 64x48 프레임, 발 바닥 정렬, 투명 배경,
##   캐릭터 키 약 37px.
## - 프레임 위치는 하드코딩하지 않고, 행(세로 범위) 안에서 배경이 아닌 열을 찾아 나눈다.
##   붙어 있는 프레임은 기대 개수가 될 때까지 열 밀도가 가장 낮은 곳에서 자른다.
## - 행 이름 글자(흰색 라벨)는 채도가 낮고 밝은 픽셀만 지워서 캐릭터를 해치지 않는다.
## - 회색 배경은 거리 기반 부드러운 키로 지우고 색을 되돌려(un-mix) 발광 테두리를 살린다.

const SRC := "res://art/추가생성 이미지.png"
const OUT := "res://assets/sprites/"
const BG := Color(0.306, 0.306, 0.306)
const FRAME := Vector2i(64, 48)
const TARGET_H := 37.0

var img: Image
var _count := 0

# 그룹별 x 범위 (원본 좌표)
const GROUPS := {
	"knight": Vector2i(0, 770),
	"hunter": Vector2i(775, 1445),
	"bell": Vector2i(1445, 2040),
	"priest": Vector2i(2040, 2752),
}
# 행 세로 범위. 기사·사냥꾼·종지기는 같은 행 배치, 사제는 행 4개.
const ROWS := {
	"idle": Vector2i(100, 272),
	"walk_down": Vector2i(306, 502),
	"walk_up": Vector2i(546, 752),
	"walk_left": Vector2i(790, 992),
	"walk_right": Vector2i(1036, 1232),
	"hitrow": Vector2i(1272, 1510),
}
const PRIEST_ROWS := {
	"idle": Vector2i(100, 270),
	"walk_down": Vector2i(306, 494),
	"walk_up": Vector2i(536, 732),
	"walk_left": Vector2i(776, 972),
}
# 기대 프레임 수
const COUNTS := {
	"knight": {"idle": 4, "walk_down": 4, "walk_up": 4, "walk_left": 4, "walk_right": 4, "hitrow": 4},
	"hunter": {"idle": 4, "walk_down": 4, "walk_up": 4, "walk_left": 3, "walk_right": 3, "hitrow": 3},
	"bell": {"idle": 3, "walk_down": 3, "walk_up": 3, "walk_left": 3, "walk_right": 3, "hitrow": 5},
	"priest": {"idle": 4, "walk_down": 4, "walk_up": 4, "walk_left": 4},
}
# 마지막 행 프레임 이름
const HIT_NAMES := {
	"knight": ["hit_0", "hit_1", "death_0", "death_1"],
	"hunter": ["hit_0", "death_0", "death_1"],
	# 종지기 행 끝의 초록 유령과 작은 등불은 사제의 쓰러짐 프레임이다.
	"bell": ["hit_0", "death_0", "death_1", "@priest:death_0", "@priest:death_1"],
}


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	img = Image.load_from_file(ProjectSettings.globalize_path(SRC))
	img.convert(Image.FORMAT_RGBA8)
	_erase_labels()
	var keyed := img.duplicate() as Image
	_soft_key(keyed)
	for g in GROUPS:
		_slice_group(g, keyed)
	_floor()
	print("[slice_classes] wrote %d images in %d ms" % [_count, Time.get_ticks_msec() - t0])
	quit()


# ---------------------------------------------------------------- 라벨 지우기

func _erase_labels() -> void:
	# 직업 제목 줄 (색 글자): 프레임이 없는 띠라 통째로 지운다.
	img.fill_rect(Rect2i(0, 10, 2752, 56), BG)
	# 행 이름 (흰 글자): 그룹 왼쪽 위 작은 상자 안의 밝은 무채색만 지운다.
	var label_y := [Vector2i(66, 102), Vector2i(272, 310), Vector2i(504, 548), Vector2i(750, 792), Vector2i(990, 1038), Vector2i(1230, 1272)]
	var starts := [30, 780, 1455]
	for sx in starts:
		for ly in label_y:
			_erase_light(Rect2i(sx, ly.x, 230, ly.y - ly.x))
	var pl := [Vector2i(66, 102), Vector2i(270, 306), Vector2i(498, 536), Vector2i(738, 778)]
	for ly in pl:
		_erase_light(Rect2i(2050, ly.x, 220, ly.y - ly.x))
	# GROUND TILE 라벨
	_erase_light(Rect2i(2230, 990, 470, 56))


func _erase_light(r: Rect2i) -> void:
	# 1) 글자 본체: 밝은 무채색 픽셀
	# 2) 글자 외곽선·그림자: 본체에서 3px 안쪽의 무채색 픽셀 (캐릭터의 채도 있는 색은 남긴다)
	r = r.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var core := {}
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := img.get_pixel(x, y)
			var mx := maxf(c.r, maxf(c.g, c.b))
			var mn := minf(c.r, minf(c.g, c.b))
			if mx - mn < 0.10 and mx > BG.r + 0.12:
				core[Vector2i(x, y)] = true
	var kill := {}
	for p in core:
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				var q: Vector2i = p + Vector2i(dx, dy)
				if not r.has_point(q) or kill.has(q):
					continue
				var c := img.get_pixel(q.x, q.y)
				var mx := maxf(c.r, maxf(c.g, c.b))
				var mn := minf(c.r, minf(c.g, c.b))
				if mx - mn < 0.10:
					kill[q] = true
	for q in kill:
		img.set_pixelv(q, BG)


# ---------------------------------------------------------------- 키잉

## 배경 키: 순수 배경색 픽셀에서 시작해 배경에 가까운 픽셀(발광 테두리 포함)로만 번지는 flood.
## 닿은 픽셀만 거리 기반 부드러운 알파 + 색 되돌리기, 닿지 않은 픽셀(외곽선 안쪽의 회색 갑옷 등)은
## 배경과 색이 비슷해도 불투명으로 둔다.
func _soft_key(im: Image) -> void:
	var w := im.get_width()
	var h := im.get_height()
	var d := im.get_data()
	var bg := BG.r
	const T0 := 0.07
	const T1 := 0.30
	var n := w * h
	var dist := PackedFloat32Array()
	dist.resize(n)
	var reach := PackedByteArray()
	reach.resize(n)
	var stack := PackedInt32Array()
	for i in n:
		var o := i * 4
		var dd := absf(d[o] / 255.0 - bg) + absf(d[o + 1] / 255.0 - bg) + absf(d[o + 2] / 255.0 - bg)
		dist[i] = dd
		if dd < 0.03:
			reach[i] = 1
			stack.append(i)
	while stack.size() > 0:
		var i := stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		var x := i % w
		var y := i / w
		for k in 4:
			var j := -1
			if k == 0 and x > 0:
				j = i - 1
			elif k == 1 and x < w - 1:
				j = i + 1
			elif k == 2 and y > 0:
				j = i - w
			elif k == 3 and y < h - 1:
				j = i + w
			if j >= 0 and reach[j] == 0 and dist[j] < T1:
				reach[j] = 1
				stack.append(j)
	for i in n:
		if reach[i] == 0:
			continue
		var o := i * 4
		var a := clampf((dist[i] - T0) / (T1 - T0), 0.0, 1.0)
		if a <= 0.0:
			d[o + 3] = 0
			continue
		for c in 3:
			var v := d[o + c] / 255.0
			d[o + c] = int(clampf((v - bg * (1.0 - a)) / a, 0.0, 1.0) * 255.0)
		d[o + 3] = int(a * 255.0)
	im.set_data(w, h, false, Image.FORMAT_RGBA8, d)


# ---------------------------------------------------------------- 그룹

func _col_counts(im: Image, xr: Vector2i, yr: Vector2i) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(xr.y - xr.x)
	for x in range(xr.x, xr.y):
		var c := 0
		for y in range(yr.x, yr.y, 2):
			if im.get_pixel(x, y).a > 0.35:
				c += 1
		out[x - xr.x] = c
	return out


func _runs(cols: PackedInt32Array, x0: int) -> Array:
	var runs := []
	var start := -1
	var gap := 0
	for i in cols.size():
		if cols[i] > 0:
			if start < 0:
				start = i
			gap = 0
		elif start >= 0:
			gap += 1
			if gap > 6:
				runs.append(Vector2i(x0 + start, x0 + i - gap + 1))
				start = -1
				gap = 0
	if start >= 0:
		runs.append(Vector2i(x0 + start, x0 + cols.size()))
	# 작은 부스러기(반짝이 등)는 버린다
	var keep := []
	for r in runs:
		var sum := 0
		for x in range(r.x, r.y):
			sum += cols[x - x0]
		if r.y - r.x >= 24 and sum > 120:
			keep.append(r)
	return keep


## 가장 넓은 구간을 밀도가 가장 낮은 열에서 둘로 나눈다
func _split_widest(runs: Array, cols: PackedInt32Array, x0: int) -> Array:
	var wi := 0
	for i in runs.size():
		if runs[i].y - runs[i].x > runs[wi].y - runs[wi].x:
			wi = i
	var r: Vector2i = runs[wi]
	var w := r.y - r.x
	# 몇 등분인지 대략 추정해 첫 경계 근처에서 최저점을 찾는다
	var parts := maxi(2, roundi(float(w) / 160.0))
	var target := r.x + w / parts
	var win := w / (parts * 2)
	var best := target
	var best_v := 1 << 30
	for x in range(target - win, target + win):
		var v := cols[x - x0]
		if v < best_v:
			best_v = v
			best = x
	var out := runs.duplicate()
	out.remove_at(wi)
	out.insert(wi, Vector2i(best + 1, r.y))
	out.insert(wi, Vector2i(r.x, best))
	return out


func _slice_group(g: String, keyed: Image) -> void:
	var xr: Vector2i = GROUPS[g]
	var rows: Dictionary = PRIEST_ROWS if g == "priest" else ROWS
	var counts: Dictionary = COUNTS[g]
	var frames := {} # name -> Image(잘린 원본 크기)
	var idle_h := []
	for row in rows:
		var yr: Vector2i = rows[row]
		var gx := xr
		if g == "bell" and row == "hitrow":
			gx = Vector2i(1445, 2200) # 사제 쓰러짐 프레임까지
		var cols := _col_counts(keyed, gx, yr)
		var runs := _runs(cols, gx.x)
		var want: int = counts[row]
		var guard := 0
		while runs.size() < want and guard < 8:
			runs = _split_widest(runs, cols, gx.x)
			guard += 1
		if runs.size() != want:
			push_warning("%s %s: %d runs (want %d)" % [g, row, runs.size(), want])
		var names := []
		for i in runs.size():
			if row == "hitrow":
				names.append(HIT_NAMES[g][i] if i < HIT_NAMES[g].size() else "extra_%d" % i)
			else:
				names.append("%s_%d" % [row, i])
		print("  %s %s: %s" % [g, row, str(runs)])
		for i in runs.size():
			var r: Vector2i = runs[i]
			var crop := _tight(keyed, Rect2i(r.x, yr.x - 8, r.y - r.x, yr.y - yr.x + 16))
			frames[names[i]] = crop
			if row == "idle":
				idle_h.append(crop.get_height())
	idle_h.sort()
	var med: float = idle_h[idle_h.size() / 2]
	var s := TARGET_H / med
	print("  %s scale=%.3f (idle h %d)" % [g, s, med])
	var has_right := false
	for n in frames:
		if (n as String).begins_with("walk_right"):
			has_right = true
	for n in frames:
		var name: String = n
		var cls := g
		if name.begins_with("@"):
			var parts := name.substr(1).split(":")
			cls = parts[0]
			name = parts[1]
		var fr := _fit(frames[n], s)
		_save(fr, "%s/%s_%s.png" % [cls, cls, name])
		if not has_right and name.begins_with("walk_left"):
			var m := fr.duplicate() as Image
			m.flip_x()
			_save(m, "%s/%s_%s.png" % [cls, cls, name.replace("walk_left", "walk_right")])


## rect 안에서 불투명 픽셀의 경계 상자로 잘라낸다
func _tight(im: Image, r: Rect2i) -> Image:
	r = r.intersection(Rect2i(Vector2i.ZERO, im.get_size()))
	var minx := r.end.x
	var miny := r.end.y
	var maxx := r.position.x
	var maxy := r.position.y
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if im.get_pixel(x, y).a > 0.2:
				minx = mini(minx, x)
				miny = mini(miny, y)
				maxx = maxi(maxx, x)
				maxy = maxi(maxy, y)
	if maxx < minx:
		return Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	return im.get_region(Rect2i(minx, miny, maxx - minx + 1, maxy - miny + 1))


## 축소해서 64x48 캔버스에 발 바닥 정렬로 놓는다. 가로 위치는 아래쪽(다리) 무게중심 기준.
func _fit(src: Image, s: float) -> Image:
	var w := maxi(1, roundi(src.get_width() * s))
	var h := maxi(1, roundi(src.get_height() * s))
	var k := minf(1.0, minf(float(FRAME.x) / w, float(FRAME.y) / h))
	w = maxi(1, int(w * k))
	h = maxi(1, int(h * k))
	var im := src.duplicate() as Image
	im.resize(w, h, Image.INTERPOLATE_LANCZOS)
	var d := im.get_data()
	for i in range(3, d.size(), 4):
		var a := d[i]
		if a < 70:
			d[i] = 0
		elif a > 180:
			d[i] = 255
	im.set_data(w, h, false, Image.FORMAT_RGBA8, d)
	# 아래 40% 의 알파 무게중심
	var sx := 0.0
	var sw := 0.0
	for y in range(int(h * 0.6), h):
		for x in w:
			var a := im.get_pixel(x, y).a
			sx += x * a
			sw += a
	var cx := (sx / sw) if sw > 0.0 else w * 0.5
	var out := Image.create_empty(FRAME.x, FRAME.y, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var dx := clampi(roundi(FRAME.x * 0.5 - cx), 0, FRAME.x - w)
	out.blit_rect(im, Rect2i(0, 0, w, h), Vector2i(dx, FRAME.y - h))
	return out


# ---------------------------------------------------------------- 바닥

func _floor() -> void:
	# 바닥 타일 영역 찾기: 어두운(배경보다 확실히 다른) 픽셀의 경계 상자
	var area := Rect2i(2200, 1040, 552, 496)
	var minx := 9999
	var miny := 9999
	var maxx := 0
	var maxy := 0
	for y in range(area.position.y, area.end.y, 2):
		for x in range(area.position.x, area.end.x, 2):
			var c := img.get_pixel(x, y)
			if c.r + c.g + c.b < 0.75 and absf(c.b - BG.b) + absf(c.r - BG.r) > 0.08:
				minx = mini(minx, x)
				miny = mini(miny, y)
				maxx = maxi(maxx, x)
				maxy = maxi(maxy, y)
	var tile := img.get_region(Rect2i(minx, miny, maxx - minx, maxy - miny))
	print("  floor tile box: ", Rect2i(minx, miny, maxx - minx, maxy - miny))
	var tw := tile.get_width()
	var th := tile.get_height()
	# 워터마크(오른쪽 아래 밝은 별) 자리를 왼쪽 이웃 패치로 덮는다
	var wm := Rect2i(int(tw * 0.74), int(th * 0.70), int(tw * 0.26), int(th * 0.30))
	tile.blit_rect(tile, Rect2i(wm.position.x - wm.size.x - 8, wm.position.y, wm.size.x, wm.size.y), wm.position)
	# 가장자리 벽 테두리를 빼고 안쪽만
	var inner := tile.get_region(Rect2i(int(tw * 0.12), int(th * 0.12), int(tw * 0.76), int(th * 0.76)))
	var n := mini(inner.get_width(), inner.get_height())
	inner = inner.get_region(Rect2i(0, 0, n, n))
	# 이음새 없애기: 반 칸 밀린 사본과 가장자리 쪽으로 갈수록 섞는다
	var out := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	var margin := n * 0.22
	for y in n:
		for x in n:
			var ex := minf(x, n - 1 - x)
			var ey := minf(y, n - 1 - y)
			var w := clampf(minf(ex, ey) / margin, 0.0, 1.0)
			var a := inner.get_pixel(x, y)
			var b := inner.get_pixel((x + n / 2) % n, (y + n / 2) % n)
			out.set_pixel(x, y, b.lerp(a, w))
	out.resize(64, 64, Image.INTERPOLATE_LANCZOS)
	_save(out, "floor_ruins.png")


func _save(im: Image, rel: String) -> void:
	var path := ProjectSettings.globalize_path(OUT + rel)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if im.save_png(path) != OK:
		push_error("save failed: " + path)
	_count += 1
