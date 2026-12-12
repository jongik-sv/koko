class_name TouchControls
extends Control
## 휴대폰 조작: 왼쪽에 닿은 곳에 생기는 가상 조이스틱, 오른쪽 아래 궁극기·순간이동 버튼(궁극기 위에 체력 물약), 오른쪽 위 일시정지.
##
## 손가락마다(터치 번호) 따로 처리해서, 조이스틱을 누른 채로 다른 손가락으로 버튼을 누를 수 있다.
## Godot 는 첫 번째 손가락만 마우스로 흉내 내므로, 두 번째 손가락으로 카드나 화면 글을 누르면
## 여기서 마우스 클릭을 만들어 넘긴다.

const STICK_R := 34.0
const ULT_R := 27.0
const BLINK_R := 20.0
const POTION_R := 16.0
const PAUSE_R := 13.0
const BLINK_ICON := preload("res://assets/sprites/icons/blink.png")

var game: Node
var _stick_id := -1
var _stick_base := Vector2.ZERO
var _stick_pos := Vector2.ZERO
var _font: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font


func _ult_center() -> Vector2:
	var s := get_viewport_rect().size
	return Vector2(s.x - 44, s.y - 46)


func _blink_center() -> Vector2:
	var s := get_viewport_rect().size
	return Vector2(s.x - 100, s.y - 30)


## 체력 물약: 궁극기 바로 위 (누르는 범위가 궁극기·순간이동과 겹치지 않게)
func _potion_center() -> Vector2:
	var s := get_viewport_rect().size
	return Vector2(s.x - 44, s.y - 110)


func _pause_center() -> Vector2:
	var s := get_viewport_rect().size
	return Vector2(s.x - 20, 40)


## 화면 위에 다른 창(스킬 트리, 결과, 일시정지)이 떠 있으면 조작 대신 그 창을 누른다
func _ui_blocking() -> bool:
	return game.skill_ui.is_open() or game.hud.overlay_visible()


func _input(ev: InputEvent) -> void:
	if not visible or game == null:
		return
	if ev is InputEventScreenTouch:
		var t := ev as InputEventScreenTouch
		if t.pressed:
			if game.hud.effects_tap(t.position):
				return # 버프·디버프 아이콘을 누름: 툴팁만
			_press(t.index, t.position)
		elif t.index == _stick_id:
			_stick_id = -1
			game.touch_move = Vector2.ZERO
		queue_redraw()
	elif ev is InputEventScreenDrag:
		var d := ev as InputEventScreenDrag
		if d.index == _stick_id:
			_stick_pos = d.position
			var off := _stick_pos - _stick_base
			if off.length() > STICK_R:
				# 손가락이 멀리 가면 받침이 따라온다
				_stick_base = _stick_pos - off.normalized() * STICK_R
				off = _stick_pos - _stick_base
			game.touch_move = (off / STICK_R).limit_length(1.0) if off.length() > 3.0 else Vector2.ZERO
			queue_redraw()


func _press(index: int, pos: Vector2) -> void:
	if pos.distance_to(_pause_center()) <= PAUSE_R + 6.0:
		# 이미 멈춘 화면이면 첫 손가락 클릭(마우스 흉내)이 알아서 닫는다
		if not game.get_tree().paused and not game.hud.overlay_visible():
			game.toggle_pause()
		get_viewport().set_input_as_handled()
		return
	if _ui_blocking():
		if index > 0:
			_click(pos) # 두 번째 손가락은 마우스로 흉내 내지 않으므로 직접 클릭
		return
	var p: Player = game.local_player
	if p == null:
		return
	if pos.distance_to(_ult_center()) <= ULT_R + 8.0:
		p.ult_request = true
		get_viewport().set_input_as_handled()
		return
	if pos.distance_to(_blink_center()) <= BLINK_R + 8.0:
		p.blink_request = true
		get_viewport().set_input_as_handled()
		return
	if pos.distance_to(_potion_center()) <= POTION_R + 8.0:
		p.potion_request = true
		get_viewport().set_input_as_handled()
		return
	if _stick_id < 0 and pos.x < get_viewport_rect().size.x * 0.6:
		_stick_id = index
		_stick_base = pos
		_stick_pos = pos
		game.touch_move = Vector2.ZERO


func _click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE_BUTTON_LEFT
		m.pressed = pressed
		m.position = pos
		m.global_position = pos
		m.device = InputEvent.DEVICE_ID_EMULATION
		Input.parse_input_event(m)


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if game == null or game.local_player == null:
		return
	var p: Player = game.local_player
	# 조이스틱
	if _stick_id >= 0:
		draw_circle(_stick_base, STICK_R, Color(0.1, 0.08, 0.2, 0.35))
		draw_arc(_stick_base, STICK_R, 0.0, TAU, 40, Color(0.6, 0.9, 1.0, 0.5), 1.5)
		draw_circle(_stick_base + (_stick_pos - _stick_base).limit_length(STICK_R), 12.0, Color(0.6, 0.9, 1.0, 0.55))
	else:
		var s := get_viewport_rect().size
		draw_string(_font, Vector2(14, s.y - 12), Loc.t("왼쪽을 눌러 이동"), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.8, 0.8, 0.9, 0.35))
	# 궁극기: 게이지가 둘레를 채운다
	var uc := _ult_center()
	var ready: bool = p.ult_charge >= 100.0 and p.ult_t <= 0.0
	draw_circle(uc, ULT_R, Color(0.12, 0.06, 0.16, 0.75))
	var k := clampf(p.ult_t / p.ult_total, 0.0, 1.0) if p.ult_t > 0.0 else clampf(p.ult_charge / 100.0, 0.0, 1.0)
	draw_arc(uc, ULT_R - 2.0, -PI * 0.5, -PI * 0.5 + TAU * k, 48, Color(1.0, 0.31, 0.72), 3.0)
	if ready:
		draw_circle(uc, ULT_R - 5.0, Color(1.0, 0.31, 0.72, 0.35 + 0.15 * sin(Time.get_ticks_msec() * 0.008)))
	draw_string(_font, uc + Vector2(-ULT_R, 4), Loc.t("궁극기"), HORIZONTAL_ALIGNMENT_CENTER, ULT_R * 2.0, 10, Color.WHITE if ready else Color(0.8, 0.75, 0.85))
	# 순간이동: 재사용 대기 동안 어둡게
	var bc := _blink_center()
	var cd: float = p.blink_cd / Player.BLINK_CD
	draw_circle(bc, BLINK_R, Color(0.06, 0.1, 0.16, 0.75))
	draw_arc(bc, BLINK_R - 2.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - cd), 40, Color(0.25, 0.89, 1.0), 2.5)
	# 아이콘 (2026-12-09, 사용자: "순간이동도 아이콘으로"). 대기 중이면 어둡게 + 남은 초
	draw_texture_rect(BLINK_ICON, Rect2(bc - Vector2(13, 13), Vector2(26, 26)), false, Color.WHITE if cd <= 0.0 else Color(0.45, 0.5, 0.6, 0.6))
	if cd > 0.0:
		draw_string_outline(_font, bc + Vector2(-BLINK_R, 5), str(ceili(p.blink_cd)), HORIZONTAL_ALIGNMENT_CENTER, BLINK_R * 2.0, 12, 3, Color(0.02, 0.03, 0.06))
		draw_string(_font, bc + Vector2(-BLINK_R, 5), str(ceili(p.blink_cd)), HORIZONTAL_ALIGNMENT_CENTER, BLINK_R * 2.0, 12, Color.WHITE)
	# 체력 물약: 남은 수, 없으면 흐리게
	var oc := _potion_center()
	var has: bool = p.potions > 0
	var pk := 1.0 if has and p.potion_cd <= 0.0 else (0.6 if has else 0.35)
	draw_circle(oc, POTION_R, Color(0.06, 0.14, 0.08, 0.75 * pk))
	draw_arc(oc, POTION_R - 1.5, 0.0, TAU, 32, Color(0.4, 1.0, 0.55, pk), 2.0)
	draw_string(_font, oc + Vector2(-POTION_R, -1), Loc.t("물약"), HORIZONTAL_ALIGNMENT_CENTER, POTION_R * 2.0, 8, Color(1, 1, 1, pk))
	draw_string(_font, oc + Vector2(-POTION_R, 9), "%d/%d" % [p.potions, Player.POTION_MAX], HORIZONTAL_ALIGNMENT_CENTER, POTION_R * 2.0, 8, Color(0.6, 1.0, 0.7, pk))
	# 일시정지
	var pc := _pause_center()
	draw_circle(pc, PAUSE_R, Color(0.1, 0.08, 0.16, 0.7))
	draw_string(_font, pc + Vector2(-PAUSE_R, 4), "II", HORIZONTAL_ALIGNMENT_CENTER, PAUSE_R * 2.0, 10, Color(0.9, 0.9, 1.0))
