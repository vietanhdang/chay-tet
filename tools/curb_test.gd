extends Node
## Xe leo vỉa hè có xuống lại đường được không: godot --headless --fixed-fps 60 -- --curb-test
## Người chơi giả: chỉ dùng phím ga và trái/phải, nhắm về giữa đường.
var m: Node
func key(k: int, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k; e.keycode = k; e.pressed = on
	Input.parse_input_event(e)
func run() -> void:
	var b: Bike = m.bike
	m.traffic.process_mode = Node.PROCESS_MODE_DISABLED
	b.traffic = null
	for sg in [b.hit_person, b.crashed]:      # không bật bảng va chạm giữa bài thử
		for c in sg.get_connections():
			sg.disconnect(c.callable)
	b.stuck.connect(func(): print("   (tự gỡ kẹt)"))
	var bad := 0
	for kind in [CityMap.Kind.MAIN, CityMap.Kind.STREET, CityMap.Kind.ALLEY]:
		for deg in [0.0, 20.0, 60.0, 90.0, 120.0]:
			for block in [0, 1, 2]:
				if block > 0 and kind == CityMap.Kind.ALLEY:
					continue
				var e := -1
				for i in m.map.edges.size():
					if m.map.edges[i].kind == kind and m.map.edges[i].len > 90.0:
						e = i
						break
				var d: Vector3 = m.map.edge_dir(e)
				var out := d.cross(Vector3.UP)
				var half: float = m.map.half_corridor(e)
				var mid: Vector3 = m.map.nodes[m.map.edges[e].a] + d * 45.0
				b.place(mid + out * (half - 0.5), d.rotated(Vector3.UP, -deg_to_rad(deg)))
				b.steer = 0.0
				b.frozen = 0.0
				b._ghost = 0.0
				b._stuck_t = 0.0
				m.street.ents.clear()
				if block == 1:  # có người đứng ngay phía lòng đường, ép xe vào tường
					m.street.ents.append({"state": "stand", "kind": "nguoi", "pos": mid + out * (half - 1.35) + d * 0.35, "r": 0.35, "dir": d})
				if block == 2:  # tắc đường: hàng xe đứng im sát mép vỉa hè
					for i in 12:
						m.street.ents.append({"state": "stand", "kind": "nguoi", "pos": mid + out * (CityMap.WIDTH[kind] * 0.5 - 0.6) + d * (i - 3) * 1.6, "r": 0.8, "dir": d})
				m.street.process_mode = Node.PROCESS_MODE_DISABLED
				var t := 0.0
				var road: float = CityMap.WIDTH[kind] * 0.5 - 0.3
				var ok := false
				while t < 6.0:
					if m.screens.is_open(): m.screens.close()      # sự kiện dọc đường bật bảng giữa bài thử thì đóng lại
					if get_tree().paused: get_tree().paused = false
					var off: Vector3 = b.position - mid
					if absf(off.dot(out)) < road and b.speed > 1.0:
						ok = true
						break
					var want := (d * 1.0 - out * signf(off.dot(out)) * 0.6).normalized()
					var diff := wrapf(atan2(want.x, want.z) - b.yaw, -PI, PI)
					key(KEY_UP, true)
					key(KEY_LEFT, diff > 0.08)
					key(KEY_RIGHT, diff < -0.08)
					await get_tree().physics_frame
					t += 1.0 / 60.0
				for k in [KEY_UP, KEY_LEFT, KEY_RIGHT]: key(k, false)
				if not ok:
					bad += 1
					print("   tạm dừng %s, bảng %s, đơ %.1f, khóa lái %s, cuốc %s, đang gõ %s" % [get_tree().paused, m.screens.current, b.frozen, not b.input_enabled, m.director.state, Inputs.typing])
				print("%s loại %d, đầu xe chĩa vào tường %d độ%s: %.1f s, tốc độ %.1f" % ["ĐẠT " if ok else "KẸT ", kind, deg, ["", ", có người chắn", ", hàng xe chắn"][block], t, b.speed])
	print("KẾT QUẢ: ", bad, " kẹt")
	get_tree().quit()
