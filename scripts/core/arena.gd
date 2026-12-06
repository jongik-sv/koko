class_name Arena
extends Node2D
## 경기장 테두리 (화면 2×2 크기의 닫힌 맵). 벽 그림이 있으면 그것을 두르고, 없으면 돌벽을 그린다.
## 그림: res://assets/sprites/arena/wall_h.png (가로 벽, 이음 반복), wall_v.png (세로 벽), corner.png (모서리)

const WALL := 24.0
const TEX_H := "res://assets/sprites/arena/wall_h.png"
const TEX_V := "res://assets/sprites/arena/wall_v.png"
const TEX_C := "res://assets/sprites/arena/corner.png"

var rect := Rect2()
var _th: Texture2D
var _tv: Texture2D
var _tc: Texture2D


func setup(r: Rect2) -> void:
	rect = r
	z_index = -9
	if ResourceLoader.exists(TEX_H):
		_th = load(TEX_H)
	if ResourceLoader.exists(TEX_V):
		_tv = load(TEX_V)
	if ResourceLoader.exists(TEX_C):
		_tc = load(TEX_C)
	queue_redraw()


func _draw() -> void:
	# 벽 바깥은 어둡게 (넓은 화면에서 경기장 밖이 보일 때)
	var far := 4000.0
	var dark := Color(0.03, 0.02, 0.05)
	var o := rect.grow(WALL)
	draw_rect(Rect2(o.position.x - far, o.position.y - far, o.size.x + far * 2.0, far), dark)
	draw_rect(Rect2(o.position.x - far, o.end.y, o.size.x + far * 2.0, far), dark)
	draw_rect(Rect2(o.position.x - far, o.position.y, far, o.size.y), dark)
	draw_rect(Rect2(o.end.x, o.position.y, far, o.size.y), dark)
	var top := Rect2(o.position.x, o.position.y, o.size.x, WALL)
	var bottom := Rect2(o.position.x, rect.end.y, o.size.x, WALL)
	var left := Rect2(o.position.x, rect.position.y, WALL, rect.size.y)
	var right := Rect2(rect.end.x, rect.position.y, WALL, rect.size.y)
	if _th != null and _tv != null:
		draw_texture_rect(_th, top, true)
		draw_texture_rect(_th, bottom, true)
		draw_texture_rect(_tv, left, true)
		draw_texture_rect(_tv, right, true)
		if _tc != null:
			for c: Vector2 in [o.position, Vector2(rect.end.x, o.position.y), Vector2(o.position.x, rect.end.y), rect.end]:
				draw_texture_rect(_tc, Rect2(c, Vector2(WALL, WALL)), false)
		return
	# 그림이 없을 때: 돌벽 (벽돌 줄눈 + 안쪽 그림자)
	var stone := Color(0.22, 0.2, 0.28)
	var hi := Color(0.38, 0.35, 0.46)
	var mortar := Color(0.12, 0.1, 0.16)
	for r: Rect2 in [top, bottom, left, right]:
		draw_rect(r, stone)
	_bricks(top, mortar)
	_bricks(bottom, mortar)
	_bricks(left, mortar, true)
	_bricks(right, mortar, true)
	# 경기장 쪽 테두리 빛과 바닥에 드리운 그림자
	draw_rect(rect, hi, false, 2.0)
	for i in 6:
		var a := 0.22 * (1.0 - i / 6.0)
		draw_rect(rect.grow(-2.0 - i * 2.0), Color(0, 0, 0, a), false, 2.0)


func _bricks(r: Rect2, c: Color, vertical := false) -> void:
	var step := 24.0
	if not vertical:
		draw_line(Vector2(r.position.x, r.get_center().y), Vector2(r.end.x, r.get_center().y), c, 1.0)
		var x := r.position.x
		var row := 0
		while x < r.end.x:
			draw_line(Vector2(x, r.position.y), Vector2(x, r.get_center().y), c, 1.0)
			draw_line(Vector2(x + step * 0.5, r.get_center().y), Vector2(x + step * 0.5, r.end.y), c, 1.0)
			x += step
			row += 1
	else:
		draw_line(Vector2(r.get_center().x, r.position.y), Vector2(r.get_center().x, r.end.y), c, 1.0)
		var y := r.position.y
		while y < r.end.y:
			draw_line(Vector2(r.position.x, y), Vector2(r.get_center().x, y), c, 1.0)
			draw_line(Vector2(r.get_center().x, y + step * 0.5), Vector2(r.end.x, y + step * 0.5), c, 1.0)
			y += step
