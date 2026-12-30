extends Node
## Đo độ mượt khi xe đang chạy (lúc phố phải dựng thêm liên tục): -- --ride-bench --gfx=2
## Thêm --pho-anh: chạy dọc Hàng Đào, Hàng Ngang, Hàng Đường, Hàng Mã, là các phố dán ảnh.
var m: Node

func _wait_built() -> void:
	## Dựng dần như lúc vào game thật, không dựng dồn một khung hình.
	m.city.update_stream(m.bike.position)
	var from := Time.get_ticks_msec()
	while m.city.busy() or (m.city.photos and not m.city.photos.settled()):
		await get_tree().process_frame
		if Time.get_ticks_msec() - from > 40000: break
	print("ĐO dựng quanh chỗ đứng xong sau %d ms" % (Time.get_ticks_msec() - from))

func _fresh() -> int:
	return m.city.photos.loaded if m.city.photos else 0

func run() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Gfx._auto = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var b: Bike = m.bike
	var on_photo := "--pho-anh" in OS.get_cmdline_user_args()
	b.assist = true
	b.bot = true
	b.input_enabled = false
	b.autopilot_speed = 0.0
	if on_photo:
		var path := _photo_path()
		b.place(path[0], path[1])
		m.gps.set_destination(path[2], "hết Hàng Mã")
	else:
		m._place_at("hoguom")
		m.gps.set_destination(m.map.curb_of("hangma").road, "hangma")
	await _wait_built()
	await get_tree().create_timer(2.0).timeout
	b.autopilot_speed = 14.0 if on_photo else 11.0
	var ms: Array[float] = []
	var last := Time.get_ticks_usec()
	var from := last
	var at := b.position
	var gone := 0.0
	var built: int = m.city.stats.chunks_built
	var fresh := _fresh()
	var load_was := 0.0
	var loads: Array[float] = []
	var streets := {}
	var slow: Array[String] = []
	while last - from < (62_000_000 if on_photo else 35_000_000):
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		ms.append((now - last) / 1000.0)
		if m.city.photos:
			load_was = m.city.photos.load_ms
			loads.append(load_was)
		if now - last > 25000:
			slow.append("giây %.1f: %.0f ms, nạp ảnh %.0f ms, dựng phố %.0f ms" % [(now - from) / 1e6, (now - last) / 1000.0, load_was, m.city.stats.get("last_build_ms", 0.0)])
		last = now
		gone += b.position.distance_to(at)
		at = b.position
		if b.current_edge >= 0:
			streets[m.map.edges[b.current_edge].name] = true
		if m.screens.is_open(): m.screens.close()
		if get_tree().paused: get_tree().paused = false
	ms.sort()
	var n := ms.size()
	var late := ms.filter(func(v): return v > 16.7).size()
	print("ĐO chạy %.0f m qua %s; dựng thêm %d ô phố, nạp %d ảnh nét" % [gone, ", ".join(streets.keys()), m.city.stats.chunks_built - built, _fresh() - fresh])
	print("ĐO %d hình: giữa %.1f ms, 99%% dưới %.1f ms, 99,9%% dưới %.1f ms, chậm nhất %.1f ms, %d hình quá 16,7 ms, %d hình quá 25 ms, %d hình quá 50 ms" % [n,
		ms[n / 2], ms[int(n * 0.99)], ms[int(n * 0.999)], ms[n - 1], late, slow.size(), ms.filter(func(v): return v > 50.0).size()])
	loads.sort()
	var some := loads.filter(func(v): return v > 0.0)
	if not some.is_empty():
		print("ĐO nạp một ảnh: giữa %.1f ms, lâu nhất %.1f ms" % [some[some.size() / 2], some[-1]])
	for s in slow.slice(0, 25):
		print("  chậm ", s)
	get_tree().quit()

func _photo_path() -> Array:
	## Từ đầu nam Hàng Đào, xuôi chiều, tới đầu tây Hàng Mã.
	var first := -1
	var far := Vector3.ZERO
	for e in m.map.edges.size():
		var ed: Dictionary = m.map.edges[e]
		if ed.name == "Phố Hàng Đào" and (first < 0 or m.map.nodes[ed.a].z > m.map.nodes[m.map.edges[first].a].z):
			first = e
		if ed.name == "Phố Hàng Mã":
			for q in [m.map.nodes[ed.a], m.map.nodes[ed.b]]:
				if q.x < far.x: far = q
	var dir: Vector3 = m.map.edge_dir(first)
	return [m.map.nodes[m.map.edges[first].a] + dir * 12.0, dir, far]
