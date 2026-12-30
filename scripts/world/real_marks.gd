class_name RealMarks
extends RefCounted
## Công trình ai cũng nhận ra quanh Hồ Gươm, dựng riêng từng cái theo số đo công khai và đặt đúng chỗ, đúng hướng
## theo hình nền trên OpenStreetMap. Trục cục bộ: -z là mặt chính, x chạy ngang mặt chính, gốc ở giữa chân công trình.

const STONE := Color("#cdc6b2")
const GREY := Color("#8f8d86")
const CREAM := Color("#efdca6")
const WHITE := Color("#f4efe2")
const HOLE := Color("#37332c")
const TILE := Color("#8a4a35")
## Mặt chính nhìn về đâu (x hướng đông, y hướng nam).
const FACING := {"nhahat": Vector2(-1, 0), "nhatho": Vector2(1, -0.4), "dongxuan": Vector2(-1, 0), "buudien": Vector2(-1, 0),
	"trangtien": Vector2(0, -1), "ngocson": Vector2(0, 1), "hoaphong": Vector2(-1, 0)}

static var frames := {}      # mã -> khung đã đặt, để chụp ảnh soi lại

static func build(cb: CityBuilder) -> void:
	for id in CityMap.real.marks:
		var kit := MeshKit.new()
		kit.leaf = MeshKit.new()
		var ring := PackedVector2Array()
		for p in CityMap.real.marks[id].ring:
			ring.append(Vector2(p[0], p[1]))
		var c := Vector2.ZERO
		for p in ring:
			c += p / ring.size()
		var at := Vector3(c.x, 0, c.y)
		match id:
			"thaprua": _thap_rua(kit, at, ring)
			"ngocson": _ngoc_son(kit, _place(ring, id), at)
			"thehuc": _the_huc(kit, ring)
			"thapbut": _thap_but(kit, at)
			"hoaphong": _hoa_phong(kit, _place(ring, id))
			"nhahat": _nha_hat(kit, _place(ring, id))
			"nhatho": _nha_tho(kit, _place(ring, id))
			"buudien": _buu_dien(kit, ring, _place(ring, id))
			"trangtien": _trang_tien(kit, ring, _place(ring, id))
			"dongxuan": _dong_xuan(kit, ring, _place(ring, id))
			"oquanchuong": _o_quan_chuong(cb, kit, at)
			"lythaito": _ly_thai_to(kit, at)
			"lethaito": _le_thai_to(kit, at)
		var mi := MeshInstance3D.new()
		mi.name = "Moc_" + id
		mi.mesh = kit.to_mesh()
		mi.material_override = cb.mat_city
		cb.add_child(mi)
		if not kit.leaf.is_empty():
			cb._still(kit.leaf, "Moc_%s_cay" % id, cb.mat_leaf)

static func _place(ring: PackedVector2Array, id: String) -> Dictionary:
	## Khung bao nhỏ nhất của hình nền: {xf, w, d}; mặt chính quay về hướng ngoài đời.
	var best := INF
	var ax := Vector2.RIGHT
	for i in ring.size():
		var u := (ring[i] - ring[i - 1]).normalized()
		var b := _extent(ring, u)
		if b.size.x * b.size.y < best:
			best = b.size.x * b.size.y
			ax = u
	var box := _extent(ring, ax)
	var ay := Vector2(-ax.y, ax.x)
	var c := ax * box.get_center().x + ay * box.get_center().y
	var pick := {}
	var most := -INF
	for s in [[ax, box.size.y, box.size.x], [-ax, box.size.y, box.size.x], [ay, box.size.x, box.size.y], [-ay, box.size.x, box.size.y]]:
		var out: Vector2 = s[0]
		var k := out.dot(FACING.get(id, Vector2.DOWN))
		if k > most:
			most = k
			pick = {"xf": RealHouses._frame(Vector3(c.x, 0, c.y), Vector3(out.x, 0, out.y)), "w": s[1], "d": s[2]}
	frames[id] = pick.xf
	return pick

static func _extent(ring: PackedVector2Array, u: Vector2) -> Rect2:
	var v := Vector2(-u.y, u.x)
	var r := Rect2(Vector2(ring[0].dot(u), ring[0].dot(v)), Vector2.ZERO)
	for p in ring:
		r = r.expand(Vector2(p.dot(u), p.dot(v)))
	return r

static func _b(kit: MeshKit, xf: Transform3D, x: float, y: float, z: float, sx: float, sy: float, sz: float, col: Color, tag: float = 0.2) -> void:
	## Khối hộp, y là chân khối.
	kit.tag = tag
	kit.box(xf * Transform3D(Basis(), Vector3(x, y + sy * 0.5, z)), Vector3(sx, sy, sz), col, 0.0, true, y > 1.0)
	kit.tag = 0.0

static func _arch(kit: MeshKit, xf: Transform3D, x: float, y: float, z: float, w: float, h: float, col: Color, pointed: bool = false, glass: bool = false) -> void:
	## Ô cửa vòm vẽ phẳng trên mặt -z; h tính cả vòm.
	var r := w * 0.5
	var rise := r * (1.5 if pointed else 1.0)
	var base := y + h - rise
	var pts: Array[Vector3] = [Vector3(x + r, y, z), Vector3(x - r, y, z)]
	for k in 9:
		var t := PI * k / 8.0
		var up := sin(t) if not pointed else 1.0 - pow(absf(cos(t)), 1.6)
		pts.append(Vector3(x - r * cos(t), base + rise * up, z))
	kit.tag = 0.4 if glass else 0.0
	for i in range(1, pts.size() - 1):
		var a := xf * pts[0]
		var b := xf * pts[i]
		var c := xf * pts[i + 1]
		if (b - a).cross(c - a).dot(-xf.basis.z) >= 0.0:
			kit.tri(a, b, c, col)
		else:
			kit.tri(a, c, b, col)
	kit.tag = 0.0

static func _turn(xf: Transform3D, k: int) -> Transform3D:
	return xf * Transform3D(Basis(Vector3.UP, k * PI * 0.5), Vector3.ZERO)

static func _hip(kit: MeshKit, xf: Transform3D, y: float, w: float, d: float, h: float, col: Color, lift: float = 0.0, top: float = 0.45) -> void:
	## Mái bốn mái; lift: đầu đao cong lên; top: phần sống mái còn lại so với bề ngang.
	var a := [Vector3(-w, 0, -d) * 0.5, Vector3(w, 0, -d) * 0.5, Vector3(w, 0, d) * 0.5, Vector3(-w, 0, d) * 0.5]
	var r0 := Vector3(-w * 0.5 * top, h, 0)
	var r1 := Vector3(w * 0.5 * top, h, 0)
	kit.tag = 0.8
	for k in 4:
		var p: Vector3 = a[k] + Vector3(0, y, 0)
		var q: Vector3 = a[(k + 1) % 4] + Vector3(0, y, 0)
		var m := (p + q) * 0.5
		var up := Vector3.UP * lift
		var t0 := (r0 if p.x < 0.0 else r1) + Vector3(0, y, 0)
		var t1 := (r0 if q.x < 0.0 else r1) + Vector3(0, y, 0)
		var want: Vector3 = xf.basis * (m - Vector3(0, m.y, 0)).normalized() + Vector3.UP
		kit.quad_to(xf * (p + up), xf * m, xf * ((t0 + t1) * 0.5), xf * t0, want, col)
		kit.quad_to(xf * m, xf * (q + up), xf * t1, xf * ((t0 + t1) * 0.5), want, col)
		kit.quad_to(xf * (p + up), xf * m, xf * ((t0 + t1) * 0.5), xf * t0, -want, col.darkened(0.45))
		kit.quad_to(xf * m, xf * (q + up), xf * t1, xf * ((t0 + t1) * 0.5), -want, col.darkened(0.45))
	kit.tag = 0.0

static func _extrude(kit: MeshKit, ring: PackedVector2Array, h: float, col: Color, tag: float = 0.2) -> void:
	kit.tag = tag
	for i in ring.size():
		var a := Vector3(ring[i - 1].x, 0, ring[i - 1].y)
		var b := Vector3(ring[i].x, 0, ring[i].y)
		var out := Vector3(b.z - a.z, 0, a.x - b.x)
		var q := (a + b) * 0.5 + out.normalized() * 0.1
		if Geometry2D.is_point_in_polygon(Vector2(q.x, q.z), ring):
			out = -out
		kit.quad_to(a, b, b + Vector3.UP * h, a + Vector3.UP * h, out, col)
	kit.tag = 0.2
	var ids := Geometry2D.triangulate_polygon(ring)
	for t in range(0, ids.size(), 3):
		var q: Array[Vector3] = []
		for m in 3:
			q.append(Vector3(ring[ids[t + m]].x, h, ring[ids[t + m]].y))
		if (q[1] - q[0]).cross(q[2] - q[0]).y > 0.0:
			kit.tri(q[0], q[1], q[2], col.darkened(0.15))
		else:
			kit.tri(q[0], q[2], q[1], col.darkened(0.15))
	kit.tag = 0.0

# ------------------------------------------------------------------ trong hồ
static func _thap_rua(kit: MeshKit, at: Vector3, ring: PackedVector2Array) -> void:
	# tầng một 6,28 x 4,54 m, tầng hai 4,8 x 3,64 m, tầng ba 2,97 x 1,9 m, đỉnh vuông 2 m; cao 8,8 m trên gò rùa
	var d := ring[1] - ring[0] if ring[0].distance_to(ring[1]) > ring[1].distance_to(ring[2]) else ring[2] - ring[1]
	var xf := Transform3D(Basis(Vector3.UP, atan2(-d.y, d.x)), at + Vector3(0, -0.1, 0))
	kit.cylinder(at + Vector3(0, -1.6, 0), 10.5, 1.1, Color("#8d8a7c"), 22)
	kit.cylinder(at + Vector3(0, -0.5, 0), 9.8, 0.4, Color("#6f8f4f"), 22)
	_b(kit, xf, 0, 0.0, 0, 7.4, 0.4, 5.6, GREY)
	var y := 0.4
	for f in [[6.28, 4.54, 3.0, 3, 2], [4.8, 3.64, 2.5, 3, 2], [2.97, 1.9, 2.0, 1, 1]]:
		_b(kit, xf, 0, y, 0, f[0], f[2], f[1], STONE)
		for k in 4:
			var n: int = f[3] if k % 2 == 0 else f[4]
			var wide: float = f[0] if k % 2 == 0 else f[1]
			var deep: float = f[1] if k % 2 == 0 else f[0]
			for i in n:
				_arch(kit, _turn(xf, k), ((i + 0.5) / n - 0.5) * wide * 0.92, y + 0.12, -deep * 0.5 - 0.03, wide / n * 0.52, f[2] * 0.78, HOLE, true)
		y += f[2]
		_b(kit, xf, 0, y, 0, f[0] + 0.5, 0.16, f[1] + 0.5, STONE.darkened(0.18))
		y += 0.16
	_b(kit, xf, 0, y, 0, 1.7, 0.8, 1.6, STONE)
	_hip(kit, xf, y + 0.8, 2.3, 2.1, 0.7, GREY, 0.25, 0.2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 36
	kit.tree(at + Vector3(6.6, -0.1, 2.0), 4.5, 4.5, rng)
	kit.tree(at + Vector3(-7.0, -0.1, -2.6), 3.4, 3.6, rng)

static func _ngoc_son(kit: MeshKit, pl: Dictionary, at: Vector3) -> void:
	# đảo Ngọc: đình Trấn Ba nhìn ra hồ, bái đường, trung đường và hậu cung nối nhau
	kit.cylinder(at + Vector3(0, -1.4, 0), 21.0, 1.45, Color("#a19c8b"), 26)
	kit.cylinder(at + Vector3(0, -0.2, 0), 20.4, 0.32, Color("#a8a08d"), 26)
	var xf: Transform3D = pl.xf
	var red := Color("#7e2f26")
	for h in [[0.0, -8.0, 15.0, 6.5, 3.6], [0.0, 0.0, 14.0, 7.0, 4.2], [0.0, 7.5, 9.0, 6.0, 3.6]]:
		_b(kit, xf, h[0], 0.1, h[1], h[2] + 1.2, 0.4, h[3] + 1.2, GREY)
		_b(kit, xf, h[0], 0.5, h[1], h[2] - 1.0, h[4] - 0.5, h[3] - 1.4, Color("#d8b777"))
		for i in 6:
			for s in [-1.0, 1.0]:
				kit.cylinder(xf * Vector3(h[0] + (i / 5.0 - 0.5) * (h[2] - 0.4), 0.5, h[1] + s * (h[3] * 0.5 - 0.3)), 0.17, h[4] - 0.5, red, 8)
		for i in 5:
			_b(kit, xf, h[0] + (i - 2) * (h[2] - 1.4) / 5.0, 0.6, h[1] - h[3] * 0.5 + 0.66, (h[2] - 1.4) / 5.0 * 0.8, h[4] - 1.1, 0.08, red.darkened(0.2), 0.0)
		_hip(kit, xf, h[4], h[2] + 2.2, h[3] + 2.4, 2.7, TILE, 0.7, 0.6)
	_b(kit, xf, 0, 0.1, -15.5, 5.4, 0.4, 5.4, GREY)      # đình Trấn Ba: tám mái, bốn cột
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			kit.cylinder(xf * Vector3(sx * 1.9, 0.5, -15.5 + sz * 1.9), 0.2, 3.0, red, 8)
	var tb := xf * Transform3D(Basis(), Vector3(0, 0, -15.5))
	_hip(kit, tb, 3.3, 6.4, 6.4, 1.3, TILE, 0.6, 0.5)
	_b(kit, tb, 0, 4.1, 0, 2.6, 0.9, 2.6, Color("#d8b777"))
	_hip(kit, tb, 4.9, 4.2, 4.2, 1.5, TILE, 0.55, 0.15)

static func _the_huc(kit: MeshKit, ring: PackedVector2Array) -> void:
	# cầu gỗ sơn son 15 nhịp, 32 cột tròn xếp đôi, mặt cầu cong
	var a := Vector3(ring[0].x, 0.1, ring[0].y)
	var b := Vector3(ring[ring.size() - 1].x, 0.1, ring[ring.size() - 1].y)
	var l := a.distance_to(b)
	var xf := Transform3D(Basis(Vector3.UP, atan2(-(b - a).z, (b - a).x)), a)
	var red := Color("#c8261f")
	var rise := 1.7
	var n := 30
	for k in n:
		var t := (k + 0.5) / n
		var tilt := Basis(Vector3.BACK, atan(rise * PI / l * cos(t * PI)))
		var c := Vector3(t * l, rise * sin(t * PI), 0)
		kit.box(xf * Transform3D(tilt, c), Vector3(l / n + 0.08, 0.2, 2.6), Color("#a8301f"), 0.0, true, true)
		for s in [-1.0, 1.0]:
			for y in [0.45, 0.98]:
				kit.box(xf * Transform3D(tilt, c + Vector3(0, y, s * 1.25)), Vector3(l / n + 0.08, 0.09, 0.09), red, 0.0, true, true)
			kit.box(xf * Transform3D(Basis(), c + Vector3(0, 0.55, s * 1.25)), Vector3(0.13, 1.1, 0.13), red)
			kit.box(xf * Transform3D(tilt, c + Vector3(0, -0.2, s * 1.2)), Vector3(l / n + 0.08, 0.24, 0.14), red.darkened(0.2), 0.0, true, true)
	for k in 16:
		var t := k / 15.0
		for s in [-1.0, 1.0]:
			kit.cylinder(xf * Vector3(t * l, -1.6, s * 1.0), 0.13, 1.5 + rise * sin(t * PI), red.darkened(0.25), 8)

static func _thap_but(kit: MeshKit, at: Vector3) -> void:
	# tháp đá năm tầng trên núi Độc Tôn, đỉnh là ngọn bút lông
	kit.cylinder(at, 6.0, 1.4, Color("#7b7d6c"), 12)
	kit.cylinder(at + Vector3(0, 1.4, 0), 4.6, 1.3, Color("#73776a"), 11)
	kit.cylinder(at + Vector3(0, 2.7, 0), 3.2, 1.2, Color("#7f8275"), 10)
	var y := 3.9
	var w := 2.6
	var xf := Transform3D(Basis(), at)
	for f in 5:
		_b(kit, xf, 0, y, 0, w, 2.5, w, GREY.lightened(0.08 - f * 0.01))
		_b(kit, xf, 0, y + 2.5, 0, w + 0.4, 0.2, w + 0.4, GREY.darkened(0.1))
		for k in 4:
			_arch(kit, _turn(xf, k), 0, y + 0.5, -w * 0.5 - 0.02, w * 0.4, 1.5, Color("#5f5e58"))
		y += 2.7
		w -= 0.3
	kit.cylinder(at + Vector3(0, y, 0), 0.45, 1.0, GREY, 10)
	kit.cone(at + Vector3(0, y + 1.0, 0), 0.55, 1.5, GREY.darkened(0.15), 10)

static func _hoa_phong(kit: MeshKit, pl: Dictionary) -> void:
	# dấu tích chùa Báo Ân: tháp gạch vuông ba tầng, bốn mặt cửa vòm
	var y := 0.1
	var w := clampf(pl.w, 3.4, 5.0)
	for f in 3:
		_b(kit, pl.xf, 0, y, 0, w, 3.0 - f * 0.4, w, Color("#a89478"))
		for k in 4:
			_arch(kit, _turn(pl.xf, k), 0, y + 0.1, -w * 0.5 - 0.02, w * 0.42, 2.3 - f * 0.4, HOLE)
		y += 3.0 - f * 0.4
		_b(kit, pl.xf, 0, y, 0, w + 0.4, 0.2, w + 0.4, Color("#8c7a63"))
		y += 0.2
		w -= 0.9
	_hip(kit, pl.xf, y, w + 1.2, w + 1.2, 1.1, GREY, 0.2, 0.1)

# ------------------------------------------------------------------ công trình lớn
static func _nha_hat(kit: MeshKit, pl: Dictionary) -> void:
	# mặt chính nhìn thẳng phố Tràng Tiền: bậc tam cấp, hàng cột tầng hai, mái đá xám, hai tháp vòm hai bên
	var xf: Transform3D = pl.xf
	var w: float = pl.w
	var d: float = pl.d
	var slate := Color("#6c7178")
	for i in 6:
		_b(kit, xf, 0, i * 0.22, -d * 0.5 - 4.0 + i * 0.6, w * 0.62, 0.22, 2.0, Color("#cfc9ba"), 0.0)
	_b(kit, xf, 0, 0, 0, w, 6.6, d, CREAM, 0.0)
	_b(kit, xf, 0, 6.6, 0, w + 0.6, 0.5, d + 0.6, WHITE, 0.0)
	_b(kit, xf, 0, 7.1, 0.4, w - 0.6, 8.6, d - 0.8, CREAM, 0.0)
	_b(kit, xf, 0, 15.7, 0.2, w + 0.8, 0.9, d + 0.8, WHITE, 0.0)
	_b(kit, xf, 0, 16.6, 0.4, w - 1.4, 1.5, d - 1.6, CREAM, 0.0)
	var z := -d * 0.5
	var bay := w * 0.6 / 7.0
	for i in 7:
		var x := (i - 3) * bay
		_arch(kit, xf, x, 1.3, z - 0.04, bay * 0.6, 4.8, WHITE)
		_arch(kit, xf, x, 1.4, z - 0.08, bay * 0.48, 4.5, Color("#59493a"), false, true)
		_arch(kit, xf, x, 7.6, z + 0.74, bay * 0.56, 6.4, WHITE)
		_arch(kit, xf, x, 7.7, z + 0.70, bay * 0.44, 6.0, Color("#59493a"), false, true)
	for i in 8:
		var x := (i - 3.5) * bay
		kit.cylinder(xf * Vector3(x, 7.1, z - 0.1), 0.46, 7.6, WHITE, 14)
		_b(kit, xf, x, 7.1, z - 0.1, 1.2, 0.5, 1.2, WHITE, 0.0)
		_b(kit, xf, x, 14.7, z - 0.1, 1.3, 0.6, 1.3, WHITE, 0.0)
	_b(kit, xf, 0, 15.2, z, w * 0.62, 1.1, 1.8, WHITE, 0.0)
	_b(kit, xf, 0, 8.0, z - 0.7, w * 0.6, 0.12, 0.12, WHITE, 0.0)
	# hai khối tháp góc có vòm
	for s in [-1.0, 1.0]:
		var x: float = s * w * 0.4
		_b(kit, xf, x, 0, z + 2.0, w * 0.18, 17.2, 6.0, CREAM, 0.0)
		_b(kit, xf, x, 17.2, z + 2.0, w * 0.18 + 0.8, 0.6, 6.8, WHITE, 0.0)
		for y in [1.6, 8.2]:
			_arch(kit, xf, x, y, z - 1.06, w * 0.09, 4.9, WHITE)
			_arch(kit, xf, x, y + 0.1, z - 1.1, w * 0.07, 4.6, Color("#59493a"), false, true)
		var c := xf * Vector3(x, 17.8, z + 2.0)
		kit.cylinder(c, w * 0.08, 1.6, CREAM, 18)
		kit.sq(Transform3D(Basis(), c + Vector3(0, 1.6, 0)), Vector3(w * 0.088, 4.2, w * 0.088), 1.0, slate, 20, 12)
		kit.cylinder(c + Vector3(0, 5.6, 0), 0.5, 1.3, WHITE, 10)
		kit.cone(c + Vector3(0, 6.9, 0), 0.6, 1.4, slate, 10)
	# mái lớn khán phòng và tháp sân khấu phía sau
	_hip(kit, xf, 18.1, w * 0.62, d * 0.55, 6.5, slate, 0.0, 0.5)
	_b(kit, xf, 0, 16.6, d * 0.28, w * 0.5, 7.0, d * 0.3, CREAM, 0.0)
	_hip(kit, xf * Transform3D(Basis(), Vector3(0, 0, d * 0.28)), 23.6, w * 0.54, d * 0.34, 4.0, slate, 0.0, 0.6)
	for s in [-1.0, 1.0]:      # cửa sổ hai bên hông
		var hx := xf * Transform3D(Basis(Vector3.UP, s * PI * 0.5), Vector3.ZERO)
		for i in int(d / 4.0):
			var x2 := (i + 0.5) * 4.0 - d * 0.5
			for y in [1.6, 8.2]:
				_arch(kit, hx, x2, y, -w * 0.5 - 0.03, 1.8, 4.4, WHITE)
				_arch(kit, hx, x2, y + 0.1, -w * 0.5 - 0.06, 1.4, 4.1, Color("#59493a"), false, true)

static func _nha_tho(kit: MeshKit, pl: Dictionary) -> void:
	# tân gô-tích: hai tháp vuông cao 31,5 m, mặt đá trát xám đen, cửa sổ hoa hồng, thánh giá ở giữa
	var xf: Transform3D = pl.xf
	var w := 20.5
	var d := maxf(pl.d, 58.0)
	var g := Color("#8a8780")
	var dark := g.darkened(0.22)
	var z := -d * 0.5
	_b(kit, xf, 0, 0, 3.0, w - 2.0, 11.0, d - 6.0, g)
	kit.tag = 0.8
	kit.prism_roof(xf * Transform3D(Basis(), Vector3(0, 11.0, 3.0)), Vector3(w - 1.0, 7.0, d - 5.0), Color("#8d5a45"))
	kit.tag = 0.0
	_b(kit, xf, 0, 0, z + 3.0, 7.0, 19.0, 5.6, g)      # thân giữa
	kit.tag = 0.2
	kit.prism_roof(xf * Transform3D(Basis(), Vector3(0, 19.0, z + 3.0)), Vector3(7.0, 4.0, 5.6), g)
	kit.tag = 0.0
	_b(kit, xf, 0, 23.0, z + 1.0, 0.35, 2.6, 0.35, dark, 0.0)
	_b(kit, xf, 0, 24.2, z + 1.0, 1.6, 0.35, 0.35, dark, 0.0)
	_arch(kit, xf, 0, 0.6, z + 0.14, 3.6, 7.0, dark, true)
	_arch(kit, xf, 0, 0.6, z + 0.10, 2.7, 6.0, Color("#4a3427"), true)
	for k in 14:      # hoa hồng tròn trên cửa chính
		var t0 := TAU * k / 14.0
		var t1 := TAU * (k + 1) / 14.0
		kit.tag = 0.4
		kit.quad_to(xf * Vector3(0, 13.0, z + 0.12), xf * Vector3(cos(t0) * 2.0, 13.0 + sin(t0) * 2.0, z + 0.12), xf * Vector3(cos(t1) * 2.0, 13.0 + sin(t1) * 2.0, z + 0.12), xf * Vector3(0, 13.0, z + 0.12), -xf.basis.z, Color("#3e5a86"))
		kit.tag = 0.0
	for s in [-1.0, 1.0]:
		var x: float = s * 6.7
		_b(kit, xf, x, 0, z + 3.4, 6.4, 28.6, 6.8, g)
		for y in [8.6, 17.4, 28.2]:
			_b(kit, xf, x, y, z + 3.4, 7.0, 0.5, 7.4, dark, 0.0)
		for cx in [-1.0, 1.0]:
			for cz in [-1.0, 1.0]:      # trụ ốp góc và chóp nhọn
				_b(kit, xf, x + cx * 3.1, 0, z + 3.4 + cz * 3.3, 1.1, 29.6, 1.1, g.lightened(0.05))
				kit.cone(xf * Vector3(x + cx * 3.1, 29.6, z + 3.4 + cz * 3.3), 0.75, 1.9, dark, 6)
		for k in 4:
			var tx := xf * Transform3D(Basis(Vector3.UP, k * PI * 0.5), Vector3(x, 0, z + 3.4))
			var face := -3.44 if k % 2 == 0 else -3.24
			if k == 0:
				_arch(kit, tx, 0, 0.6, face, 2.2, 5.6, Color("#4a3427"), true)
			for o in [-1.0, 1.0]:
				_arch(kit, tx, o * 1.0, 10.0, face, 1.1, 6.2, HOLE, true, true)
				_arch(kit, tx, o * 1.0, 19.0, face, 1.2, 7.8, HOLE, true)
	for s in [-1.0, 1.0]:      # trụ tường và cửa sổ kính màu hai bên hông
		var hx := xf * Transform3D(Basis(Vector3.UP, s * PI * 0.5), Vector3(0, 0, 4.0))
		var n := int((d - 14.0) / 5.0)
		for i in n:
			var x3 := (i + 0.5) * 5.0 - n * 2.5
			_arch(kit, hx, x3, 2.6, -(w - 2.0) * 0.5 - 0.04, 1.9, 6.6, Color("#46607f"), true, true)
			_b(kit, hx, x3 + 2.5, 0, -(w - 2.0) * 0.5 - 0.5, 0.9, 9.4, 1.2, dark)

static func _panels(kit: MeshKit, ring: PackedVector2Array, floors: int, fh: float, y0: float, step: float, fill: float, trim: Color, arched: bool) -> void:
	## Cửa sổ đều nhịp trên mọi cạnh dài của hình nền.
	for i in ring.size():
		var a := Vector3(ring[i - 1].x, 0, ring[i - 1].y)
		var b := Vector3(ring[i].x, 0, ring[i].y)
		var l := a.distance_to(b)
		if l < step * 0.8:
			continue
		var out := Vector3(b.z - a.z, 0, a.x - b.x) / l
		var m := (a + b) * 0.5 + out * 0.2
		if Geometry2D.is_point_in_polygon(Vector2(m.x, m.z), ring):
			out = -out
		var xf := RealHouses._frame((a + b) * 0.5, out)
		var n := maxi(1, int(l / step))
		for f in floors:
			for k in n:
				var x := ((k + 0.5) / n - 0.5) * l
				var w := l / n * fill
				if arched:
					_arch(kit, xf, x, y0 + f * fh, -0.03, w + 0.4, fh * 0.8, trim)
					_arch(kit, xf, x, y0 + f * fh + 0.1, -0.06, w, fh * 0.72, Color("#4d4a46"), false, true)
				else:
					kit.tag = 1.3
					Houses._window(kit, xf, Vector2(x, y0 + (f + 0.42) * fh), Vector2(w, fh * 0.6), -0.05, 0, fmod(absf(x * 7.3 + f), 1.0), 0.7 if (k + f) % 3 == 0 else 0.0)
					kit.tag = 0.0
		for f in floors + 1:
			kit.box(xf * Transform3D(Basis(), Vector3(0, y0 + f * fh - 0.15, -0.15)), Vector3(l + 0.3, 0.26, 0.4), trim, 0.0, true, true)

static func _buu_dien(kit: MeshKit, ring: PackedVector2Array, pl: Dictionary) -> void:
	# khối trắng năm tầng nhìn ra hồ, tháp đồng hồ trên nóc
	_extrude(kit, ring, 21.0, Color("#dedbd0"), 0.0)
	_panels(kit, ring, 5, 3.9, 1.2, 3.2, 0.72, Color("#f6f4ec"), false)
	var p := RealHouses._inside(ring)
	var xf: Transform3D = pl.xf
	xf.origin = Vector3(p.x, 0, p.y)
	_b(kit, xf, 0, 21.0, 0, 7.0, 9.0, 7.0, Color("#e8e6dd"))
	_b(kit, xf, 0, 30.0, 0, 7.8, 0.6, 7.8, Color("#f6f4ec"), 0.0)
	for k in 4:
		var t := _turn(xf, k)
		_b(kit, t, 0, 23.4, -3.55, 4.6, 4.6, 0.12, Color("#23303c"), 0.0)
		_b(kit, t, 0, 23.7, -3.62, 4.0, 4.0, 0.1, Color("#f7f5ee"), 0.0)
		kit.box(t * Transform3D(Basis(Vector3.BACK, 0.5), Vector3(0.3, 26.3, -3.72)), Vector3(0.18, 1.5, 0.06), Color("#1c1c1c"))
		kit.box(t * Transform3D(Basis(Vector3.BACK, -1.2), Vector3(-0.7, 26.0, -3.72)), Vector3(0.14, 1.9, 0.06), Color("#1c1c1c"))
	kit.cylinder(xf * Vector3(0, 30.6, 0), 0.2, 10.0, Color("#c33a2c"), 6)

static func _trang_tien(kit: MeshKit, ring: PackedVector2Array, pl: Dictionary) -> void:
	# trung tâm thương mại sáu tầng kiểu Pháp, góc phố có chóp mái
	_extrude(kit, ring, 20.0, Color("#e3d6b4"), 0.0)
	_panels(kit, ring, 2, 5.0, 0.4, 5.2, 0.62, WHITE, true)
	_panels(kit, ring, 3, 3.1, 10.6, 2.6, 0.5, WHITE, false)
	var top := 0
	for i in ring.size():      # đỉnh gần ngã tư Tràng Tiền – Đinh Tiên Hoàng: phía bắc nhất
		if ring[i].y < ring[top].y:
			top = i
	var p := ring[top].lerp(RealHouses._inside(ring), 0.12)
	kit.cylinder(Vector3(p.x, 0, p.y), 5.2, 21.0, Color("#eadfc2"), 20)
	kit.cylinder(Vector3(p.x, 21.0, p.y), 5.6, 0.6, WHITE, 20)
	kit.sq(Transform3D(Basis(), Vector3(p.x, 21.6, p.y)), Vector3(4.9, 4.6, 4.9), 1.0, Color("#5f6a72"), 20, 12)
	kit.cylinder(Vector3(p.x, 26.0, p.y), 0.14, 4.0, WHITE, 6)

static func _dong_xuan(kit: MeshKit, ring: PackedVector2Array, pl: Dictionary) -> void:
	# mặt tiền còn giữ các đầu hồi tam giác thời Pháp
	_extrude(kit, ring, 11.0, Color("#d9cfae"), 0.3)
	var xf: Transform3D = pl.xf
	var z: float = -pl.d * 0.5
	var bay: float = pl.w * 0.92 / 5.0
	for i in 5:
		var x := (i - 2) * bay
		_b(kit, xf, x, 0, z + 0.3, bay - 0.8, 11.5, 1.4, CREAM)
		kit.tag = 0.2
		kit.prism_roof(xf * Transform3D(Basis(), Vector3(x, 11.5, z + 0.3)), Vector3(bay - 0.8, 4.6, 1.4), CREAM)
		kit.tag = 0.0
		_arch(kit, xf, x, 0.2, z - 0.46, bay * 0.5, 7.0, HOLE)
		for k in [-1.0, 0.0, 1.0]:
			_arch(kit, xf, x + k * bay * 0.2, 8.0, z - 0.46, bay * 0.11, 3.0 + (1.6 if k == 0.0 else 0.0), Color("#a89c78"))

static func _o_quan_chuong(cb: CityBuilder, kit: MeshKit, at: Vector3) -> void:
	# cửa ô bắc ngang phố Hàng Chiếu; vòm giữa nới bằng lòng đường của game để xe chui lọt
	var ne := cb.map.nearest_edge(at)
	if ne.edge < 0:
		return
	var ed: Dictionary = cb.map.edges[ne.edge]
	var p: Vector3 = ne.point
	var xf := RealHouses._frame(Vector3(p.x, 0, p.z), cb.map.edge_dir(ne.edge))
	var half: float = CityMap.road_w(ed) * 0.5
	var brick := Color("#8c7560")
	var h := 5.4
	var side: float = CityMap.walk_w(ed) + 0.5
	for s in [-1.0, 1.0]:
		_b(kit, xf, s * (half + side * 0.5 - 0.1), 0, 0, side, h, 6.0, brick)
		for f in [0, 2]:
			_arch(kit, _turn(xf, f), s * (half + side * 0.5 - 0.1) * (1.0 if f == 0 else -1.0), 0.2, -3.04, minf(1.4, side * 0.6), 2.6, HOLE)
	for k in 10:      # vòm cuốn
		var t := PI * (k + 0.5) / 10.0
		var y := h - 1.6 + sin(t) * 1.5
		_b(kit, xf, cos(t) * half, y, 0, half * 0.34, h + 0.5 - y, 6.0, brick)
	_b(kit, xf, 0, h, 0, half * 2.0 + side * 2.0, 0.7, 6.2, brick)
	for s in [-1.0, 1.0]:      # lan can hoa
		_b(kit, xf, 0, h + 0.7, s * 2.9, half * 2.0 + side * 2.0, 0.9, 0.3, brick.lightened(0.1))
	_b(kit, xf, 0, h + 0.7, 0, 4.4, 2.6, 3.4, brick)
	for f in 4:
		_arch(kit, _turn(xf, f), 0, h + 0.8, -1.74 if f % 2 == 0 else -2.24, 1.2, 1.9, HOLE)
	_hip(kit, xf, h + 3.3, 6.2, 5.2, 1.7, TILE, 0.55, 0.45)

static func _ly_thai_to(kit: MeshKit, at: Vector3) -> void:
	# tượng đồng cao hơn 10 m tính cả bệ, vua đứng nhìn về phía hồ (tây)
	var xf := RealHouses._frame(at, Vector3.LEFT)
	var bronze := Color("#5a5140")
	_b(kit, xf, 0, 0.1, 0, 13.0, 0.4, 13.0, Color("#b9b4a8"))
	_b(kit, xf, 0, 0.5, 0, 8.0, 0.5, 8.0, Color("#b0aa9c"))
	_b(kit, xf, 0, 1.0, 0, 4.4, 3.2, 4.4, Color("#8a6a5c"))
	_b(kit, xf, 0, 4.2, 0, 4.9, 0.35, 4.9, Color("#a8a295"))
	var t := xf * Transform3D(Basis(), Vector3(0, 4.5, 0))
	kit.loft(t, [[0.0, 1.35, 1.1, 0.0], [1.2, 1.15, 0.95, 0.0], [2.6, 0.95, 0.75, 0.0], [3.7, 1.05, 0.7, 0.0], [4.4, 0.95, 0.6, 0.0], [4.75, 0.35, 0.32, 0.0]], bronze, 16)
	kit.sq(t * Transform3D(Basis(), Vector3(0, 5.15, -0.05)), Vector3(0.38, 0.5, 0.42), 1.0, bronze, 12, 8)
	kit.box(t * Transform3D(Basis(), Vector3(0, 5.72, -0.05)), Vector3(1.15, 0.1, 0.8), bronze)      # mũ miện
	kit.limb(t, Vector3(-0.95, 4.2, 0), Vector3(-0.75, 3.0, -0.75), 0.28, 0.2, bronze, 8)
	kit.limb(t, Vector3(0.95, 4.2, 0), Vector3(0.7, 3.2, -0.8), 0.28, 0.2, bronze, 8)

static func _le_thai_to(kit: MeshKit, at: Vector3) -> void:
	# trụ đá mảnh, tượng vua nhỏ trên đỉnh cầm kiếm trỏ xuống hồ (đông)
	var xf := RealHouses._frame(at, Vector3.RIGHT)
	_b(kit, xf, 0, 0.1, 0, 5.0, 0.5, 5.0, Color("#b9b4a8"))
	_b(kit, xf, 0, 0.6, 0, 1.8, 1.4, 1.8, STONE)
	kit.cylinder(at + Vector3(0, 2.0, 0), 0.5, 4.6, STONE, 14)
	_b(kit, xf, 0, 6.6, 0, 1.3, 0.3, 1.3, STONE)
	kit.loft(xf * Transform3D(Basis(), Vector3(0, 6.9, 0)), [[0.0, 0.34, 0.3, 0.0], [0.8, 0.26, 0.22, 0.0], [1.2, 0.3, 0.2, 0.0], [1.42, 0.1, 0.1, 0.0]], Color("#4f4a3c"), 12)
	kit.blob(at + Vector3(0, 8.5, 0), 0.15, Color("#4f4a3c"))
	kit.limb(Transform3D(), xf * Vector3(0.25, 8.0, -0.1), xf * Vector3(0.3, 7.2, -0.7), 0.05, 0.03, Color("#4f4a3c"), 6)
