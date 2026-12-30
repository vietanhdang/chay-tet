extends Node
## Thử chuyện ngoài đường: godot --headless --fixed-fps 60 -- --street-test --log
## Người sang đường, đụng người, đụng xe, còi, lấn làn, vỉa hè, tốc độ, cảnh sát, đèn đếm giây.
var m: Node
var bad := 0
var b: Bike
var edge := -1
var dir := Vector3.ZERO
var right := Vector3.ZERO

func check(name: String, ok: bool, more: String = "") -> void:
	if not ok: bad += 1
	print("%s  %s  %s" % ["ĐẠT" if ok else "HỎNG", name, more])

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func throttle(on: bool) -> void:
	if on: Input.action_press("throttle")
	else: Input.action_release("throttle")

func reset(lat: float, speed: float, back: float = 0.0) -> void:
	## Đặt xe lên đường thử, lệch tâm `lat` m sang phải.
	throttle(false)
	m.street.clear()
	m.traffic.vehicles.clear()
	m.streets._crash_cd = 0.0
	m.streets._shout_cd = 0.0
	m.streets._warn_cd = 0.0
	m.streets._lane_t = 0.0
	m.streets._walk_t = 0.0
	m.streets._pending = {}
	b.frozen = 0.0
	b._crash_cd = 0.0
	var c: Vector3 = m.map.nodes[m.map.edges[edge].a] + dir * (m.map.edges[edge].len * 0.5 - back)
	b.place(c + right * lat, dir)
	b.speed = speed

func answer(i: int) -> int:
	## Trả lời hết các bảng đang mở; trả về số bảng đã qua.
	var n := 0
	while m.screens.is_open() and n < 9:
		if m.screens.current == "room":        # đang diễn bên đường: bỏ qua lời, bấm khi có lựa chọn
			var u: RoomUI = m.homelife.ui
			if u and is_instance_valid(u):
				u._skip = true
				var ob: Array = u._opts.find_children("*", "Button", true, false).filter(func(x): return not x.is_queued_for_deletion())
				if not ob.is_empty():
					ob[min(i if n == 0 else 0, ob.size() - 1)].pressed.emit()
					n += 1
				elif not u.busy and not u.spots.is_empty() and u._goal < 0:
					u._goal = min(i, u.spots.size() - 1) if n < 3 else u.spots.size() - 1      # nhãn cuối là đứng dậy
					n += 1
			await get_tree().process_frame
			continue
		for k in 5: await get_tree().process_frame
		var btns: Array = m.screens.find_children("*", "Button", true, false).filter(func(x): return x.is_visible_in_tree() and not x.disabled)
		if btns.is_empty():
			m.screens.finish_telling()
			continue
		btns[min(i if n == 0 else 0, btns.size() - 1)].pressed.emit()
		n += 1
		for k in 3: await get_tree().process_frame
	return n

func no_spawn() -> void:
	m.street._t = 999.0

func run() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	b = m.bike
	seed(7)
	m.street.rng.seed = 7
	m.streets.rng.seed = 7
	# đường hai chiều rộng, dài, xa chốt cảnh sát
	for e in m.map.edges.size():
		var ed: Dictionary = m.map.edges[e]
		if ed.kind == CityMap.Kind.MAIN and ed.oneway == 0 and ed.len > 130.0:
			edge = e
			break
	dir = m.map.edge_dir(edge)
	right = dir.cross(Vector3.UP)
	m.traffic.process_mode = Node.PROCESS_MODE_DISABLED
	m.police.posts.clear()
	var half: float = CityMap.road_w(m.map.edges[edge]) * 0.5

	# 1. dừng nhường người sang đường
	reset(2.0, 0.0); no_spawn()
	var kind0: int = Game.s.reputation
	var e1: Dictionary = m.street.spawn("bacu", "cross", b.position + dir * 7.0 + right * 5.0, b.position + dir * 7.0 - right * 11.0, 1.2)
	await wait(3.0)
	check("nhường người sang đường", e1.thanked and Game.s.reputation == kind0 + 1, "danh tiếng %d -> %d" % [kind0, Game.s.reputation])

	# 2. đụng nhẹ người: không bảng, không ngã
	reset(2.0, 2.6); no_spawn()
	var e2: Dictionary = m.street.spawn("nguoi", "cross", b.position + dir * 1.6, b.position + dir * 1.6 + right * 0.02, 0.0)
	e2.to = e2.pos + right * 9.0
	await wait(1.0)
	check("đụng nhẹ không ai ngã", e2.state != "fallen" and not m.screens.is_open())

	# 3. đụng mạnh: ngã ngồi, hiện bảng, tiền trừ, rồi đứng dậy
	reset(2.0, 10.0); no_spawn()
	var e3: Dictionary = m.street.spawn("nguoi", "cross", b.position + dir * 5.0, b.position + dir * 5.0 + right * 9.0, 0.0)
	await wait(1.0)
	check("đụng mạnh: người ngã ngồi", e3.state == "fallen", "tốc độ còn %.1f" % b.speed)
	await wait(1.6)
	check("đụng mạnh: hiện bảng chuyện", m.screens.is_open())
	var mon: int = Game.s.money
	var n: int = await answer(1)
	check("đi hết bảng va chạm người", n >= 1 and not get_tree().paused and not m.screens.is_open() and not m.stage.is_open(), "%d bảng, tiền %d -> %d" % [n, mon, Game.s.money])
	no_spawn()
	await wait(8.0)
	check("người đứng dậy đi tiếp", e3.state != "fallen", e3.state)

	# 4. chó luôn tránh được
	reset(2.0, 12.0); no_spawn()
	throttle(true)
	var e4: Dictionary = m.street.spawn("cho", "cross", b.position + dir * 14.0 + right * 5.0, b.position + dir * 14.0 - right * 12.0, 3.6)
	await wait(1.5)
	check("chó chạy ngang không bị đụng", e4.state != "fallen" and b.speed > 8.0)

	# 5. còi giục người đang sang đường
	reset(2.0, 0.0); no_spawn()
	var e5: Dictionary = m.street.spawn("sinhvien", "cross", b.position + dir * 9.0 + right * 5.0, b.position + dir * 9.0 - right * 12.0, 1.0)
	await wait(0.3)
	b.honked.emit()
	check("còi: người đi nhanh hơn", e5.hurry > 1.5)
	# 6. còi giục xe đỗ
	reset(2.0, 0.0); no_spawn()
	var e6: Dictionary = m.street.spawn("oto", "park", b.position + dir * 9.0, b.position + dir * 60.0, 4.5)
	await wait(0.2)
	b.honked.emit()
	await wait(3.0)
	check("còi: xe đỗ chắn lối chạy đi", e6.state in ["drive", "gone"], e6.state)

	# 7. xe trước dạt ra khi bấm còi
	reset(2.0, 0.0); no_spawn()
	m.traffic.process_mode = Node.PROCESS_MODE_INHERIT
	var v: Dictionary = {}
	for tries in 60:
		await get_tree().process_frame
		for x in m.traffic.vehicles:
			if m.traffic.tag_of(x) == "bike" and x.habit == "" and m.map.edges[x.e].kind != CityMap.Kind.ALLEY and x.s > 40.0 and x.s < m.map.edges[x.e].len - 50.0:
				v = x
				break
		if not v.is_empty(): break
	if v.is_empty():
		check("có xe để thử", false)
	else:
		m.traffic.vehicles.assign([v])
		b.place(v.pos - v.dir * 6.0, v.dir)
		b.speed = v.speed
		var r: String = m.traffic.honk(b.position, b.forward())
		var shifted: float = v.shift_to
		check("còi: xe trước dạt ra", r == "ok" and absf(shifted) > 1.0, "dạt %.1f m" % shifted)
		# 8. đâm mạnh vào xe: đổ xe, hỏng xe, bảng chuyện
		m.streets._crash_cd = 0.0
		m.streets._shout_cd = 0.0
		b._crash_cd = 0.0
		var hp: float = Game.s.bike_hp
		v.speed = 1.0
		b.place(v.pos - v.dir * 4.0, v.dir)
		b.speed = 13.0
		await wait(2.9)
		check("đâm xe: hỏng xe, hiện bảng", m.screens.is_open() and Game.s.bike_hp < hp, "độ bền %.0f -> %.0f, xe kia đứng %.1f s" % [hp, Game.s.bike_hp, v.stun])
		await answer(0)
	m.traffic.process_mode = Node.PROCESS_MODE_DISABLED

	# 9. xe hỏng nặng chạy chậm
	reset(2.0, 0.0, 60.0); no_spawn()
	Game.s.bike_hp = 20.0
	throttle(true)
	await wait(6.0)
	check("xe hỏng chạy chậm", b.kmh() < 36.0, "%.0f km/h" % b.kmh())
	Game.s.bike_hp = 100.0

	# 9b. đứng yên bẻ lái thì xe xoay tại chỗ
	reset(2.0, 0.0, 60.0); no_spawn()
	var y0: float = b.yaw
	var at0: Vector3 = b.position
	Input.action_press("steer_right")
	await wait(1.5)
	Input.action_release("steer_right")
	check("đứng yên xoay được xe", absf(angle_difference(y0, b.yaw)) > 0.6 and b.position.distance_to(at0) < 0.3, "%.2f rad" % absf(angle_difference(y0, b.yaw)))

	# 9c. cắt ngang vạch liền: lần đầu nhắc, lần sau phạt nguội
	Game.s.cam_day = -1
	var cut_ok := []
	for i in 8:
		m.streets._cam_ms = -100000
		m.streets._line_cd = 0.0
		reset(2.0, 6.0, 50.0); no_spawn()
		await wait(0.2)
		mon = Game.s.money
		b.position -= right * 3.0
		b.speed = 6.0
		await wait(0.3)
		cut_ok.append(Game.s.money - mon)
	var main_road: bool = m.map.edges[edge].kind == CityMap.Kind.MAIN
	check("vạch liền: nhắc ba lần, phạt nguội có trần", main_road and cut_ok == [0, 0, 0, -30000, -30000, -30000, 0, 0], str(cut_ok))

	# 9d. tắc đường: hàng xe dồn lại, nhích chậm, bản đồ tô đỏ
	reset(2.0, 0.0, 60.0)
	m.traffic.process_mode = Node.PROCESS_MODE_INHERIT
	m.traffic.start_jam(edge, m.map.edges[edge].a)
	var n0: int = m.traffic.vehicles.filter(func(jv): return jv.e == edge).size()
	await wait(4.0)
	var spd := 0.0
	for jv in m.traffic.vehicles:
		if jv.e == edge and jv.from == m.map.edges[edge].a: spd = maxf(spd, jv.speed)
	check("tắc đường", n0 >= 8 and spd < 3.5 and m.traffic.congestion(edge) == 1.0, "%d xe, nhanh nhất %.1f m/s" % [n0, spd])
	m.traffic.jam = {}
	m.traffic.process_mode = Node.PROCESS_MODE_DISABLED

	# 10. lấn làn, có và không có cảnh sát
	reset(-3.0, 8.0, 50.0); no_spawn()
	await _hold(8.0, 3.2)
	check("lấn làn bị nhắc", m.streets._warn_cd > 0.0 and m.traffic.wrong_lane and not m.screens.is_open())
	m.police.posts.append({"pos": b.position + dir * 40.0, "dir": -dir, "alcohol": false, "mesh": null, "checked": false, "edge": edge})
	m.police._cool = 0.0
	reset(-3.0, 8.0, 50.0); no_spawn()
	mon = Game.s.money
	var fines: int = Game.s.fines
	await _hold(8.0, 3.2)
	check("lấn làn gặp chốt thì bị dừng", m.screens.is_open())
	await answer(0)
	check("nói chuyện xong đi tiếp", not get_tree().paused, "tiền %d -> %d, biên bản %d -> %d" % [mon, Game.s.money, fines, Game.s.fines])
	# đi đúng làn thì không bị gì
	reset(3.0, 8.0, 50.0); no_spawn()
	m.police._cool = 0.0
	await _hold(8.0, 4.0)
	check("đi đúng làn không bị nhắc", m.streets._warn_cd <= 0.0 and not m.screens.is_open())
	# 11. vỉa hè
	reset(half + minf(1.4, CityMap.walk_w(m.map.edges[edge]) - 0.5), 7.0, 50.0); no_spawn()
	m.police._cool = 0.0
	await _hold(7.0, 2.5)
	var on: Dictionary = m.map.nearest_edge(b.position, false)
	check("leo vỉa hè gặp chốt thì bị dừng", m.screens.is_open(), "%s, lòng %.1f, vỉa hè %.1f, xe cách tim %.1f, tốc độ %.1f, trên hè %.1f s, thấy chốt %s" % [m.map.edges[on.edge].name, half * 2.0, CityMap.walk_w(m.map.edges[edge]), on.dist, b.speed, m.streets._walk_t, m.police.near_post()])
	await answer(1)
	# 12. quá tốc độ
	reset(3.0, 15.0, 50.0); no_spawn()
	m.police._cool = 0.0
	await _hold(15.0, 2.0)
	check("quá tốc độ trước chốt bị dừng", m.screens.is_open())
	await answer(2)
	# 13. xác suất được tha
	var free := 0
	for i in 400:
		if m.streets.rng.randf() < ContentStreet.POLICE_TALK[0].p: free += 1
	print("nhận lỗi lần đầu: được nhắc nhở %.0f%%" % (free / 4.0))

	# 14. đèn đếm giây khớp với màu đèn
	var node: int = m.traffic.light_nodes[0] if m.traffic.light_nodes is Array else m.traffic.light_nodes.keys()[0]
	var wrong := 0
	for axis in [Vector3(0, 0, 1), Vector3(1, 0, 0)]:
		m.traffic.time = 0.05
		var last := ""
		var left := 0
		for i in 700:
			m.traffic.time += 0.1
			var st: String = m.traffic.light_state(node, axis)
			if last != "" and st != last and left > 1: wrong += 1
			last = st
			left = m.traffic.light_left(node, axis)
			if left < 1: wrong += 1
	check("số đếm khớp lúc đổi đèn", wrong == 0, "%d lần sai" % wrong)
	print("KẾT QUẢ: %d hỏng" % bad)
	get_tree().quit()

func _hold(speed: float, sec: float) -> void:
	## Giữ nguyên tốc độ, hướng thẳng theo đường.
	var t := 0.0
	while t < sec and not m.screens.is_open():
		b.speed = speed
		b.yaw = atan2(dir.x, dir.z)
		await get_tree().process_frame
		t += get_process_delta_time()
