extends RefCounted
## Xuất dữ liệu cho bản Rust: godot --headless -s tools/rust/chay.gd -- rust/data
## city.json: bản đồ, chỗ đặt công trình, ổ gà; models.bin: các mẫu xe, người, cây, công trình.

var out: StreamPeerBuffer
var n := 0
var dir := ""

func run(d: String) -> void:
	dir = d
	Gfx.level = 3
	CityMap.old = true
	city()
	models()

func v3(p: Vector3) -> Array: return [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)]

func city() -> void:
	var m := CityMap.new()
	var cb := CityBuilder.new()
	cb.map = m
	cb._reserve_landmarks()
	cb._index_frontages()
	cb._pick_lights()
	cb._make_potholes()
	var nd := []
	for i in m.nodes.size(): nd.append([snappedf(m.nodes[i].x, 0.001), snappedf(m.nodes[i].z, 0.001), m.node_land[i]])
	var ed := []
	for e in m.edges.size():
		var q: Dictionary = m.edges[e]
		ed.append({"a": q.a, "b": q.b, "k": q.kind, "n": q.name, "ow": 0 if q.oneway == 0 else (1 if m.can_travel(e, q.a) else -1), "h": q.hidden, "g": cb.road_grade(e)})
	var lm := {}
	for id in CityMap.LANDMARKS:
		var l: Dictionary = CityMap.LANDMARKS[id]
		var c := m.curb_of(id)
		var xf := Landmarks._frame(cb, id)
		lm[id] = {"name": l.name, "kind": l.kind, "pos": [l.pos.x, l.pos.y], "curb": v3(c.pos), "road": v3(c.get("road", c.pos)), "edge": c.edge, "o": v3(xf.origin), "x": v3(xf.basis.x), "z": v3(xf.basis.z)}
	var rs := []
	for r in cb.reserved: rs.append([r.position.x, r.position.y, r.size.x, r.size.y])
	var ds := []
	for d in CityMap.DISTRICTS: ds.append({"id": d.id, "name": d.name, "r": [d.rect.position.x, d.rect.position.y, d.rect.size.x, d.rect.size.y]})
	var riv := []
	for r in CityMap.RIVER: riv.append([r.x, r.y])
	var lk := []
	for l in CityMap.LAKES: lk.append({"c": [l.c.x, l.c.y], "r": [l.r.x, l.r.y], "n": l.name})
	var f := FileAccess.open(dir + "/city.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"nodes": nd, "edges": ed, "lm": lm, "reserved": rs, "districts": ds, "river": riv, "river_w": CityMap.RIVER_W, "lakes": lk,
		"potholes": cb.potholes.map(v3), "covers": cb.covers.map(v3), "patches": cb.patches.map(func(p): return [v3(p[0]), v3(p[1]), p[2], p[3]]), "lights": cb.lights_nodes, "signs": SignAtlas.TEXTS}, "", false))
	print("bản đồ: ", nd.size(), " nút ", ed.size(), " đoạn ", cb.potholes.size(), " ổ gà")
	cbx = cb

var cbx: CityBuilder

func put(name: String, k: MeshKit, from: int = 0) -> void:
	if k.v.is_empty(): return
	var h := {}
	var idx := PackedInt32Array()
	var body := StreamPeerBuffer.new()
	var cnt := 0
	for i in range(from, k.v.size()):
		var key := [k.v[i].snapped(Vector3.ONE * 0.0002), k.n[i].snapped(Vector3.ONE * 0.02), k.c[i].to_rgba32(), k.uv[i]]
		if not h.has(key):
			h[key] = cnt
			cnt += 1
			for a in 3: body.put_float(k.v[i][a])
			for a in 3: body.put_8(int(clampf(k.n[i][a], -1, 1) * 127.0))
			body.put_8(0)
			for a in [k.c[i].r8, k.c[i].g8, k.c[i].b8, k.c[i].a8]: body.put_u8(a)
			body.put_float(k.uv[i].x)
			body.put_float(k.uv[i].y)
		idx.append(h[key])
	var nb := name.to_utf8_buffer()
	out.put_u32(nb.size()); out.put_data(nb)
	out.put_u32(cnt); out.put_u32(idx.size())
	out.put_data(body.data_array)
	out.put_data(idx.to_byte_array())
	n += 1

func arr(m: ArrayMesh, s: int = 0) -> MeshKit:
	var k := MeshKit.new()
	k.add_arrays(m, Transform3D(), s)
	return k

func models() -> void:
	out = StreamPeerBuffer.new()
	var W := Color("#f0f0f0")
	# xe của mình: thân không bánh, hai bánh, người lái, khách
	var k := MeshKit.new()
	FineModels.bo_banh = true
	FineModels._scooter(k, Color("#c83a2c"))
	put("xe", k)
	k = MeshKit.new()
	FineModels._scooter(k, W)
	put("xe_trang", k)
	FineModels.bo_banh = false
	k = MeshKit.new(); FineModels.wheel(k, Vector3.ZERO, 0.29, 0.095, 5, Color("#8f959b"), 1.0); put("banh_truoc", k)
	k = MeshKit.new(); FineModels.wheel(k, Vector3.ZERO, 0.29, 0.115, 5, Color("#8f959b"), 0.0); put("banh_sau", k)
	var i := 0
	for q in [[Color("#e8711a"), false, "ride", Color("#ff8a1d"), 10], [Color("#c0392b"), false, "back", Color("#f0f0f0"), 8], [Color("#3f6fa3"), false, "back", Color("#f0f0f0"), 8], [Color("#d9a5a0"), true, "back", Color("#f0f0f0"), 8], [Color("#4f7f78"), true, "back", Color("#f0f0f0"), 8]]:
		var rd := Figure.dress(q[0], q[1])
		rd.merge({"pose": q[2], "helmet": q[3], "q": q[4]}, true)
		if i == 0: rd.merge({"wear": "khoac", "under": Color("#2a2d33"), "pants": Color("#2d3440"), "low": "quan", "cut": "ngan"}, true)
		k = MeshKit.new()
		k.detail = 1.4 if i == 0 else 1.0
		Figure.add(k, Transform3D(), rd)
		put("lai" if i == 0 else "khach%d" % (i - 1), k)
		# lúc xuống xe: người lái dắt bộ tám nhịp, khách đứng chờ
		for f in range(-1, 8 if i == 0 else 0):
			rd.pose = "walk" if f >= 0 else "stand"
			rd.step = maxf(f, 0) / 8.0
			k = MeshKit.new()
			Figure.add(k, Transform3D(), rd)
			put("dat%d" % (f + 1) if i == 0 else "cho%d" % (i - 1), k)
		i += 1
	# dòng xe
	Models.detail = 0.7
	i = 0
	for c in [[Color("#1d1d1f"), Color("#2c6fbb"), Color("#f2f2f2"), false, false], [Color("#b3202a"), Color("#e67e22"), Color("#ffd24a"), true, true], [Color("#e8e6e0"), Color("#7f8c8d"), Color("#1d1d1f"), false, false],
			[Color("#2a4f9a"), Color("#c0392b"), Color("#e8a0b0"), true, true], [Color("#6d6f73"), Color("#16a085"), Color("#c0392b"), false, true], [Color("#8a1f3c"), Color("#f1c40f"), Color("#3b5998"), true, false]]:
		Models.detail = 0.7
		put("may%d" % i, arr(Models.scooter(c[0], true, c[1], c[2], c[4], Color("#8e44ad"), i % 2 == 0, c[3])))
		Models.detail = 0.5
		put("may%d_xa" % i, arr(Models.scooter(c[0], true, c[1], c[2], c[4], Color("#8e44ad"), i % 2 == 0, c[3])))
		i += 1
	Models.detail = 0.5
	put("ba_dao", arr(Models.tet_bike(true))); put("ba_quat", arr(Models.tet_bike(false))); put("ba_gac", arr(Models.tricycle()))
	Models.detail = 1.0
	put("oto", arr(Models.car(W)))
	Models.detail = 0.5
	put("oto_xa", arr(Models.car(W)))
	Models.detail = 1.0
	put("buyt", arr(Models.bus_mesh()))
	# người đi bộ: mỗi người tám nhịp bước và một dáng đứng; người ngồi ghế
	for v in 10:
		for f in range(-1, 8):
			var o := Figure.look(v / 2 + (v % 2) * 1, v % 2 == 1)
			if v >= 8:
				o = Figure.look(6, true)
				o.merge({"wear": "thun", "cut": "bui", "low": "quan", "pants": Color("#2a2426"), "shirt": [Color("#6b5a78"), Color("#8a4a4a")][v - 8], "non": true, "scarf": null}, true)
			o.q = 6
			if f >= 0:
				o.pose = "walk"
				o.step = f / 8.0
			k = MeshKit.new()
			k.detail = 0.8
			Figure.add(k, Transform3D(), o)
			if v == 9: Props.vendor_goods(k)
			put("nguoi%d_%d" % [v, f + 1], k)
		var s := Figure.look(v / 2, v % 2 == 1)
		s.pose = "stool"
		s.q = 6
		k = MeshKit.new()
		k.detail = 0.8
		Figure.add(k, Transform3D(), s)
		put("ngoi%d" % v, k)
	# cây hoa
	for kd in ["dao", "quat", "mai", "cuc", "xo_hoa", "dao_to"]:
		for v in 3:
			var m := TetPlants.mesh(kd, v, false)
			put("%s%d" % [kd, v], arr(m))
			if m.get_surface_count() > 1: put("%s%d_la" % [kd, v], arr(m, 1))
	for f in ["pho", "com", "tra", "bia", "lo_keo", "dua", "banh_chung", "rau"]: put("an_" + f, arr(Food.mesh(f)))
	k = MeshKit.new(); Food.stool(k, Transform3D(), Color("#d6342b")); put("ghe_do", k)
	k = MeshKit.new(); Food.stool(k, Transform3D(), Color("#2c6fd6")); put("ghe_xanh", k)
	k = MeshKit.new(); Food.table(k, Transform3D(), Vector2(0.9, 0.6), 0.5, Color("#3f7fd0")); put("ban", k)
	k = MeshKit.new(); FineModels.lathe(k, Transform3D(), [[0.0, 0.001], [0.0, 0.10], [0.06, 0.19], [0.22, 0.27], [0.36, 0.27], [0.52, 0.19], [0.58, 0.10], [0.58, 0.001]], W, 14); put("long_den", k)
	# công trình mốc: mỗi cái hai lưới, thân và biển chữ
	for id in CityMap.LANDMARKS:
		k = MeshKit.new()
		var sg := MeshKit.new()
		var r := RandomNumberGenerator.new()
		r.seed = hash(id)
		Landmarks.build(cbx, k, sg, id, r)
		put("moc_" + id, k)
		put("moc_" + id + "_bien", sg)
	cbx._build_bridges()
	put("cau", arr(cbx.get_node("Bridges").mesh))
	var f := FileAccess.open(dir + "/models.bin", FileAccess.WRITE)
	f.store_32(n)
	f.store_buffer(out.data_array)
	print(n, " mẫu, ", out.data_array.size() / 1024, " KB")
