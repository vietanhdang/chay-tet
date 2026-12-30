extends Node
## Đo cảm giác lái: xe trễ bao lâu sau khi bấm phím, và hình xe có đi đều giữa các khung hình không.
## godot -- --ride-feel   (chạy có cửa sổ, chừng 25 giây)
var m: Node

func key(k: int, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k; e.keycode = k; e.pressed = on
	Input.parse_input_event(e)

func awake() -> void:
	## Bảng thoại bật lên giữa lúc đo thì đóng lại, không thì xe đứng yên.
	if m.screens.is_open(): m.screens.close()
	if get_tree().paused: get_tree().paused = false
	m.bike.input_enabled = true
	m.bike.frozen = 0.0

func tick() -> void:
	awake()
	await get_tree().physics_frame

func lane(v: float) -> void:
	## Đặt xe giữa đoạn phố dài nhất, đường trống.
	var best := 0
	for i in m.map.edges.size():
		if m.map.edges[i].len > m.map.edges[best].len: best = i
	var ed: Dictionary = m.map.edges[best]
	m.street.clear()
	m.bike.place(m.map.nodes[ed.a].lerp(m.map.nodes[ed.b], 0.12), m.map.edge_dir(best))
	m.bike.steer = 0.0
	m.bike.lean = 0.0
	m.bike.speed = v
	m.cam.snap()

func turn(v: float) -> void:
	lane(v)
	for i in 10: await tick()
	m.bike.speed = v
	var y: float = m.bike.yaw
	key(KEY_D, true)
	var at := {}
	for i in 45:
		await tick()
		m.bike.speed = v
		var g := absf(rad_to_deg(wrapf(m.bike.yaw - y, -PI, PI)))
		for w in [2.0, 10.0, 25.0]:
			if g >= w and not at.has(w): at[w] = i + 1
	key(KEY_D, false)
	print("[lái] %2.0f km/h: xoay 2 độ sau %s ms, 10 độ sau %s ms, 25 độ sau %s ms" % [v * 3.6, ms(at.get(2.0)), ms(at.get(10.0)), ms(at.get(25.0))])
	await tick()
	# nhấp phím 0,1 giây thì lệch bao nhiêu
	lane(v)
	for i in 10: await tick()
	y = m.bike.yaw
	key(KEY_D, true)
	for i in 6: await tick()
	key(KEY_D, false)
	for i in 40: await tick()
	print("[lái] %2.0f km/h: nhấp phím 0,1 giây lệch %.1f độ" % [v * 3.6, absf(rad_to_deg(wrapf(m.bike.yaw - y, -PI, PI)))])

func ms(n: Variant) -> String:
	return "hơn 750" if n == null else str(roundi(n * 1000.0 / Engine.physics_ticks_per_second))

func speedup() -> void:
	lane(0.0)
	for i in 10: await tick()
	key(KEY_W, true)
	var t20 := 0
	var t40 := 0
	for i in 900:
		await tick()
		if t20 == 0 and m.bike.kmh() >= 20.0: t20 = i + 1
		if m.bike.kmh() >= 40.0:
			t40 = i + 1
			break
	key(KEY_W, false)
	print("[ga] 0-20 km/h: %.1f giây, 0-40 km/h: %.1f giây" % [t20 / 60.0, t40 / 60.0])

func even(fps: int) -> void:
	## Quãng hình xe đi mỗi khung so với quãng phải đi: 0% là đều tuyệt đối.
	Engine.max_fps = fps
	lane(8.0)
	m.bike.autopilot_speed = 8.0
	for i in 20: await get_tree().process_frame
	var body: Node3D = m.bike._lean_node
	var last := body.global_position
	var cam: Vector3 = m.cam.global_position
	var err: Array[float] = []
	var gap: Array[float] = []
	var still := 0
	var t := 0.0
	while t < 4.0:
		awake()
		await RenderingServer.frame_pre_draw
		var d := get_process_delta_time()
		t += d
		var go := body.global_position.distance_to(last)
		if go < 0.0005: still += 1
		err.append(absf(go - m.bike.speed * d) / maxf(m.bike.speed * d, 0.001))
		gap.append(absf(go - cam.distance_to(m.cam.global_position)))
		last = body.global_position
		cam = m.cam.global_position
	err.sort()
	gap.sort()
	m.bike.autopilot_speed = -1.0
	print("[đều] %d hình/giây: %d khung, xe đứng im ở %d khung, lệch giữa %.0f%%, 95%% dưới %.0f%%; xe rung so với máy quay 95%% dưới %.1f cm" % [fps, err.size(), still, err[err.size() / 2] * 100.0, err[int(err.size() * 0.95)] * 100.0, gap[int(gap.size() * 0.95)] * 100.0])

func run() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Gfx._auto = false
	m.screens.close()
	get_tree().paused = false
	m.bike.input_enabled = true
	m.traffic.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(1.0).timeout
	for v in [4.0, 8.0, 13.0]:
		await turn(v)
	await speedup()
	for f in [60, 90, 144]:
		await even(f)
	get_tree().quit()
