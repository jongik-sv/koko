extends SceneTree
## art/ 의 AI 생성 참고 시트를 잘라 게임용 도트 스프라이트로 만든다.
##
## 실행: godot --headless --path . -s tools/slice_sprites.gd
##
## - art/ 원본은 건드리지 않는다. 결과는 assets/sprites/** 에 ASCII 이름으로 쓴다.
## - AI 도트는 픽셀 격자가 정확하지 않다. 원본 한 "도트"가 약 8px 이므로 1/8 로 줄인다
##   (아이템 아이콘은 32x32 를 맞추려고 1/14).
## - 배경색을 투명으로 바꾸고, 축소 후 알파를 0/1 로 잘라 도트 느낌을 살린다.
## - 오른쪽 아래 생성 도구 워터마크(반짝이 모양)는 지운다.
## - 이펙트는 검은 배경 그대로 둔다 (게임에서 가산 블렌딩으로 그린다).

const ART := "res://art/"
const OUT := "res://assets/sprites/"
const OUTLINE := Color(0.06, 0.05, 0.09, 0.0)

var _count := 0


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	_hero()
	_enemies()
	_items()
	_fx()
	_floor()
	print("[slice] wrote %d images in %d ms" % [_count, Time.get_ticks_msec() - t0])
	quit()


# ---------------------------------------------------------------- helpers

func _load(file: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(ART + file))
	img.convert(Image.FORMAT_RGBA8)
	return img


func _save(img: Image, rel: String) -> void:
	var path := ProjectSettings.globalize_path(OUT + rel)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := img.save_png(path)
	if err != OK:
		push_error("save failed: " + path)
	_count += 1


## 배경과 가까운 색을 투명으로. 거리 = RGB 차이 합 (0..3)
func _key(img: Image, bg: Color, thr: float) -> void:
	var d := img.get_data()
	var br := int(bg.r * 255.0)
	var bgg := int(bg.g * 255.0)
	var bb := int(bg.b * 255.0)
	var lim := int(thr * 255.0)
	var o := [int(OUTLINE.r * 255.0), int(OUTLINE.g * 255.0), int(OUTLINE.b * 255.0)]
	for i in range(0, d.size(), 4):
		var dist: int = absi(d[i] - br) + absi(d[i + 1] - bgg) + absi(d[i + 2] - bb)
		if dist < lim:
			d[i] = o[0]
			d[i + 1] = o[1]
			d[i + 2] = o[2]
			d[i + 3] = 0
	img.set_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, d)


## 축소 후 알파를 반으로 잘라 가장자리를 딱 떨어지게
func _shrink(img: Image, w: int, h: int, hard_alpha := true) -> void:
	img.resize(w, h, Image.INTERPOLATE_LANCZOS)
	if not hard_alpha:
		return
	var d := img.get_data()
	for i in range(3, d.size(), 4):
		d[i] = 255 if d[i] >= 128 else 0
	img.set_data(w, h, false, Image.FORMAT_RGBA8, d)


func _fill(img: Image, r: Rect2i, c: Color) -> void:
	img.fill_rect(r.intersection(Rect2i(Vector2i.ZERO, img.get_size())), c)


## src 의 rect 를 잘라 size 크기 캔버스 가운데(또는 바닥 정렬)에 놓는다
func _crop_to(src: Image, rect: Rect2i, canvas: Vector2i, bottom := false, fill := Color(0, 0, 0, 0)) -> Image:
	var out := Image.create_empty(canvas.x, canvas.y, false, Image.FORMAT_RGBA8)
	out.fill(fill)
	var r := rect.intersection(Rect2i(Vector2i.ZERO, src.get_size()))
	var dst := Vector2i((canvas.x - r.size.x) / 2, canvas.y - r.size.y if bottom else (canvas.y - r.size.y) / 2)
	out.blit_rect(src, r, dst)
	return out


# ---------------------------------------------------------------- hero

func _hero() -> void:
	var src := _load("마법사 캐릭터 시트.png")
	var bg := src.get_pixel(8, 8)
	_key(src, bg, 0.16)
	_fill(src, Rect2i(1860, 1860, 188, 188), Color(0, 0, 0, 0)) # 워터마크
	# 1~5행: 512px 칸 4개. 행마다 세로 범위만 다르다.
	var rows := {
		"idle": Vector2i(40, 345),
		"walk_down": Vector2i(375, 680),
		"walk_up": Vector2i(695, 1015),
		"walk_left": Vector2i(1040, 1350),
		"walk_right": Vector2i(1375, 1695),
	}
	var canvas := Vector2i(512, 384) # -> 64x48
	var sheet := Image.create_empty(64 * 4, 48 * 6, false, Image.FORMAT_RGBA8)
	var row_i := 0
	for anim in rows:
		var yr: Vector2i = rows[anim]
		for col in 4:
			var f := _crop_to(src, Rect2i(col * 512, yr.x, 512, yr.y - yr.x), canvas, true)
			_shrink(f, 64, 48)
			_save(f, "player/mage_%s_%d.png" % [anim, col])
			sheet.blit_rect(f, Rect2i(0, 0, 64, 48), Vector2i(col * 64, row_i * 48))
		row_i += 1
	# 6행: 피격 1 + 쓰러짐 3 (칸 정렬이 달라 박스 기준). 마지막 '지팡이만 남은' 칸은 워터마크와 겹쳐 제외.
	var last := [
		["hit_0", Rect2i(80, 1690, 340, 340)],
		["death_0", Rect2i(440, 1720, 330, 330)],
		["death_1", Rect2i(820, 1720, 350, 330)],
		["death_2", Rect2i(1240, 1720, 350, 330)],
	]
	for k in last.size():
		var f := _crop_to(src, last[k][1], canvas, true)
		_shrink(f, 64, 48)
		_save(f, "player/mage_%s.png" % last[k][0])
		sheet.blit_rect(f, Rect2i(0, 0, 64, 48), Vector2i(k * 64, 5 * 48))
	_save(sheet, "player/mage_sheet.png")


# ---------------------------------------------------------------- enemies

func _enemies() -> void:
	var src := _load("적 캐릭터 모음1.png")
	var bg := src.get_pixel(8, 1024)
	_key(src, bg, 0.07)
	var list := {
		"bat_swarm": Rect2i(136, 56, 416, 424),
		"slime": Rect2i(832, 96, 408, 368),
		"skeleton": Rect2i(1480, 56, 432, 424),
		"ghost": Rect2i(176, 552, 336, 440),
		"dark_knight": Rect2i(872, 544, 328, 448),
		"gargoyle": Rect2i(1496, 544, 416, 448),
	}
	for name in list:
		var r: Rect2i = list[name]
		var side := maxi(r.size.x, r.size.y) + 16
		var f := _crop_to(src, r, Vector2i(side, side), true)
		var n := int(round(side / 8.0))
		_shrink(f, n, n)
		_save(f, "enemies/%s.png" % name)
	var boss := _crop_to(src, Rect2i(576, 1064, 912, 896), Vector2i(928, 928), true)
	_shrink(boss, 116, 116)
	_save(boss, "enemies/boss_treant.png")


# ---------------------------------------------------------------- items

func _items() -> void:
	var src := _load("아이템·UI 아이콘.png")
	var names := [
		"gem_blue", "gem_green", "gem_red", "chest",
		"potion", "magnet", "coin", "void_orb",
		"lantern", "boomerang", "gauntlet", "chain_anchor",
		"flail", "scythe", "bell", "grimoire",
	]
	var xs := [21, 530, 1042, 1553]
	var ys := [16, 530, 1044, 1553]
	var cell := 472
	for i in names.size():
		var r := Rect2i(xs[i % 4], ys[i / 4], cell, cell)
		var f := Image.create_empty(cell, cell, false, Image.FORMAT_RGBA8)
		f.blit_rect(src, r, Vector2i.ZERO)
		var bg := f.get_pixel(20, 20)
		if i == 15:
			# 워터마크: 셀 안 오른쪽 아래
			_fill(f, Rect2i(1880 - r.position.x, 1880 - r.position.y, 200, 200), bg)
		_key(f, bg, 0.10)
		# 셀 테두리의 어두운 격자선 찌꺼기 제거
		for y in cell:
			for x in cell:
				if x < 10 or y < 10 or x >= cell - 10 or y >= cell - 10:
					f.set_pixel(x, y, OUTLINE)
		_shrink(f, 32, 32)
		_save(f, "items/%s.png" % names[i])


# ---------------------------------------------------------------- fx

func _fx() -> void:
	var src := _load("무기·투사체·이펙트.png")
	_fill(src, Rect2i(1885, 1890, 110, 110), Color.BLACK) # 워터마크
	# [이름, 원본 영역, 캔버스 크기(원본 px)]. 영역 안 픽셀만 복사하므로 글자 라벨과
	# 이웃 이펙트가 섞이지 않는다. 같은 애니메이션은 같은 캔버스 크기를 쓴다.
	var frames := [
		["magic_missile_0", Rect2i(50, 96, 280, 152), 464],
		["magic_missile_1", Rect2i(384, 96, 368, 152), 464],
		["magic_missile_2", Rect2i(832, 72, 464, 200), 464],
		["fireball", Rect2i(240, 296, 512, 256), 512],
		["lightning_0", Rect2i(88, 600, 230, 320), 320],
		["lightning_1", Rect2i(420, 600, 270, 320), 320],
		["holy_blade_0", Rect2i(1030, 590, 270, 314), 320],
		["holy_blade_1", Rect2i(1360, 590, 290, 314), 320],
		["holy_blade_2", Rect2i(1670, 590, 320, 314), 320],
		["ice_shard_0", Rect2i(40, 1010, 280, 286), 480],
		["ice_shard_1", Rect2i(340, 1010, 480, 286), 480],
		["poison_cloud_0", Rect2i(1008, 1000, 288, 264), 400],
		["poison_cloud_1", Rect2i(1312, 992, 400, 288), 400],
		["poison_cloud_2", Rect2i(1688, 1016, 304, 248), 400],
		["explosion_0", Rect2i(24, 1400, 240, 248), 320],
		["explosion_1", Rect2i(320, 1400, 240, 256), 320],
		["explosion_2", Rect2i(616, 1384, 304, 296), 320],
		["explosion_3", Rect2i(928, 1384, 312, 304), 320],
		["explosion_4", Rect2i(1256, 1368, 296, 304), 320],
		["hit_spark_0", Rect2i(80, 1800, 112, 200), 256],
		["hit_spark_1", Rect2i(320, 1800, 140, 200), 256],
		["hit_spark_2", Rect2i(560, 1790, 170, 230), 256],
		["hit_spark_3", Rect2i(800, 1780, 200, 256), 256],
		["level_up_burst", Rect2i(1552, 1392, 472, 648), 648],
	]
	for fr in frames:
		var size: int = fr[2]
		var f := _crop_to(src, fr[1], Vector2i(size, size), false, Color.BLACK)
		var n := int(round(size / 8.0))
		_shrink(f, n, n, false)
		_save(f, "fx/%s.png" % fr[0])


# ---------------------------------------------------------------- floor

## 32x32 이음새 없는 어두운 돌바닥 (임시). 진짜 타일은 나중에 교체.
func _floor() -> void:
	var img := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var mortar := Color("0c0b14")
	var tones := [Color("1b1928"), Color("1f1d2e"), Color("181622"), Color("222033")]
	# 벽돌 4개: 위 2개, 아래 2개는 반 칸 엇갈림 (가로로 감싸므로 이음새 없음)
	var stones := [[0, 0, 0], [16, 0, 1], [8, 16, 2], [24, 16, 3]]
	for y in 32:
		for x in 32:
			img.set_pixel(x, y, mortar)
	for s in stones:
		var base: Color = tones[s[2]]
		for yy in 15:
			for xx in 15:
				var x: int = (s[0] + xx) % 32
				var y: int = (s[1] + yy) % 32
				var c := base
				var v := rng.randf()
				if v < 0.12:
					c = base.darkened(0.25)
				elif v > 0.94:
					c = base.lightened(0.12)
				if yy == 0 or xx == 0:
					c = base.lightened(0.08) # 윗/왼 가장자리 빛
				img.set_pixel(x, y, c)
	# 이끼와 룬 빛 몇 점
	for p in [Vector2i(5, 9), Vector2i(6, 9), Vector2i(20, 26), Vector2i(29, 4)]:
		img.set_pixel(p.x, p.y, Color("1f5a52"))
	img.set_pixel(12, 22, Color("3fd6e0"))
	_save(img, "floor_placeholder.png")
