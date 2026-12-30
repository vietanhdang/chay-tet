class_name TetDecor
extends Node
## Phố xá ngày Tết: đào quất mai trước cửa, dãy hàng hoa, cờ tổ quốc, dây cờ trong ngõ, phướn đỏ, cổng chào.
## Bốn chặng: 23-24, 25-26, 27-28, 29-30 tháng Chạp; càng gần giao thừa phố càng dày. Chạy tự do thì đủ cả.
## Mỗi món có một ngưỡng cố định theo chỗ đứng, nên hôm sau thêm món mới chứ món cũ không nhảy chỗ.

const DENSITY := [0.28, 0.52, 0.8, 1.0]
var city: CityBuilder
var stage := -1
var _queue: Array[Vector2i] = []
var _job := {}

func setup(c: CityBuilder) -> void:
	city = c
	stage = _want()
	city.chunk_built.connect(func(k: Vector2i): _queue.append(k))

func _want() -> int:
	if Game.s.get("free", false):
		return 3
	return clampi((int(Game.s.get("day", 1)) - 1) / 2, 0, 3)

func tick(budget_ms: float = 2.0) -> void:
	if _want() != stage:
		stage = _want()
		_drop()
		_queue.assign(city.chunks.keys())
	if _queue.is_empty() and _job.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	while not (_queue.is_empty() and _job.is_empty()):
		_step()
		if (Time.get_ticks_usec() - t0) / 1000.0 > budget_ms:
			break

func flush() -> void:
	tick(10000.0)

func _step() -> void:
	if _job.is_empty():
		var k: Vector2i = _queue.pop_front()
		if not city.chunks.has(k):
			return
		_job = {"k": k, "kit": MeshKit.new(), "far": MeshKit.new(), "signs": MeshKit.new(), "todo": [], "plants": {}}
		if Gfx.level == 0:
			_job.kit.detail = 0.6
		for e in city.sides_by_chunk.get(k, []):
			for side in [-1, 1]:
				for part in 4:
					_job.todo.append([e, side, part])
		return
	if not _job.todo.is_empty():
		var w: Array = _job.todo.pop_back()
		_edge(_job, w[0], w[1], w[2])
		return
	if not city.chunks.has(_job.k):
		_drop()
		return
	if not _job.has("node"):
		_job.node = Node3D.new()
		_job.node.name = "Tet"
		_job.parts = [["kit", city.mat_city], ["far", city.mat_city], ["signs", city.mat_sign]]
		return
	if not _job.plants.is_empty():
		# cây hoa: mỗi mẫu một lưới dùng chung, chỗ đứng để card tự nhân bản
		var key: String = _job.plants.keys()[0]
		var xs: Array = _job.plants[key]
		_job.plants.erase(key)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = TetPlants.mesh(key.left(-1), int(key.right(1)))
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mm.mesh.surface_set_material(0, city.mat_city)
		if mm.mesh.get_surface_count() > 1:
			mm.mesh.surface_set_material(1, city.mat_leaf)
		mmi.visibility_range_end = Gfx.q("fine")
		mmi.add_to_group("fine")
		if Gfx.level < 2:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_job.node.add_child(mmi)
		return
	if not _job.parts.is_empty():
		var part: Array = _job.parts.pop_back()
		var mk: MeshKit = _job[part[0]]
		if mk.is_empty():
			return
		var mi := MeshInstance3D.new()
		mi.mesh = mk.to_mesh()
		mi.material_override = part[1]
		if part[0] == "kit":
			mi.visibility_range_end = Gfx.q("fine")
			mi.add_to_group("fine")
		else:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if Gfx.level == 0:
				mi.visibility_range_end = 170.0
		_job.node.add_child(mi)
		return
	var root: Node3D = city.chunks[_job.k]
	var old := root.get_node_or_null("Tet")
	if old:
		root.remove_child(old)
		old.queue_free()
	root.add_child(_job.node)
	_job = {}

func _put(job: Dictionary, kind: String, p: Vector3, rng: RandomNumberGenerator, scale: float = 1.0) -> void:
	var key := kind + str(rng.randi() % 2)
	if not job.plants.has(key):
		job.plants[key] = []
	job.plants[key].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale), p))

func _drop() -> void:
	if _job.has("node"):
		_job.node.free()
	_job = {}

func _roll(e: int, side: int, i: int, what: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector4i(e, side, i, what))
	return r

func _edge(job: Dictionary, e: int, side: int, part: int) -> void:
	## part: 0-1 dãy hàng hoa (nửa đầu, nửa sau), 2 chậu trước cửa và cờ, 3 phướn, dây cờ, cổng chào.
	var map: CityMap = city.map
	var ed: Dictionary = map.edges[e]
	if ed.kind == CityMap.Kind.BRIDGE:
		return
	var kit: MeshKit = job.kit
	var a: Vector3 = map.nodes[ed.a]
	var b: Vector3 = map.nodes[ed.b]
	var dir := (b - a).normalized()
	var out := dir.cross(Vector3.UP) * side
	var w: float = CityMap.road_w(ed) * 0.5
	var sw: float = CityMap.walk_w(ed)
	var front := map.half_corridor(e)
	var dist := map.district_at(Vector2(a.x, a.z).lerp(Vector2(b.x, b.z), 0.5))
	var start := city.arm_trim(e, ed.a) + 3.0
	var stop := a.distance_to(b) - city.arm_trim(e, ed.b) - 3.0
	var alley: bool = ed.kind == CityMap.Kind.ALLEY
	var up := Vector3.UP * (0.03 if alley else 0.16)
	var d: float = DENSITY[stage]
	var works := dist in ["donganh"]          # khu công nghiệp: chỉ có cờ và phướn
	# dãy phố bán hoa Tết: Tây Hồ nhiều đào nhất, phố cổ và vài phố khác điểm xuyết
	var hv := CityMap.hash01(e, 77, 3)
	var market: bool = not alley and not works and stop - start > 40.0 and hv < {"tayho": 0.5, "phoco": 0.3}.get(dist, 0.14) and stage >= (0 if hv < 0.07 else 1)
	if market and part < 2:
		var i := 0
		var s := start + 2.0
		while s < stop - 2.0:
			var r := _roll(e, side, i, 1)
			var p := a + dir * s + out * (w + sw * 0.42) + up
			if i % 2 == part and r.randf() < minf(1.0, d + 0.25):
				var x := r.randf()
				var kind := "dao" if x < 0.34 else ("quat" if x < 0.62 else ("dao_to" if x < 0.74 else ("mai" if x < 0.82 else ("cuc" if x < 0.91 else "xo_hoa"))))
				_put(job, kind, p, r, r.randf_range(0.9, 1.15))
				if kind == "cuc":
					_put(job, "cuc", p + dir * 0.55, r)
				if i % 9 == 4:
					Props.person(kit, p + dir * 0.9 + out * 0.3, r.randf() * TAU, r, r.randf() < 0.5, "non" if r.randf() < 0.6 else "")
			s += 1.55
			i += 1
	# trước cửa nhà: một đôi chậu, hoặc xô hoa
	var n := 0
	var t := start + 2.5
	while part == 2 and t < stop - 2.0 and not works:
		var r := _roll(e, side, n, 2)
		if r.randf() < d * (0.5 if alley else 0.72):
			var p := a + dir * (t + r.randf_range(-1.0, 1.0)) + out * (front - 0.5) + up
			var x := r.randf()
			var kind := "dao" if x < 0.36 else ("quat" if x < 0.7 else ("mai" if x < 0.78 else ("cuc" if x < 0.93 else "xo_hoa")))
			var sc := 0.7 if alley else r.randf_range(0.85, 1.1)
			_put(job, kind, p, r, sc)
			if r.randf() < 0.4 and not alley:        # nhà cẩn thận bày cả đôi
				_put(job, kind, p + dir * 2.1, r, sc)
		# cờ tổ quốc cắm chéo trên biển hiệu
		var f := _roll(e, side, n, 3)
		if f.randf() < d * 0.5 - 0.08:
			job.far.add_arrays(_tpl("co%d" % (f.randi() % 3)), Transform3D(Basis(out.cross(Vector3.UP), Vector3.UP, -out), a + dir * (t + f.randf_range(1.2, 2.4)) + out * (front - 0.15) + Vector3.UP * (3.1 if alley else 4.35)))
		t += 5.8
		n += 1
	if part != 3:
		return
	# phướn đỏ dọc phố lớn
	if not alley:
		var m := 0
		var q := start + 9.0
		while q < stop - 4.0:
			var r := _roll(e, side, m, 4)
			if r.randf() < d * (0.85 if ed.kind == CityMap.Kind.MAIN else 0.4):
				job.far.add_arrays(_tpl("phuon%d" % (m % 2)), Transform3D(Basis(out.cross(Vector3.UP), Vector3.UP, -out), a + dir * q + out * (w + 0.7) + up))
			q += 27.0
			m += 1
	if side < 0:
		return
	# dây cờ nhỏ giăng ngang: ngõ nào cũng có, phố thì thưa (phố cổ đã có đèn lồng)
	if (alley or (ed.kind == CityMap.Kind.STREET and dist != "phoco")) and not works:
		var gap := 13.0 if alley else 30.0
		var j := 0
		var z := start + 5.0
		while z < stop - 3.0:
			if _roll(e, 0, j, 5).randf() < d * (0.9 if alley else 0.6):
				var h := 3.9 if alley else 6.3
				_bunting(job.far, a + dir * z + out * front + Vector3.UP * h, a + dir * (z + 1.5) - out * front + Vector3.UP * h, dir, j)
			z += gap
			j += 1
	# cổng chào có đèn, băng chữ giữa đoạn phố lớn
	if ed.kind == CityMap.Kind.MAIN and stop - start > 60.0 and _roll(e, 0, 0, 6).randf() < d * 0.75:
		_arch(job.far, job.signs, a + dir * (start + stop) * 0.5, dir, w + 0.6)

static var _tpls := {}

func _tpl(key: String) -> ArrayMesh:
	## Cờ và phướn dựng một lần rồi chép. Trục Z hướng ra lòng đường, X dọc theo phố.
	if not _tpls.has(key):
		var k := MeshKit.new()
		var r := RandomNumberGenerator.new()
		r.seed = hash(key)
		if key.begins_with("co"):
			_flag(k, Vector3.ZERO, Vector3.BACK, Vector3.RIGHT, r)
		else:
			_pennon(k, Vector3.ZERO, Vector3.FORWARD, key == "phuon0")
		_tpls[key] = k.to_mesh()
	return _tpls[key]

func _two(k: MeshKit, p: Vector3, q: Vector3, r: Vector3, col: Color, glow: float = 0.0) -> void:
	k.tri(p, q, r, col, glow)
	k.tri(p, r, q, col, glow)

func _flag(k: MeshKit, base: Vector3, away: Vector3, along: Vector3, r: RandomNumberGenerator) -> void:
	var tip := base + away * 1.15 + Vector3.UP * 1.0
	k.limb(Transform3D(), base, tip, 0.02, 0.016, Color("#d8d4c8"), 4)
	# lá cờ rủ nhẹ dọc cán: đỏ, giữa sao vàng
	var red := Color("#da251d")
	var x := (base - tip).normalized()
	var sway := along * r.randf_range(-0.16, 0.16)
	var hang := Vector3.DOWN * 0.78 + sway
	var p0 := tip
	var p1 := tip + x * 1.1
	var p2 := p1 + hang
	var p3 := p0 + hang
	_two(k, p0, p1, p2, red)
	_two(k, p0, p2, p3, red)
	var c := (p0 + p1 + p2 + p3) * 0.25
	var nn := x.cross(hang).normalized()
	var v := (-hang).normalized()
	for s in [-1.0, 1.0]:
		var o: Vector3 = c + nn * 0.015 * s
		for i in 5:
			var a0 := TAU * i / 5.0
			var pt := func(ang: float, rad: float) -> Vector3: return o + (v * cos(ang) + x * sin(ang)) * rad
			_two(k, o, pt.call(a0 - TAU * 0.1, 0.085), pt.call(a0, 0.22), Color("#ffde00"))
			_two(k, o, pt.call(a0, 0.22), pt.call(a0 + TAU * 0.1, 0.085), Color("#ffde00"))

func _pennon(k: MeshKit, p: Vector3, dir: Vector3, red: bool) -> void:
	var col := Color("#cf1f28") if red else Color("#f2b41c")
	var trim := Color("#ffd54a") if red else Color("#cf1f28")
	k.cylinder(p, 0.04, 4.6, Color("#b9b4a8"), 5)
	k.boxp(p + Vector3.UP * 4.45 + dir * 0.36, Vector3(0.03, 0.03, 0.76), Color("#b9b4a8"), atan2(dir.x, dir.z))
	var o := p + Vector3.UP * 4.4 + dir * 0.06
	var u := dir * 0.62
	_two(k, o, o + u, o + u + Vector3.DOWN * 2.2, col)
	_two(k, o, o + u + Vector3.DOWN * 2.2, o + Vector3.DOWN * 2.2, col)
	_two(k, o + Vector3.DOWN * 2.2, o + u + Vector3.DOWN * 2.2, o + u * 0.5 + Vector3.DOWN * 2.6, col)
	var side := dir.cross(Vector3.UP) * 0.02
	for i in 3:                # ba bông hoa năm cánh trên nền phướn
		var c := o + u * 0.5 + Vector3.DOWN * (0.45 + i * 0.62)
		for s in [-1.0, 1.0]:
			for j in 5:
				var a0 := TAU * j / 5.0
				_two(k, c + side * s, c + side * s + (Vector3.UP * cos(a0 - 0.45) + dir * sin(a0 - 0.45)) * 0.19, c + side * s + (Vector3.UP * cos(a0 + 0.45) + dir * sin(a0 + 0.45)) * 0.19, trim)

func _bunting(k: MeshKit, p0: Vector3, p1: Vector3, dir: Vector3, j: int) -> void:
	k.wire(p0, p1, 0.45, Color("#4a4038"), 0.012, 4)
	var n := maxi(6, int(p0.distance_to(p1) / 0.62))
	var cols := [Color("#da251d"), Color("#ffd32e"), Color("#da251d"), Color("#2f9e5a"), Color("#da251d"), Color("#2c7bd6")]
	var u := (p1 - p0).normalized() * 0.17
	for i in n:
		var t := (i + 0.5) / n
		var q := p0.lerp(p1, t) + Vector3.DOWN * 0.45 * 4.0 * t * (1.0 - t)
		_two(k, q - u, q + u, q + Vector3.DOWN * 0.38 + dir * 0.05, cols[(i + j) % cols.size()])

func _arch(k: MeshKit, signs: MeshKit, c: Vector3, dir: Vector3, half: float) -> void:
	var right := dir.cross(Vector3.UP)
	var steel := Color("#9a958a")
	for s in [-1.0, 1.0]:
		var foot: Vector3 = c + right * half * s
		k.cylinder(foot, 0.11, 6.6, Color("#c8102e"), 7)
		for i in 7:            # dây đèn hoa quấn cột
			var a := i * 1.5
			TetPlants.gem(k, foot + Vector3(cos(a) * 0.2, 1.2 + i * 0.8, sin(a) * 0.2), 0.16, [Color("#ff9ec2"), Color("#ffd86b")][i % 2], 0.9)
	k.box(Transform3D(Basis(right, Vector3.UP, -dir), c + Vector3.UP * 6.45), Vector3(half * 2.0, 0.12, 0.12), steel)
	k.box(Transform3D(Basis(right, Vector3.UP, -dir), c + Vector3.UP * 8.1), Vector3(8.0, 0.1, 0.1), steel)
	var idx := SignAtlas.index_of("CHÚC MỪNG NĂM MỚI")
	for s in [-1.0, 1.0]:
		var r: Vector3 = right * s
		var o: Vector3 = c - dir * 0.09 * s + Vector3.UP * 7.3
		signs.quad_uv(o - r * 3.0 - Vector3.UP * 0.75, o + r * 3.0 - Vector3.UP * 0.75, o + r * 3.0 + Vector3.UP * 0.75, o - r * 3.0 + Vector3.UP * 0.75, SignAtlas.uv_for(idx), Color.WHITE)
	var n := 15                # vòng cung hoa đèn phía trên
	for i in n:
		var t := float(i) / (n - 1)
		var q := c + right * lerpf(-half, half, t) + Vector3.UP * (6.75 + sin(t * PI) * 2.2)
		var col: Color = [Color("#ff7fae"), Color("#ffd23f"), Color("#ff4d4d")][i % 3]
		TetPlants.gem(k, q, 0.3 if i % 2 == 0 else 0.2, col, 1.0)
