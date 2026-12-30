class_name Traffic
extends Node3D
## Xe chạy theo làn trên đồ thị đường: xe máy, ô tô, xe buýt.
## Mỗi loại xe vẽ bằng một MultiMesh (một lệnh vẽ). Xe xa người chơi bị cất đi.
## Có đèn giao thông ở nút giao đường lớn, mật độ xe theo giờ và theo ngày.

const SPAWN_MIN := 70.0
const SPAWN_MAX := 290.0
const DESPAWN := 340.0
const LIGHT_CYCLE := 34.0
const GREEN := 14.0
const YELLOW := 3.0

var map: CityMap
var city: CityBuilder
var player: Node3D
var rng := RandomNumberGenerator.new()
var vehicles: Array[Dictionary] = []
var kinds := []            # [{mesh, mm, cap, len, radius, max_speed, weight, alley}]
var edge_load := {}        # cạnh -> số xe (để tô đỏ chỗ tắc)
var time := 0.0
var density_mult := 1.0
var light_nodes: Array[int] = []
var _light_offset := {}
var _arrows: Array = []
var _heads := {}           # màu -> MultiMesh
var _head_slots := []      # [{node, axis, pos, yaw}]
var _last_phase_key := ""
var horn_cd := 0.0
var obstacles: Array[Dictionary] = []   # người sang đường, xe đỗ: {pos, r}
var wrong_lane := false                 # người chơi đang ở làn ngược chiều: xe đối diện nháy đèn
var _flash: Array[MeshInstance3D] = []
var _count: Array[Label3D] = []         # số giây đếm ngược ở ngã tư gần nhất
signal shout(cat: String, pos: Vector3)
signal jammed(name: String)
var jam_on := true
var jam := {}                           # đoạn đang tắc: {e, from, t}
var route_hint := Callable()            # danh sách nút trên tuyến đang đi, để tắc đúng chỗ người chơi sắp qua
var _jam_cd := 25.0
var _mat: ShaderMaterial

func setup(m: CityMap, c: CityBuilder, p: Node3D) -> void:
	map = m
	city = c
	player = p
	rng.seed = 77
	_mat = ShaderMaterial.new()
	_mat.shader = Gfx.shader("res://shaders/city.gdshader")
	_mat.set_shader_parameter("wall_tex_amount", 0.0)
	var bike_combos := [
		[Color("#1d1d1f"), Color("#2c6fbb"), Color("#f2f2f2"), false],
		[Color("#b3202a"), Color("#e67e22"), Color("#ffd24a"), true],
		[Color("#e8e6e0"), Color("#7f8c8d"), Color("#1d1d1f"), false],
		[Color("#2a4f9a"), Color("#c0392b"), Color("#e8a0b0"), true],
		[Color("#6d6f73"), Color("#16a085"), Color("#c0392b"), false],
		[Color("#8a1f3c"), Color("#f1c40f"), Color("#3b5998"), true],
	]
	Models.detail = 0.62 if Gfx.level > 0 else 0.42
	for c2 in bike_combos:
		_add_kind(Models.scooter(c2[0], true, c2[1], c2[2], rng.randf() < 0.35, Color("#8e44ad"), rng.randf() < 0.5, c2[3]), 24, 1.8, 0.55, 11.5, 6.0, true)
	for col in [Color("#f4f4f2"), Color("#1f1f22"), Color("#a7adb3"), Color("#8b1e24")]:
		_add_kind(Models.car(col), 8, 4.4, 1.15, 12.5, 1.0, false)
	_add_kind(Models.bus_mesh(), 3, 10.8, 1.5, 10.0, 0.35, false)
	for i in range(6, kinds.size()):
		kinds[i].tag = "car"
	kinds[-1].tag = "bus"
	# xe chở hàng Tết: cồng kềnh, chạy chậm
	_add_kind(Models.tet_bike(true), 3, 2.3, 0.85, 7.5, 0.45, true)
	kinds[-1].tag = "quat"
	_add_kind(Models.tet_bike(false), 3, 2.3, 0.85, 7.5, 0.45, true)
	kinds[-1].tag = "quat"
	_add_kind(Models.tricycle(), 3, 3.2, 0.95, 6.5, 0.4, false)
	kinds[-1].tag = "bagac"
	Models.detail = 1.0
	for i in 2:
		var fm := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.28
		sm.height = 0.56
		sm.radial_segments = 8
		sm.rings = 4
		var m2 := StandardMaterial3D.new()
		m2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m2.albedo_color = Color(2.4, 2.3, 1.9)
		sm.material = m2
		fm.mesh = sm
		fm.visible = false
		add_child(fm)
		_flash.append(fm)
	for i in 6:
		var lb := Label3D.new()
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.font_size = 96
		lb.pixel_size = 0.016
		lb.outline_size = 18
		lb.visible = false
		add_child(lb)
		_count.append(lb)
	light_nodes = c.lights_nodes
	for n in light_nodes:
		_light_offset[n] = CityMap.hash01(n, 3, 9) * LIGHT_CYCLE
	_build_lights()

func _add_kind(mesh: Mesh, cap: int, length: float, radius: float, max_speed: float, weight: float, alley: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = cap
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat
	add_child(mi)
	kinds.append({"mm": mm, "cap": cap, "len": length, "radius": radius, "max_speed": max_speed, "weight": weight, "alley": alley, "used": 0, "tag": "bike"})

func set_night(f: float) -> void:
	_mat.set_shader_parameter("night", f)

# ------------------------------------------------------------------ đèn giao thông
func _build_lights() -> void:
	var kit := MeshKit.new()
	for n in light_nodes:
		var c: Vector3 = map.nodes[n]
		var r := city.node_radius(n)
		for e in map.adj[n]:
			var o := map.other(e, n)
			var d: Vector3 = (map.nodes[o] - c).normalized()
			var right := d.cross(Vector3.UP)
			# cột đèn ở góc bên phải của làn đi vào nút giao
			var base = c + d * (maxf(r, city.arm_trim(e, n)) + 0.8) - right * (CityMap.road_w(map.edges[e]) * 0.5 + 0.9)
			kit.boxp(base + Vector3.UP * 2.0, Vector3(0.16, 4.0, 0.16), Color("#3a3a3a"))
			kit.boxp(base + Vector3.UP * 4.0, Vector3(0.45, 1.25, 0.35), Color("#1b1b1b"), atan2(d.x, d.z))
			var axis := "ns" if abs(d.z) > abs(d.x) else "ew"
			if right_on_red(n):
				kit.boxp(base + Vector3.UP * 3.12, Vector3(0.52, 0.46, 0.3), Color("#1b1b1b"), atan2(d.x, d.z))
				_arrows.append(Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), base + Vector3.UP * 3.12 + d * 0.17))
			_head_slots.append({"node": n, "axis": axis, "pos": base + Vector3.UP * 4.0 + d * 0.2, "yaw": atan2(d.x, d.z)})
	var mi := MeshInstance3D.new()
	mi.mesh = kit.to_mesh()
	mi.material_override = city.mat_city
	add_child(mi)
	_build_arrows()
	for col in ["red", "yellow", "green"]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var sm := SphereMesh.new()
		sm.radius = 0.16
		sm.height = 0.32
		sm.radial_segments = 8
		sm.rings = 4
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = {"red": Color(2.2, 0.15, 0.1), "yellow": Color(2.0, 1.4, 0.1), "green": Color(0.2, 2.0, 0.6)}[col]
		sm.material = m
		mm.mesh = sm
		mm.instance_count = _head_slots.size()
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		_heads[col] = mm

func right_on_red(n: int) -> bool:
	## Nút có mũi tên xanh phụ: đèn đỏ vẫn được rẽ phải. Phần lớn ngã tư có, vài nút thì không, như ngoài đời.
	return _light_offset.has(n) and CityMap.hash01(n, 5, 7) < 0.82

func _build_arrows() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in [[-0.18, 0.045], [0.02, 0.045], [0.02, -0.045], [-0.18, 0.045], [0.02, -0.045], [-0.18, -0.045], [0.0, 0.15], [0.2, 0.0], [0.0, -0.15]]:
		st.add_vertex(Vector3(p[0], p[1], 0))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.2, 2.0, 0.6)
	st.set_material(m)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = _arrows.size()
	for i in _arrows.size():
		mm.set_instance_transform(i, _arrows[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

func light_state(n: int, approach_dir: Vector3) -> String:
	## Trạng thái đèn cho xe đi vào nút n theo hướng approach_dir.
	if not _light_offset.has(n):
		return "none"
	var t := fmod(time + _light_offset[n], LIGHT_CYCLE)
	var ns_phase := t < GREEN + YELLOW
	var axis_ns: bool = abs(approach_dir.z) > abs(approach_dir.x)
	var local := t if ns_phase else t - (GREEN + YELLOW)
	var mine := ns_phase == axis_ns
	if not mine:
		return "red"
	return "green" if local < GREEN else "yellow"

func light_left(n: int, approach_dir: Vector3) -> int:
	## Số giây còn lại của màu đèn hiện tại.
	if not _light_offset.has(n):
		return 0
	var t := fmod(time + _light_offset[n], LIGHT_CYCLE)
	var ns_phase := t < GREEN + YELLOW
	var local := t if ns_phase else t - (GREEN + YELLOW)
	var axis_ns: bool = abs(approach_dir.z) > abs(approach_dir.x)
	if ns_phase != axis_ns or local >= GREEN:
		return int(ceil(GREEN + YELLOW - local))
	return int(ceil(GREEN - local))

func _update_count() -> void:
	var near := -1
	var bd := 95.0
	for n in light_nodes:
		var d: float = map.nodes[n].distance_to(player.position)
		if d < bd:
			bd = d
			near = n
	var i := 0
	if near >= 0:
		for h in _head_slots:
			if h.node != near or i >= _count.size():
				continue
			var dir := Vector3(sin(h.yaw), 0, cos(h.yaw)) * -1.0
			var st := light_state(near, dir)
			_count[i].text = str(light_left(near, dir))
			_count[i].modulate = {"red": Color("#ff5545"), "yellow": Color("#ffcf3a"), "green": Color("#5fe39a")}.get(st, Color.WHITE)
			_count[i].position = h.pos + Vector3.UP * 1.15
			_count[i].visible = true
			i += 1
	while i < _count.size():
		_count[i].visible = false
		i += 1

func _update_light_visuals() -> void:
	var key := str(int(time * 2.0))
	if key == _last_phase_key:
		return
	_last_phase_key = key
	_update_count()
	var hidden := Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0, -50, 0))
	for i in _head_slots.size():
		var h: Dictionary = _head_slots[i]
		# hướng đi vào nút = ngược hướng từ nút ra cột đèn
		var dir := Vector3(sin(h.yaw), 0, cos(h.yaw)) * -1.0
		var st := light_state(h.node, dir)
		for col in _heads:
			var y = {"red": 0.38, "yellow": 0.0, "green": -0.38}[col]
			var xf := Transform3D(Basis(), h.pos + Vector3.UP * y) if col == st else hidden
			_heads[col].set_instance_transform(i, xf)

# ------------------------------------------------------------------ xe
func target_count() -> int:
	var r: float = Game.rush_factor()
	return int(clamp(28.0 * r * density_mult * Gfx.q("crowd"), 8.0, 76.0))

func _pick_kind() -> int:
	var total := 0.0
	for k in kinds:
		if k.used < k.cap:
			total += k.weight
	var x := rng.randf() * total
	for i in kinds.size():
		var k: Dictionary = kinds[i]
		if k.used >= k.cap:
			continue
		x -= k.weight
		if x <= 0.0:
			return i
	return -1

func _spawn() -> void:
	var ki := _pick_kind()
	if ki < 0:
		return
	var kd: Dictionary = kinds[ki]
	for attempt in 8:
		var a := rng.randf() * TAU
		var d := rng.randf_range(SPAWN_MIN, SPAWN_MAX)
		var p := player.position + Vector3(cos(a) * d, 0, sin(a) * d)
		var ne := map.nearest_edge(p)
		if ne.edge < 0 or ne.dist > 40.0:
			continue
		var e: int = ne.edge
		var ed: Dictionary = map.edges[e]
		if ed.kind == CityMap.Kind.ALLEY and not kd.alley:
			continue
		var from: int = ed.a if rng.randf() < 0.5 else ed.b
		if not map.can_travel(e, from):
			from = map.other(e, from)
		var half: float = CityMap.road_w(ed) * 0.5
		var lane: float
		if kd.alley:
			lane = rng.randf_range(0.2, 0.9) * half
		else:
			lane = half * (0.45 if ed.kind != CityMap.Kind.MAIN else rng.randf_range(0.3, 0.65))
		if ed.oneway != 0:
			lane = rng.randf_range(-0.8, 0.8) * half
		var v := {"kind": ki, "e": e, "from": from, "s": ne.t * ed.len if from == ed.a else (1.0 - ne.t) * ed.len,
			"lane": lane, "speed": 0.0, "vmax": kd.max_speed * rng.randf_range(0.8, 1.1), "len": kd.len,
			"radius": kd.radius, "yaw": 0.0, "pos": Vector3.ZERO, "blocked": 0.0, "stopline": false,
			"habit": "", "shift": 0.0, "shift_to": 0.0, "shift_t": 0.0, "stun": 0.0, "fall": 0.0}
		# một số ít người đi ẩu: vượt đèn, đi ngược chiều sát lề, leo vỉa hè giờ tắc
		if kd.tag == "bike":
			var hx := rng.randf()
			if hx < 0.05:
				v.habit = "red"
			elif hx < 0.08 and ed.oneway == 0 and ed.kind != CityMap.Kind.ALLEY:
				v.habit = "wrong"
			elif hx < 0.14 and Game.rush_factor() > 1.3:
				v.habit = "walk"
		_place(v)
		# tránh đè lên xe khác và người chơi
		if v.pos.distance_to(player.position) < 25.0:
			continue
		var clash := false
		for o in vehicles:
			if o.pos.distance_to(v.pos) < 4.0:
				clash = true
				break
		if clash:
			continue
		v.yaw = v.target_yaw
		vehicles.append(v)
		kd.used += 1
		return

func _place(v: Dictionary) -> void:
	var ed: Dictionary = map.edges[v.e]
	var to := map.other(v.e, v.from)
	var a: Vector3 = map.nodes[v.from]
	var b: Vector3 = map.nodes[to]
	var dir := (b - a).normalized()
	var right := dir.cross(Vector3.UP)
	var lane: float = v.lane + v.shift
	var half: float = CityMap.road_w(ed) * 0.5
	if v.habit == "wrong" and ed.oneway == 0 and ed.kind != CityMap.Kind.ALLEY:
		lane = -half * 0.93
	elif v.habit == "walk" and ed.kind in [CityMap.Kind.MAIN, CityMap.Kind.STREET] and v.s > 14.0 and v.s < ed.len - 14.0:
		lane = half + 1.1
	v.at_lane = lerp(v.get("at_lane", lane), lane, 0.08)
	v.pos = a + dir * v.s + right * v.at_lane
	v.dir = dir
	v.to = to
	v.target_yaw = atan2(dir.x, dir.z)

func _may_turn_right(v: Dictionary, left: float) -> bool:
	## Xe máy rẽ phải lúc đèn đỏ ở nút có mũi tên xanh, chờ xe đang đi ngang qua trước đã.
	if left > 30.0 or not kinds[v.kind].alley or not right_on_red(v.to):
		return false
	if int(v.get("next", -1)) < 0:
		v.next = _pick_next(v)
	if v.next < 0:
		return false
	var c: Vector3 = map.nodes[v.to]
	var nd: Vector3 = (map.nodes[map.other(v.next, v.to)] - c).normalized()
	if nd.dot(v.dir.cross(Vector3.UP)) < 0.6:
		return false
	if left > city.node_radius(v.to) + 4.0:
		return true
	for o in vehicles:
		if o != v and o.e != v.e and o.speed > 2.0 and o.pos.distance_to(c) < 14.0 and o.dir.dot(nd) > 0.7 and (c - o.pos).dot(nd) > -2.0:
			return v.speed > 0.5 and left < city.node_radius(v.to) - 1.0
	return true

func _pick_next(v: Dictionary) -> int:
	var at: int = v.to
	var opts: Array = []
	var weights: Array = []
	var kd: Dictionary = kinds[v.kind]
	for e in map.adj[at]:
		if e == v.e and map.degree(at) > 1:
			continue
		var ed: Dictionary = map.edges[e]
		if ed.kind == CityMap.Kind.ALLEY and not kd.alley:
			continue
		if not map.can_travel(e, at):
			continue
		opts.append(e)
		weights.append(3.0 if ed.kind == CityMap.Kind.MAIN else (0.4 if ed.kind == CityMap.Kind.ALLEY else 1.0))
	if opts.is_empty():
		return -1
	var total := 0.0
	for w in weights:
		total += w
	var x := rng.randf() * total
	var pick: int = opts[0]
	for i in opts.size():
		x -= weights[i]
		if x <= 0.0:
			pick = opts[i]
			break
	return pick

func _choose_next(v: Dictionary) -> bool:
	var at: int = v.to
	var kd: Dictionary = kinds[v.kind]
	var pick: int = v.get("next", -1)
	v.next = -1
	if pick < 0: pick = _pick_next(v)
	if pick < 0:
		return false
	var old_half: float = CityMap.road_w(map.edges[v.e]) * 0.5
	var nh: float = CityMap.road_w(map.edges[pick]) * 0.5
	v.lane = clamp(v.lane / max(0.1, old_half) * nh, -nh * 0.9, nh * 0.9)
	v.shift_t = 0.0
	if not kd.alley:
		v.lane = abs(v.lane) if map.edges[pick].oneway == 0 else v.lane
	v.e = pick
	v.from = at
	v.s = 0.0
	v.stopline = false
	return true

# ------------------------------------------------------------------ tắc đường
func _jam_tick(delta: float) -> void:
	if not jam.is_empty():
		jam.t -= delta
		var mid: Vector3 = (map.nodes[map.edges[jam.e].a] + map.nodes[map.edges[jam.e].b]) * 0.5
		if jam.t <= 0.0 or mid.distance_to(player.position) > DESPAWN:
			jam = {}
		elif horn_cd <= 0.0 and mid.distance_to(player.position) < 70.0:
			horn_cd = rng.randf_range(1.2, 4.0)
			Sfx.play("horn", -20.0, rng.randf_range(0.75, 1.25))
		return
	_jam_cd -= delta
	if not jam_on or _jam_cd > 0.0:
		return
	var rush: float = Game.rush_factor()
	_jam_cd = rng.randf_range(45.0, 90.0) / maxf(0.6, rush)
	if rng.randf() < clampf((rush - 0.7) * 0.75, 0.0, 0.95):
		var pick := _jam_spot()
		if not pick.is_empty():
			start_jam(pick[0], pick[1])

func _jam_spot() -> Array:
	## [cạnh, nút vào]: ưu tiên phố lớn trên tuyến phía trước, không thì một phố gần đó. Phải đủ xa để không thấy xe hiện ra.
	var out: Array = []
	var r: Array = route_hint.call() if route_hint.is_valid() else []
	for i in r.size() - 1:
		for e in map.adj[r[i]]:
			if map.other(e, r[i]) == r[i + 1] and _jam_ok(e, r[i]):
				out.append([e, r[i]])
	if not out.is_empty():
		return out[rng.randi() % mini(out.size(), 3)]
	for e in map.edges.size():
		var from: int = map.edges[e].a if rng.randf() < 0.5 else map.edges[e].b
		if _jam_ok(e, from):
			out.append([e, from])
	return out[rng.randi() % out.size()] if not out.is_empty() else []

func _jam_ok(e: int, from: int) -> bool:
	var ed: Dictionary = map.edges[e]
	if ed.hidden or not ed.kind in [CityMap.Kind.MAIN, CityMap.Kind.STREET] or ed.len < 70.0 or not map.can_travel(e, from):
		return false
	var a := map.project(player.position, e)
	return a.dist > 75.0 and map.nodes[from].distance_to(player.position) < 260.0

func start_jam(e: int, from: int) -> void:
	var ed: Dictionary = map.edges[e]
	var to := map.other(e, from)
	jam = {"e": e, "from": from, "t": rng.randf_range(70.0, 120.0)}
	var half: float = CityMap.road_w(ed) * 0.5
	var lanes: Array = [0.24, 0.52, 0.8] if ed.kind == CityMap.Kind.MAIN else [0.3, 0.72]
	var s0: float = ed.len - city.node_radius(to) - 3.0
	var n := int((26 if ed.kind == CityMap.Kind.MAIN else 16) * clampf(Gfx.q("crowd") + 0.2, 0.6, 1.1))
	var tail: Array = lanes.map(func(_l): return s0)
	for i in n:
		var ki := _pick_kind()
		if ki < 0:
			break
		var kd: Dictionary = kinds[ki]
		var l := 0
		for j in lanes.size():
			if tail[j] > tail[l]: l = j
		if not kd.alley:
			l = 0 if lanes.size() == 2 else mini(l, 1)      # ô tô đứng làn trong, chừa mép cho xe máy lách
		var s: float = tail[l] - kd.len * 0.5
		if s < 10.0:
			continue
		tail[l] = s - kd.len * 0.5 - rng.randf_range(1.4, 3.2)
		var v := {"kind": ki, "e": e, "from": from, "s": s, "lane": (lanes[l] + rng.randf_range(-0.05, 0.05)) * half, "speed": 0.0,
			"vmax": kd.max_speed * rng.randf_range(0.8, 1.1), "len": kd.len, "radius": kd.radius, "yaw": 0.0, "pos": Vector3.ZERO,
			"blocked": 0.0, "stopline": false, "habit": "", "shift": 0.0, "shift_to": 0.0, "shift_t": 0.0, "stun": 0.0, "fall": 0.0}
		_place(v)
		if vehicles.any(func(o): return o.pos.distance_to(v.pos) < (o.len + v.len) * 0.5 and absf(o.lane - v.lane) < 1.5):
			continue
		v.yaw = v.target_yaw
		vehicles.append(v)
		kd.used += 1
	jammed.emit(ed.name)

func _jam_crawl(v: Dictionary) -> float:
	## Nhích rồi lại dừng, dồn thành từng đợt từ đầu hàng xuống cuối hàng.
	return 2.6 * clampf(sin(time * 0.55 + v.s * 0.07) + 0.25, 0.0, 1.0)

func _process(delta: float) -> void:
	if map == null:
		return
	time += delta
	_jam_tick(delta)
	_update_light_visuals()
	horn_cd -= delta
	# sinh và cất xe
	var want := target_count()
	var spawned := 0
	while vehicles.size() < want and spawned < 3:
		_spawn()
		spawned += 1
	var keep: Array[Dictionary] = []
	for v in vehicles:
		if v.pos.distance_to(player.position) > DESPAWN:
			kinds[v.kind].used -= 1
		else:
			keep.append(v)
	vehicles = keep
	# nhóm xe theo (cạnh, hướng) để tìm xe phía trước
	var groups := {}
	edge_load.clear()
	for v in vehicles:
		var key: int = v.e * 2 + (0 if v.from == map.edges[v.e].a else 1)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(v)
		edge_load[v.e] = edge_load.get(v.e, 0) + 1
	var rush: float = Game.rush_factor()
	var slow: float = clamp(1.25 - rush * 0.28, 0.45, 1.0)
	var flash_i := 0
	var blink := fmod(time, 0.36) < 0.2
	for v in vehicles:
		# vừa bị đâm: đứng lại, xe đổ rồi dựng dậy
		if v.stun > 0.0:
			v.stun -= delta
			v.speed = 0.0
			v.fall = move_toward(v.fall, 1.15 if v.get("down", false) and v.stun > 1.0 else 0.0, delta * 3.5)
			continue
		v.fall = 0.0
		v.shift_t -= delta
		v.shift = move_toward(v.shift, v.shift_to if v.shift_t > 0.0 else 0.0, delta * 1.7)
		var ed: Dictionary = map.edges[v.e]
		var len: float = ed.len
		var desired: float = v.vmax * (slow if ed.kind == CityMap.Kind.MAIN else 0.85)
		if ed.kind == CityMap.Kind.ALLEY:
			desired = min(desired, 5.5)
		if not jam.is_empty() and v.e == jam.e and v.from == jam.from and v.s > 8.0:
			desired = minf(desired, _jam_crawl(v))
		# đèn đỏ
		var stop_at := INF
		var r := city.node_radius(v.to)
		var st := light_state(v.to, v.dir)
		if v.habit == "red" and st == "red":
			desired *= 0.7
		elif st == "red" or (st == "yellow" and len - v.s > r + 6.0):
			stop_at = len - r - 1.5
			if st == "red" and _may_turn_right(v, len - v.s):
				stop_at = INF
				desired = minf(desired, 3.6)
		# xe phía trước cùng chiều
		var key: int = v.e * 2 + (0 if v.from == ed.a else 1)
		for o in groups.get(key, []):
			if o == v:
				continue
			var gap: float = o.s - v.s
			if gap > 0.0 and gap < 18.0 and abs(o.at_lane - v.at_lane) < (o.radius + v.radius + 0.25):
				stop_at = min(stop_at, v.s + gap - (o.len + v.len) * 0.5 - 1.2)
		# người sang đường, xe đỗ phía trước
		for o in obstacles:
			var od: Vector3 = o.pos - v.pos
			var of := od.dot(v.dir)
			if of > 0.0 and of < 16.0:
				var ol: float = od.dot(v.dir.cross(Vector3.UP))
				if absf(ol) < v.radius + o.r + 0.5:
					stop_at = min(stop_at, v.s + of - v.len * 0.5 - o.r - 1.2)
					if v.speed < 1.0 and o.r > 0.9 and v.shift_t <= 0.0:
						_dodge(v, ol, ed)       # xe đỗ chắn lối: lách qua
		# người chơi phía trước
		var to_p: Vector3 = player.position - v.pos
		var fwd_d := to_p.dot(v.dir)
		var lat_d: float = abs(to_p.dot(v.dir.cross(Vector3.UP)))
		if fwd_d > 0.0 and fwd_d < 14.0 and lat_d < v.radius + 0.9:
			stop_at = min(stop_at, v.s + fwd_d - v.len * 0.5 - 1.6)
			v.blocked += delta
			# bị chắn lâu: xe máy tìm đường lách
			if v.blocked > 1.0 and kinds[v.kind].len < 2.5 and v.shift_t <= 0.0 and st != "red":
				_dodge(v, to_p.dot(v.dir.cross(Vector3.UP)), ed)
			if v.blocked > 1.6 and horn_cd <= 0.0 and fwd_d < 9.0:
				horn_cd = 4.0
				v.blocked = 0.0
				Sfx.play("horn", -16.0 - fwd_d, rng.randf_range(0.8, 1.2))
		else:
			v.blocked = 0.0
		# người chơi lấn làn: xe đối diện nháy đèn
		if wrong_lane and flash_i < _flash.size() and fwd_d > 4.0 and fwd_d < 45.0 and lat_d < 5.0 and v.dir.dot(player.forward()) < -0.6:
			_flash[flash_i].visible = blink
			_flash[flash_i].position = v.pos + v.dir * (v.len * 0.5 + 0.15) + Vector3.UP * 0.9
			flash_i += 1
		var target_v := desired
		if stop_at != INF:
			var dist_to_stop: float = stop_at - v.s
			target_v = min(target_v, max(0.0, sqrt(max(0.0, 2.0 * 4.5 * dist_to_stop))))
			if dist_to_stop < 0.3:
				target_v = 0.0
		v.speed = move_toward(v.speed, target_v, (3.0 if target_v > v.speed else 7.0) * delta)
		v.s += v.speed * delta
		if v.s >= len:
			var over: float = v.s - len
			if _choose_next(v):
				v.s = over
			else:
				v.s = len
				v.speed = 0.0
		_place(v)
		v.yaw = lerp_angle(v.yaw, v.target_yaw, 1.0 - exp(-delta * 7.0))
	while flash_i < _flash.size():
		_flash[flash_i].visible = false
		flash_i += 1
	# cập nhật MultiMesh
	var counts := []
	counts.resize(kinds.size())
	counts.fill(0)
	for v in vehicles:
		var kd: Dictionary = kinds[v.kind]
		var i: int = counts[v.kind]
		counts[v.kind] = i + 1
		kd.mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, v.yaw) * Basis(Vector3.BACK, v.fall), v.pos))
	for i in kinds.size():
		kinds[i].mm.visible_instance_count = counts[i]

func _dodge(v: Dictionary, other_lat: float, ed: Dictionary) -> void:
	## Lách sang bên còn trống, không vượt quá mép đường.
	var half: float = CityMap.road_w(ed) * 0.5
	var here: float = v.lane + v.shift
	var lo := -half * 0.85 if ed.oneway != 0 else (-half * 0.3)
	var hi := half * 0.92
	var left := here + other_lat - 2.3
	var right := here + other_lat + 2.3
	var to := left
	if left < lo or (right <= hi and absf(right - here) < absf(left - here)):
		to = right
	if to < lo or to > hi:
		return
	v.shift_to = to - v.lane
	v.shift_t = 3.2

func honk(p: Vector3, fwd: Vector3) -> String:
	## Người chơi bấm còi. Xe ngay trước dạt sang phải (hoặc trái nếu hết chỗ).
	## Trả về "red" nếu xe trước đang chờ đèn đỏ, "ok" nếu có xe nhường, "" nếu không có ai.
	var res := ""
	for v in vehicles:
		var d: Vector3 = v.pos - p
		var f := d.dot(fwd)
		if f < 0.5 or f > 20.0 or v.dir.dot(fwd) < 0.7 or v.stun > 0.0:
			continue
		if absf(d.dot(fwd.cross(Vector3.UP))) > 1.9:
			continue
		if light_state(v.to, v.dir) == "red" and v.speed < 1.0:
			shout.emit("coi_dendo", v.pos)
			return "red"
		if v.shift_t <= 0.0:
			_dodge(v, -d.dot(v.dir.cross(Vector3.UP)), map.edges[v.e])
			res = "ok"
	return res

func stun(v: Dictionary, sec: float, down: bool) -> void:
	v.stun = sec
	v.down = down and kinds[v.kind].len < 2.5

func tag_of(v: Dictionary) -> String:
	return kinds[v.kind].tag

func push_player(p: Vector3, fwd: Vector3, speed: float) -> Dictionary:
	## Va chạm đơn giản giữa xe người chơi (hình tròn) và xe khác (hình viên thuốc).
	var res := {"hit": false, "pos": p, "v": {}, "rel": 0.0}
	for v in vehicles:
		var d: Vector3 = p - v.pos
		if d.length_squared() > 64.0:
			continue
		var along: float = clamp(d.dot(v.dir), -v.len * 0.5 + v.radius, v.len * 0.5 - v.radius)
		var closest: Vector3 = v.pos + v.dir * along
		var off: Vector3 = p - closest
		off.y = 0
		var min_d: float = v.radius + 0.42
		if off.length() < min_d:
			var n := off.normalized() if off.length() > 0.01 else -fwd
			p = closest + n * min_d
			res.hit = true
			res.pos = p
			res.v = v
			res.rel = (fwd * speed - v.dir * v.speed).dot(-n)
	return res

func congestion(e: int) -> float:
	## 0..1: mức đông của cạnh, dùng để tô bản đồ và tính tuyến tránh tắc.
	if not jam.is_empty() and jam.e == e:
		return 1.0
	var ed: Dictionary = map.edges[e]
	var base: float = clamp((Game.rush_factor() - 1.0) * 0.45, 0.0, 0.7) if ed.kind == CityMap.Kind.MAIN else 0.0
	var load: float = edge_load.get(e, 0) / max(1.0, ed.len / 25.0)
	return clamp(base + load * 0.6, 0.0, 1.0)

func vehicles_near(p: Vector3, r: float) -> int:
	var c := 0
	for v in vehicles:
		if v.pos.distance_to(p) < r:
			c += 1
	return c
