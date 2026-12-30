extends Node
## Chụp khu bản đồ thật ở vài chỗ ai cũng nhận ra: -- --map-show=<thư mục>
## Thêm --only=<tên> để chụp một chỗ.
var m: Node
var out := ""

# tên ảnh, phố, đứng gần điểm nào (mét trong game), giờ, nhìn ngược chiều vẽ của phố
const SPOTS := [
	["ngo_trungyen", "Ngõ Trung Yên", Vector2(-75, -347), 15.0], ["ngo_huyen", "Ngõ Huyện", Vector2(-469, 97), 15.0], ["pho_thanhha", "Phố Thanh Hà", Vector2(-198, -818), 15.0], ["hong_ha", "Đường Hồng Hà", Vector2(464, 50), 15.0],
	["dinh_tien_hoang", "Phố Đinh Tiên Hoàng", Vector2(105, 60), 9.0, false],
	["le_thai_to", "Phố Lê Thái Tổ", Vector2(-160, 150), 16.0, false],
	["hang_dao", "Phố Hàng Đào", Vector2(-170, -200), 9.5, false],
	# phố dán ảnh thật
	["anh_dao", "Phố Hàng Đào", Vector2(-170, -200), 9.5], ["anh_ngang", "Phố Hàng Ngang", Vector2(-170, -400), 9.5], ["anh_duong", "Phố Hàng Đường", Vector2(-170, -550), 9.5],
	["anh_gai", "Phố Hàng Gai", Vector2(-300, -150), 9.5], ["anh_bac", "Phố Hàng Bạc", Vector2(-50, -300), 15.0], ["anh_ma", "Phố Hàng Mã", Vector2(-480, -700), 9.5],
	["dem_ngang", "Phố Hàng Ngang", Vector2(-170, -400), 19.5], ["dem_ma", "Phố Hàng Mã", Vector2(-480, -700), 19.5],
	["hang_ma", "Phố Hàng Mã", Vector2(-480, -700), 18.5, false],
	["trang_tien", "Phố Tràng Tiền", Vector2(250, 560), 9.0, false],
	["nha_chung", "Phố Nhà Chung", Vector2(-330, 190), 10.0, false],
	["hang_chieu", "Phố Hàng Chiếu", Vector2(-130, -760), 9.5, false],
	["trang_thi", "Phố Tràng Thi", Vector2(-420, 460), 15.0, false],
]
# tên ảnh, mốc, máy ảnh đứng lệch mốc bao nhiêu, nhìn cao bao nhiêu; mốc có mặt chính thì -z là phía trước mặt
const VIEWS := [
	["moc_thaprua", "thaprua", Vector3(26, 5, 16), 4.0], ["moc_thehuc", "thehuc", Vector3(30, 5, 34), 1.0],
	["moc_ngocson", "ngocson", Vector3(24, 6, -44), 3.0], ["moc_thapbut", "thapbut", Vector3(26, 3, 22), 9.0],
	["moc_nhahat", "nhahat", Vector3(4, 7, -74), 9.0], ["moc_nhatho", "nhatho", Vector3(16, 4, -78), 13.0],
	["moc_buudien", "buudien", Vector3(-20, 9, -80), 12.0], ["moc_trangtien", "trangtien", Vector3(24, 7, -85), 9.0],
	["moc_dongxuan", "dongxuan", Vector3(16, 6, -70), 6.0], ["moc_oquanchuong", "oquanchuong", Vector3(-26, 4, 6), 4.0],
	["moc_lythaito", "lythaito", Vector3(-24, 3, 6), 5.0], ["tren_cao_ho", "thaprua", Vector3(40, 130, 260), 0.0],
]

# dãy nhà dựng theo ảnh: tên ảnh, đứng ở mét nào trên phố, lệch tim đường, nhìn về đâu (mét, bên), cao bao nhiêu
const FRONTS := [
	["theo_anh_tay1", 95.0, 3.0, 95.0, -1.0, 4.2], ["theo_anh_tay2", 113.0, 3.0, 113.0, -1.0, 4.2], ["theo_anh_tay3", 80.0, 3.0, 80.0, -1.0, 4.2],
	["theo_anh_dong1", 86.0, -3.0, 86.0, 1.0, 4.2], ["theo_anh_dong2", 102.0, -3.0, 102.0, 1.0, 4.2], ["theo_anh_dong3", 114.0, -3.0, 113.0, 1.0, 4.2],
	["dan_anh_tay", 45.0, 3.0, 45.0, -1.0, 4.2], ["dan_anh_dong", 45.0, -3.0, 45.0, 1.0, 4.2], ["dan_anh_doc", 16.0, 1.5, 70.0, 0.0, 3.6],
	["theo_anh_doc", 66.0, 1.5, 125.0, 0.0, 3.6], ["theo_anh_nguoc", 122.0, -1.5, 70.0, 0.0, 3.6],
]

func _shoot(title: String) -> void:
	await get_tree().create_timer(0.8).timeout
	if title.begins_with("theo_anh") or title.begins_with("dan_anh"):
		m.hud.visible = false
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [out, title], 0.92)
	print("[ảnh] %s · %d lệnh vẽ · %d nghìn tam giác" % [title, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])

func _clock(h: float) -> void:
	Game.s.phase = "sang" if h < 11.5 else ("chieu" if h < 17.5 else "toi")
	Game.s.clock = h * 60.0

func run() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	m.bike.input_enabled = false
	m.bike.autopilot_speed = 0.0
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.split("=")[1]
	for q in SPOTS:
		if only != "" and only != q[0]: continue
		var best := -1
		var bd := INF
		for e in m.map.edges.size():
			var ed: Dictionary = m.map.edges[e]
			var mid: Vector3 = (m.map.nodes[ed.a] + m.map.nodes[ed.b]) * 0.5
			var d := Vector2(mid.x, mid.z).distance_to(q[2])
			if ed.name == q[1] and ed.len > 25.0 and d < bd:
				bd = d
				best = e
		if best < 0:
			print("[bỏ] ", q[0], ": không có ", q[1]); continue
		var ed: Dictionary = m.map.edges[best]
		var dir: Vector3 = m.map.edge_dir(best)
		_clock(q[3])
		m.bike.place(m.map.nodes[ed.a].lerp(m.map.nodes[ed.b], 0.25) - dir.cross(Vector3.UP) * -1.8, dir)
		m.city.build_all_near(m.bike.position)
		m.cam.snap()
		await _shoot(q[0])
	m.hud.visible = false
	m.cam.set_process(false)
	m.cam.set_physics_process(false)
	_clock(9.0)
	for v in FRONTS:
		if only != "" and only != v[0] and only != "theo_anh": continue
		var ax := Facades.axis()
		var e := Facades.at(ax, 1.0, v[1], v[2])
		var to := Facades.at(ax, v[4], v[3], 7.2)
		var p := Vector3(e.x, 0, e.y)
		m.bike.place(m.map.nearest_edge(Vector3(ax.o.x, 0, ax.o.y)).point, Vector3(ax.u.x, 0, ax.u.y))
		m.city.build_all_near(p)
		m.hud.visible = false
		m.cam.fov = 95.0 if v[4] != 0.0 else 75.0
		m.cam.global_position = p + Vector3.UP * 2.2
		m.cam.look_at(Vector3(to.x, v[5], to.y))
		await _shoot(v[0])
	m.cam.fov = 70.0
	for v in VIEWS:
		if only != "" and only != v[0] and only != "moc": continue
		var c := Vector3.ZERO
		var ring: Array = CityMap.real.marks[v[1]].ring
		for p in ring:
			c += Vector3(p[0], 0, p[1]) / ring.size()
		var eye: Vector3 = c + v[2]
		if RealMarks.frames.has(v[1]):
			var xf: Transform3D = RealMarks.frames[v[1]]
			c = xf.origin
			eye = xf * v[2]
		var ne: Dictionary = m.map.nearest_edge(eye)      # xe phải đứng gần thì phố quanh đó mới được giữ lại
		m.bike.place(ne.point, m.map.edge_dir(ne.edge))
		m.city.build_all_near(ne.point)
		m.hud.visible = false
		m.cam.global_position = eye
		m.cam.look_at(c + Vector3(0, v[3], 0))
		await _shoot(v[0])
	get_tree().quit()
