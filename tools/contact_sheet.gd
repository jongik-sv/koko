extends SceneTree
## assets/sprites 아래 PNG 를 한 장에 모아 확인용 미리보기를 만든다.
## 실행: godot --headless --path . -s tools/contact_sheet.gd -- <출력경로.png> [폴더...]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path: String = args[0] if args.size() > 0 else "/tmp/contact.png"
	var dirs: Array = args.slice(1) if args.size() > 1 else ["player", "enemies", "items", "fx"]
	var imgs: Array[Image] = []
	for d in dirs:
		var base: String = "res://assets/sprites/" + str(d) + "/"
		var files := DirAccess.get_files_at(base)
		files.sort()
		for f in files:
			if f.ends_with(".png") and not f.ends_with("_sheet.png"):
				imgs.append(Image.load_from_file(ProjectSettings.globalize_path(base + f)))
	var cell := 128
	var cols := 12
	var rows := int(ceil(imgs.size() / float(cols)))
	var sheet := Image.create_empty(cols * cell, rows * cell, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("5a3a6a"))
	for i in imgs.size():
		var im := imgs[i]
		im.convert(Image.FORMAT_RGBA8)
		var s := mini(cell / maxi(im.get_width(), 1), cell / maxi(im.get_height(), 1))
		s = maxi(s, 1)
		var w := im.get_width() * s
		var h := im.get_height() * s
		if w > cell or h > cell:
			var k := minf(cell / float(im.get_width()), cell / float(im.get_height()))
			w = int(im.get_width() * k)
			h = int(im.get_height() * k)
		im.resize(w, h, Image.INTERPOLATE_NEAREST)
		var pos := Vector2i((i % cols) * cell + (cell - w) / 2, (i / cols) * cell + (cell - h) / 2)
		sheet.blend_rect(im, Rect2i(0, 0, w, h), pos)
	sheet.save_png(out_path)
	print("[contact] %d sprites -> %s" % [imgs.size(), out_path])
	quit()
