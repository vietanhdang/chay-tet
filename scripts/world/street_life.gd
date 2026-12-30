class_name StreetLife
extends Node3D
## Người và vật trên đường quanh người chơi: người đi vỉa hè, người sang đường, gánh hàng rong,
## chó chạy ngang, ô tô đỗ chắn lối. Người bị đụng chỉ ngã ngồi rồi đứng dậy, không có thương tích nặng.

signal shout(cat: String, pos: Vector3, kind: String)
signal yielded(ent: Dictionary)

const R_MIN := 38.0
const R_MAX := 120.0
const DESPAWN := 150.0
const MAX_CROSS := 2          # cùng lúc nhiều nhất chừng này người đang sang hoặc chờ sang đường

var map: CityMap
var city: CityBuilder
var bike: Bike
var traffic: Traffic
var keep_clear: Array[Vector3] = []     # quanh điểm đón, trả: không đặt xe chắn lối
var fear := 0                           # mức tai tiếng của người lái: từ 2 trở lên thấy xe là người ta chạy
var calm := false                       # đang mở ô chat: không ai bất ngờ sang đường
var ents: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
var _mat: ShaderMaterial
var _meshes := {}
var _t := 0.0

func setup(m: CityMap, c: CityBuilder, b: Bike, t: Traffic) -> void:
	map = m
	city = c
	bike = b
	traffic = t
	rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS      # dựng sẵn cả khi đang ở màn hình đầu; đi lại vẫn dừng theo Game.paused
	for k in ["nguoi", "sinhvien", "bacu", "ganhhang"]:
		for v in 4:
			for f in range(-1, STEPS):
				_warm.append([k, v, f])
	_mat = ShaderMaterial.new()
	_mat.shader = Gfx.shader("res://shaders/city.gdshader")
	_mat.set_shader_parameter("wall_tex_amount", 0.0)

func set_night(f: float) -> void:
	_mat.set_shader_parameter("night", f)

func clear() -> void:
	for e in ents:
		e.node.queue_free()
	ents.clear()
	traffic.obstacles.clear()

const STEPS := 8
const STILL := ["cho", "oto"]

func _mesh_for(kind: String, v: int, frame: int = -1) -> Mesh:
	## frame -1 là đứng, 0..7 là nhịp bước đi.
	var step := frame / float(STEPS) if frame >= 0 else -1.0
	var look := kind + str(v)
	var key := look + "|" + str(frame)
	if _meshes.has(key):
		return _meshes[key]
	var kit := MeshKit.new()
	var r := RandomNumberGenerator.new()
	r.seed = hash(look)
	match kind:
		"bacu":
			Props.person(kit, Vector3.ZERO, 0.0, r, false, "non", step)
			kit.boxp(Vector3(0.34, 0.5, 0.2), Vector3(0.05, 1.0, 0.05), Color("#8a6a3a"))
			kit.boxp(Vector3(-0.34, 0.6, 0.1), Vector3(0.28, 0.32, 0.18), Color("#c0392b"))
		"ganhhang":
			Props.vendor(kit, Vector3.ZERO, 0.0, r, step)
		"sinhvien":
			Props.person(kit, Vector3.ZERO, 0.0, r, false, "", step)
			kit.boxp(Vector3(0, 1.2, -0.22), Vector3(0.34, 0.46, 0.18), Color("#2c7bd6"))
			for s in [-1.0, 1.0]:
				kit.sq(Transform3D(Basis(), Vector3(0.135 * s, 1.52, 0.03)), Vector3(0.025, 0.05, 0.045), 0.9, Color("#f4f4f2"), 7, 4)
		"cho":
			var col: Color = [Color("#c98a3c"), Color("#6b4a2c"), Color("#e9ddc4"), Color("#2b2624")][v]
			var t := Transform3D()
			kit.sq(Transform3D(Basis(), Vector3(0, 0.42, 0)), Vector3(0.12, 0.14, 0.34), 0.85, col, 10, 6)
			kit.sq(Transform3D(Basis(), Vector3(0, 0.62, 0.38)), Vector3(0.1, 0.1, 0.12), 0.95, col, 10, 6)
			kit.sq(Transform3D(Basis(), Vector3(0, 0.585, 0.5)), Vector3(0.05, 0.045, 0.08), 0.9, col.darkened(0.3), 8, 5)
			kit.limb(t, Vector3(0, 0.5, 0.24), Vector3(0, 0.6, 0.34), 0.085, 0.075, col)
			kit.limb(t, Vector3(0, 0.5, -0.32), Vector3(0, 0.76, -0.46), 0.03, 0.018, col)
			for x in [-0.07, 0.07]:
				kit.limb(t, Vector3(x, 0.69, 0.35), Vector3(x * 1.3, 0.77, 0.33), 0.03, 0.015, col.darkened(0.3), 5)
				for z in [-0.24, 0.24]:
					kit.limb(t, Vector3(x, 0.36, z), Vector3(x, 0.04, z + 0.02), 0.045, 0.028, col.darkened(0.1), 6)
		"oto":
			Models.detail = 0.62
			_meshes[key] = Models.car([Color("#f4f4f2"), Color("#1f1f22"), Color("#a7adb3"), Color("#22507a")][v])
			Models.detail = 1.0
			return _meshes[key]
		_:
			Props.person(kit, Vector3.ZERO, 0.0, r, false, "", step)
	_meshes[key] = kit.to_mesh()
	return _meshes[key]

func spawn(kind: String, state: String, pos: Vector3, to: Vector3, speed: float) -> Dictionary:
	var n := MeshInstance3D.new()
	var v := rng.randi() % 4
	n.mesh = _mesh_for(kind, v)
	n.material_override = _mat
	add_child(n)
	var d := to - pos
	d.y = 0.0
	var e := {"node": n, "kind": kind, "v": v, "state": state, "pos": pos, "to": to, "dir": d.normalized(), "speed": speed,
		"t": rng.randf() * 3.0, "wait": rng.randf_range(0.3, 1.2), "r": 1.0 if kind == "oto" else 0.35, "after": Vector3.ZERO,
		"thanked": false, "scared": false, "hurry": 1.0, "leave": -1.0}
	ents.append(e)
	_draw(e, 0.0)
	return e

func want_count() -> int:
	var h: float = fmod(Game.s.clock / 60.0, 24.0)
	return 3 if h >= 22.0 or h < 6.0 else int(7 * minf(Gfx.q("crowd"), 1.2))

func _try_spawn() -> void:
	# ưu tiên phía trước mặt người chơi
	var a: float = bike.yaw + (rng.randf_range(-0.7, 0.7) if rng.randf() < 0.75 else rng.randf() * TAU)
	var p := bike.position + Vector3(sin(a), 0, cos(a)) * rng.randf_range(R_MIN, R_MAX)
	var ne := map.nearest_edge(p, false)
	if ne.edge < 0 or ne.dist > 30.0 or ne.point.distance_to(bike.position) < R_MIN:
		return
	var ed: Dictionary = map.edges[ne.edge]
	if ed.kind == CityMap.Kind.BRIDGE:
		return
	# tránh ngay giữa ngã tư
	if min(ne.t, 1.0 - ne.t) * ed.len < 16.0:
		return
	for e in ents:
		if e.pos.distance_to(ne.point) < 9.0:
			return
	var dir := map.edge_dir(ne.edge)
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var right := dir.cross(Vector3.UP) * side
	var half: float = CityMap.road_w(ed) * 0.5
	var walk: float = half + CityMap.walk_w(ed) * 0.45
	var x := rng.randf()
	if ed.kind == CityMap.Kind.ALLEY or x < 0.68:
		# đi dọc vỉa hè
		var along := dir * (1.0 if rng.randf() < 0.5 else -1.0)
		var room: float = (1.0 - ne.t if along.dot(dir) > 0.0 else ne.t) * ed.len - 10.0
		if room > 8.0:
			var k: String = ["nguoi", "nguoi", "sinhvien", "bacu", "ganhhang"][rng.randi() % 5]
			spawn(k, "walk", ne.point + right * walk, ne.point + right * walk + along * min(room, 60.0), rng.randf_range(0.7, 1.3))
	elif x < 0.93:
		if ents.filter(func(e): return e.state in ["wait", "cross"]).size() >= MAX_CROSS:
			return
		var k: String = ["nguoi", "nguoi", "sinhvien", "bacu", "ganhhang", "cho"][rng.randi() % 6]
		var sp: float = {"nguoi": 1.4, "sinhvien": 1.3, "bacu": 0.95, "ganhhang": 1.05, "cho": 3.6}[k]
		var e := spawn(k, "wait", ne.point + right * walk, ne.point - right * walk, sp)
		e.after = dir * (20.0 if rng.randf() < 0.5 else -20.0)
	elif ed.kind == CityMap.Kind.STREET and ents.filter(func(e): return e.kind == "oto").size() < 1:
		for c in keep_clear:
			if c.distance_to(ne.point) < 45.0:
				return
		# đỗ quay đúng chiều của làn bên đó
		var hd: Vector3 = dir if side > 0.0 else -dir
		if map.is_wrong_way(ne.edge, hd):
			hd = -hd
		var pos: Vector3 = ne.point + right * (half - 1.2)
		var e := spawn("oto", "park", pos, pos + hd * 40.0, 4.5)
		e.r = 1.05

func honk(p: Vector3, fwd: Vector3) -> void:
	## Người chơi bấm còi: người đang sang đường đi nhanh lên, chủ xe đỗ ẩu chạy ra.
	for e in ents:
		var d: Vector3 = e.pos - p
		if d.length() > 22.0 or d.normalized().dot(fwd) < 0.55:
			continue
		if e.state == "cross" and e.hurry < 1.5:
			e.hurry = 1.7
			if e.kind == "cho":
				Sfx.play("bark", -8.0)
			else:
				shout.emit("coi_nguoi", e.pos, e.kind)
		elif e.state == "park" and e.leave < 0.0 and d.length() < 16.0:
			e.leave = 1.8
			shout.emit("do_xe", e.pos, "")

func push(p: Vector3, fwd: Vector3, speed: float) -> Dictionary:
	## Va chạm giữa xe người chơi và người, xe đỗ. Chó luôn tránh kịp.
	var res := {"hit": false, "pos": p, "ent": {}}
	for e in ents:
		if e.state in ["fallen", "gone"] or e.kind == "cho":
			continue
		var c: Vector3 = e.pos
		if e.kind == "oto":
			var along: float = clamp((p - c).dot(e.dir), -1.1, 1.1)
			c += e.dir * along
		var off := p - c
		off.y = 0.0
		var min_d: float = e.r + 0.42
		if off.length() < min_d:
			res.hit = true
			res.ent = e
			res.pos = c + (off.normalized() if off.length() > 0.01 else -fwd) * min_d
			return res
	return res

func knock(e: Dictionary) -> void:
	e.state = "fallen"
	e.t = 0.0
	e.thanked = true      # vừa bị đụng thì không cảm ơn nữa

func _draw(e: Dictionary, bob: float) -> void:
	var yaw := atan2(e.dir.x, e.dir.z)
	var b := Basis(Vector3.UP, yaw)
	var y := 0.0
	if e.state == "fallen":
		b = b * Basis(Vector3.RIGHT, -0.9)      # ngồi bệt, ngả ra sau
		y = 0.05
	elif bob > 0.0 and not e.kind in STILL:
		e.node.mesh = _mesh_for(e.kind, e.v, int(e.t * bob * STEPS / TAU) % STEPS)
	elif bob > 0.0 and e.kind == "cho":
		b = b * Basis(Vector3.BACK, sin(e.t * bob) * 0.05)
		y = absf(sin(e.t * bob)) * 0.05
	if bob == 0.0 and not e.kind in STILL:
		e.node.mesh = _mesh_for(e.kind, e.v)
	e.node.transform = Transform3D(b, e.pos + Vector3.UP * y)

var _warm: Array = []        # khung bước đi cần dựng sẵn, mỗi khung hình làm một cái

func _process(delta: float) -> void:
	if not _warm.is_empty():
		var w: Array = _warm.pop_back()
		_mesh_for(w[0], w[1], w[2])
	if map == null or Game.paused:
		return
	_t -= delta
	if _t <= 0.0:
		_t = 0.25
		if ents.size() < want_count():
			_try_spawn()
	traffic.obstacles.clear()
	var keep: Array[Dictionary] = []
	for e in ents:
		_step(e, delta)
		if e.state == "gone" or e.pos.distance_to(bike.position) > DESPAWN:
			e.node.queue_free()
			continue
		keep.append(e)
		if e.state in ["cross", "fallen", "park"]:
			traffic.obstacles.append({"pos": e.pos, "r": e.r})
	ents = keep

func _step(e: Dictionary, delta: float) -> void:
	e.t += delta
	var to_b: Vector3 = bike.position - e.pos
	var dist := to_b.length()
	match e.state:
		"wait":
			# đợi: không bước ra khi xe đã quá gần để kịp phanh
			e.wait -= delta
			var stop_need := 12.0 + bike.speed * 1.9
			var coming: bool = bike.forward().dot(-to_b) > 0.0
			if e.wait <= 0.0 and not calm and (dist > stop_need or not coming or bike.speed < 1.0) and dist < 75.0 and not _car_close(e):
				e.state = "cross"
			_draw(e, 0.0)
			return
		"park":
			if e.leave >= 0.0:
				e.leave -= delta
				if e.leave <= 0.0:
					e.state = "drive"
			_draw(e, 0.0)
			return
		"drive":
			e.speed = min(e.speed + delta * 2.0, 8.0)
		"fallen":
			if e.t > 7.0:
				e.state = "cross"
				e.hurry = 1.3
			_draw(e, 0.0)
			return
	if fear >= 2 and not e.scared and dist < 17.0 and bike.speed > 4.0 and e.state in ["walk", "cross"] and e.kind != "cho" and bike.forward().dot(-to_b) > 0.0:
		e.scared = true
		e.hurry = 2.3
		shout.emit("ne", e.pos, e.kind)
	var v: float = e.speed * e.hurry
	if e.state == "cross":
		var ahead := -to_b
		var f := ahead.dot(bike.forward())
		var lat: float = absf(ahead.dot(bike.forward().cross(Vector3.UP)))
		if e.kind == "cho":
			# chó: thấy xe gần thì vọt nhanh
			if f > 0.0 and f < 12.0 and bike.speed > 2.0:
				v *= 1.9
				if not e.scared:
					e.scared = true
					Sfx.play("bark", -6.0)
					shout.emit("cho", e.pos, "")
		elif f > 0.0 and f < 2.5 + bike.speed * 0.9 and bike.speed > 3.0 and lat < 2.4:
			# xe lao tới sát: đứng khựng lại
			v = 0.0
			if not e.scared and f < 6.0:
				e.scared = true
				shout.emit("suyt", e.pos, e.kind)
		# được nhường đường
		if not e.thanked and e.kind != "cho" and f > 0.0 and f < 13.0 and lat < 4.0 and bike.speed < 0.8:
			e.thanked = true
			yielded.emit(e)
	var left: Vector3 = e.to - e.pos
	left.y = 0.0
	if left.length() < 0.15 + v * delta:
		if e.state == "cross" and e.after != Vector3.ZERO:
			e.state = "walk"
			e.hurry = 1.0
			e.to = e.pos + e.after
			e.dir = e.after.normalized()
		else:
			e.state = "gone"
		return
	e.pos += left.normalized() * v * delta
	_draw(e, 0.0 if e.kind == "oto" or v == 0.0 else (14.0 if e.kind == "cho" else 7.0))

func _car_close(e: Dictionary) -> bool:
	for v in traffic.vehicles:
		var d: Vector3 = e.pos - v.pos
		if d.length() < 14.0 and d.dot(v.dir) > 0.0 and v.speed > 3.0:
			return true
	return false
