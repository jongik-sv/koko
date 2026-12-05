class_name LevelUpUi
extends CanvasLayer
## 레벨업 카드 3장. 1인은 게임을 멈추고 고른다.
## 협동(M3)에서는 멈추지 않고, 고르는 플레이어만 잠시 무적이 된다.
## 조작: 1·2·3 키, 좌우 + 확인, 마우스 클릭, 게임패드.

signal chosen(index: int)

const COLORS := {
	"cyan": Color(0.25, 0.89, 1.0),
	"gold": Color(1.0, 0.79, 0.29),
	"magenta": Color(1.0, 0.31, 0.72),
}

var _root: Control
var _cards: Array[Button] = []
var _sel := 0
var _opts: Array = []
var _open := false
var _title: Label
var _add_mat := CanvasItemMaterial.new()


func _ready() -> void:
	layer = 20
	_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.07, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_title = Label.new()
	var ls := LabelSettings.new()
	ls.font_size = 26
	ls.font_color = Color(1.0, 0.82, 0.3)
	ls.outline_size = 6
	ls.outline_color = Color(0.55, 0.05, 0.4)
	_title.label_settings = ls
	_title.text = "LEVEL UP!"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_title, Control.PRESET_CENTER_TOP, Vector2(-150, 30), Vector2(300, 34))
	_root.add_child(_title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_place(row, Control.PRESET_CENTER, Vector2(-237, -95), Vector2(474, 210))
	_root.add_child(row)
	for i in 3:
		var b := Button.new()
		b.custom_minimum_size = Vector2(148, 200)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_pick.bind(i))
		b.mouse_entered.connect(func() -> void: _select(i))
		row.add_child(b)
		var v := VBoxContainer.new()
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.offset_left = 10
		v.offset_right = -10
		v.offset_top = 12
		v.offset_bottom = -10
		v.add_theme_constant_override("separation", 6)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(v)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(0, 56)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.name = "Icon"
		v.add_child(icon)
		for nm in ["Name", "Lv", "Desc"]:
			var l := Label.new()
			l.name = nm
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var s := LabelSettings.new()
			s.font_size = {"Name": 14, "Lv": 10, "Desc": 10}[nm]
			s.outline_size = 2
			s.outline_color = Color(0.03, 0.02, 0.06)
			l.label_settings = s
			v.add_child(l)
		_cards.append(b)
	_root.hide()


func open(opts: Array, player_name: String) -> void:
	_opts = opts
	_open = true
	_title.text = "LEVEL UP!" if player_name == "" else "LEVEL UP! " + player_name
	for i in 3:
		var o: Dictionary = opts[i]
		var b := _cards[i]
		var c: Color = COLORS[o.color]
		var v := b.get_child(0)
		var ic: TextureRect = v.get_node("Icon")
		ic.texture = load(o.icon)
		# 이펙트 이미지는 검은 배경이라 가산 블렌딩으로 배경을 지운다
		ic.material = _add_mat if String(o.icon).contains("/fx/") else null
		var nm: Label = v.get_node("Name")
		nm.text = o.name
		nm.label_settings.font_color = c
		var lv: Label = v.get_node("Lv")
		lv.text = "새로 획득" if o.level == 1 and o.kind == "weapon" else ("" if o.level == 0 else "Lv %d" % o.level)
		lv.label_settings.font_color = Color(0.7, 0.68, 0.8)
		var ds: Label = v.get_node("Desc")
		ds.text = o.desc
		ds.label_settings.font_color = Color(0.9, 0.88, 0.96)
	_select(1)
	_root.show()


func _select(i: int) -> void:
	_sel = i
	for k in 3:
		var c: Color = COLORS[_opts[k].color] if k < _opts.size() else Color.WHITE
		var on := k == _sel
		for st in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.09, 0.08, 0.14, 0.97) if not on else Color(0.13, 0.11, 0.2, 0.98)
			sb.border_color = c if on else c.darkened(0.45)
			sb.set_border_width_all(3 if on else 2)
			sb.set_corner_radius_all(6)
			sb.shadow_color = Color(c.r, c.g, c.b, 0.45 if on else 0.0)
			sb.shadow_size = 8 if on else 0
			_cards[k].add_theme_stylebox_override(st, sb)


func _pick(i: int) -> void:
	if not _open:
		return
	_open = false
	_root.hide()
	chosen.emit(i)


func is_open() -> bool:
	return _open


func _unhandled_input(ev: InputEvent) -> void:
	if not _open:
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.physical_keycode:
			KEY_1: _pick(0)
			KEY_2: _pick(1)
			KEY_3: _pick(2)
	if ev.is_action_pressed("move_left"):
		_select(maxi(_sel - 1, 0))
	elif ev.is_action_pressed("move_right"):
		_select(mini(_sel + 1, 2))
	elif ev.is_action_pressed("confirm"):
		_pick(_sel)


## 앵커 기준 위치(off)와 크기(sz)로 배치한다. position 을 직접 쓰면 부모 크기에 따라 어긋난다.
func _place(c: Control, preset: int, off: Vector2, sz: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = off.x
	c.offset_top = off.y
	c.offset_right = off.x + sz.x
	c.offset_bottom = off.y + sz.y
