extends RefCounted
## 보이는 Control 글 중 한글이 남은 것을 모은다
var found := {}
var Loc_ = null

func scan(n: Node, where: String) -> void:
	if n is CanvasItem and not (n as CanvasItem).is_visible_in_tree():
		return
	var txt := ""
	if n is RichTextLabel:
		txt = (n as RichTextLabel).get_parsed_text()
	elif n is Label:
		txt = n.atr((n as Label).text) if (n as Label).auto_translate_mode != Node.AUTO_TRANSLATE_MODE_DISABLED else (n as Label).text
	elif n is Button:
		txt = n.atr((n as Button).text) if (n as Button).auto_translate_mode != Node.AUTO_TRANSLATE_MODE_DISABLED else (n as Button).text
		if n is OptionButton:
			pass
	elif n is LineEdit:
		txt = (n as LineEdit).text + " " + n.atr((n as LineEdit).placeholder_text)
	if txt != "" and _hangul(txt) and txt != "한국어":
		var src := ""
		var p: Node = n
		while p != null and src == "":
			if p.get_script() != null:
				src = str(p.get_script().resource_path).get_file()
			p = p.get_parent()
		var key := txt.strip_edges().replace("\n", " ⏎ ")
		if not found.has(key):
			found[key] = "%s @%s" % [src, where]
	for ch in n.get_children():
		scan(ch, where)

func _hangul(s: String) -> bool:
	for i in s.length():
		var c := s.unicode_at(i)
		if (c >= 0xAC00 and c <= 0xD7A3) or (c >= 0x3131 and c <= 0x318E):
			return true
	return false

func report(tag: String) -> void:
	for k in found:
		print("[ui-ko] %s | %s" % [k, found[k]])
	var L = load("res://scripts/core/loc.gd")
	for k in L.missing:
		print("[t-miss] %s => %s" % [str(k).replace("\n", " ⏎ "), str(L.missing[k]).replace("\n", " ⏎ ")])
	print("[audit] %s ui=%d tmiss=%d" % [tag, found.size(), L.missing.size()])
