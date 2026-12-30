class_name PhotoFront
extends Node3D
## Vài phố nổi tiếng dán ảnh chụp thật lên đúng từng căn nhà, do tools/pho_anh.py ghép từ ảnh 360 trên Mapillary (CC BY-SA 4.0).
## RealHouses vẫn dựng thân nhà, hông và mái; ở đây chỉ là lớp ảnh trước mặt nhà. Không có tệp ảnh thì phố vẫn là nhà 3D như thường.
## Ở xa mọi tấm dùng chung một ảnh gộp nhỏ, tới gần mới nạp ảnh nét của tấm đó.

const DIR := "res://assets/map/anh_pho/"
const FILE := "res://assets/map/anh_pho.json"
const OUT := 0.06                                 # ảnh nằm trước tường chừng này mét
const NEAR := [70.0, 110.0, 150.0, 190.0]         # theo mức đồ họa: gần hơn thì dùng ảnh nét

static var data := {}
static var walls := {}      # số thứ tự nhà -> {cạnh: cao thân nhà}

var tiles: Array = []       # {mat, name, box, near, wait}
var focus := Vector3.INF     # chỗ xe đang đứng, CityBuilder báo
var _far: Texture2D
var loaded := 0             # đã nạp bao nhiêu ảnh nét, cho tools/ride_bench.gd
var load_ms := 0.0          # khung hình này tốn bao lâu để nạp (web nạp ngay trong khung hình)
var _next := 0.0
var _night := 0.0

static func prepare() -> void:
	data = {}
	walls = {}
	if not FileAccess.file_exists(FILE) or not ResourceLoader.exists(DIR + "xa.webp"):
		return
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if int(d.count) != CityMap.real.houses.size():
		push_warning("anh_pho.json ghép theo bản đồ cũ, chạy lại tools/pho_anh.py cat")
		return
	data = d
	for h in d.houses:
		var w := {}
		for q: Array in d.houses[h]:
			w[int(q[0])] = q[4]
		walls[int(h)] = w

func _init() -> void:
	name = "PhotoFront"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_far = load(DIR + "xa.webp")
	var kits: Array = []
	for t: Array in data.tiles:
		kits.append(MeshKit.new())
	for h in data.houses:
		var ring := RealHouses.ring_of(CityMap.real.houses[int(h)])
		for q: Array in data.houses[h]:
			_put(kits[int(q[1])], ring[int(q[0])], ring[(int(q[0]) + 1) % ring.size()], q[2], q[3], data.tiles[int(q[1])][1])
	for f: Array in data.fills:
		_put(kits[int(f[0])], Vector2(f[1], f[2]), Vector2(f[3], f[4]), f[5], f[6], data.tiles[int(f[0])][1])
	var sh: Shader = load("res://shaders/anh_pho.gdshader")
	for i in kits.size():
		if kits[i].is_empty():
			continue
		var t: Array = data.tiles[i]
		var mat := ShaderMaterial.new()
		mat.shader = sh
		var mi := MeshInstance3D.new()
		mi.mesh = kits[i].to_mesh()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # bóng của khối nhà do ShadeMap lo
		mi.set_meta("loai", "photo")
		add_child(mi)
		var o := {"mat": mat, "name": t[0], "box": mi.mesh.get_aabb(), "uv": Vector4(t[2], t[3], t[4], t[5]), "near": false, "wait": false}
		tiles.append(o)
		_show_far(o)

static func _put(kit: MeshKit, a: Vector2, b: Vector2, u0: float, u1: float, tall: float) -> void:
	var out := Vector2(b.y - a.y, a.x - b.x).normalized()
	a += out * OUT
	b += out * OUT
	var up := Vector3.UP * tall
	var p := Vector3(a.x, 0, a.y)
	var q := Vector3(b.x, 0, b.y)
	# nhìn từ lòng đường: b ở bên trái, a ở bên phải
	kit.quad_uv(q, p, p + up, q + up, Rect2(u1, 0, u0 - u1, 1))

func _show_far(o: Dictionary) -> void:
	o.near = false
	o.mat.set_shader_parameter("anh", _far)
	o.mat.set_shader_parameter("o", o.uv)

func set_night(f: float) -> void:
	if absf(f - _night) < 0.002:
		return
	_night = f
	for o in tiles:
		o.mat.set_shader_parameter("night", f)

static func _gap(b: AABB, p: Vector3) -> float:
	return Vector2(p.x - clampf(p.x, b.position.x, b.end.x), p.z - clampf(p.z, b.position.z, b.end.z)).length()

func settled() -> bool:
	return tiles.all(func(o): return o.near or _gap(o.box, focus) >= NEAR[Gfx.level])

func load_all() -> void:
	for o in tiles:
		if not o.near and _gap(o.box, focus) < NEAR[Gfx.level]:
			o.wait = false
			_show_near(o, load(DIR + o.name + ".webp"))

func _process(dt: float) -> void:
	## Mỗi lần đổi nhiều nhất một tấm để khỏi khựng khung hình.
	load_ms = 0.0
	_next -= dt
	if _next > 0.0 or focus == Vector3.INF:
		return
	_next = 0.04
	var r: float = NEAR[Gfx.level]
	var want = null
	var best := r
	for o in tiles:
		if o.wait:      # đang nạp dở ở luồng phụ
			var file: String = DIR + o.name + ".webp"
			if ResourceLoader.load_threaded_get_status(file) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				o.wait = false
				_show_near(o, ResourceLoader.load_threaded_get(file))
			return
		var d := _gap(o.box, focus)
		if o.near and d > r * 1.25:
			_show_far(o)
		elif not o.near and d < best:
			best = d
			want = o
	if want != null:
		var t := Time.get_ticks_usec()
		want.wait = ResourceLoader.load_threaded_request(DIR + want.name + ".webp") == OK
		load_ms = (Time.get_ticks_usec() - t) / 1000.0

func _show_near(o: Dictionary, tex: Texture2D) -> void:
	if tex == null:
		return
	o.near = true
	loaded += 1
	o.mat.set_shader_parameter("anh", tex)
	o.mat.set_shader_parameter("o", Vector4(0, 0, 1, 1))
