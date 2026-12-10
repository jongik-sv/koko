class_name NetSync
extends Node2D
## 화면 상태 복제 (온라인 협동).
##
## 방장: 초당 20번, 참가자마다 그 참가자 화면 주변에 보이는 스프라이트(적, 투사체, 보석,
##       하수인, 무기 장식)를 한 묶음 바이트 배열로 만들어 보낸다. 플레이어와 HUD 정보,
##       이펙트 사건(Fx 호출)도 같은 묶음에 넣는다.
## 참가자: 받은 묶음으로 스프라이트 풀을 갱신하고, 다음 묶음까지 위치를 보간해 그린다.
##
## 판정은 방장만 하므로 참가자 쪽 관리자(적·투사체 등)는 비어 있고, 보이는 것은 모두 이 노드의 스프라이트다.

const RATE := 20.0
const VIEW := Vector2(360, 215) # 기본: 화면 반너비(320)/반높이(180) + 여유
const MARGIN := Vector2(40, 35)
var _views := {} # peer -> 그 참가자 화면 반크기 + 여유 (휴대폰은 화면이 더 넓다)
const MAX_EVENTS := 80
const MAX_NUMBERS := 30 # 한 묶음에 넣을 피해 숫자 최대 수

var game: Node

# 방장
var _acc := 0.0
var _tex_ids := {} # 경로 -> id
var _tex_sent := {} # peer -> {id: true} 그 참가자에게 알려 준 텍스처
var _events: Array = [] # [이름, 인자, 받는 peer(0=모두), 위치]
var _bytes := {} # peer -> 이번 10초 보낸 바이트
var _bytes_t := 0.0
var _parts := {}
var _wire := 0 # 압축 후 보낸 바이트
var _need_full := {} # peer -> true: 다음 묶음은 전부 전체 기록으로
var _resyncs := 0
var sources: Array[Node] = []

# 참가자
var _tex := {} # id -> Texture2D
var _sprites := {} # 방장 스프라이트 id -> [Sprite2D, from, to]
var _pool: Array[Sprite2D] = []
var _snap_time := 0.0
var _add := CanvasItemMaterial.new()
var _players_from := {} # peer -> 위치
var _players_to := {}
var _last_q := -1
var _req_t := 0 # 다시 맞추기 요청을 너무 자주 보내지 않게 (ms)


func _ready() -> void:
	y_sort_enabled = true
	_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD


# ================================================================ 방장

## Fx 호출을 참가자에게도 보낸다. peer 가 0 이면 모두.
func push_event(name: String, args: Array, peer := 0) -> void:
	if _events.size() >= 400:
		return
	var pos: Variant = args[0] if not args.is_empty() and args[0] is Vector2 else null
	_events.append([name, args, peer, pos, game.fx.src_peer])


func set_view(peer: int, size: Vector2) -> void:
	var half := (size * 0.5).clamp(Vector2(200, 120), Vector2(640, 360))
	_views[peer] = half + MARGIN


func request_full(peer: int) -> void:
	_need_full[peer] = true
	_resyncs += 1


func host_step(delta: float) -> void:
	_acc += delta
	_bytes_t += delta
	if _bytes_t >= 10.0:
		var wire := _wire / 10240.0
		_wire = 0
		print("[net] wire total send=%.1f KB/s (compressed, all peers) resyncs=%d" % [wire, _resyncs])
		_resyncs = 0
		for id in _bytes:
			print("[net] peer=%d send=%.1f KB/s  sp=%.1f ev=%.1f pl=%.1f" % [id, _bytes[id] / 10240.0, _parts.get("sp", 0) / 10240.0, _parts.get("ev", 0) / 10240.0, _parts.get("pl", 0) / 10240.0])
		_parts.clear()
		_bytes.clear()
		_bytes_t = 0.0
	if _acc < 1.0 / RATE:
		return
	_acc = 0.0
	var players_state: Array = []
	for p: Player in game.players:
		players_state.append(_player_state(p))
	var header := {
		"t": game.time, "f": game.fast, "k": game.kills, "sn": game.stage_no, "ss": game.stage_start, "pl": players_state,
		"b": _boss_state(),
	}
	if game.shrines != null:
		header["sh"] = game.shrines.net_state() # 맵 사당 상태 (사당마다 2바이트)
	for p: Player in game.players:
		if p.peer_id == 1 or not game.ready_peers.has(p.peer_id):
			continue
		var s := header.duplicate()
		s["sp"] = _pack_sprites(p.position, p.peer_id)
		s["o"] = anchor_for(p.position)
		s["q"] = _seq[p.peer_id]
		s["ev"] = _events_for(p.peer_id, p.position)
		var raw := var_to_bytes(s)
		var packed := raw.compress(FileAccess.COMPRESSION_DEFLATE)
		_bytes[p.peer_id] = _bytes.get(p.peer_id, 0) + raw.size()
		_wire += packed.size()
		_parts["sp"] = _parts.get("sp", 0) + (s.sp as PackedByteArray).size()
		_parts["ev"] = _parts.get("ev", 0) + var_to_bytes(s.ev).size()
		_parts["pl"] = _parts.get("pl", 0) + var_to_bytes(s.pl).size()
		Net.snapshot.rpc_id(p.peer_id, packed, raw.size())
	_events.clear()


func _boss_state() -> Array:
	var b: EnemyManager.Enemy = game.enemies.elite_alive()
	if b == null:
		return []
	return [b.def.name, b.hp / b.max_hp, snappedf(b.stag / b.stag_need, 0.01), b.stag_t > 0.0]


func _player_state(p: Player) -> Array:
	var sp: AnimatedSprite2D = p._sprite
	# 순서는 Player.apply_state 와 맞춘다 (키 이름을 빼서 크기를 줄인다)
	return [
		p.peer_id, p.position, String(sp.animation), sp.flip_h, sp.self_modulate,
		p.hp, p.max_hp, p.shield, p.alive, p.downed, p.revive_progress, p.bleed_t,
		p.auras, p.taunt_t > 0.0, p.level, p.xp, p.xp_next, p.ult_charge, p.ult_t,
		p.ult_total, p.blink_cd, p.choose_t, p.status_bits, p.gold, p.gold_earned,
		p.potions, snappedf(p.potion_cd, 0.1), p.second_wind,
		p.buff_list(), # 초 단위로 올림해서 1초에 한 번만 바뀐다
		p.pending_levels, # 스킬 포인트 (화면 버튼)
	]


func _events_for(peer: int, center: Vector2) -> Array:
	var view: Vector2 = _views.get(peer, VIEW)
	var out: Array = []
	var numbers := 0
	for ev: Array in _events:
		if ev[2] != 0 and ev[2] != peer:
			continue
		if ev[3] != null:
			var d: Vector2 = ev[3] - center
			if absf(d.x) > view.x or absf(d.y) > view.y:
				continue
		if ev[0] == "damage_number_e":
			numbers += 1
			if numbers > MAX_NUMBERS:
				continue
		# 셋째: 받는 사람이 아닌 다른 사람이 낸 이펙트면 true (참가자 화면에서 어둡고 옅게)
		out.append([ev[0], ev[1], ev[4] >= 0 and ev[4] != peer])
		if out.size() >= MAX_EVENTS:
			break
	return out


func _tex_id(t: Texture2D, peer: int) -> int:
	var path := t.resource_path
	if path == "":
		return -1
	var id: int = _tex_ids.get(path, -1)
	if id < 0:
		id = _tex_ids.size()
		_tex_ids[path] = id
	var sent: Dictionary = _tex_sent.get_or_add(peer, {})
	if not sent.has(id):
		sent[id] = true
		Net.tex_def.rpc_id(peer, id, path)
	return id


## 스프라이트 기록 (참가자마다 지난번 보낸 것과 비교해 줄인다)
##   머리 u32 = 종류(위 2비트) | id(아래 30비트)
##   종류 0: 전체  = 머리 + 위치 4 + 모양 17   (처음 보거나 모양이 바뀜, 또는 FULL_EVERY 마다)
##   종류 1: 위치만 = 머리 + 위치 4
##   종류 2: 그대로 = 머리
## 위치는 참가자별 기준점(1024 격자) 기준 0.5픽셀 단위라, 기준점이 바뀌기 전까지 멈춘 것은 "그대로"가 된다.
const FULL_EVERY := 30
var _last := {} # peer -> {id: [위치 int, 모양 bytes]}
var _seq := {} # peer -> 묶음 번호


func anchor_for(center: Vector2) -> Vector2:
	return (center / 1024.0).round() * 1024.0


func _pack_sprites(center: Vector2, peer: int) -> PackedByteArray:
	var anchor := anchor_for(center)
	var view: Vector2 = _views.get(peer, VIEW)
	var seq: int = _seq.get(peer, 0) + 1
	_seq[peer] = seq
	var last: Dictionary = {} if _need_full.has(peer) else _last.get(peer, {})
	_need_full.erase(peer)
	var now := {}
	var b := StreamPeerBuffer.new()
	var st := StreamPeerBuffer.new()
	# 사람마다의 장식 층(meta "op")은 한 겹 펼친다. op: 그 그림의 주인 peer (-1 = 주인 없음)
	var items: Array = []
	for src in sources:
		for c in src.get_children():
			if c is Sprite2D:
				items.append([c, src, int(c.get_meta("op", -1)), true])
			elif c.has_meta("op") and (c as CanvasItem).visible:
				for cc in c.get_children():
					if cc is Sprite2D:
						items.append([cc, src, int(c.get_meta("op")), false])
	for it: Array in items:
		var s: Sprite2D = it[0]
		var src: Node = it[1]
		var op: int = it[2]
		if not s.visible or s.texture == null:
			continue
		var d := s.position - center
		if absf(d.x) > view.x or absf(d.y) > view.y:
			continue
		var tid := _tex_id(s.get_meta("walk0") if s.has_meta("walk0") else s.texture, peer)
		if tid < 0:
			continue
		var id := s.get_instance_id() & 0x3fffffff
		var r := s.position - anchor
		var px := clampi(int(r.x * 2.0), -32768, 32767)
		var py := clampi(int(r.y * 2.0), -32768, 32767)
		var pk := (px + 32768) << 16 | (py + 32768)
		var col := s.self_modulate * s.modulate
		if op >= 0:
			# 방장 화면용으로 옅게 한 것은 빼고(투사체 modulate), 받는 사람의 것이 아니면 옅게
			if it[3]:
				col = s.self_modulate
			if op != peer:
				col *= Player.OTHER_TINT
		st.clear()
		st.put_u16(tid)
		st.put_u8(int(fposmod(s.rotation, TAU) / TAU * 255.0))
		st.put_16(int(clampf(s.scale.x, -60.0, 60.0) * 512.0))
		st.put_16(int(clampf(s.scale.y, -60.0, 60.0) * 512.0))
		st.put_u8((1 if s.flip_h else 0) | (2 if s.material != null else 0) | (4 if s.flip_v else 0))
		for v in [col.r, col.g, col.b, col.a]:
			st.put_u8(int(clampf(v, 0.0, 3.98) * 64.0))
		st.put_16(int(s.offset.x * 2.0))
		st.put_16(int(s.offset.y * 2.0))
		st.put_8(clampi(s.z_index + src.z_index, -128, 127))
		var shape := st.data_array
		var prev: Array = last.get(id, [])
		now[id] = [pk, shape]
		if (id + seq) % FULL_EVERY == 0 or prev.is_empty() or prev[1] != shape:
			b.put_u32(id)
			b.put_16(px)
			b.put_16(py)
			b.put_data(shape)
		elif prev[0] != pk:
			b.put_u32(id | 0x40000000)
			b.put_16(px)
			b.put_16(py)
		else:
			b.put_u32(id | 0x80000000)
	_last[peer] = now
	return b.data_array


# ================================================================ 참가자

func on_tex_def(id: int, path: String) -> void:
	if ResourceLoader.exists(path):
		_tex[id] = load(path)


func apply(s: Dictionary) -> void:
	_snap_time = Time.get_ticks_msec() / 1000.0
	# 플레이어 (방장 쪽에서 지워진 플레이어는 여기서도 지운다)
	var ids := {}
	for st: Array in s.pl:
		ids[st[0]] = true
	for p: Player in game.players.duplicate():
		if not ids.has(p.peer_id) and p != game.local_player:
			game.players.erase(p)
			_players_to.erase(p.peer_id)
			p.queue_free()
	for st: Array in s.pl:
		var p: Player = game.player_by_peer(st[0])
		if p == null:
			continue
		var to: Vector2 = st[1]
		_players_from[p.peer_id] = p.position if p.position.distance_to(to) < 64.0 else to
		_players_to[p.peer_id] = to
		p.apply_state(st)
	# 스프라이트
	var need: bool = _last_q >= 0 and s.q != _last_q + 1
	_last_q = s.q
	var anchor: Vector2 = s.o
	var seen := {}
	var b := StreamPeerBuffer.new()
	b.data_array = s.sp
	while b.get_position() < b.get_size():
		var head := b.get_u32()
		var kind := head >> 30
		var id := head & 0x3fffffff
		var e: Array = _sprites.get(id, [])
		if kind == 2:
			# 그대로: 위치도 모양도 지난번과 같다
			if not e.is_empty():
				seen[id] = true
				e[1] = e[2]
			else:
				need = true
			continue
		var pos := anchor + Vector2(b.get_16(), b.get_16()) * 0.5
		if kind == 1:
			if not e.is_empty():
				seen[id] = true
				var cur: Vector2 = e[0].position
				e[1] = cur if cur.distance_to(pos) < 64.0 else pos
				e[2] = pos
			else:
				need = true
			continue
		var tid := b.get_u16()
		var rot := b.get_u8() / 255.0 * TAU
		var sc := Vector2(b.get_16(), b.get_16()) / 512.0
		var flags := b.get_u8()
		var col := Color(b.get_u8() / 64.0, b.get_u8() / 64.0, b.get_u8() / 64.0, b.get_u8() / 64.0)
		var off := Vector2(b.get_16(), b.get_16()) * 0.5
		var z := b.get_8()
		var tex: Texture2D = _tex.get(tid)
		if tex == null:
			need = true
			continue
		seen[id] = true
		if e.is_empty():
			var sp: Sprite2D = _pool.pop_back() if not _pool.is_empty() else null
			if sp == null:
				sp = Sprite2D.new()
				add_child(sp)
			e = [sp, pos, pos]
			_sprites[id] = e
			sp.position = pos
		else:
			var cur: Vector2 = e[0].position
			e[1] = cur if cur.distance_to(pos) < 64.0 else pos
			e[2] = pos
		var spr: Sprite2D = e[0]
		spr.show()
		spr.texture = tex
		var wf := _walk_frames(tex)
		if wf.is_empty():
			if spr.has_meta("wf"):
				spr.remove_meta("wf")
		else:
			spr.set_meta("wf", wf)
		spr.rotation = rot
		spr.scale = sc
		spr.flip_h = flags & 1 != 0
		spr.flip_v = flags & 4 != 0
		spr.material = _add if flags & 2 != 0 else null
		spr.self_modulate = col
		spr.offset = off
		spr.z_index = z
	for id in _sprites.keys():
		if not seen.has(id):
			var e: Array = _sprites[id]
			e[0].hide()
			_pool.append(e[0])
			_sprites.erase(id)
	if need and Time.get_ticks_msec() - _req_t > 200:
		_req_t = Time.get_ticks_msec()
		Net.req_full.rpc_id(1)
	# 이펙트 사건
	for ev: Array in s.ev:
		if game.fx.has_method(ev[0]):
			game.fx.other = ev.size() > 2 and ev[2]
			game.fx.callv(ev[0], ev[1])
			game.fx.other = false
		elif ev[0] == "toast":
			game.hud.toast(ev[1][0])
		elif ev[0] == "banner":
			game.hud.callv("stage_banner", ev[1])
		elif ev[0] == "awaken":
			game.hud.awaken_show(ev[1][0])
		elif ev[0] == "ult_banner":
			game.hud.callv("ult_banner", ev[1])


var _wf_cache := {} # 첫 프레임 경로 -> 걷기 프레임들 (아니면 빈 배열)


## "..._walk_0.png" 이면 같은 줄의 프레임을 모두 읽는다
func _walk_frames(tex: Texture2D) -> Array:
	var path := tex.resource_path
	if not path.ends_with("_walk_0.png"):
		return []
	if not _wf_cache.has(path):
		var base := path.trim_suffix("0.png")
		var arr: Array = []
		for i in 8:
			if not ResourceLoader.exists(base + "%d.png" % i):
				break
			arr.append(load(base + "%d.png" % i))
		_wf_cache[path] = arr
	return _wf_cache[path]


## 다음 묶음이 올 때까지 위치를 보간한다.
func client_step() -> void:
	var k := clampf((Time.get_ticks_msec() / 1000.0 - _snap_time) * RATE, 0.0, 1.0)
	var clock := Time.get_ticks_msec() / 1000.0
	for e: Array in _sprites.values():
		var sp: Sprite2D = e[0]
		sp.position = (e[1] as Vector2).lerp(e[2], k)
		# 적 걷기 프레임: 움직이는 동안만 넘긴다
		if sp.has_meta("wf"):
			var wf: Array = sp.get_meta("wf")
			var moving := (e[1] as Vector2).distance_squared_to(e[2]) > 0.04
			var f := (int(clock * 7.0) + (sp.get_instance_id() & 7)) % wf.size() if moving else 0
			if sp.texture != wf[f]:
				sp.texture = wf[f]
	for id in _players_to:
		var p: Player = game.player_by_peer(id)
		if p != null:
			p.position = (_players_from[id] as Vector2).lerp(_players_to[id], k)
