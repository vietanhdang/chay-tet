class_name Landmarks
extends RefCounted
## Công trình mốc dựng cách điệu: bến xe, ga, chợ, chợ hoa, bệnh viện (tên chung),
## tòa văn phòng tên tự đặt, khu công nghiệp, nhà trọ.

static func _frame(cb: CityBuilder, id: String) -> Transform3D:
	## Khung cục bộ: gốc ở tâm khuôn viên, -z cục bộ nhìn ra con đường gần nhất.
	if cb.lots.has(id):
		var lot: Dictionary = cb.lots[id]
		var k: float = lot.scale
		return Transform3D(Basis(Vector3.UP.cross(lot.out) * k, Vector3.UP * k, lot.out * k), lot.center)
	var c := cb._landmark_lot_center(id)
	var ne := cb.map.nearest_edge(c, false)
	var to_road := Vector3.FORWARD
	if ne.edge >= 0:
		to_road = (ne.point - c)
		to_road.y = 0
		to_road = to_road.normalized()
	var out := -to_road
	var xaxis := Vector3.UP.cross(out)
	return Transform3D(Basis(xaxis, Vector3.UP, out), Vector3(c.x, 0, c.z))

static func build(cb: CityBuilder, kit: MeshKit, signs: MeshKit, id: String, rng: RandomNumberGenerator) -> void:
	var lm: Dictionary = CityMap.LANDMARKS[id]
	var xf := _frame(cb, id)
	match lm.kind:
		"busstation":
			_bus_station(kit, signs, xf, lm.name, rng)
		"station":
			_rail_station(kit, signs, xf, rng)
		"market":
			_market(kit, signs, xf, rng)
		"flowers":
			_flower_market(kit, signs, xf, rng)
		"hospital":
			_hospital(kit, signs, xf, rng)
		"offices":
			_offices(kit, xf, rng)
		"tower":
			_named_tower(kit, signs, xf, lm.name, rng)
		"factory":
			_factory_zone(kit, signs, xf, rng)
		"home", "dorm":
			_home_marker(kit, signs, cb, id, rng)

static func _bus_station(kit: MeshKit, signs: MeshKit, xf: Transform3D, name: String, rng: RandomNumberGenerator) -> void:
	kit.box(xf * Transform3D(Basis(), Vector3(0, 0.05, 0)), Vector3(88, 0.1, 68), Color("#a7a399"))
	# nhà chờ bán vé
	kit.box(xf * Transform3D(Basis(), Vector3(0, 4.0, 24)), Vector3(60, 8.0, 14), Color("#e3dccb"))
	kit.box(xf * Transform3D(Basis(), Vector3(0, 8.3, 22)), Vector3(64, 0.6, 20), Color("#3f6e9a"))
	# cổng
	for s in [-1.0, 1.0]:
		kit.box(xf * Transform3D(Basis(), Vector3(9 * s, 3.5, -33)), Vector3(1.2, 7.0, 1.2), Color("#d1c8b6"))
	kit.box(xf * Transform3D(Basis(), Vector3(0, 7.4, -33)), Vector3(20, 1.4, 1.0), Color("#c8102e"))
	var label := "BẾN XE GIÁP BÁT" if name.contains("Giáp Bát") else "ĐẶT VÉ XE TẾT"
	Houses.big_sign(signs, kit, xf * Transform3D(Basis(), Vector3(0, 0, -33)), label, 7.4, 16.0, -0.6)
	# xe khách đậu thành hàng
	for k in 7:
		var p: Vector3 = xf * Vector3(-30 + k * 9.5, 0, 0)
		Props.bus(kit, p, atan2(xf.basis.z.x, xf.basis.z.z) + rng.randf_range(-0.05, 0.05), rng)
	# dòng người về quê với túi đồ
	for k in 30:
		var p: Vector3 = xf * Vector3(rng.randf_range(-35, 35), 0.1, rng.randf_range(10, 16))
		Props.person(kit, p, rng.randf() * TAU, rng)
		if rng.randf() < 0.5:
			kit.boxp(p + Vector3(0.35, 0.3, 0), Vector3(0.5, 0.6, 0.3), Color("#7b3f2a").lerp(Color("#2b5f8a"), rng.randf()))

static func _rail_station(kit: MeshKit, signs: MeshKit, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	var wall := Color("#e8d9b0")
	kit.box(xf * Transform3D(Basis(), Vector3(0, 6.0, 0)), Vector3(96, 12, 26), wall)
	kit.box(xf * Transform3D(Basis(), Vector3(0, 9.0, -2)), Vector3(28, 18, 22), wall.lightened(0.05))
	for k in 14:
		var x := -44.0 + k * 6.8
		if abs(x) < 14.0:
			continue
		Houses._face(kit, xf, Vector2(x, 4.0), Vector2(3.0, 3.6), -13.03, Color("#4a5a66"))
		Houses._face(kit, xf, Vector2(x, 9.0), Vector2(3.0, 2.6), -13.03, Color("#ffd49a"), 0.6)
	# mặt đồng hồ
	Houses._face(kit, xf, Vector2(0, 14.5), Vector2(4.0, 4.0), -13.05, Color("#f7f3e6"), 0.8)
	Houses.big_sign(signs, kit, xf * Transform3D(Basis(), Vector3(0, 0, -13)), "GA HÀ NỘI", 10.5, 14.0, -0.2)
	for k in 18:
		Props.person(kit, xf * Vector3(rng.randf_range(-40, 40), 0.1, rng.randf_range(-17, -14)), rng.randf() * TAU, rng)

static func _market(kit: MeshKit, signs: MeshKit, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	kit.box(xf * Transform3D(Basis(), Vector3(0, 0.06, 0)), Vector3(70, 0.12, 50), Color("#8f8a7e"))
	for r in 3:
		var z := -14.0 + r * 14.0
		for c in 2:
			var x := -18.0 + c * 36.0
			kit.box(xf * Transform3D(Basis(), Vector3(x, 4.2, z)), Vector3(30, 0.3, 10), Color("#6e8193"))
			for s in [-1.0, 1.0]:
				kit.box(xf * Transform3D(Basis(), Vector3(x + 14 * s, 2.1, z)), Vector3(0.3, 4.2, 0.3), Color("#555555"))
			# đống rau củ, sọt
			for k in 9:
				var p: Vector3 = xf * Vector3(x + rng.randf_range(-13, 13), 0.4, z + rng.randf_range(-4, 4))
				var veg: Color = [Color("#5f9e3a"), Color("#e9a23b"), Color("#c0392b"), Color("#a3c45a"), Color("#f2e08a")][rng.randi() % 5]
				kit.boxp(p, Vector3(1.1, 0.6, 0.8), Color("#a07a48"))
				kit.blob(p + Vector3.UP * 0.55, 0.45, veg)
			for k in 4:
				Props.person(kit, xf * Vector3(x + rng.randf_range(-12, 12), 0.12, z + rng.randf_range(-5, 5)), rng.randf() * TAU, rng, false, "non" if rng.randf() < 0.5 else "")
	Houses.big_sign(signs, kit, xf * Transform3D(Basis(), Vector3(0, 0, -25)), "CHỢ LONG BIÊN", 5.0, 12.0, -0.4)
	for s in [-1.0, 1.0]:
		kit.box(xf * Transform3D(Basis(), Vector3(7 * s, 2.7, -25)), Vector3(0.5, 5.4, 0.5), Color("#666666"))
	kit.box(xf * Transform3D(Basis(), Vector3(0, 5.8, -25)), Vector3(14.6, 0.4, 0.5), Color("#666666"))

static func _flower_market(kit: MeshKit, signs: MeshKit, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	kit.box(xf * Transform3D(Basis(), Vector3(0, 0.05, 0)), Vector3(60, 0.1, 40), Color("#a29a86"))
	for k in 60:
		var p: Vector3 = xf * Vector3(rng.randf_range(-27, 27), 0.1, rng.randf_range(-17, 17))
		Props.tet_plant(kit, p, rng)
	for k in 6:
		var x := -25.0 + k * 10.0
		kit.box(xf * Transform3D(Basis(), Vector3(x, 2.6, -18)), Vector3(8.0, 0.15, 4.0), Color("#d1202a"))
		for s in [-1.0, 1.0]:
			kit.box(xf * Transform3D(Basis(), Vector3(x + 3.8 * s, 1.3, -18)), Vector3(0.12, 2.6, 0.12), Color("#5a5a5a"))
	for k in 20:
		Props.person(kit, xf * Vector3(rng.randf_range(-25, 25), 0.1, rng.randf_range(-16, 16)), rng.randf() * TAU, rng)
	Houses.big_sign(signs, kit, xf * Transform3D(Basis(), Vector3(0, 0, -20)), "CHỢ HOA XUÂN", 4.2, 10.0, -0.3)

static func _hospital(kit: MeshKit, signs: MeshKit, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	var white := Color("#eef0ee")
	kit.box(xf * Transform3D(Basis(), Vector3(0, 11, 8)), Vector3(60, 22, 18), white)
	kit.box(xf * Transform3D(Basis(), Vector3(-22, 7, -4)), Vector3(16, 14, 16), white.darkened(0.03))
	for f in 6:
		for k in 10:
			var lit := rng.randf() < 0.6
			Houses._face(kit, xf, Vector2(-26 + k * 5.8, 2.5 + f * 3.4), Vector2(3.2, 1.6), -1.03, Color("#ffeec8") if lit else Color("#61798a"), 0.7 if lit else 0.0)
	# chữ thập xanh (không dùng biểu tượng chữ thập đỏ)
	var cxf := xf * Transform3D(Basis(), Vector3(18, 18, -1.2))
	kit.box(cxf, Vector3(3.0, 0.9, 0.3), Color("#1aa260"), 1.0)
	kit.box(cxf, Vector3(0.9, 3.0, 0.3), Color("#1aa260"), 1.0)
	Houses.big_sign(signs, kit, xf * Transform3D(Basis(), Vector3(0, 0, -1)), "BỆNH VIỆN", 6.0, 12.0, -0.3)
	for k in 14:
		Props.person(kit, xf * Vector3(rng.randf_range(-25, 25), 0.1, rng.randf_range(-12, -3)), rng.randf() * TAU, rng)

static func _offices(kit: MeshKit, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	for k in 2:
		var x := -12.0 + k * 24.0
		var h := rng.randf_range(50, 80)
		kit.box(xf * Transform3D(Basis(), Vector3(x, h * 0.5, 6)), Vector3(18, h, 18), Color("#86a0b4"))
		for f in int(h / 3.6):
			var lit := rng.randf() < 0.65
			Houses._face(kit, xf, Vector2(x, 2 + f * 3.6), Vector2(17, 1.8), -3.03, Color("#ffe1a8") if lit else Color("#4d6577"), 0.7 if lit else 0.0)

static func _named_tower(kit: MeshKit, signs: MeshKit, xf: Transform3D, name: String, rng: RandomNumberGenerator) -> void:
	var h := 62.0
	kit.box(xf * Transform3D(Basis(), Vector3(0, h * 0.5, 4)), Vector3(26, h, 22), Color("#9aaab6"))
	for f in 16:
		var lit := rng.randf() < 0.5
		Houses._face(kit, xf, Vector2(0, 3 + f * 3.7), Vector2(25, 1.9), -7.03, Color("#ffe1a8") if lit else Color("#51697b"), 0.7 if lit else 0.0)
	kit.box(xf * Transform3D(Basis(), Vector3(0, 3.6, -9)), Vector3(14, 0.4, 5), Color("#3b4650"))
	var label := "TÒA NHÀ HOÀNG KIM" if name.contains("Hoàng Kim") else "THÀNH HƯNG GROUP"
	Houses.big_sign(signs, kit, xf * Transform3D(Basis(), Vector3(0, 0, -7)), label, 5.2, 12.0, -0.3)
	# bảo vệ đứng cổng
	Props.person(kit, xf * Vector3(5, 0.1, -10), atan2(-xf.basis.z.x, -xf.basis.z.z), rng)

static func _factory_zone(kit: MeshKit, signs: MeshKit, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	for k in 3:
		var x := -38.0 + k * 38.0
		kit.box(xf * Transform3D(Basis(), Vector3(x, 5, 10)), Vector3(32, 10, 40), Color("#d9d6ce"))
		kit.prism_roof(xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x, 10, 10)), Vector3(40.5, 2.5, 32.5), Color("#4f86b8"))
	Houses.big_sign(signs, kit, xf * Transform3D(Basis(), Vector3(0, 0, -30)), "KHU CÔNG NGHIỆP", 5.5, 13.0, -0.3)
	for s in [-1.0, 1.0]:
		kit.box(xf * Transform3D(Basis(), Vector3(8 * s, 3, -30)), Vector3(1.0, 6, 1.0), Color("#a9a49a"))
	for k in 24:
		Props.person(kit, xf * Vector3(rng.randf_range(-20, 20), 0.1, rng.randf_range(-28, -20)), rng.randf() * TAU, rng)

static func _home_marker(kit: MeshKit, signs: MeshKit, cb: CityBuilder, id: String, rng: RandomNumberGenerator) -> void:
	var p := cb.map.landmark_pos(id)
	var cp := cb.map.curb_point(p)
	if cp.edge < 0:
		return
	var e: int = cp.edge
	var d := cb.map.edge_dir(e)
	var out: Vector3 = d.cross(Vector3.UP) * cp.side
	var xaxis := Vector3.UP.cross(out)
	var front: Vector3 = cp.pos + out * (CityMap.walk_w(cb.map.edges[e]) + 0.4)
	var xf := Transform3D(Basis(xaxis, Vector3.UP, out), front)
	Houses.big_sign(signs, kit, xf, "NHÀ TRỌ", 4.2, 3.2, -0.4)
	# đèn ống trước cửa phòng trọ
	kit.box(xf * Transform3D(Basis(), Vector3(0, 3.2, -0.3)), Vector3(1.2, 0.1, 0.1), Color("#f2f6ff"), 1.0)
