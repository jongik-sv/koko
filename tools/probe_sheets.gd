extends SceneTree
## 시트 분석용: 배경색 샘플과 1/8 해상도 연결요소 bbox 출력

const SHEETS := {
	"hero": "마법사 캐릭터 시트.png",
	"enemies": "적 캐릭터 모음1.png",
	"fx": "무기·투사체·이펙트.png",
	"items": "아이템·UI 아이콘.png",
}

func _init() -> void:
	var art := ProjectSettings.globalize_path("res://art/")
	for key in SHEETS:
		var img := Image.load_from_file(art + SHEETS[key])
		img.convert(Image.FORMAT_RGBA8)
		var bg := img.get_pixel(8, 8)
		print("== ", key, " size=", img.get_size(), " bg=", bg.to_html(false), " mid-left=", img.get_pixel(8, 1024).to_html(false))
		var s := 8
		var w := img.get_width() / s
		var h := img.get_height() / s
		var small: Image = img.duplicate()
		small.resize(w, h, Image.INTERPOLATE_NEAREST)
		var fg := PackedByteArray()
		fg.resize(w * h)
		for y in h:
			for x in w:
				var c := small.get_pixel(x, y)
				var d := absf(c.r - bg.r) + absf(c.g - bg.g) + absf(c.b - bg.b)
				fg[y * w + x] = 1 if d > 0.12 else 0
		# dilate 2
		var dil := PackedByteArray()
		dil.resize(w * h)
		for y in h:
			for x in w:
				if fg[y * w + x] == 0:
					continue
				for dy in range(-2, 3):
					for dx in range(-2, 3):
						var xx := x + dx
						var yy := y + dy
						if xx >= 0 and yy >= 0 and xx < w and yy < h:
							dil[yy * w + xx] = 1
		var seen := PackedByteArray()
		seen.resize(w * h)
		var boxes := []
		for y in h:
			for x in w:
				var i := y * w + x
				if dil[i] == 0 or seen[i] == 1:
					continue
				var stack := [Vector2i(x, y)]
				seen[i] = 1
				var r := Rect2i(x, y, 1, 1)
				var n := 0
				while stack.size() > 0:
					var p: Vector2i = stack.pop_back()
					n += 1
					r = r.expand(p).expand(p + Vector2i.ONE)
					for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var q: Vector2i = p + o
						if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h:
							continue
						var j := q.y * w + q.x
						if dil[j] == 1 and seen[j] == 0:
							seen[j] = 1
							stack.append(q)
				if n > 20:
					boxes.append(Rect2i(r.position * s, r.size * s))
		for b in boxes:
			print("  box ", b.position, " ", b.size)
	quit()
