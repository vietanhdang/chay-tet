class_name RealHouses
extends RefCounted
## Nhà dựng theo hình nền thật (tools/map_real.py): thân nhà là đa giác đúng như ngoài đời, cạnh giáp phố mới có
## cửa hàng, ban công, biển hiệu; hông trống có cửa sổ, tường chung với nhà bên để trơn.
## Mỗi nhà: [số tầng, kiểu (0 nhà phố, 1 nhà lớn, 2 đền chùa nhà thờ), loại từng cạnh, x0, z0, x1, z1…] (đề-xi-mét).

const STEP := 3.2
const TILE := [Color("#a8553a"), Color("#9c4d36"), Color("#b0654a"), Color("#8f4a38")]
const TOLE := [Color("#6f8fa3"), Color("#8b8f8c"), Color("#7d9a86"), Color("#a5674f"), Color("#9aa3a6")]
const CEMENT := Color("#a9a49a")
const CREAM := [Color("#ecd9a0"), Color("#e9cf8f"), Color("#efe3c2"), Color("#e6d2a8"), Color("#dfe0d8")]
const SHUT := [Color("#3f6b55"), Color("#4f7a66"), Color("#5b4632"), Color("#3f5f73")]

var by_chunk := {}       # ô phố -> [chỉ số nhà]
var trees := {}          # ô phố -> [Vector3]
var lots := {}           # ô phố -> [nhà dựng theo ảnh phố thật, xem Facades]
var shot_trees: Array = []

func _init() -> void:
	Facades.prepare()
	PhotoFront.prepare()
	var ax := Facades.axis()
	var photo := not PhotoFront.data.is_empty()      # có ảnh thật thì khỏi cần đoạn dựng tay
	for l in Facades.lots() if not photo else []:
		var k := Vector2i(floori(l.xf.origin.x / CityBuilder.CHUNK), floori(l.xf.origin.z / CityBuilder.CHUNK))
		if not lots.has(k):
			lots[k] = []
		lots[k].append(l)
	for i in CityMap.real.houses.size():
		var h: Array = CityMap.real.houses[i]
		if not photo and not ax.is_empty() and Facades.covers(ring_of(h), ax):
			continue
		var k := Vector2i(floori(h[3] * 0.1 / CityBuilder.CHUNK), floori(h[4] * 0.1 / CityBuilder.CHUNK))
		if not by_chunk.has(k):
			by_chunk[k] = []
		by_chunk[k].append(i)
	for t in CityMap.real.trees:
		var k := Vector2i(floori(t[0] / CityBuilder.CHUNK), floori(t[1] / CityBuilder.CHUNK))
		if not trees.has(k):
			trees[k] = []
		trees[k].append(Vector3(t[0], 0.0, t[1]))
	for t in PhotoFront.data.get("trees", []):
		shot_trees.append([Vector3(t[0], 0, t[1]), t[2], t[3]])
	for t in Facades.TREES if not photo and not ax.is_empty() else []:
		var p := Facades.at(ax, t[0], t[1], 5.7)
		shot_trees.append([Vector3(p.x, 0, p.y), t[2], t[3]])

static func ring_of(h: Array) -> PackedVector2Array:
	var r := PackedVector2Array()
	for i in range(3, h.size(), 2):
		r.append(Vector2(h[i], h[i + 1]) * 0.1)
	return r

func build(cb: CityBuilder, job: Dictionary, i: int) -> void:
	var h: Array = CityMap.real.houses[i]
	var ring := ring_of(h)
	var codes: String = h[2]
	var floors := int(h[0])
	var style := int(h[1])
	var rng := RandomNumberGenerator.new()
	rng.seed = i * 7919 + 17
	var kit: MeshKit = job.kit
	var dist := cb.map.district_at(ring[0])
	var pal: Array = CityBuilder.PALETTE.get(dist, CityBuilder.PALETTE.dongda)
	var col: Color = pal[rng.randi() % pal.size()]
	col = col.lerp(Color("#d9cdb4"), rng.randf_range(0.1, 0.45)).lightened(rng.randf_range(-0.08, 0.04))
	var grand := style == 1
	if grand and floors <= 6:
		col = CREAM[rng.randi() % CREAM.size()]
	var fh := 3.6 if grand else STEP
	var photo: Dictionary = PhotoFront.walls.get(i, {})
	if not photo.is_empty():      # cao đúng như trong ảnh
		floors = clampi(roundi((photo.values().max() - 0.4) / fh), 1, 6)
	var H := floors * fh + 0.4 if photo.is_empty() else float(photo.values().max())
	# mái ngói hai mái chỉ hợp nhà bốn góc, dốc về phía phố
	var tiled := ring.size() == 4 and floors <= 4 and (rng.randf() < (0.6 if dist == "phoco" else 0.3)) or style == 2
	tiled = tiled and photo.is_empty()
	var front := -1
	var best := 0.0
	var side := col.lerp(CEMENT, rng.randf_range(0.25, 0.8))
	var glassy := grand and floors >= 8
	for k in ring.size():
		var a := ring[k]
		var b := ring[(k + 1) % ring.size()]
		var l := a.distance_to(b)
		var out := Vector3(b.y - a.y, 0, a.x - b.x) / l
		var A := Vector3(a.x, 0, a.y)
		var B := Vector3(b.x, 0, b.y)
		var code := codes[k]
		if code == "P" and l > best:
			best = l
			front = k
		var up := Vector3.UP * H
		if photo.has(k):
			kit.tag = 0.2
			kit.quad_to(A, B, B + up, A + up, out, side)
			kit.tag = 0.0
			var xf := _frame((A + B) * 0.5, out)
			Houses._fade(kit, xf, Vector3(-l * 0.5, 0.178, -0.08), Vector3(l * 0.5, 0.178, -0.08), Vector3(0, 0, -1.7), 0.7)
		elif grand and code != "T" and l > 4.0:
			_grand_wall(cb, job, kit, A, B, out, floors, fh, H, col, glassy, code == "P", rng)
		elif code == "P" and l >= 2.4:
			_shop_wall(cb, job, A, B, out, floors, col, dist, pal, tiled, rng)
		else:
			kit.tag = 0.3 if code == "H" and l > 2.8 and floors > 1 else 0.2
			kit.quad_to(A, B, B + up, A + up, out, side if code != "P" else col)
			kit.tag = 0.0
	_roof(kit, ring, H, floors, tiled, maxi(front, 0), col, rng)
	if style == 0 and not tiled and rng.randf() < 0.45:
		var c := _inside(ring)
		if rng.randf() < 0.6:
			kit.cylinder(Vector3(c.x, H, c.y), 0.6, 1.3, Color("#d0d3d6"), 7)
		else:
			var d := ring[1] - ring[0]
			kit.tag = 0.2
			kit.box(Transform3D(Basis(Vector3.UP, atan2(-d.y, d.x)), Vector3(c.x, H + 1.2, c.y)), Vector3(2.4, 2.4, 2.4), side)
			kit.tag = 0.0

static func _inside(ring: PackedVector2Array) -> Vector2:
	var ids := Geometry2D.triangulate_polygon(ring)
	var best := ring[0]
	var most := 0.0
	for t in range(0, ids.size(), 3):
		var s := absf((ring[ids[t + 1]] - ring[ids[t]]).cross(ring[ids[t + 2]] - ring[ids[t]]))
		if s > most:
			most = s
			best = (ring[ids[t]] + ring[ids[t + 1]] + ring[ids[t + 2]]) / 3.0
	return best

static func _frame(p: Vector3, out: Vector3) -> Transform3D:
	## Trục của Houses: x dọc phố, z đi sâu vào trong nhà.
	return Transform3D(Basis(Vector3.UP.cross(-out), Vector3.UP, -out), p)

static func _shop_wall(cb: CityBuilder, job: Dictionary, a: Vector3, b: Vector3, out: Vector3, floors: int, col: Color, dist: String, pal: Array, tiled: bool, rng: RandomNumberGenerator) -> void:
	var l := a.distance_to(b)
	var n := maxi(1, roundi(l / 4.4)) if l > 6.4 else 1
	for k in n:
		var p := a.lerp(b, (k + 0.5) / n)
		var paint: Color = col if k == 0 else (pal[rng.randi() % pal.size()] as Color).lerp(Color("#d9cdb4"), rng.randf_range(0.1, 0.45))
		Houses.build(job.kit, job.signs, _frame(p, out), l / n, 8.0, dist, rng, CityMap.Kind.STREET, pal, cb._cell_at(job, p),
			{"floors": floors, "col": paint, "tiled": tiled})

static func _grand_wall(cb: CityBuilder, job: Dictionary, kit: MeshKit, a: Vector3, b: Vector3, out: Vector3, floors: int, fh: float, H: float, col: Color, glassy: bool, front: bool, rng: RandomNumberGenerator) -> void:
	## Mặt nhà lớn: kiểu Pháp tường vàng cửa chớp, hoặc cao ốc băng kính.
	var l := a.distance_to(b)
	var xf := _frame((a + b) * 0.5, out)
	var near: MeshKit = cb._cell_at(job, xf.origin)
	var trim := col.lerp(Color("#fbf7ea"), 0.6)
	kit.tag = 0.2
	kit.quad_to(a, b, b + Vector3.UP * H, a + Vector3.UP * H, out, col)
	kit.tag = 0.0
	Houses._fade(kit, xf, Vector3(-l * 0.5, 0.06, -0.02), Vector3(l * 0.5, 0.06, -0.02), Vector3(0, 0, -1.6), 0.6)
	var n := maxi(1, int((l - 0.8) / (3.4 if not glassy else 4.0)))
	var bay := (l - 0.8) / n
	var shut: Color = SHUT[int(absf(a.x + a.z)) % SHUT.size()]
	for f in floors:
		var y0 := f * fh + 0.4
		if f > 0:
			near.box(xf * Transform3D(Basis(), Vector3(0, y0 - 0.12, -0.08)), Vector3(l, 0.2 if f > 1 else 0.36, 0.2), trim, 0.0, true, true)
		for k in n:
			var x := (k + 0.5) * bay - (l - 0.8) * 0.5
			if f == 0 and front:
				var at := xf * Transform3D(Basis(), Vector3(x, 0, 0))
				Houses._shop(kit, at, bay - 0.7, -0.03, (rng.randi() % 4) * 0.25 + 0.12, 0.6)
				Houses._face(kit, at, Vector2(0, 1.6), Vector2(bay - 0.35, 3.2), -0.02, trim)
				continue
			var lit := 0.7 if rng.randf() < 0.4 else 0.0
			kit.tag = 1.3
			if glassy:
				Houses._window(kit, xf, Vector2(x, y0 + 1.6), Vector2(bay - 0.3, 2.4), -0.03, 0, rng.randf(), lit)
				kit.tag = 0.0
				continue
			var w := minf(1.5, bay * 0.45)
			Houses._window(kit, xf, Vector2(x, y0 + 1.6), Vector2(w, 2.2), -0.03, 1, rng.randf(), lit)
			kit.tag = 0.0
			Houses._face(kit, xf, Vector2(x, y0 + 1.6), Vector2(w + 0.36, 2.56), -0.02, trim)
			near.box(xf * Transform3D(Basis(), Vector3(x, y0 + 3.0, -0.12)), Vector3(w + 0.7, 0.12, 0.3), trim)
			if front:      # cánh chớp mở hai bên
				for s in [-1.0, 1.0]:
					near.tag = 0.6
					near.box(xf * Transform3D(Basis(), Vector3(x + s * (w * 0.75 + 0.06), y0 + 1.6, -0.06)), Vector3(w * 0.5, 2.2, 0.05), shut)
					near.tag = 0.0
	# gờ mái
	kit.box(xf * Transform3D(Basis(), Vector3(0, H - 0.1, -0.22)), Vector3(l + 0.3, 0.3, 0.5), trim, 0.0, true, true)
	kit.box(xf * Transform3D(Basis(), Vector3(0, H + 0.45, 0.12)), Vector3(l, 0.9, 0.24), col.darkened(0.04))

static func _roof(kit: MeshKit, ring: PackedVector2Array, H: float, floors: int, tiled: bool, front: int, col: Color, rng: RandomNumberGenerator) -> void:
	var ids := Geometry2D.triangulate_polygon(ring)
	if kit.foot != null and H > 3.5:      # bóng nhà: ShadeMap vẽ mỗi miếng bằng bốn góc
		for t in range(0, ids.size(), 3):
			kit.foot.append([PackedVector2Array([ring[ids[t]], ring[ids[t + 1]], ring[ids[t + 2]], ring[ids[t + 2]]]), H])
	if tiled and ring.size() == 4:
		var p: Array[Vector3] = []
		for k in 4:
			var q := ring[(front + k) % 4]
			p.append(Vector3(q.x, H, q.y))
		# cạnh p0-p1 giáp phố: sống mái chạy song song với phố, đua ra ngoài một chút
		var run := minf(p[0].distance_to(p[3]), p[1].distance_to(p[2]))
		var up := Vector3.UP * clampf(run * 0.22, 0.8, 3.2)
		var m0 := (p[0] + p[3]) * 0.5 + up
		var m1 := (p[1] + p[2]) * 0.5 + up
		var eave := ((p[0] - p[3]).normalized() * 0.5 + Vector3.DOWN * 0.2)
		var tc: Color = TILE[rng.randi() % TILE.size()]
		kit.tag = 0.8
		kit.quad_to(p[0] + eave, p[1] + eave, m1, m0, Vector3.UP, tc)
		kit.quad_to(p[3], p[2], m1, m0, Vector3.UP, tc.darkened(0.06))
		kit.tag = 0.2
		for e in [[p[0], p[3], m0], [p[1], p[2], m1]]:      # hai đầu hồi
			kit.tri(e[0], e[1], e[2], col)
			kit.tri(e[1], e[0], e[2], col)
		kit.tag = 0.0
		return
	var tole := rng.randf() < 0.45 and floors < 7
	var c: Color = TOLE[rng.randi() % TOLE.size()] if tole else Color("#b5aea1").lerp(col, 0.2)
	kit.tag = 0.6 if tole else 0.2
	for t in range(0, ids.size(), 3):
		var q: Array[Vector3] = []
		for m in 3:
			q.append(Vector3(ring[ids[t + m]].x, H, ring[ids[t + m]].y))
		if (q[1] - q[0]).cross(q[2] - q[0]).y > 0.0:
			kit.tri(q[0], q[1], q[2], c)
		else:
			kit.tri(q[0], q[2], q[1], c)
	kit.tag = 0.0

func plant(job: Dictionary, k: Vector2i) -> void:
	for t in shot_trees:
		if Vector2i(floori(t[0].x / CityBuilder.CHUNK), floori(t[0].z / CityBuilder.CHUNK)) == k:
			job.solid.tree(t[0], t[1], t[2], job.rng)
			job.kit.pool(Vector3(t[0].x, 0.17, t[0].z), 1.4, 0.5)
	## Cây đúng chỗ ngoài đời; ven Hồ Gươm phần lớn là cây già tán rộng.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(k) + 5
	for p: Vector3 in trees.get(k, []):
		var big := rng.randf() < 0.35
		job.solid.tree(p, rng.randf_range(9.0, 13.0) if big else rng.randf_range(6.0, 9.0), rng.randf_range(9.0, 13.0) if big else rng.randf_range(6.0, 8.5), rng)
		job.kit.pool(Vector3(p.x, 0.17, p.z), 1.6, 0.5)

func tree_near(p: Vector3, r: float) -> bool:
	var k := Vector2i(floori(p.x / CityBuilder.CHUNK), floori(p.z / CityBuilder.CHUNK))
	return trees.get(k, []).any(func(q: Vector3): return Vector2(q.x - p.x, q.z - p.z).length() < r)

static func _off_road(cb: CityBuilder, ring: PackedVector2Array) -> Array:
	## Cắt bỏ phần đè lên lòng đường.
	var parts: Array = [ring]
	var box := CityMap._bounds(ring)
	for ed in cb.map.edges:
		var a := Vector2(cb.map.nodes[ed.a].x, cb.map.nodes[ed.a].z)
		var b := Vector2(cb.map.nodes[ed.b].x, cb.map.nodes[ed.b].z)
		var half := CityMap.road_w(ed) * 0.5 + 0.1
		if not Rect2(a, Vector2.ZERO).expand(b).grow(half).intersects(box):
			continue
		var strip: PackedVector2Array = Geometry2D.offset_polyline(PackedVector2Array([a, b]), half, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)[0]
		var next: Array = []
		for part in parts:
			next.append_array(CityMap._clip_no_hole(part, strip))
		parts = next
	return parts

static func park(kit: MeshKit, cb: CityBuilder) -> void:
	## Bãi cỏ, bồn hoa và lối đi lát gạch quanh hồ, trong vườn hoa.
	for pass_i in [2, 0, 1]:
		for g in CityMap.real.grass:
			if int(g[0]) == pass_i:
				var y: float = {2: 0.06, 0: 0.12, 1: 0.2}[pass_i]
				kit.tag = 0.7 if pass_i == 2 else 0.0
				for part in _off_road(cb, _points(g)):
					cb._flat(kit, part, y, [Color("#56703c"), Color("#a8483c"), Color("#b3aa98")][pass_i])
	kit.tag = 0.7
	for g in CityMap.real.paths:
		var rings: Array = [_points(g)]
		if int(g[0]) > 0:
			rings = Geometry2D.offset_polyline(rings[0], float(g[0]) * 0.05, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)
		for ring in rings:
			if Geometry2D.is_polygon_clockwise(ring) and int(g[0]) > 0:
				continue      # lòng của lối đi khép vòng
			for part in _off_road(cb, ring):
				cb._flat(kit, part, 0.15, Color("#bdb4a2"))
	kit.tag = 0.0

static func _points(g: Array) -> PackedVector2Array:
	var r := PackedVector2Array()
	for i in range(1, g.size(), 2):
		r.append(Vector2(g[i], g[i + 1]) * 0.1)
	return r
