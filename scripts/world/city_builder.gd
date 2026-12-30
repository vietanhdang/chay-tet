class_name CityBuilder
extends Node3D
## Dựng thành phố: nền, sông hồ, mặt đường, cầu (dựng một lần),
## và các khu nhà ống dựng dần theo ô 140 m quanh người chơi.

const CHUNK := 140.0
var load_r := 470.0

var map: CityMap
var mat_city: ShaderMaterial
var mat_road: ShaderMaterial
var mat_sign: ShaderMaterial
var mat_shade: ShaderMaterial
var mat_leaf: ShaderMaterial
var shade: ShadeMap      # bóng nhà tính sẵn cho cả khu
var mat_water: StandardMaterial3D
var mat_lake: Material

var chunks := {}            # Vector2i -> Node3D
var queue: Array[Vector2i] = []
var sides_by_chunk := {}    # Vector2i -> [[edge, side], ...]
var landmarks_by_chunk := {}
var reserved: Array[Rect2] = []
var potholes: Array[Vector3] = []
var covers: Array[Vector3] = []      # nắp cống
var patches: Array = []               # miếng vá: [tâm, hướng, rộng, dài]
var lamps: Array[Vector3] = []
var lights_nodes: Array[int] = []      # nút có đèn giao thông
var stats := {"chunks_built": 0, "last_build_ms": 0.0}
var _focus := Vector3.ZERO
var tet: TetDecor
var photos: PhotoFront      # lớp ảnh chụp thật của vài phố, không có tệp ảnh thì null
var real: RealHouses      # nhà dựng theo hình nền thật; null thì xếp nhà ống tự do như bản đồ cũ
signal chunk_built(key: Vector2i)

const PALETTE := {
	"phoco": [Color("#e9cb86"), Color("#dfb574"), Color("#f1e4c4"), Color("#d8a77c"), Color("#e9dab4"), Color("#c3b7a2"), Color("#a9b8a6")],
	"dongda": [Color("#ecdfc2"), Color("#f3ead3"), Color("#cddad8"), Color("#e9cdbf"), Color("#ddd8cb"), Color("#f0d29c"), Color("#c6d4c0")],
	"badinh": [Color("#f1e7cb"), Color("#f2dba6"), Color("#dbdfd7"), Color("#ebd3c3"), Color("#d3dbc9"), Color("#eac37d")],
	"caugiay": [Color("#e1e5e8"), Color("#ece7dc"), Color("#cdd7de"), Color("#f1e6d1"), Color("#dad6d1"), Color("#d9c3ae")],
	"thanhxuan": [Color("#f0dbb5"), Color("#eaeef0"), Color("#efd0cb"), Color("#cfe2da"), Color("#f7e6b6"), Color("#d9d6e6"), Color("#eae5d7")],
	"giaiphong": [Color("#e9dcc0"), Color("#e0e0d7"), Color("#eed6ba"), Color("#cfdce3"), Color("#ebddb5")],
	"tayho": [Color("#f3ecdd"), Color("#ead7bb"), Color("#dae5d4"), Color("#f4e3ce"), Color("#d5b795")],
	"donganh": [Color("#ddd8cc"), Color("#d4ccba"), Color("#e8dfd0"), Color("#c0cacd")],
	"longbien": [Color("#eadec2"), Color("#ddd6ca"), Color("#f0e0c8"), Color("#cfd9d5"), Color("#d9b58f")],
}

func setup(m: CityMap) -> void:
	map = m
	shade = ShadeMap.new()
	add_child(shade)
	if CityMap.real.has("houses"):
		real = RealHouses.new()
		if not PhotoFront.data.is_empty():
			photos = PhotoFront.new()
			add_child(photos)
	_make_materials()
	_reserve_landmarks()
	_index_frontages()
	_pick_lights()
	_make_potholes()
	_build_ground_and_water()
	_build_roads()
	_build_bridges()
	tet = TetDecor.new()
	add_child(tet)
	tet.setup(self)

# ------------------------------------------------------------------ vật liệu
func _make_materials() -> void:
	mat_city = ShaderMaterial.new()
	mat_city.shader = Gfx.shader("res://shaders/city.gdshader")
	mat_city.set_shader_parameter("wall_tex", load("res://assets/textures/nha_vua.jpg"))
	mat_city.set_shader_parameter("has_tex", 1.0)
	mat_city.set_shader_parameter("tuong_tex", load("res://assets/pho/tuong.jpg"))
	mat_city.set_shader_parameter("via_tex", load("res://assets/pho/via.jpg"))
	mat_road = ShaderMaterial.new()
	mat_road.shader = Gfx.shader("res://shaders/road.gdshader")
	mat_road.set_shader_parameter("asphalt", load("res://assets/pho/nhua.jpg"))
	mat_sign = ShaderMaterial.new()
	mat_sign.shader = load("res://shaders/sign.gdshader")
	mat_shade = ShaderMaterial.new()
	mat_shade.shader = load("res://shaders/shade.gdshader")
	mat_shade.render_priority = -1
	mat_leaf = ShaderMaterial.new()
	mat_leaf.shader = Gfx.shader("res://shaders/la.gdshader")
	mat_leaf.set_shader_parameter("leaf_tex", load("res://assets/pho/la.png"))
	mat_water = StandardMaterial3D.new()
	mat_water.albedo_color = Color("#8a6a4a")
	mat_water.roughness = 0.18
	mat_water.metallic_specular = 0.7
	if real != null:
		mat_lake = ShaderMaterial.new()
		mat_lake.shader = load("res://shaders/ho.gdshader")
	else:
		mat_lake = StandardMaterial3D.new()
		mat_lake.albedo_color = Color("#4f6f63")
		mat_lake.roughness = 0.12
		mat_lake.metallic_specular = 0.7

func set_sign_texture(t: Texture2D) -> void:
	mat_sign.set_shader_parameter("atlas", t)

func set_night(f: float, wet: float) -> void:
	mat_city.set_shader_parameter("night", f)
	mat_city.set_shader_parameter("wet", wet)
	mat_road.set_shader_parameter("night", f)
	mat_road.set_shader_parameter("wet", wet)
	mat_sign.set_shader_parameter("night", f)
	if photos:
		photos.set_night(f)
	mat_leaf.set_shader_parameter("night", f)

# ------------------------------------------------------------------ chuẩn bị
const LM_SIZE := {"busstation": Vector2(90, 70), "station": Vector2(100, 34), "market": Vector2(70, 50),
	"flowers": Vector2(60, 40), "hospital": Vector2(70, 50), "offices": Vector2(50, 40), "tower": Vector2(34, 30),
	"factory": Vector2(110, 70)}
var lots := {}       # id -> {center, out, scale}: chỗ đặt công trình, không lấn đường nào

func _reserve_landmarks() -> void:
	for id in CityMap.LANDMARKS:
		if not map.landmark_here(id):
			continue
		var lm: Dictionary = CityMap.LANDMARKS[id]
		var c := map.landmark_pos(id)
		if LM_SIZE.has(lm.kind):
			var lot := _find_lot(id, LM_SIZE[lm.kind])
			lots[id] = lot
			c = lot.center
			var s: Vector2 = LM_SIZE[lm.kind] * lot.scale
			var ax: Vector3 = lot.out
			# hộp bao theo trục của khuôn viên đã xoay
			var w: float = absf(ax.z) * s.x + absf(ax.x) * s.y
			var h: float = absf(ax.x) * s.x + absf(ax.z) * s.y
			reserved.append(Rect2(Vector2(c.x - w * 0.5, c.z - h * 0.5), Vector2(w, h)))
		var key := _chunk_key(c)
		if not landmarks_by_chunk.has(key):
			landmarks_by_chunk[key] = []
		landmarks_by_chunk[key].append(id)

func _find_lot(id: String, size: Vector2) -> Dictionary:
	## Thử các đoạn đường quanh mốc, hai bên lề, thu nhỏ dần công trình
	## cho tới khi cả khuôn viên nằm gọn trong ô phố. Khách sẽ đứng ngay trước cửa.
	var p := map.landmark_pos(id)
	var best := {}
	var best_cost := INF
	for e in map.edges.size():
		var ed: Dictionary = map.edges[e]
		if ed.hidden or ed.kind == CityMap.Kind.BRIDGE:
			continue
		var a: Vector3 = map.nodes[ed.a]
		var b: Vector3 = map.nodes[ed.b]
		if ((a + b) * 0.5).distance_to(p) > 230.0:
			continue
		for sc in [1.0, 0.85, 0.7, 0.55, 0.45]:
			for side in [-1.0, 1.0]:
				for t in [0.5, 0.4, 0.6, 0.3, 0.7]:
					var out: Vector3 = map.edge_dir(e).cross(Vector3.UP) * side
					var road := a.lerp(b, t)
					var center: Vector3 = road + out * (map.half_corridor(e) + 1.0 + size.y * 0.5 * sc)
					var cost: float = center.distance_to(p) + (1.0 - sc) * 160.0
					if cost < best_cost and _lot_clear(center, out, size * sc):
						best_cost = cost
						best = {"center": center, "out": out, "scale": sc}
						map.landmark_curb[id] = {"pos": road + out * (CityMap.road_w(ed) * 0.5 + 1.0),
							"road": road + out * (CityMap.road_w(ed) * 0.5 - 1.6), "edge": e, "side": side}
	if best.is_empty():
		push_warning("không có chỗ cho " + id)
		best = {"center": p, "out": Vector3.BACK, "scale": 0.4}
	return best

func _lot_clear(c: Vector3, out: Vector3, s: Vector2) -> bool:
	var x := Vector3.UP.cross(out)
	for i in 7:
		for j in 7:
			var q := c + x * s.x * (i / 6.0 - 0.5) + out * s.y * (j / 6.0 - 0.5)
			if map.is_drivable(q, 0.0) or map.is_water(Vector2(q.x, q.z), 2.0):
				return false
			for r in reserved:
				if r.has_point(Vector2(q.x, q.z)):
					return false
	return true

func _landmark_lot_center(id: String) -> Vector3:
	return lots[id].center if lots.has(id) else map.landmark_pos(id)

func _chunk_key(p: Vector3) -> Vector2i:
	return Vector2i(floor(p.x / CHUNK), floor(p.z / CHUNK))

func chunk_center(k: Vector2i) -> Vector3:
	return Vector3((k.x + 0.5) * CHUNK, 0, (k.y + 0.5) * CHUNK)

func _index_frontages() -> void:
	for e in map.edges.size():
		var ed: Dictionary = map.edges[e]
		if ed.kind == CityMap.Kind.BRIDGE:
			continue
		var mid: Vector3 = (map.nodes[ed.a] + map.nodes[ed.b]) * 0.5
		var key := _chunk_key(mid)
		if not sides_by_chunk.has(key):
			sides_by_chunk[key] = []
		sides_by_chunk[key].append(e)

func _pick_lights() -> void:
	for n in map.nodes.size():
		if map.node_land[n] == 1 and map.degree(n) >= 3 and map.node_has_main(n):
			var has_alley := false
			for e in map.adj[n]:
				if map.edges[e].kind == CityMap.Kind.ALLEY:
					has_alley = true
			if not has_alley:
				lights_nodes.append(n)

func road_grade(e: int) -> int:
	## 0 đẹp, 1 thường, 2 xấu. Tính theo tên phố nên cả phố cùng một chất lượng. Phố lớn hầu hết đẹp, ngõ cũ hay xấu.
	var ed: Dictionary = map.edges[e]
	var h := CityMap.hash01(absi(hash(ed.name)) % 9973, 3, 17)
	var cut: Array = {CityMap.Kind.MAIN: [0.72, 0.95], CityMap.Kind.STREET: [0.45, 0.8], CityMap.Kind.ALLEY: [0.3, 0.65]}.get(ed.kind, [1.0, 1.0])
	return 0 if h < cut[0] else (1 if h < cut[1] else 2)

func _make_potholes() -> void:
	## Phố đẹp gần như phẳng lì, phố thường lác đác, phố xấu có từng cụm ổ gà; luôn chừa lối để lách.
	var rng := RandomNumberGenerator.new()
	rng.seed = 2027
	for e in map.edges.size():
		var ed: Dictionary = map.edges[e]
		if ed.kind == CityMap.Kind.BRIDGE:
			continue
		var g := road_grade(e)
		var a: Vector3 = map.nodes[ed.a]
		var dir := map.edge_dir(e)
		var right := dir.cross(Vector3.UP)
		var w: float = CityMap.road_w(ed)
		if g > 0:
			var s := rng.randf_range(18.0, 90.0 if g == 1 else 40.0)
			while s < ed.len - 16.0:
				var side := rng.randf_range(-0.38, 0.38)
				for k in (1 if g == 1 else rng.randi_range(2, 4)):      # một cụm nằm về một bên đường
					var q := s + k * rng.randf_range(1.6, 3.0)
					if q < ed.len - 14.0:
						potholes.append(a + dir * q + right * clampf(side + rng.randf_range(-0.1, 0.1), -0.42, 0.42) * w)
				s += rng.randf_range(90.0, 220.0) if g == 1 else rng.randf_range(45.0, 100.0)
			s = rng.randf_range(10.0, 50.0)
			while s < ed.len - 12.0:
				patches.append([a + dir * s + right * rng.randf_range(-0.35, 0.35) * w, dir, rng.randf_range(0.7, 1.7), rng.randf_range(1.5, 4.5)])
				s += rng.randf_range(60.0, 140.0) if g == 1 else rng.randf_range(18.0, 50.0)
		# nắp cống chạy thẳng hàng dọc một bên đường, phố nào cũng có
		if ed.kind != CityMap.Kind.ALLEY:
			var line: float = [-0.3, 0.24, 0.33][absi(hash(ed.name)) % 3]
			var s := rng.randf_range(16.0, 45.0)
			while s < ed.len - 14.0:
				covers.append(a + dir * s + right * line * w)
				s += rng.randf_range(48.0, 72.0)

func _blob(kit: MeshKit, c: Vector3, r: float, col: Color, seed_v: int, rough: float, n: int = 9) -> void:
	var pts: Array[Vector3] = []
	for i in n:
		var k := r * (1.0 - rough * CityMap.hash01(seed_v, i, 5))
		pts.append(c + Vector3(cos(TAU * i / n) * k, 0, sin(TAU * i / n) * k))
	for i in range(1, n - 1, 2):
		kit.quad_to(pts[0], pts[(i + 2) % n], pts[i + 1], pts[i], Vector3.UP, col)

func _road_wear(kit: MeshKit) -> void:
	for p in patches:
		var f: Vector3 = p[1] * p[3] * 0.5
		var rr: Vector3 = p[1].cross(Vector3.UP) * p[2] * 0.5
		var c: Vector3 = p[0] + Vector3.UP * 0.034
		kit.quad_to(c - f - rr, c - f + rr, c + f + rr, c + f - rr, Vector3.UP, Color("#4b4744").lerp(Color("#625c56"), CityMap.hash01(int(c.x), int(c.z), 9)))
	for p in potholes:
		var h := int(p.x * 7.0) + int(p.z * 13.0)
		var r := 0.55 + 0.25 * CityMap.hash01(h, 1, 3)
		_blob(kit, p + Vector3.UP * 0.036, r * 1.25, Color("#8a8173"), h, 0.3)      # mép nhựa vỡ, lộ đá
		_blob(kit, p + Vector3.UP * 0.040, r, Color("#5a5046"), h + 1, 0.3)
		_blob(kit, p + Vector3(0.05, 0.044, 0.04), r * 0.62, Color("#3a342c"), h + 2, 0.35)
	for p in covers:
		_blob(kit, p + Vector3.UP * 0.036, 0.52, Color("#918d85"), 0, 0.0, 13)
		_blob(kit, p + Vector3.UP * 0.041, 0.43, Color("#575552"), 0, 0.0, 13)
		for k in 3:
			var c: Vector3 = p + Vector3((k - 1) * 0.2, 0.046, 0)
			kit.quad_to(c + Vector3(-0.03, 0, 0.26), c + Vector3(0.03, 0, 0.26), c + Vector3(0.03, 0, -0.26), c + Vector3(-0.03, 0, -0.26), Vector3.UP, Color("#a5a199"))

# ------------------------------------------------------------------ nền, sông, hồ
func _build_ground_and_water() -> void:
	if not CityMap.real.is_empty():
		_build_real_ground()
		return
	var kit := MeshKit.new()
	var cell := 20.0
	var x0 := -1000.0
	var z0 := -1560.0
	var nx := 140
	var nz := 125
	var water := PackedByteArray()
	water.resize(nx * nz)
	for j in nz:
		for i in nx:
			var p := Vector2(x0 + (i + 0.5) * cell, z0 + (j + 0.5) * cell)
			water[j * nx + i] = 1 if CityMap.is_water(p, -4.0) else 0
	for j in nz:
		for i in nx:
			if water[j * nx + i] == 1:
				continue
			var px := x0 + i * cell
			var pz := z0 + j * cell
			var p2 := Vector2(px + cell * 0.5, pz + cell * 0.5)
			var col := _ground_color(p2)
			kit.quad(Vector3(px, 0, pz + cell), Vector3(px + cell, 0, pz + cell), Vector3(px + cell, 0, pz), Vector3(px, 0, pz), col)
			# kè bờ: tường thẳng xuống nước
			var stone := Color("#8d8a80")
			if i + 1 < nx and water[j * nx + i + 1] == 1:
				kit.quad_to(Vector3(px + cell, -1.4, pz + cell), Vector3(px + cell, -1.4, pz), Vector3(px + cell, 0, pz), Vector3(px + cell, 0, pz + cell), Vector3.RIGHT, stone)
			if i > 0 and water[j * nx + i - 1] == 1:
				kit.quad_to(Vector3(px, -1.4, pz), Vector3(px, -1.4, pz + cell), Vector3(px, 0, pz + cell), Vector3(px, 0, pz), Vector3.LEFT, stone)
			if j + 1 < nz and water[(j + 1) * nx + i] == 1:
				kit.quad_to(Vector3(px, -1.4, pz + cell), Vector3(px + cell, -1.4, pz + cell), Vector3(px + cell, 0, pz + cell), Vector3(px, 0, pz + cell), Vector3.BACK, stone)
			if j > 0 and water[(j - 1) * nx + i] == 1:
				kit.quad_to(Vector3(px + cell, -1.4, pz), Vector3(px, -1.4, pz), Vector3(px, 0, pz), Vector3(px + cell, 0, pz), Vector3.FORWARD, stone)
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = kit.to_mesh()
	ground.material_override = mat_city
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	# mặt nước sông (nâu đỏ phù sa) nằm thấp hơn nền
	var river := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(3200, 3000)
	river.mesh = pm
	river.position = Vector3(100, -1.0, -400)
	river.material_override = mat_water
	river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(river)
	# hồ: mặt nước xanh hơn
	for l in CityMap.LAKES:
		var lk := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.0
		cm.bottom_radius = 1.0
		cm.height = 0.1
		cm.radial_segments = 40
		lk.mesh = cm
		lk.scale = Vector3(l.r.x + 6, 1, l.r.y + 6)
		lk.position = Vector3(l.c.x, -0.85, l.c.y)
		lk.material_override = mat_lake
		lk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lk)
	_build_lake_decor()

func _build_real_ground() -> void:
	## Nền và mặt nước theo đúng đường bờ thật: ô nền nào chạm nước thì cắt theo bờ.
	var kit := MeshKit.new()
	var cell := 20.0
	var area := map.area_rect().grow(340.0)      # nền trải xa hơn tầm nhìn để không lộ mép
	for j in int(area.size.y / cell):
		for i in int(area.size.x / cell):
			var r := Rect2(area.position + Vector2(i, j) * cell, Vector2(cell, cell))
			var q := r.end
			var col := _ground_color(r.get_center())
			var parts: Array = [PackedVector2Array([r.position, Vector2(q.x, r.position.y), q, Vector2(r.position.x, q.y)])]
			var cut := false
			for w in CityMap.water:
				if not w.box.intersects(r):
					continue
				cut = true
				var next: Array = []
				for part in parts:
					next.append_array(Geometry2D.clip_polygons(part, w.ring))
				parts = next
			if not cut:
				kit.quad(Vector3(r.position.x, 0, q.y), Vector3(q.x, 0, q.y), Vector3(q.x, 0, r.position.y), Vector3(r.position.x, 0, r.position.y), col)
				continue
			for part in parts:
				_flat(kit, part, 0.0, col)
	# kè đá thẳng xuống nước, có gờ trên mép
	var stone := Color("#8d8a80")
	for w in CityMap.water:
		for i in w.ring.size():
			var a := Vector3(w.ring[i - 1].x, 0, w.ring[i - 1].y)
			var b := Vector3(w.ring[i].x, 0, w.ring[i].y)
			if not area.has_point(w.ring[i]) and not area.has_point(w.ring[i - 1]) or a.distance_to(b) < 0.05:
				continue
			var inward := (b - a).normalized().cross(Vector3.UP)
			var mid := Vector2(a.x + b.x, a.z + b.z) * 0.5
			var across := Vector2(inward.x, inward.z) * 0.2
			if CityMap.is_water(mid + across) and CityMap.is_water(mid - across):
				continue      # mép chẻ đôi giữa hồ, hai bên đều là nước
			var probe := (a + b) * 0.5 + inward * 0.2
			if not Geometry2D.is_point_in_polygon(Vector2(probe.x, probe.z), w.ring):
				inward = -inward
			var drop := Vector3.DOWN * 1.4
			kit.quad_to(a + drop, b + drop, b, a, inward, stone)
			if not w.river:
				kit.box(Transform3D(Basis(Vector3.UP, atan2(b.x - a.x, b.z - a.z)), (a + b) * 0.5 + Vector3.UP * 0.12), Vector3(0.5, 0.24, a.distance_to(b) + 0.3), Color("#b8b3a6"))
	if real != null:
		RealHouses.park(kit, self)
	_still(kit, "Ground", mat_city)
	for river in [true, false]:
		var wk := MeshKit.new()
		for w in CityMap.water:
			if w.river == river:
				_flat(wk, w.ring, -0.9, Color.WHITE)
		if not wk.is_empty():
			_still(wk, "River" if river else "Lakes", mat_water if river else mat_lake)
	if real != null:
		RealMarks.build(self)
	else:
		_build_real_lake_decor()

func _still(kit: MeshKit, title: String, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = title
	mi.mesh = kit.to_mesh()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _flat(kit: MeshKit, ring: PackedVector2Array, y: float, col: Color) -> void:
	## Trải phẳng một đa giác, mặt trước hướng lên trời.
	var ids := Geometry2D.triangulate_polygon(ring)
	for k in range(0, ids.size(), 3):
		var p: Array[Vector3] = []
		for m in 3:
			p.append(Vector3(ring[ids[k + m]].x, y, ring[ids[k + m]].y))
		if (p[1] - p[0]).cross(p[2] - p[0]).y > 0.0:
			kit.tri(p[0], p[1], p[2], col)
		else:
			kit.tri(p[0], p[2], p[1], col)

func _build_real_lake_decor() -> void:
	# Hồ Gươm: Tháp Rùa và đền Ngọc Sơn đúng chỗ ngoài đời, cầu Thê Húc bắc sang bờ đông
	var kit := MeshKit.new()
	var tr: Array = CityMap.real.decor.thaprua
	var isl := Vector3(tr[0], -1.0, tr[1])
	kit.cylinder(isl, 7.0, 1.2, Color("#6f8f4f"), 14)
	var y := 0.2
	for f in [Vector3(5.0, 3.0, 3.8), Vector3(4.0, 2.4, 3.0), Vector3(2.6, 2.0, 2.2)]:
		kit.boxp(isl + Vector3(0, y + 1.0 + f.y * 0.5, 0), f, Color("#cfc8b4"))
		for s in [-1.0, 1.0]:      # ô cửa vòm tối trên hai mặt dài
			for k in [-1.0, 0.0, 1.0]:
				kit.boxp(isl + Vector3(k * f.x * 0.3, y + 1.0 + f.y * 0.42, s * f.z * 0.5), Vector3(f.x * 0.17, f.y * 0.55, 0.06), Color("#4b463c"))
		y += f.y
		kit.boxp(isl + Vector3(0, y + 1.06, 0), Vector3(f.x + 0.5, 0.18, f.z + 0.5), Color("#a59d88"))
	kit.prism_roof(Transform3D(Basis(), isl + Vector3(0, y + 1.1, 0)), Vector3(2.6, 1.2, 2.4), Color("#8d8573"))
	kit.leaf = MeshKit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 36
	kit.tree(isl + Vector3(5, 1.1, 1.5), 4.0, 4.0, rng)
	var ns: Array = CityMap.real.decor.ngocson
	var den := Vector3(ns[0], -1.0, ns[1])
	kit.cylinder(den, 10.0, 1.2, Color("#7b8f5a"), 18)
	kit.boxp(den + Vector3(0, 3.0, 0), Vector3(9.0, 3.6, 6.0), Color("#c9a873"))
	kit.prism_roof(Transform3D(Basis(), den + Vector3(0, 4.8, 0)), Vector3(10.6, 2.6, 7.6), Color("#8a4a35"))
	for p in [Vector3(-7, 1.1, 4.5), Vector3(5.5, 1.1, -6.5), Vector3(-5, 1.1, -7)]:
		kit.tree(den + p, 5.5, 6.0, rng)
	var shore := Vector2(ns[0], ns[1])
	while CityMap.is_water(shore) and shore.x < ns[0] + 120.0:
		shore.x += 1.0
	var from := Vector3(ns[0] + 8.5, 0.1, ns[1])
	var span := shore.x + 1.0 - from.x
	if span > 4.0:      # cầu gỗ đỏ cong
		var n := int(span / 1.6)
		for k in n:
			var t := (k + 0.5) / n
			var c := from + Vector3(t * span, 1.5 * sin(t * PI), 0)
			var tilt := Basis(Vector3.BACK, atan(1.5 * PI / span * cos(t * PI)))
			kit.box(Transform3D(tilt, c), Vector3(span / n + 0.1, 0.22, 2.4), Color("#c2272d"))
			for s in [-1.0, 1.0]:
				kit.box(Transform3D(tilt, c + Vector3(0, 0.95, s * 1.15)), Vector3(span / n + 0.1, 0.12, 0.12), Color("#d8322f"))
				kit.boxp(c + Vector3(0, 0.5, s * 1.15), Vector3(0.12, 0.9, 0.12), Color("#b5222a"))
				if k % 3 == 1:
					kit.boxp(c + Vector3(0, -1.0, s * 1.0), Vector3(0.2, 2.0, 0.2), Color("#8f1d22"))
	var mi := MeshInstance3D.new()
	mi.name = "HoGuom"
	mi.mesh = kit.to_mesh()
	mi.material_override = mat_city
	add_child(mi)
	_still(kit.leaf, "HoGuomCay", mat_leaf)

func _ground_color(p: Vector2) -> Color:
	var d := map.district_at(p)
	var dr := CityMap.dist_to_river(p)
	if dr < (CityMap.RIVER_W * 0.5 if CityMap.real.is_empty() else 0.0) + 40.0:
		return Color("#9e9a78") # bãi bờ sông
	match d:
		"tayho":
			return Color("#7f9a5c")
		"donganh":
			return Color("#8aa060") if CityMap.hash01(int(p.x / 60), int(p.y / 60), 3) > 0.4 else Color("#a6a07a")
		"longbien":
			return Color("#8f9a6a")
	return Color("#8e8a80")

func _build_lake_decor() -> void:
	# Hồ Gươm: tháp nhỏ trên đảo và cầu gỗ đỏ, dựng cách điệu
	var kit := MeshKit.new()
	var c: Vector2 = CityMap.LAKES[1].c
	var isl := Vector3(c.x + 6, -0.8, c.y + 12)
	kit.cylinder(isl, 6.0, 1.0, Color("#6f8f4f"), 10)
	kit.boxp(isl + Vector3(0, 2.6, 0), Vector3(3.6, 3.2, 3.6), Color("#cfc8b4"))
	kit.boxp(isl + Vector3(0, 4.9, 0), Vector3(2.8, 1.6, 2.8), Color("#cfc8b4"))
	kit.boxp(isl + Vector3(0, 6.1, 0), Vector3(2.0, 1.0, 2.0), Color("#cfc8b4"))
	kit.blob(isl + Vector3(3, 2.2, 2), 2.2, Color("#4f7a3f"))
	# cầu đỏ cong nối ra đền phía bắc hồ
	var b0 := Vector3(c.x - 30, 0.0, c.y - 60)
	for k in 8:
		var t := k / 7.0
		var p := b0 + Vector3(t * 24.0, 1.2 * sin(t * PI), 10.0 * t)
		kit.boxp(p, Vector3(3.6, 0.3, 2.4), Color("#c2272d"), atan2(24.0, 10.0))
	var mi := MeshInstance3D.new()
	mi.mesh = kit.to_mesh()
	mi.material_override = mat_city
	add_child(mi)

# ------------------------------------------------------------------ mặt đường
func arm_trim(e: int, n: int) -> float:
	## Từ tâm nút n phải lùi bao xa thì mặt đường e mới hết chồng lên các nhánh khác.
	var r := node_radius(n)
	if CityMap.real.is_empty() or map.is_bend(n):
		return r
	if _trims.has(Vector2i(e, n)):
		return _trims[Vector2i(e, n)]
	var d := (map.nodes[map.other(e, n)] - map.nodes[n]).normalized()
	for f in map.adj[n]:
		if f == e:
			continue
		var o := (map.nodes[map.other(f, n)] - map.nodes[n]).normalized()
		var ang := d.angle_to(o)
		if ang < 2.6:      # hai nhánh gần thẳng hàng thì mép đường không cắt nhau
			r = maxf(r, (map.half_corridor(f) + map.half_corridor(e) * cos(ang)) / maxf(0.2, sin(ang)))
	r = minf(r, minf(32.0, map.edges[e].len * 0.45))
	_trims[Vector2i(e, n)] = r
	return r

var _trims := {}

func _bend_side(e: int, n: int, side: float) -> float:
	## Ở khúc cua, dãy nhà phía trong phải bắt đầu muộn hơn, phía ngoài kéo dài ra cho kín góc.
	if not map.is_bend(n):
		return arm_trim(e, n)
	var f: int = map.adj[n][0] if map.adj[n][1] == e else map.adj[n][1]
	var d := (map.nodes[map.other(e, n)] - map.nodes[n]).normalized()
	var o := (map.nodes[map.other(f, n)] - map.nodes[n]).normalized()
	var turn := PI - d.angle_to(o)
	var out := map.edge_dir(e).cross(Vector3.UP) * side
	var inset := map.half_corridor(e) * tan(minf(turn, 2.2) * 0.5)
	return minf(inset + 1.0, map.edges[e].len * 0.45) if out.dot(o) > 0.0 else -minf(inset, 9.0)

func _road_side(e: int, n: int) -> Vector3:
	## Hướng ngang của mặt đường ở đầu n: khúc cua thì lấy đường phân giác để hai đoạn khít nhau.
	var dir := map.edge_dir(e)
	if not map.is_bend(n):
		return dir.cross(Vector3.UP)
	var f: int = map.adj[n][0] if map.adj[n][1] == e else map.adj[n][1]
	var o := (map.nodes[map.other(f, n)] - map.nodes[n]).normalized()
	var on := -o if map.edges[e].a == n else o      # hướng đi tiếp theo chiều a -> b
	var mid := (dir + on).normalized()
	return mid.cross(Vector3.UP) / maxf(0.45, mid.dot(dir)) if mid != Vector3.ZERO else dir.cross(Vector3.UP)

func node_radius(n: int) -> float:
	if map.is_bend(n):
		return 0.0
	var r := 0.0
	for e in map.adj[n]:
		r = max(r, map.half_corridor(e))
	return r

func _build_roads() -> void:
	var kit := MeshKit.new()
	var walk := MeshKit.new()
	var tile := Color("#b9b2a3")
	var curb := Color("#d8d4c8")
	for e in map.edges.size():
		var ed: Dictionary = map.edges[e]
		var a: Vector3 = map.nodes[ed.a]
		var b: Vector3 = map.nodes[ed.b]
		var dir := (b - a).normalized()
		var right := dir.cross(Vector3.UP)
		var w: float = CityMap.road_w(ed) * 0.5
		var sw: float = CityMap.walk_w(ed)
		var ra := arm_trim(e, ed.a) if map.degree(ed.a) > 1 else 0.0
		var rb := arm_trim(e, ed.b) if map.degree(ed.b) > 1 else 0.0
		var sa := _road_side(e, ed.a)
		var sb := _road_side(e, ed.b)
		var len: float = a.distance_to(b)
		var pa = a + dir * min(ra, len * 0.45)
		var pb = b - dir * min(rb, len * 0.45)
		var kcode = [0.0, 0.33, 0.66, 1.0][ed.kind]
		var col := Color(kcode, 0, 0)
		var y := Vector3.UP * 0.03
		var v0 := a.distance_to(pa)
		var v1 := a.distance_to(pb)
		_road_quad(kit, pa - sa * w + y, pb - sb * w + y, pb + sb * w + y, pa + sa * w + y, col, v0, v1)
		if ed.kind != CityMap.Kind.ALLEY and ed.kind != CityMap.Kind.BRIDGE:
			for s in [-1.0, 1.0]:
				var i0: Vector3 = pa + sa * s * w
				var i1: Vector3 = pb + sb * s * w
				var o0: Vector3 = pa + sa * s * (w + sw)
				var o1: Vector3 = pb + sb * s * (w + sw)
				var h := Vector3.UP * 0.16
				walk.tag = 0.7
				walk.quad_to(i0 + h, i1 + h, o1 + h, o0 + h, Vector3.UP, tile)
				walk.tag = 0.0
				walk.quad_to(i0, i1, i1 + h, i0 + h, -right * s, curb)
	# nút giao: một mảng vuông nhựa đường
	for n in map.nodes.size():
		if map.node_land[n] == 0 or map.degree(n) < 2 or map.is_bend(n):
			continue
		if not CityMap.real.is_empty():
			_junction(kit, n)
			continue
		var r := node_radius(n)
		var c: Vector3 = map.nodes[n] + Vector3.UP * 0.031
		var col := Color(1.0, 0, 0)
		_road_quad(kit, c + Vector3(-r, 0, r), c + Vector3(r, 0, r), c + Vector3(r, 0, -r), c + Vector3(-r, 0, -r), col, 0, 0, true)
	_road_wear(walk)
	var road := MeshInstance3D.new()
	road.name = "Roads"
	road.mesh = kit.to_mesh()
	road.material_override = mat_road
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(road)
	var wm := MeshInstance3D.new()
	wm.name = "Sidewalks"
	wm.mesh = walk.to_mesh()
	wm.material_override = mat_city
	wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wm)

func _junction(kit: MeshKit, n: int) -> void:
	## Ngã rẽ góc bất kỳ: mảng nhựa nối đầu các nhánh với nhau.
	var c: Vector3 = map.nodes[n] + Vector3.UP * 0.031
	var rim: Array[Vector3] = []
	for e in map.adj[n]:
		var d := (map.nodes[map.other(e, n)] - map.nodes[n]).normalized()
		for s in [-1.0, 1.0]:
			rim.append(c + d * arm_trim(e, n) + d.cross(Vector3.UP) * s * map.half_corridor(e))
	rim.sort_custom(func(p, q): return atan2(p.z - c.z, p.x - c.x) < atan2(q.z - c.z, q.x - c.x))
	for i in rim.size():
		_road_quad(kit, c, rim[i - 1], rim[i], c, Color(1.0, 0, 0), 0, 0, true)

func _road_quad(kit: MeshKit, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, v0: float, v1: float, plain: bool = false) -> void:
	# a: đầu-trái, b: cuối-trái, c: cuối-phải, d: đầu-phải (nhìn từ trên xuống)
	var nn := Vector3.UP
	var uvs := [Vector2(-1, v0), Vector2(-1, v1), Vector2(1, v1), Vector2(1, v0)]
	if plain:
		uvs = [Vector2(0.5, 0), Vector2(0.5, 0), Vector2(0.5, 0), Vector2(0.5, 0)]
	var pts := [a, b, c, d]
	for t in [[0, 1, 2], [0, 2, 3]]:
		var p0: Vector3 = pts[t[0]]
		var cr = (pts[t[1]] - p0).cross(pts[t[2]] - p0).y
		# mặt trước của Godot: chiều kim đồng hồ nhìn từ trên xuống
		var order: Array = [t[0], t[2], t[1]] if cr > 0.0 else t
		for k in order:
			kit.v.append(pts[k]); kit.n.append(nn); kit.c.append(col); kit.uv.append(uvs[k])

# ------------------------------------------------------------------ cầu
func _build_bridges() -> void:
	var kit := MeshKit.new()
	for e in map.edges.size():
		var ed: Dictionary = map.edges[e]
		if ed.kind != CityMap.Kind.BRIDGE:
			continue
		var a: Vector3 = map.nodes[ed.a]
		var b: Vector3 = map.nodes[ed.b]
		var dir := (b - a).normalized()
		var right := dir.cross(Vector3.UP)
		var len := a.distance_to(b)
		var w: float = CityMap.road_w(ed) * 0.5 + CityMap.walk_w(ed)
		var yaw := atan2(dir.x, dir.z)
		var mid := (a + b) * 0.5
		# mặt cầu và lan can
		kit.box(Transform3D(Basis(Vector3.UP, yaw), mid + Vector3.DOWN * (0.5 if CityMap.real.is_empty() else 0.43)), Vector3(w * 2.0, 0.9, len), Color("#77736a"))
		for s in [-1.0, 1.0]:
			kit.box(Transform3D(Basis(Vector3.UP, yaw), mid + right * s * w + Vector3.UP * 0.5), Vector3(0.25, 1.0, len), Color("#9a958a"))
		var steps := int(len / 30.0)
		var style: String = ed.name
		for k in steps + 1:
			var p = a + dir * (len * k / max(1, steps))
			# trụ cầu
			kit.box(Transform3D(Basis(Vector3.UP, yaw), p + Vector3.DOWN * 3.0), Vector3(w * 1.6, 5.0, 3.0), Color("#8b857a"))
			if style == "Cầu Long Biên":
				# dàn thép cổ màu gỉ, các nhịp vòm lặp lại
				var rust := Color("#7b4a35")
				for s in [-1.0, 1.0]:
					kit.box(Transform3D(Basis(Vector3.UP, yaw), p + right * s * (w + 0.4) + Vector3.UP * 4.5), Vector3(0.5, 9.0, 0.5), rust)
					if k < steps:
						var q = p + dir * (len / steps) * 0.5
						kit.box(Transform3D(Basis(Vector3.UP, yaw), q + right * s * (w + 0.4) + Vector3.UP * 8.8), Vector3(0.5, 0.5, len / steps), rust)
						for diag in [-1.0, 1.0]:
							var bas := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, diag * 0.75)
							kit.box(Transform3D(bas, q + right * s * (w + 0.4) + Vector3.UP * 4.5), Vector3(0.35, 11.0, 0.35), rust)
				if k < steps:
					kit.box(Transform3D(Basis(Vector3.UP, yaw), p + dir * (len / steps) * 0.5 + Vector3.UP * 9.1), Vector3(w * 2.0 + 1.2, 0.3, 0.4), rust)
			elif style == "Cầu Nhật Tân" and (k == steps / 3 or k == 2 * steps / 3):
				# trụ tháp dây văng sơn trắng
				var white := Color("#e9e6de")
				kit.box(Transform3D(Basis(Vector3.UP, yaw), p + Vector3.UP * 22.0), Vector3(2.0, 44.0, 2.0), white)
				for s in [-1.0, 1.0]:
					for c in 6:
						var far = p + dir * (8.0 + c * 9.0) * s + right * (w - 0.5)
						var far2 = p + dir * (8.0 + c * 9.0) * s - right * (w - 0.5)
						kit.wire(p + Vector3.UP * (42.0 - c * 3.0), far + Vector3.UP * 1.0, 0.0, white, 0.08, 1)
						kit.wire(p + Vector3.UP * (42.0 - c * 3.0), far2 + Vector3.UP * 1.0, 0.0, white, 0.08, 1)
			else:
				for s in [-1.0, 1.0]:
					var lp = p + right * s * w
					kit.box(Transform3D.IDENTITY.translated(lp + Vector3.UP * 3.5), Vector3(0.18, 7.0, 0.18), Color("#5e5e5e"))
					kit.boxp(lp + Vector3.UP * 7.0 - right * s * 0.8, Vector3(1.6, 0.2, 0.4), Color("#ffe8b0"), yaw, 1.0)
					lamps.append(lp + Vector3.UP * 7.0)
	var mi := MeshInstance3D.new()
	mi.name = "Bridges"
	mi.mesh = kit.to_mesh()
	mi.material_override = mat_city
	add_child(mi)

# ------------------------------------------------------------------ nạp dần theo ô
func update_stream(focus: Vector3) -> void:
	_focus = focus
	if photos:
		photos.focus = focus
	var kc := _chunk_key(focus)
	var r := int(ceil(load_r / CHUNK))
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var k := kc + Vector2i(dx, dz)
			if chunks.has(k) or queue.has(k):
				continue
			if chunk_center(k).distance_to(Vector3(focus.x, 0, focus.z)) < load_r:
				queue.append(k)
	queue.sort_custom(func(a, b): return chunk_center(a).distance_squared_to(_focus) < chunk_center(b).distance_squared_to(_focus))
	for k in chunks.keys():
		if chunk_center(k).distance_to(Vector3(focus.x, 0, focus.z)) > load_r + 170.0:
			chunks[k].queue_free()
			chunks.erase(k)
			stalls.erase(k)
			shade.drop(k)

func pending_count() -> int:
	return queue.size()

var _stall_k := Vector2i.ZERO
var stalls := {}              # ô phố -> các quán trà đá trong ô: [{pos, road}]

func stall_near(p: Vector3, r: float) -> Dictionary:
	var best := {}
	var kc := _chunk_key(p)
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			for s in stalls.get(kc + Vector2i(dx, dz), []):
				var d: float = Vector2(s.pos.x - p.x, s.pos.z - p.z).length()
				if d < r:
					r = d
					best = s
	return best

func busy() -> bool:
	return not queue.is_empty() or not _job.is_empty()

func busy_within(p: Vector3, r: float) -> bool:
	var at := Vector3(p.x, 0, p.z)
	return (not _job.is_empty() and chunk_center(_job.k).distance_to(at) < r) or queue.any(func(k): return chunk_center(k).distance_to(at) < r)

func warm(focus: Vector3, r: float) -> void:
	## Dựng sẵn quanh một chỗ sắp tới, không dỡ ô nào.
	var kc := _chunk_key(focus)
	var n := int(ceil(r / CHUNK))
	for dz in range(-n, n + 1):
		for dx in range(-n, n + 1):
			var k := kc + Vector2i(dx, dz)
			if not chunks.has(k) and not queue.has(k) and chunk_center(k).distance_to(Vector3(focus.x, 0, focus.z)) < r:
				queue.append(k)

var _job := {}       # ô phố đang dựng dở: chia thành nhiều bước nhỏ để không khựng hình

func build_next(budget_ms: float = 6.0) -> void:
	var t0 := Time.get_ticks_usec()
	while true:
		if _job.is_empty():
			if queue.is_empty():
				break
			var k: Vector2i = queue.pop_front()
			if chunks.has(k):
				continue
			_job = _start_chunk(k)
		if _step_chunk(_job):
			_job = {}
		if (Time.get_ticks_usec() - t0) / 1000.0 > budget_ms:
			break
	stats.last_build_ms = (Time.get_ticks_usec() - t0) / 1000.0
	stats.worst_ms = maxf(stats.get("worst_ms", 0.0), stats.last_build_ms)

func build_all_near(focus: Vector3) -> void:
	update_stream(focus)
	while busy():
		build_next(1000.0)
	if photos:
		photos.load_all()
	tet.flush()

func _build_chunk(k: Vector2i) -> void:
	var job := _start_chunk(k)
	while not _step_chunk(job):
		pass

func _start_chunk(k: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(k)
	var job := {"k": k, "kit": MeshKit.new(), "solid": MeshKit.new(), "leaf": MeshKit.new(), "cells": {}, "foot": [], "signs": MeshKit.new(), "dark": MeshKit.new(), "rng": rng, "steps": []}
	for w in ["kit", "solid"]:
		job[w].dark = job.dark
		job[w].leaf = job.leaf
		if Gfx.level == 0:
			job[w].detail = 0.6
	job.kit.solid = job.solid
	job.kit.foot = job.foot
	var st: Array = job.steps
	stalls[k] = []
	for e in sides_by_chunk.get(k, []):
		for side in ([-1.0, 1.0] if real == null else []):
			var pos := {"at": -1.0}
			st.append(func(): return _build_frontage(job, e, side, rng, pos))
		for side in [-1.0, 1.0]:
			st.append(func():
				_stall_k = k
				_build_street_props(job, e, rng, side)
				return true)
		st.append(func():
			_build_lanterns(job.solid, e)
			return true)
	if real == null:
		st.append(func():
			_build_block_fill(job.kit, k, rng)
			return true)
	else:
		for i in real.by_chunk.get(k, []):
			st.append(func():
				real.build(self, job, i)
				return true)
		for l in real.lots.get(k, []):
			st.append(func():
				Facades.build(self, job, l)
				return true)
		st.append(func():
			real.plant(job, k)
			return true)
	for id in landmarks_by_chunk.get(k, []):
		st.append(func():
			Landmarks.build(self, job.kit, job.signs, id, rng)
			return true)
	job.root = Node3D.new()
	job.root.name = "Chunk_%d_%d" % [k.x, k.y]
	st.append(func():      # đến đây mới biết ô này có mấy đoạn, đoạn nào có gì
		var parts := [["kit", job.kit, mat_city], ["solid", job.solid, mat_city], ["leaf", job.leaf, mat_leaf], ["signs", job.signs, mat_sign], ["dark", job.dark, mat_shade]]
		for c in job.cells.values():
			parts.append_array([["fine", c, mat_city], ["near", c.near, mat_city], ["mid", c.mid, mat_city]])
		for w in parts:
			if not w[1].is_empty():
				st.append(_pack_step(job, w[0], w[1], w[2]))
		return true)
	return job

func _cell(job: Dictionary, e: int, t: float) -> MeshKit:
	## Mỗi con phố chia đôi: đồ nhỏ của từng nửa hiện và ẩn riêng theo khoảng cách.
	var key := e * 2 + (1 if t > 0.5 else 0)
	if not job.cells.has(key):
		var f := MeshKit.new()
		f.near = MeshKit.new()
		f.mid = MeshKit.new()
		for k: MeshKit in [f, f.near, f.mid]:
			k.dark = job.dark
			k.leaf = job.leaf
			k.detail = 0.55 if Gfx.level == 0 else 1.0
		job.cells[key] = f
	return job.cells[key]

func _cell_at(job: Dictionary, p: Vector3) -> MeshKit:
	## Như _cell nhưng chia theo ô vuông, cho nhà không gắn với đoạn phố nào.
	var key := Vector2i(floori(p.x / 47.0), floori(p.z / 47.0))
	if not job.cells.has(key):
		var f := MeshKit.new()
		f.near = MeshKit.new()
		f.mid = MeshKit.new()
		for k: MeshKit in [f, f.near, f.mid]:
			k.dark = job.dark
			k.leaf = job.leaf
			k.detail = 0.55 if Gfx.level == 0 else 1.0
		job.cells[key] = f
	return job.cells[key]

func _pack_step(job: Dictionary, kind: String, part: MeshKit, mat: Material) -> Callable:
	var pack := {"task": -1, "arr": []}
	return func():
		# gộp đỉnh trùng ở luồng phụ: còn chừng một phần ba, máy yếu nhẹ hẳn (web không có luồng phụ)
		if not OS.has_feature("web"):
			if pack.task < 0:
				pack.task = WorkerThreadPool.add_task(func(): pack.arr = part.packed())
				return false
			if not WorkerThreadPool.is_task_completed(pack.task):
				return false
			WorkerThreadPool.wait_for_task_completion(pack.task)
		var mi := MeshInstance3D.new()
		if pack.arr.is_empty():
			mi.mesh = part.to_mesh()
		else:
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pack.arr)
			mi.mesh = am
		mi.material_override = mat
		mi.set_meta("loai", kind)
		if kind in ["kit", "signs", "dark", "mid"]:      # bóng của khối nhà do ShadeMap lo
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if kind in ["fine", "near", "mid", "dark"]:
			mi.add_to_group("tam")
			set_range(mi, kind)
		job.root.add_child(mi)
		return true

static func set_range(mi: GeometryInstance3D, kind: String) -> void:
	## Xe dựng, người ngồi, song sắt: gần thì đủ nét, xa hơn thì bản đơn giản, xa nữa khỏi vẽ.
	mi.visibility_range_begin = Gfx.q("near") if kind == "mid" else 0.0
	mi.visibility_range_end = Gfx.q("near") if kind == "near" else Gfx.q("fine")

func _step_chunk(job: Dictionary) -> bool:
	## Làm một bước; trả về true khi ô đã xong và đã hiện ra.
	if job.steps[0].call():
		job.steps.pop_front()
	if not job.steps.is_empty():
		return false
	if chunks.has(job.k):
		job.root.free()
		return true
	add_child(job.root)
	chunks[job.k] = job.root
	shade.add(job.k, job.foot)
	stats.chunks_built += 1
	chunk_built.emit(job.k)
	job.steps = []
	return true

func _footprint_ok(xf: Transform3D, w: float, depth: float) -> bool:
	for p in [Vector3(-w * 0.4, 0, 1.0), Vector3(w * 0.4, 0, 1.0), Vector3(0, 0, depth * 0.5), Vector3(-w * 0.4, 0, depth - 0.5), Vector3(w * 0.4, 0, depth - 0.5)]:
		var q: Vector3 = xf * p
		var q2 := Vector2(q.x, q.z)
		if CityMap.is_water(q2, 4.0):
			return false
		if map.is_drivable(q, -0.2):
			return false
		for r in reserved:
			if r.has_point(q2):
				return false
	return true

func _fit_depth(xf: Transform3D, want: float) -> float:
	## Ô phố thật có chỗ rất nông: nhà hai mặt phố chia đôi khoảng đất ở giữa. Trả về 0 nếu không đủ chỗ.
	var free := 2.0
	while free < want * 2.0:
		var q: Vector3 = xf * Vector3(0, 0, free)
		if CityMap.is_water(Vector2(q.x, q.z), 3.0):
			return minf(want, free - 1.0) if free > 6.0 else 0.0
		if map.is_drivable(q, 0.0):
			return minf(want, free * 0.5) if free > 10.0 else 0.0
		free += 1.5
	return want

func _build_frontage(job: Dictionary, e: int, side: float, rng: RandomNumberGenerator, state: Dictionary) -> bool:
	## Mỗi lần gọi dựng ba căn; trả về true khi hết dãy.
	var ed: Dictionary = map.edges[e]
	var a: Vector3 = map.nodes[ed.a]
	var b: Vector3 = map.nodes[ed.b]
	var len := a.distance_to(b)
	var dir := (b - a).normalized()
	var out := dir.cross(Vector3.UP) * side
	var xaxis := Vector3.UP.cross(out)
	var basis := Basis(xaxis, Vector3.UP, out)
	var half := map.half_corridor(e)
	var dist := map.district_at(Vector2(a.x, a.z).lerp(Vector2(b.x, b.z), 0.5))
	var start := _bend_side(e, ed.a, side) + 0.5
	var stop := len - _bend_side(e, ed.b, side) - 0.5
	var pos: float = start if not state.has("on") else state.at
	state.on = true
	var guard := 0
	while pos < stop - 3.0:
		guard += 1
		if guard > 3:
			state.at = pos
			return false
		var w := rng.randf_range(3.6, 5.6)
		if dist == "phoco":
			w = rng.randf_range(3.2, 4.6)
		elif dist == "caugiay" and rng.randf() < 0.15:
			w = rng.randf_range(10.0, 16.0)
		elif dist == "donganh" and rng.randf() < 0.3:
			w = rng.randf_range(14.0, 26.0)
		if pos + w > stop:
			w = stop - pos
		if w < 3.0:
			break
		var center := a + dir * (pos + w * 0.5) + out * half
		var xf := Transform3D(basis, center)
		var depth := rng.randf_range(11.0, 17.0)
		if not CityMap.real.is_empty():
			depth = _fit_depth(xf, depth)
		if depth > 0.0 and _footprint_ok(xf, w, depth):
			Houses.build(job.kit, job.signs, xf, w, depth, dist, rng, ed.kind, PALETTE.get(dist, PALETTE.dongda), _cell(job, e, pos / len))
		pos += w + (0.0 if rng.randf() < 0.85 else rng.randf_range(0.5, 2.0))
	return true

func _build_block_fill(kit: MeshKit, k: Vector2i, rng: RandomNumberGenerator) -> void:
	## Khối mái phía sau dãy nhà mặt phố, để nhìn xa không thấy lòng khối trống.
	var c := chunk_center(k)
	var dist := map.district_at(Vector2(c.x, c.z))
	var pal: Array = PALETTE.get(dist, PALETTE.dongda)
	for t in 10:
		var p := c + Vector3(rng.randf_range(-CHUNK * 0.5, CHUNK * 0.5), 0, rng.randf_range(-CHUNK * 0.5, CHUNK * 0.5))
		var ne := map.nearest_edge(p)
		var clear := 26.0
		if not CityMap.real.is_empty() and (ne.edge < 0 or map.edges[ne.edge].kind == CityMap.Kind.BRIDGE):
			continue      # bãi giữa sông, chỗ xa phố: để trống
		if ne.edge >= 0 and ne.dist < map.half_corridor(ne.edge) + clear:
			continue
		if CityMap.is_water(Vector2(p.x, p.z), 12.0):
			continue
		var bad := false
		for r in reserved:
			if r.grow(6).has_point(Vector2(p.x, p.z)):
				bad = true
		if bad:
			continue
		var h := rng.randf_range(8.0, 20.0)
		if dist == "donganh" or dist == "tayho":
			h = rng.randf_range(4.0, 9.0)
		var s := Vector3(rng.randf_range(10, 22), h, rng.randf_range(10, 22))
		var col: Color = pal[rng.randi() % pal.size()].darkened(0.08)
		kit.tag = 0.3
		kit.boxp(p + Vector3.UP * h * 0.5, s, col, 0.0)
		kit.tag = 0.0
		if rng.randf() < 0.5:
			kit.cylinder(p + Vector3(2, h, 1), 0.7, 1.6, Color("#c9ccd0"), 6)

# ------------------------------------------------------------------ đồ vật dọc phố
func _build_street_props(job: Dictionary, e: int, rng: RandomNumberGenerator, side: float) -> void:
	var kit: MeshKit = job.solid
	var ed: Dictionary = map.edges[e]
	var a: Vector3 = map.nodes[ed.a]
	var b: Vector3 = map.nodes[ed.b]
	var len := a.distance_to(b)
	var dir := (b - a).normalized()
	var right := dir.cross(Vector3.UP)
	var w: float = CityMap.road_w(ed) * 0.5
	var sw: float = CityMap.walk_w(ed)
	var dist := map.district_at(Vector2(a.x, a.z))
	var start := arm_trim(e, ed.a) + 2.0
	var stop := len - arm_trim(e, ed.b) - 2.0
	var pole_col := Color("#7d7a74")
	var curb_off: float = w + 0.45 if ed.kind != CityMap.Kind.ALLEY else w + 0.3
	var prev := Vector3.INF
	var s := start + rng.randf_range(0.0, 6.0)
	while s < stop:
		var p: Vector3 = a + dir * s + right * side * curb_off
		# cột điện bê tông với chùm dây
		var h := 8.5
		kit.cylinder(p, 0.15, h, pole_col, 7)
		kit.pool(Vector3(p.x, 0.175, p.z), 0.55, 0.6)
		kit.boxp(p + Vector3.UP * (h - 1.0), Vector3(1.4, 0.15, 0.15), pole_col, atan2(dir.x, dir.z) + PI * 0.5)
		if rng.randf() < 0.35:
			kit.cylinder(p + Vector3.UP * 5.8 + right * side * 0.3, 0.35, 0.9, Color("#3b3b3b"), 5) # cuộn dây
		if prev != Vector3.INF:
			for wi in 5:
				var off = Vector3.UP * (h - 1.2 - wi * 0.35) + right * side * (wi - 2) * 0.12
				_cell(job, e, s / len).wire(prev + off, p + off, 0.4 + wi * 0.12, Color("#2e2d2d"), 0.018, 4)
		prev = p
		# đèn đường trên đường chính
		if (ed.kind == CityMap.Kind.MAIN and rng.randf() < 0.5) or (ed.kind == CityMap.Kind.STREET and CityMap.hash01(int(p.x), int(p.z), 7) < 0.6):
			var lp = p + Vector3.UP * 7.2 - right * side * 1.5
			kit.limb(Transform3D(), p + Vector3.UP * 6.9, lp + Vector3.UP * 0.1, 0.05, 0.035, pole_col, 5)
			kit.boxp(lp, Vector3(0.5, 0.18, 1.0), Color("#ffe3a6"), atan2(dir.x, dir.z), 1.0)
			lamps.append(lp)
		s += rng.randf_range(22.0, 30.0)
	# cây xanh vỉa hè
	if ed.kind != CityMap.Kind.ALLEY and dist in ["dongda", "badinh", "tayho", "giaiphong", "caugiay", "longbien"]:
		var t := start + rng.randf_range(4, 12)
		while t < stop:
			var p: Vector3 = a + dir * t + right * side * (w + sw * 0.55)
			if real != null and real.tree_near(p, 7.0):
				t += 8.0
				continue
			var th := rng.randf_range(4.5, 7.5)
			kit.tree(p, th + 1.2, rng.randf_range(6.0, 8.5), rng)
			kit.pool(Vector3(p.x, 0.222, p.z), 1.5, 0.55)
			kit.box(Transform3D(Basis(), p + Vector3.UP * 0.18), Vector3(1.0, 0.06, 1.0), Color("#5a4a3a"))
			t += rng.randf_range(14.0, 24.0)
	# xe máy dựng trên vỉa hè, ghế nhựa quán trà đá, hàng rong, đồ Tết
	if ed.kind != CityMap.Kind.BRIDGE:
		var t2 := start + rng.randf_range(0, 8)
		while t2 < stop - 2.0:
			var base: Vector3 = a + dir * t2 + right * side * (w + sw * 0.6 if ed.kind != CityMap.Kind.ALLEY else w - 0.6)
			var roll := rng.randf()
			var fine := _cell(job, e, t2 / len)
			if roll < 0.45:
				var n := rng.randi_range(2, 6)
				if ed.kind == CityMap.Kind.ALLEY and w < 2.1:      # ngõ hẹp mà dựng xe ngang thì bít lối
					n = 0
					t2 += 3.0
				for i in n:
					var bp: Vector3 = base + dir * i * 0.8
					fine.pool(Vector3(bp.x, 0.18 if ed.kind != CityMap.Kind.ALLEY else 0.05, bp.z), 0.55, 0.75, 1.9, atan2(right.x, right.z) * side)
					Props.parked_bike(fine, base + dir * i * 0.8 + Vector3.UP * (0.16 if ed.kind != CityMap.Kind.ALLEY else 0.03), atan2(right.x, right.z) * side, rng)
				t2 += n * 0.8
			elif roll < 0.6:
				fine.pool(Vector3(base.x, 0.178, base.z), 1.6, 0.5)
				Props.tea_stall(fine, base + Vector3.UP * 0.16, rng)
				if ed.kind != CityMap.Kind.ALLEY:
					stalls[_stall_k].append({"pos": base, "road": a + dir * t2 + right * side * (w - 1.6)})
			elif roll < 0.7:
				fine.pool(Vector3(base.x, 0.178, base.z), 0.8, 0.6)
				Props.vendor(fine, base + Vector3.UP * 0.16, atan2(dir.x, dir.z), rng)
			elif roll < 0.8:
				fine.pool(Vector3(base.x, 0.178, base.z), 0.8, 0.65)
				Props.tet_plant(fine, base + Vector3.UP * 0.16, rng)
			elif roll < 0.86 and dist in ["phoco", "dongda"]:
				Props.flower_bike(fine, base + Vector3.UP * 0.16, atan2(dir.x, dir.z), rng)
			t2 += rng.randf_range(6.0, 14.0)

func _build_lanterns(kit: MeshKit, e: int) -> void:
	## Dây đèn lồng giăng ngang phố cổ ngày Tết.
	var ed: Dictionary = map.edges[e]
	var a: Vector3 = map.nodes[ed.a]
	var b: Vector3 = map.nodes[ed.b]
	var dir := (b - a).normalized()
	var right := dir.cross(Vector3.UP)
	var w: float = CityMap.road_w(ed) * 0.5
	var sw: float = CityMap.walk_w(ed)
	var dist := map.district_at(Vector2(a.x, a.z))
	var start := arm_trim(e, ed.a) + 2.0
	var stop := a.distance_to(b) - arm_trim(e, ed.b) - 2.0
	if dist == "phoco" and ed.kind == CityMap.Kind.STREET:
		var t3 := start + 6.0
		while t3 < stop - 4.0:
			var p0: Vector3 = a + dir * t3 + right * (w + sw) + Vector3.UP * 6.5
			var p1: Vector3 = a + dir * t3 - right * (w + sw) + Vector3.UP * 6.5
			kit.wire(p0, p1, 0.8, Color("#3a2a20"), 0.02, 6)
			for i in 6:
				var tt := (i + 0.5) / 6.0
				var q := p0.lerp(p1, tt) - Vector3.UP * (0.8 * 4.0 * tt * (1.0 - tt) + 0.35)
				var lc := Color("#e0262b") if i % 2 == 0 else Color("#f2b41c")
				kit.lantern(q, 0.3, lc)
			t3 += 9.0
