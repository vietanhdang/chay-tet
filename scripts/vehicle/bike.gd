class_name Bike
extends Node3D
## Xe máy của người chơi: ga, phanh, lái, nghiêng; va chạm theo hành lang đường;
## hỗ trợ lái giữ làn theo vạch dẫn; ghi lại sự kiện cho điểm hài lòng.

signal bumped(strength: float)          # sập ổ gà, va quẹt
signal crashed(strength: float)         # đâm tường, đâm xe
signal hard_brake
signal stuck                           # kẹt trên vỉa hè, đang tự gỡ
signal honked
signal hit_vehicle(v: Dictionary, rel: float)
signal hit_person(ent: Dictionary, at_speed: float)

const MAX_SPEED := 15.5      # m/s ~ 56 km/h
const ACCEL := 5.0
const BRAKE := 8.5
const DRAG := 0.55
const REV_SPEED := 2.2       # lùi bằng chân, chậm thôi
const RADIUS := 0.45

var map: CityMap
var traffic: Node = null
var street: StreetLife = null
var frozen := 0.0             # vừa va chạm: đứng lại nói chuyện
var top_mult := 1.0          # xe hỏng thì chạy chậm hơn
var potholes: Array[Vector3] = []
var covers: Array[Vector3] = []      # nắp cống: xóc nhẹ hơn ổ gà
var _bumps := {}                     # ô lưới 8 m -> [[chỗ xóc, độ mạnh]]

var speed := 0.0
var yaw := 0.0
var steer := 0.0
var lean := 0.0
var assist := false          # bật lâu dài bằng phím G
var forced_assist := false   # do ô chat bật
var assist_target := Callable() # trả về điểm phía trước trên tuyến
var input_enabled := true    # tắt tạm khi khách đang lên xe
var bot := false             # chế độ tự lái để kiểm thử, người chơi không bao giờ dùng
var autopilot_speed := -1.0  # >0 khi xe tự chạy (cảnh chậm, cắt cảnh)
var has_passenger := false
var near_stop := false        # đang ở sát điểm đón / trả
var current_edge := -1
var last_decel := 0.0
var wobble := 0.0            # mệt thì tay lái chao
var _prev_speed := 0.0
var reversing := false       # đang chống chân lùi xe
var _still_t := 0.0          # đã đứng yên bao lâu
var _brk_was := false
var _bump_cd := 0.0
var _crash_cd := 0.0
var _hard_cd := 0.0
var _mesh: MeshInstance3D
var _lean_node: Node3D
var headlight: SpotLight3D
var rider_shirt := Color("#e8711a")
var pass_color := Color("#c0392b")
var pass_female := false

# Vật lý chạy 60 nhịp/giây còn màn hình vẽ theo nhịp riêng: hình xe và máy quay dùng vị trí đã bù cho khớp từng khung.
var view_pos := Vector3.ZERO
var view_yaw := 0.0
var _step := Vector3.ZERO    # nhịp vật lý vừa rồi đi được bao nhiêu
var _yaw_step := 0.0

func _ready() -> void:
	process_priority = -10       # chạy trước máy quay
	_lean_node = Node3D.new()
	add_child(_lean_node)
	_mesh = MeshInstance3D.new()
	_lean_node.add_child(_mesh)
	_refresh_mesh()
	headlight = SpotLight3D.new()
	headlight.position = Vector3(0, 1.05, 0.8)
	headlight.rotation = Vector3(-0.12, PI, 0)
	headlight.spot_range = 38.0
	headlight.spot_angle = 32.0
	headlight.light_energy = 0.0
	headlight.light_color = Color("#fff1cf")
	headlight.shadow_enabled = false
	_lean_node.add_child(headlight)

func set_passenger(on: bool, shirt: Color = Color("#c0392b"), female: bool = false) -> void:
	has_passenger = on
	pass_female = female
	pass_color = shirt
	_refresh_mesh()

func _refresh_mesh() -> void:
	var dt := Models.detail
	Models.detail = 1.7       # xe của mình ở ngay trước mắt: mịn hơn hẳn
	_mesh.mesh = Models.scooter(Color("#c83a2c"), true, rider_shirt, Color("#ff8a1d"), has_passenger, pass_color, pass_female)
	Models.detail = dt
	if _mesh.material_override == null:
		var m := ShaderMaterial.new()
		m.shader = Gfx.shader("res://shaders/city.gdshader")
		m.set_shader_parameter("wall_tex_amount", 0.0)
		_mesh.material_override = m

func set_night(f: float) -> void:
	headlight.light_energy = 3.0 * f
	(_mesh.material_override as ShaderMaterial).set_shader_parameter("night", f)

func forward() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))

func place(p: Vector3, heading: Vector3) -> void:
	position = Vector3(p.x, 0, p.z)
	yaw = atan2(heading.x, heading.z)
	speed = 0.0
	sync_view()
	if _lean_node:
		_lean_node.position = Vector3(0, _lean_node.position.y, 0)
		_lean_node.rotation = Vector3(0, yaw, 0)      # đang tạm dừng vẫn phải quay đúng hướng

func sync_view() -> void:
	## Xe vừa được dời chỗ: hình xe về đúng vị trí, không trượt từ chỗ cũ sang.
	_step = Vector3.ZERO
	_yaw_step = 0.0
	view_pos = position
	view_yaw = yaw

func _process(delta: float) -> void:
	if map == null:
		return
	var f := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	view_pos = position + _step * f
	view_yaw = yaw + _yaw_step * f
	var d := minf(delta, 0.05)
	lean = lerpf(lean, steer * clampf(speed / MAX_SPEED, 0.0, 1.0) * 0.46, 1.0 - exp(-d * 9.0))
	_lean_node.rotation = Vector3(0, view_yaw, lean)
	# leo, xuống bậc vỉa hè cao 16 cm
	_lean_node.position = Vector3(view_pos.x - position.x, move_toward(_lean_node.position.y, 0.16 if _on_walk else 0.0, d * 1.2), view_pos.z - position.z)

func back_to_road(heading: Vector3 = Vector3.ZERO) -> void:
	## Phím R: dựng xe lại giữa làn phải khi bị kẹt.
	var ne := map.nearest_edge(position)
	if ne.edge < 0:
		return
	var d := map.edge_dir(ne.edge)
	var want := heading if heading != Vector3.ZERO else forward()
	if d.dot(want) < 0.0:
		d = -d
	if map.is_wrong_way(ne.edge, d):
		d = -d
	var off := CityMap.road_w(map.edges[ne.edge]) * (0.0 if map.edges[ne.edge].oneway != 0 else 0.22) as float
	place(ne.point + d.cross(Vector3.UP) * off, d)
	steer = 0.0

func kmh() -> float:
	return speed * 3.6

func _physics_process(delta: float) -> void:
	if map == null:
		return
	var thr := 0.0
	var brk := 0.0
	var st := 0.0
	if input_enabled:
		thr = Inputs.drive("throttle")
		brk = Inputs.drive("brake")
		st = Inputs.drive("steer_right") - Inputs.drive("steer_left")
		if Inputs.typing and speed > 1.5:
			# đang gõ chữ: xe tự chạy chậm, giữ làn
			thr = 0.5 if speed < 4.5 else 0.0
			brk = 0.25 if speed > 6.0 else 0.0
	if autopilot_speed >= 0.0:
		thr = 0.6 if speed < autopilot_speed else 0.0
		brk = 0.5 if speed > autopilot_speed + 1.0 else 0.0
	if frozen > 0.0:
		frozen -= delta
		thr = 0.0
		brk = 1.0
	# hỗ trợ lái: bám vạch dẫn nếu người chơi không tự đánh lái
	var using_assist := (assist or forced_assist) and assist_target.is_valid()
	if using_assist and abs(st) < 0.15:
		var tgt: Vector3 = assist_target.call(position, 7.0 + speed * 0.9)
		if tgt != Vector3.INF:
			var to := tgt - position
			to.y = 0
			var want := atan2(to.x, to.z)
			var diff := wrapf(want - yaw, -PI, PI)
			st = clamp(-diff * 2.2, -1.0, 1.0)
	# đánh lái: dương = phải
	# chạm phím thì nhích nhẹ, giữ phím thì tay lái vào càng lúc càng nhanh; trả lái luôn nhanh hơn vào lái
	_steer_t = _steer_t + delta if absf(st) > 0.15 and st * steer >= 0.0 else 0.0
	var rate := minf(1.8 + 20.0 * _steer_t, 9.0) * lerpf(1.1, 0.85, clampf(speed / MAX_SPEED, 0.0, 1.0)) if abs(st) > abs(steer) and st * steer >= 0.0 else 12.0
	if using_assist and abs(st) > 0.0:
		rate = 4.0
	steer = move_toward(steer, st, delta * rate)
	if wobble > 0.0:
		steer += sin(Time.get_ticks_msec() * 0.0021) * wobble * 0.12
	# tốc độ
	var accel := 0.0
	if thr > 0.0:
		accel += ACCEL * thr * (1.0 - clamp(speed / MAX_SPEED, 0.0, 1.0) * 0.85)
	if brk > 0.0:
		accel -= BRAKE * brk
	elif near_stop and thr == 0.0 and speed > 0.0:
		accel -= 3.2      # tới gần khách, nhả ga là xe tự dừng êm
	accel -= DRAG * speed * 0.12 + (0.4 if thr == 0.0 and speed > 0.0 else 0.0)
	if speed > MAX_SPEED * top_mult:
		accel = min(accel, -2.0)
	# lùi: dừng hẳn rồi bấm lại (hoặc giữ thêm một nhịp) phím phanh. Đang phanh để đón khách thì không tự lùi.
	var can_rev: bool = input_enabled and autopilot_speed < 0.0 and frozen <= 0.0 and not Inputs.typing
	_still_t = _still_t + delta if absf(speed) < 0.2 else 0.0
	if not can_rev or thr > 0.0 or brk <= 0.0:
		reversing = false
	elif not reversing and _still_t > 0.0 and (not _brk_was or (_still_t > 0.7 and not near_stop)):
		reversing = true
	_brk_was = brk > 0.0
	if reversing:
		speed = move_toward(speed, -REV_SPEED * brk, 2.6 * delta)
	elif speed < 0.0:
		speed = minf(0.0, speed + (6.0 + ACCEL * thr) * delta)
	else:
		speed = clamp(speed + accel * delta, 0.0, MAX_SPEED)
	if thr == 0.0 and brk == 0.0 and abs(speed) < 0.15:
		speed = 0.0
	# rẽ
	var turn_rate: float = lerp(1.75, 0.56, pow(clamp(speed / MAX_SPEED, 0.0, 1.0), 0.8))
	# gần như đứng yên mà vẫn giữ ga: chống chân xoay xe tại chỗ (thay cho số lùi)
	turn_rate *= -1.0 if speed < -0.05 else 1.0      # lùi thì đuôi xe đi về phía bẻ lái
	# đứng yên bẻ lái: chống chân xoay xe tại chỗ, không cần ga
	var pivot := 0.75 if thr > 0.0 or (absf(speed) < 0.6 and brk <= 0.0) else 0.0
	if not input_enabled or frozen > 0.0:
		pivot = 0.0
	turn_rate *= clamp(max(absf(speed) / 1.6 if speed < 0.0 else speed / 2.2, pivot), 0.0, 1.0)
	var yaw_was := yaw
	yaw -= steer * turn_rate * delta
	_unstick(thr, delta)
	_on_walk = on_sidewalk(position)
	# di chuyển
	var nxt := position + forward() * speed * delta
	nxt = _collide_world(nxt, delta)
	_step = nxt - position
	_yaw_step = wrapf(yaw - yaw_was, -PI, PI)
	position = nxt
	# đo phanh gấp
	last_decel = (_prev_speed - speed) / max(delta, 0.0001)
	_prev_speed = speed
	_hard_cd -= delta
	if last_decel > 6.0 and speed > 2.0 and _hard_cd <= 0.0:
		_hard_cd = 1.2
		hard_brake.emit()
	# ổ gà
	_bump_cd -= delta
	if _bump_cd <= 0.0 and speed > 2.5:
		for b in _bumps_at(position):
			if abs(b[0].x - position.x) < 0.75 and abs(b[0].z - position.z) < 0.75:
				_bump_cd = 0.8
				if b[1] < 1.0:
					Sfx.play("bump", -14.0, 1.5)      # nắp cống kêu cạch, khách không để ý
					_jolt = 0.5
				else:
					_jolt = 1.0
					bumped.emit(clamp(speed / 10.0, 0.3, 1.2))
				break
	_jolt = move_toward(_jolt, 0.0, delta * 3.0)
	_mesh.position.y = absf(sin(_jolt * 9.0)) * _jolt * 0.09
	_crash_cd -= delta
	if Input.is_action_just_pressed("horn") and input_enabled:
		Sfx.play("horn")
		honked.emit()
	var ne := map.nearest_edge(position)
	current_edge = ne.edge

var _jolt := 0.0
var _on_walk := false
var _steer_t := 0.0          # đã giữ phím lái về một phía bao lâu

func _bumps_at(p: Vector3) -> Array:
	if _bumps.is_empty() and not potholes.is_empty():
		for l in [[potholes, 1.0], [covers, 0.4]]:
			for q in l[0]:
				# ghi vào cả các ô lân cận để chỉ phải tra một ô
				for dx in [-1.0, 1.0]:
					for dz in [-1.0, 1.0]:
						var k := Vector2i(floori((q.x + dx) / 8.0), floori((q.z + dz) / 8.0))
						if not _bumps.has(k): _bumps[k] = []
						if not _bumps[k].any(func(o): return o[0] == q): _bumps[k].append([q, l[1]])
	return _bumps.get(Vector2i(floori(p.x / 8.0), floori(p.z / 8.0)), [])

func pothole_ahead(dist: float) -> bool:
	var f := forward()
	for i in 4:
		for b in _bumps_at(position + f * dist * (i + 1) / 4.0):
			var d: Vector3 = b[0] - position
			if b[1] >= 1.0 and d.dot(f) > 0.0 and d.length() < dist and absf(d.dot(f.cross(Vector3.UP))) < 1.6:
				return true
	return false

var _ghost := 0.0            # đang gỡ kẹt: lách qua người, xe chắn lối
var _pass_people := 0.0      # bị người đứng chắn giữa đường: lách qua
var _touch_t := 0.0
var _stuck_t := 0.0
var _stuck_from := Vector3.ZERO
var _wall_cd := 0.0

func on_sidewalk(p: Vector3) -> bool:
	## Có đang ở trên bậc vỉa hè không (mặt đường của mọi nhánh và nút giao đều tính là lòng đường).
	var up := false
	for e in map.edges_near(p):
		var ed: Dictionary = map.edges[e]
		var pr := map.project(p, e)
		if pr.dist <= CityMap.road_w(ed) * 0.5:
			return false
		if ed.kind == CityMap.Kind.ALLEY or ed.kind == CityMap.Kind.BRIDGE or pr.dist > map.half_corridor(e):
			continue
		var end_d: float = minf(pr.t, 1.0 - pr.t) * ed.len
		if end_d > map.half_corridor(e):
			up = true
	return up

func _unstick(thr: float, delta: float) -> void:
	## Giữ ga mà nhích không nổi trên vỉa hè: tự quay đầu xe ra đường và lách qua vật cản.
	_ghost = maxf(0.0, _ghost - delta)
	_pass_people = maxf(0.0, _pass_people - delta)
	_touch_t = maxf(0.0, _touch_t - delta)
	var walk := on_sidewalk(position)
	if thr <= 0.0 or frozen > 0.0 or not (walk or _touch_t > 0.0):
		_stuck_t = 0.0
		_stuck_from = position
	else:
		_stuck_t += delta
		if position.distance_to(_stuck_from) > 0.7:
			_stuck_t = 0.0
			_stuck_from = position
		elif _stuck_t > 0.9:
			_stuck_t = 0.0
			if walk:
				_ghost = 2.0
				stuck.emit()
			else:
				_pass_people = 2.0
	if _ghost > 0.0 and thr > 0.0:
		var ne := map.nearest_edge(position)
		if ne.edge >= 0 and on_sidewalk(position):
			var d := map.edge_dir(ne.edge)
			if d.dot(forward()) < 0.0:
				d = -d
			var to: Vector3 = ne.point - position
			to.y = 0.0
			_turn_to(d + to.normalized() * 0.8, 2.6 * delta)

func _turn_to(dir: Vector3, step: float) -> void:
	yaw = rotate_toward(yaw, atan2(dir.x, dir.z), step)

func _wall(nxt: Vector3, delta: float) -> Vector3:
	## Chạm tường nhà: trượt dọc theo tường, đầu xe tự quay song song, không bị dính.
	_wall_cd -= delta
	if map.is_drivable(nxt, RADIUS):
		return nxt
	var ne := map.nearest_edge(nxt)
	if ne.edge < 0:
		speed = 0.0
		return position
	var lim := map.half_corridor(ne.edge) - RADIUS - 0.02
	var off: Vector3 = nxt - ne.point
	off.y = 0
	if off.length() <= lim:
		return nxt
	var n := off.normalized()
	var into := forward().dot(n)
	nxt = ne.point + n * lim
	if speed < 0.0 and into < 0.0:
		speed *= maxf(0.0, 1.0 + into)      # lùi chạm tường
	elif into > 0.0:
		if into > 0.25 and speed > 3.0 and _crash_cd <= 0.0:
			_crash_cd = 1.0
			crashed.emit(speed * into / MAX_SPEED)
			Sfx.play("crash")
		if _wall_cd <= 0.0:
			speed *= 1.0 - into * 0.85      # cú chạm đầu mất đà, sau đó chỉ còn cọ sát
		speed *= maxf(0.0, 1.0 - into * 2.5 * delta)
		var along := forward() - n * into
		if along.length() < 0.15:
			along = map.edge_dir(ne.edge) * (1.0 if map.edge_dir(ne.edge).dot(forward()) >= 0.0 else -1.0)
			along -= n * along.dot(n)
		if along.length() > 0.01:
			_turn_to(along.normalized() - n * 0.12, 2.4 * delta)
	_wall_cd = 0.4
	return nxt

func _rub(from: Vector3, to: Vector3, keep: float) -> void:
	## Chỉ mất tốc độ khi đang đâm vào, còn đang lách ra thì không bị giữ lại.
	var n := from - to
	n.y = 0.0
	var into: float = clampf(forward().dot(n.normalized()), 0.0, 1.0) if n.length() > 0.0001 else 0.0
	speed *= lerpf(1.0, keep, into)

func _collide_world(nxt: Vector3, delta: float) -> Vector3:
	nxt = _wall(nxt, delta)
	if _ghost > 0.0:
		return nxt
	var hit_at := speed
	# va chạm xe khác
	if traffic and traffic.has_method("push_player"):
		var res: Dictionary = traffic.push_player(nxt, forward(), speed)
		if res.hit:
			_rub(nxt, res.pos, 0.3)
			nxt = res.pos
			if _crash_cd <= 0.0 and hit_at > 2.0:
				_crash_cd = 1.0
				crashed.emit(clamp(hit_at / MAX_SPEED, 0.2, 1.0))
				Sfx.play("crash")
				hit_vehicle.emit(res.v, res.rel)
	if street and _pass_people <= 0.0:
		var pr: Dictionary = street.push(nxt, forward(), speed)
		if pr.hit:
			_touch_t = 0.5
			_rub(nxt, pr.pos, 0.2)
			nxt = pr.pos
			if _crash_cd <= 0.0 and hit_at > 2.0:
				_crash_cd = 1.0
				crashed.emit(clamp(hit_at / MAX_SPEED, 0.2, 1.0))
				Sfx.play("crash", -10.0)
				hit_person.emit(pr.ent, hit_at)
	return _wall(nxt, 0.0)      # bị đẩy lùi cũng không được lọt vào trong nhà
