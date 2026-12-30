extends Node
## Soát khu bản đồ thật rồi cho xe tự chạy theo GPS qua vài mốc:
## godot --headless --fixed-fps 60 -- --map-test
## Thêm --leg=0..4 để chỉ chạy một chặng (chạy song song cho nhanh).
var m: Node
var bad := 0

func fail(t: String) -> void:
	bad += 1
	print("[LỖI] ", t)

func run() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var map: CityMap = m.map
	if CityMap.real.is_empty():
		fail("đang bật --old-map")
	# đường không nằm trên nước, làn nào cũng chạy được
	for e in map.edges.size():
		var ed: Dictionary = map.edges[e]
		for t in [0.1, 0.3, 0.5, 0.7, 0.9]:
			var p: Vector3 = map.nodes[ed.a].lerp(map.nodes[ed.b], t)
			if ed.kind != CityMap.Kind.BRIDGE and CityMap.is_water(Vector2(p.x, p.z), 0.0):
				fail("%s nằm trên nước ở %s" % [ed.name, p])
			if not map.is_drivable(p, 0.5):
				fail("%s không chạy được ở %s" % [ed.name, p])
	# mốc nào cũng tới được mốc nào, cả khi tôn trọng đường một chiều
	var ids := CityMap.LANDMARKS.keys()
	var longest := 0.0
	for a in ids:
		var ca := map.curb_of(a)
		if ca.edge < 0:
			fail("không có chỗ tấp xe ở " + a)
			continue
		for b in ids:
			var cb := map.curb_of(b)
			if cb.edge < 0: continue
			var na := map.nearest_node(ca.road)
			var nb := map.nearest_node(cb.road)
			var path := map.find_path(na, nb, {})
			if path.is_empty():
				fail("không có đường %s -> %s" % [a, b])
			var l := 0.0
			for i in path.size() - 1:
				l += map.nodes[path[i]].distance_to(map.nodes[path[i + 1]])
			longest = maxf(longest, l)
	print("soát %d đoạn, %d mốc, tuyến dài nhất %.0f m, %d lỗi" % [map.edges.size(), ids.size(), longest, bad])
	# xe tự chạy
	var b: Bike = m.bike
	b.assist = true
	b.bot = true
	b.input_enabled = false
	b.autopilot_speed = 10.0
	var stops := ["hoguom", "hangma", "cholongbien", "gahanoi", "caulongbien", "hoguom"]
	var leg := -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--leg="): leg = int(a.split("=")[1])
	m._place_at(stops[maxi(leg, 0)])
	for id in stops.slice(1) if leg < 0 else [stops[leg + 1]]:
		var to: Vector3 = map.curb_of(id).road
		m.gps.set_destination(to, id)
		var t := 0.0
		var gone := 0.0
		var wet := 0
		var last := b.position
		var limit := 120.0 + b.position.distance_to(to) * 0.6      # bản đồ đúng tỷ lệ thì chặng dài, phố đông
		var mark := b.position
		var still := 0.0
		while b.position.distance_to(to) > 22.0 and t < limit:
			await get_tree().process_frame
			t += 1.0 / 60.0
			gone += b.position.distance_to(last)
			last = b.position
			still += 1.0 / 60.0
			if b.position.distance_to(mark) > 6.0:
				mark = b.position
				still = 0.0
			elif still > 75.0:      # lâu hơn mọi lần chờ đèn đỏ
				fail("đứng yên quá 75 giây ở %s, %s" % [map.edges[b.current_edge].name if b.current_edge >= 0 else "?", b.position])
				break
			if m.screens.is_open(): m.screens.close()
			if get_tree().paused: get_tree().paused = false
			if not map.is_drivable(b.position, 0.0): wet += 1
		print("tới %s: %.0f giây, %.0f m%s" % [id, t, gone, "" if t < limit else ", KHÔNG TỚI"])
		if t >= limit: fail("xe tự chạy không tới được %s, còn %.0f m, kẹt ở %s" % [id, b.position.distance_to(to), map.edges[b.current_edge].name if b.current_edge >= 0 else "?"])
		if wet > 0: fail("%d hình xe ở ngoài đường" % wet)
	print("XONG: %d lỗi" % bad)
	get_tree().quit(1 if bad > 0 else 0)
