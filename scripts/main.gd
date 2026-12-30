extends Node3D
## Cảnh chính: dựng thành phố, xe, giao thông, GPS, giao diện, và điều phối một ngày chạy xe.

var map: CityMap
var city: CityBuilder
var bike: Bike
var cam: ChaseCamera
var sky: DayNight
var atlas: SignAtlas
var traffic: Traffic
var gps: GPS
var hud: HUD
var director: RideDirector
var screens: Screens
var waypoint: Waypoint
var police: Police
var street: StreetLife
var streets: StreetDirector
var wild: WildDirector
var lamps: StreetLamps
var stage: Stage
var homelife: HomeDirector
var feed: PhoneFeed

var playing := false
var board: RideBoard
var _last_node := -1
var _wrong_edge := -1
var _phase_money := 0
var hangouts: Hangouts
var roadside: Roadside
var _phase_rides := 0
var _last_result := {}
var _chat_active := false
var _shot := false
var _bot := false
var _test_ts := 1.0

var loader: Loader

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	loader = Loader.new()
	add_child(loader)
	if "--load-test" in OS.get_cmdline_user_args():
		Loader.force = true
	if not Loader.instant():
		await loader.begin("Đang dựng phố xá Hà Nội")
	map = CityMap.new()
	print("map: nodes=%d edges=%d (%d ms)" % [map.nodes.size(), map.edges.size(), Time.get_ticks_msec() - t0])
	Story.map = map
	if "--check-story" in OS.get_cmdline_user_args():
		var chk: Node = load("res://tools/check_story.gd").new()
		add_child(chk)
		chk.run()
		return
	sky = DayNight.new()
	add_child(sky)
	city = CityBuilder.new()
	add_child(city)
	city.setup(map)
	loader.progress(0.15)
	if "--check-lots" in OS.get_cmdline_user_args():
		for id in city.lots:
			print("%-14s tỉ lệ %.2f, lệch %.0f m" % [id, city.lots[id].scale, map.landmark_pos(id).distance_to(city.lots[id].center)])
		get_tree().quit()
		return
	atlas = SignAtlas.new()
	add_child(atlas)
	if DisplayServer.get_name() != "headless":
		atlas.build()
		await atlas.built
		city.set_sign_texture(SignAtlas.texture)

	bike = Bike.new()
	bike.map = map
	bike.potholes = city.potholes
	bike.covers = city.covers
	add_child(bike)
	_place_at("phongtro")
	cam = ChaseCamera.new()
	cam.target = bike
	add_child(cam)
	sky.follow = bike

	traffic = Traffic.new()
	add_child(traffic)
	traffic.setup(map, city, bike)
	bike.traffic = traffic
	gps = GPS.new()
	add_child(gps)
	gps.setup(map, traffic, bike)
	bike.assist_target = _assist_point

	hud = HUD.new()
	hud.map = map
	hud.bike = bike
	hud.gps = gps
	hud.traffic = traffic
	add_child(hud)
	hud.minimap.map = map
	hud.minimap.bike = bike
	hud.minimap.gps = gps
	hud.minimap.traffic = traffic
	hud.mirror.visible = false

	director = RideDirector.new()
	director.map = map
	director.bike = bike
	director.gps = gps
	director.hud = hud
	director.traffic = traffic
	waypoint = Waypoint.new()
	waypoint.bike = bike
	add_child(waypoint)
	director.waypoint = waypoint
	hud.waypoint = waypoint
	add_child(director)
	police = Police.new()
	add_child(police)
	police.setup(map, city, bike)
	police.pulled_over.connect(_on_pulled_over)
	street = StreetLife.new()
	add_child(street)
	street.setup(map, city, bike, traffic)
	bike.street = street
	lamps = StreetLamps.new()
	lamps.city = city
	lamps.bike = bike
	add_child(lamps)
	_apply_gfx()
	Gfx.changed.connect(_apply_gfx)

	add_child(Effects.new())
	stage = Stage.new()
	add_child(stage)
	screens = Screens.new()
	add_child(screens)
	board = RideBoard.new()
	board.m = self
	add_child(board)
	screens.board = board
	board.changed.connect(screens.refresh_ride)
	feed = PhoneFeed.new()
	add_child(feed)
	var wallet := Wallet.new()
	wallet.m = self
	add_child(wallet)
	hangouts = Hangouts.new()
	hangouts.m = self
	hangouts.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(hangouts)
	roadside = Roadside.new()
	roadside.m = self
	roadside.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(roadside)
	homelife = HomeDirector.new()
	homelife.m = self
	screens.home = homelife
	add_child(homelife)

	wild = WildDirector.new()
	add_child(wild)
	wild.setup(self)
	streets = StreetDirector.new()
	add_child(streets)
	streets.setup(self)
	streets.log_on = "--log" in OS.get_cmdline_user_args()
	_connect()
	if Loader.instant():
		_build_near()
	else:
		await loader.city(city, city.tet, bike.position, 0.2)
		loader.done()
	cam.snap()
	print("sẵn sàng sau %d ms" % (Time.get_ticks_msec() - t0))
	Sfx.start_loops()
	_apply_time()
	_parse_args()
	if "--street-test" in OS.get_cmdline_user_args() or "--wild-test" in OS.get_cmdline_user_args():
		Game.new_game()
		_start_playing()
		var st: Node = load("res://tools/wild_test.gd" if "--wild-test" in OS.get_cmdline_user_args() else "res://tools/street_test.gd").new()
		st.m = self
		add_child(st)
		st.run()
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--home-show="):
			var hs: Node = load("res://tools/home_show.gd").new()
			hs.m = self
			hs.out = a.split("=")[1]
			add_child(hs)
			hs.run()
			return
		if a.begins_with("--wild-show="):
			Game.new_game()
			var ws: Node = load("res://tools/wild_show.gd").new()
			ws.m = self
			ws.out = a.split("=")[1]
			add_child(ws)
			ws.run()
			return
		if a == "--life-test":
			Game.new_game()
			var lt: Node = load("res://tools/life_test.gd").new()
			lt.m = self
			add_child(lt)
			lt.run()
			return
		if a.begins_with("--stage-show="):
			Game.new_game()
			var sg: Node = load("res://tools/stage_show.gd").new()
			sg.m = self
			sg.out = a.split("=")[1]
			add_child(sg)
			sg.run()
			return
		if a.begins_with("--view-show="):
			Game.new_game()
			_start_playing()
			var vs: Node = load("res://tools/view_show.gd").new()
			vs.m = self
			vs.out = a.split("=")[1]
			add_child(vs)
			vs.run()
			return
		if a.begins_with("--map-show="):
			Game.testing = true
			Game.new_game()
			_start_playing()
			var ms: Node = load("res://tools/map_show.gd").new()
			ms.m = self
			ms.out = a.split("=")[1]
			add_child(ms)
			ms.run()
			return
		if a == "--bench":
			Game.new_game()
			_start_playing()
			var be: Node = load("res://tools/bench.gd").new()
			be.m = self
			add_child(be)
			be.run()
			return
		if a.begins_with("--wear-show="):
			Game.new_game()
			_start_playing()
			var we: Node = load("res://tools/wear_show.gd").new()
			we.m = self
			we.out = a.split("=")[1]
			add_child(we)
			we.run()
			return
		if a.begins_with("--street-show="):
			Game.new_game()
			_start_playing()
			var sh: Node = load("res://tools/street_show.gd").new()
			sh.m = self
			sh.out = a.split("=")[1]
			add_child(sh)
			sh.run()
			return
	for da in OS.get_cmdline_user_args():
		if da.begins_with("--deep-show="):
			var dn: Node = load("res://tools/deep_show.gd").new()
			dn.m = self
			dn.out = da.split("=")[1]
			add_child(dn)
			dn.run()
			return
	for ua in OS.get_cmdline_user_args():
		if ua.begins_with("--ui-show="):
			var us: Node = load("res://tools/ui_show.gd").new()
			us.m = self
			us.dir = ua.split("=")[1]
			add_child(us)
			us.run()
			return
	for ha in OS.get_cmdline_user_args():
		if ha.begins_with("--hang-show=") or ha.begins_with("--road-show=") or ha.begins_with("--trailer="):
			Game.new_game()
			_start_playing()
			screens.close()
			var hs: Node = load("res://tools/%s.gd" % ha.split("=")[0].substr(2).replace("-", "_")).new()
			hs.m = self
			hs.dir = ha.split("=")[1]
			add_child(hs)
			hs.run()
			return
	if "--control-test" in OS.get_cmdline_user_args():
		Game.new_game()
		_start_playing()
		var kt: Node = load("res://tools/control_test.gd").new()
		kt.m = self
		add_child(kt)
		kt.run()
		return
	if "--map-test" in OS.get_cmdline_user_args():
		Game.testing = true
		Game.new_game()
		_start_playing()
		var mt: Node = load("res://tools/map_test.gd").new()
		mt.m = self
		add_child(mt)
		mt.run()
		return
	if "--hang-dao" in OS.get_cmdline_user_args() and not CityMap.real.is_empty():
		# vào thẳng dãy Hàng Đào dựng theo ảnh, chạy tự do nên không đụng lượt chơi đang lưu
		await _on_free()
		var ax := Facades.axis()
		var p := Facades.at(ax, 1.0, 14.0, 1.6)
		bike.place(Vector3(p.x, 0, p.y), Vector3(ax.u.x, 0, ax.u.y))
		city.build_all_near(bike.position)
		cam.snap()
		return
	if "--ride-feel" in OS.get_cmdline_user_args():
		Game.testing = true
		Game.new_game()
		_start_playing()
		var rf: Node = load("res://tools/ride_feel.gd").new()
		rf.m = self
		add_child(rf)
		rf.run()
		return
	if "--ride-bench" in OS.get_cmdline_user_args():
		Game.testing = true
		Game.new_game()
		_start_playing()
		var rb: Node = load("res://tools/ride_bench.gd").new()
		rb.m = self
		add_child(rb)
		rb.run()
		return
	if "--talk-test" in OS.get_cmdline_user_args():
		Game.new_game()
		_start_playing()
		var tt: Node = load("res://tools/talk_test.gd").new()
		tt.m = self
		add_child(tt)
		tt.run()
		return
	if "--curb-test" in OS.get_cmdline_user_args():
		_start_playing()
		var ct: Node = load("res://tools/curb_test.gd").new()
		ct.m = self
		add_child(ct)
		ct.run()
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--board-test"):
			_start_playing()
			var bt: Node = load("res://tools/board_test.gd").new()
			bt.m = self
			if a.contains("="): bt.dir = a.split("=")[1]
			add_child(bt)
			bt.run()
			return
	if "--load-test" in OS.get_cmdline_user_args():
		var lt: Node = load("res://tools/load_test.gd").new()
		lt.m = self
		add_child(lt)
		lt.run()
	if "--crowd-test" in OS.get_cmdline_user_args():
		_start_playing()
		var ct: Node = load("res://tools/crowd_test.gd").new()
		ct.m = self
		add_child(ct)
		ct.run()
		return
	if "--drive-test" in OS.get_cmdline_user_args():
		_start_playing()
		var dt: Node = load("res://tools/drive_test.gd").new()
		dt.m = self
		add_child(dt)
		dt.run()
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autoweek="):
			var bot: Node = load("res://tools/autoweek.gd").new()
			bot.m = self
			_bot = true
			seed(int(a.split("=")[1]))
			bot.rng.seed = int(a.split("=")[1])
			Story.rng.seed = int(a.split("=")[1])
			add_child(bot)
			var from := ""
			for b in OS.get_cmdline_user_args():
				if b.begins_with("--home="):
					from = b.split("=")[1]
			_on_new_game("Tùng", from)
			return
	if OS.has_feature("web"):
		_hide_cb = JavaScriptBridge.create_callback(func(_a): _go_away())
		JavaScriptBridge.get_interface("window").ctHide = _hide_cb
	if not _shot:
		stage.open("phong", {"time": "sang", "dao": true})
		screens.show_title(Game.has_save())
		_menu_pause(true)
		_warm_up()

func _warm_up() -> void:
	## Trong lúc người chơi còn ở màn tựa: dựng sẵn dần những chỗ có thể bắt đầu.
	if Loader.instant():
		return
	var spots: Array = [map.curb_of("hoguom").road]
	if Game.has_save():
		var at = Game.saved_at(CityMap.tag())
		if at is Array and at.size() == 3:
			spots.push_front(Vector3(at[0], 0, at[1]))
	for p in spots:
		city.warm(p, city.load_r)
	while not playing and is_inside_tree() and city.busy():
		city.build_next(4.0)
		await get_tree().process_frame

func _load(text: String) -> void:
	## Dựng phố quanh xe sau màn "đang tải". Gọi bằng await, xong thì gọi loader.done().
	if _bot or Loader.instant():
		_build_near()
		return
	_menu_pause(true)
	await loader.begin(text)
	await loader.city(city, city.tet, bike.position)

func _connect() -> void:
	bike.bumped.connect(func(s):
		director.on_bump(s)
		cam.shake(0.25 * s)
		Sfx.play("bump", -8.0))
	bike.crashed.connect(func(s):
		director.on_crash(s)
		cam.shake(0.8 * s)
		Sfx.play("crash", -4.0))
	bike.hard_brake.connect(director.on_hard_brake)
	hud.skip_line.connect(director.skip_line)
	hud.chat_submitted.connect(_on_chat_submitted)
	hud.chat_cancelled.connect(_end_chat)
	director.ride_finished.connect(_on_ride_finished)
	director.state_changed.connect(func(_s): board.clear())
	screens.new_game_requested.connect(_on_new_game)
	screens.continue_requested.connect(_on_continue)
	screens.free_requested.connect(_on_free)
	screens.hour_requested.connect(func(h):
		Game.s.clock = h * 60.0
		_free_phase())
	screens.quit_requested.connect(func(): get_tree().reload_current_scene())
	screens.offer_chosen.connect(func(o):
		_accept(o))
	screens.result_closed.connect(_on_result_closed)
	screens.phase_continue.connect(_next_phase)
	screens.end_phase_requested.connect(_end_phase)
	bike.stuck.connect(func(): hud.toast("Đang gỡ kẹt: giữ ga và lái ra đường, hoặc nhấn R"))
	screens.closed.connect(func():
		if playing:
			_menu_pause(false))
	Story.crisis_support.connect(func():
		_end_chat()
		screens.show_crisis()
		_menu_pause(true))

func _accept(o: Dictionary) -> void:
	## Lưu đúng lúc nhận cuốc. Tắt máy giữa đường thì lần sau đón lại khách này.
	director.accept(o)
	board.clear()
	_note_place()
	Game.s.resume = var_to_str(o)
	Game.save()

func _note_place() -> void:
	Game.s.at = [bike.position.x, bike.position.z, bike.yaw]
	Game.s.map = CityMap.tag()

func _safe_to_save() -> bool:
	return playing and director.state == "idle" and not get_tree().paused and not screens.is_open() and streets._pending.is_empty() and Game.s.get("scene", "") == ""

func _autosave() -> void:
	if _safe_to_save():
		_note_place()
		Game.save()

func _scene(k: String) -> void:
	## Đang ở cảnh nào giữa hai buổi: morning, start, end; rỗng là đang ngoài đường.
	Game.s.scene = k
	_note_place()
	Game.save()

func _go_away() -> void:
	## Tab bị ẩn, máy ngủ: lưu lại và tạm dừng.
	_autosave()
	if playing and not get_tree().paused and not screens.is_open() and not hud.chat_open():
		screens.show_pause()
		_menu_pause(true)

func _assist_point(p: Vector3, ahead: float) -> Vector3:
	if gps.active:
		return gps.assist_point(p, ahead)
	# không có tuyến: bám làn phải theo hướng đang đi
	var ne := map.nearest_edge(p, true)
	if ne.edge < 0:
		return p + bike.forward() * ahead
	var d := map.edge_dir(ne.edge)
	if d.dot(bike.forward()) < 0.0:
		d = -d
	var right := d.cross(Vector3.UP)
	var half: float = map.half_corridor(ne.edge)
	return ne.point + d * ahead + right * min(2.2, half * 0.4)

func _place_at(id: String) -> void:
	var home := map.curb_of(id)
	bike.place(home.road, map.edge_dir(home.edge))

func _parse_args() -> void:
	var argv := OS.get_cmdline_user_args()
	for a in argv:
		if a.begins_with("--hour="):
			Game.s.clock = float(a.split("=")[1]) * 60.0
		elif a.begins_with("--at="):
			_place_at(a.split("=")[1])
			_build_near()
			cam.snap()
		elif a.begins_with("--yaw="):
			bike.yaw += float(a.split("=")[1])
			cam.snap()
		elif a == "--autodrive":
			_shot = true
			bike.assist = true
			bike.bot = true
			bike.autopilot_speed = 10.0
			bike.input_enabled = false
			playing = true
			_menu_pause(false)
			director.state_changed.connect(func(st): print("[state] ", st, " clock ", Game.clock_text()))
			director.ride_finished.connect(func(r): print("[result] stars=%d score=%.1f fare=%d tip=%d comment=%s comps=%s" % [r.stars, r.score, r.fare, r.tip, r.comment, str(r.components)]))
		elif a.begins_with("--timescale="):
			_test_ts = float(a.split("=")[1])
			Engine.max_physics_steps_per_frame = 40
		elif a.begins_with("--quit-after-sec="):
			var sec := float(a.split("=")[1])
			get_tree().create_timer(sec, true, false, true).timeout.connect(func():
				print("[quit] state=", director.state, " progress=", director.progress(), " remaining=", gps.remaining)
				get_tree().quit())
		elif a.begins_with("--shots="):
			_shots(a.split("=")[1])
		elif a.begins_with("--day="):
			Game.s.day = int(a.split("=")[1])
		elif a.begins_with("--back="):
			# lùi xe theo đường để thử cảnh tới đón khách
			bike.back_to_road()
			var ed: Dictionary = map.edges[bike.current_edge if bike.current_edge >= 0 else map.nearest_edge(bike.position).edge]
			var from: Vector3 = map.nodes[ed.a] if map.nodes[ed.a].distance_to(bike.position) > map.nodes[ed.b].distance_to(bike.position) else map.nodes[ed.b]
			var to_ride: Vector3 = (director.ride.pickup_pos - from).normalized()
			bike.position -= to_ride * min(float(a.split("=")[1]), from.distance_to(bike.position) - 12.0)
			bike.back_to_road(to_ride)
			gps.compute()
			_build_near()
			cam.snap()
		elif a.begins_with("--ride="):
			_debug_ride(a.split("=")[1])
	_apply_time()
	if "--shot" in argv:
		_shot = true
		playing = true
		_shot_later()
	if _shot:
		Game.clock_running = true
		Engine.time_scale = _test_ts

func _shots(dir: String) -> void:
	for i in 40:
		await get_tree().create_timer(3.0, true, false, true).timeout
		get_viewport().get_texture().get_image().save_png("%s/s%02d.png" % [dir, i])

func _shot_later() -> void:
	await get_tree().create_timer(1.5).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png("/tmp/claude-0/s/307181380528/scratchpad/shot.png")
	print("shot saved")
	get_tree().quit()

func _debug_ride(id: String) -> void:
	var e: Dictionary = Story.encounter(id)
	if not e.is_empty():
		var o: Dictionary = Story._offer_from_encounter(e)
		bike.place(o.pickup_pos, Vector3(0, 0, 1))
		director.accept(o)

# ------------------------------------------------------------------ vào game
func _on_new_game(name: String, home: String, call_idx: int = -1) -> void:
	Game.new_game(name, home, call_idx)
	ContentLink.start_again()
	_place_at("phongtro")
	await _load("Xóm trọ Triều Khúc, " + Game.day_label())
	cam.snap()
	_start_playing()
	loader.done()
	_scene("morning")
	feed.clear()
	homelife.morning(func():
		_scene("")
		stage.close()
		cam.snap()
		screens.show_phase_end("Đầu ngõ trọ Triều Khúc", [Narr.FIXED.help1, Narr.FIXED.help2], "Nổ máy", false)
		_menu_pause(true))

func _on_free() -> void:
	## Chạy tự do: không ngày giờ, không truyện, không lưu. Lượt chơi đang lưu giữ nguyên.
	Game.new_game()
	Game.s.free = true
	Game.s.day = 5
	Game.s.clock = 8 * 60.0
	Game.s.messages = []
	_place_at("hoguom")
	await _load("Hồ Gươm, một sáng cuối năm")
	loader.done()
	stage.close()
	cam.snap()
	_start_playing()
	feed.clear()
	wild.new_phase()
	_menu_pause(false)
	hud.toast("Chạy tự do: đi đâu cũng được. P nhận khách, Esc đổi giờ hoặc thoát")

func _free_phase() -> void:
	if Game.s.clock >= 1440.0:
		Game.s.clock -= 1440.0
	var h: float = Game.s.clock / 60.0
	var ph := "sang" if h >= 6.0 and h < 12.0 else ("chieu" if h >= 12.0 and h < 18.0 else "toi")
	if ph != Game.s.phase:
		Game.s.phase = ph
		police.place_for_phase(Game.s.day, ph)
		wild.new_phase()

var _save_t := 8.0
var _hide_cb: JavaScriptObject

func _on_continue() -> void:
	if not Game.load_save():
		Game.new_game()
	if director.state != "idle":
		var keep = Game.s.get("resume")
		director.cancel()
		if keep != null:
			Game.s.resume = keep
	_place_at("phongtro")
	var same_map: bool = Game.s.get("map", "cu") == CityMap.tag()      # bản lưu cũ nằm trên bản đồ thu gọn
	var at = Game.s.get("at") if same_map else null
	if at is Array and at.size() == 3:
		bike.place(Vector3(at[0], 0, at[1]), Vector3(sin(at[2]), 0, cos(at[2])))
	await _load("Chơi tiếp: %s, %s" % [Game.day_label(), Game.phase_name().to_lower()])
	loader.done()
	cam.snap()
	_start_playing()
	_menu_pause(false)
	var from: Array = Game.s.get("phase_from", [Game.s.earned_total, Game.s.rides])
	_phase_money = int(from[0])
	_phase_rides = int(from[1])
	var sc: String = Game.s.get("scene", "morning" if Game.s.phase == "sang" and Game.s.clock < 6 * 60 + 40 else "")
	if Game.s.has("resume"):
		var o = str_to_var(Game.s.resume)
		Game.s.erase("resume")
		# cuốc dở dang ở bản đồ cũ thì thôi: khách cốt truyện chưa đi xong sẽ hiện lại trên bảng cuốc
		if same_map and o is Dictionary and o.has("pickup_pos"):
			_accept(o)
			hud.toast("Chơi tiếp: %s vẫn đang đợi bạn" % o.name)
	elif sc == "morning":
		homelife.morning(_start_events)
	elif sc == "start":
		_start_events()
	elif sc == "end":
		_end_phase()

func _start_playing() -> void:
	playing = true
	_phase_money = Game.s.earned_total
	_phase_rides = Game.s.rides
	board.clear()
	_apply_time()
	police.place_for_phase(Game.s.day, Game.s.phase)
	street.clear()
	Game.s.phase_from = [_phase_money, _phase_rides]

func _menu_pause(on: bool) -> void:
	Game.paused = on
	Game.clock_running = playing and not on
	get_tree().paused = on
	if on and hud.chat_open():      # có bảng hiện lên giữa lúc gõ chữ: cất ô chat, không thì phím lái bị khóa
		hud.close_chat()
		_end_chat()
	if on:
		Engine.time_scale = 1.0

# ------------------------------------------------------------------ nhập liệu
func _unhandled_input(event: InputEvent) -> void:
	if not playing or screens.is_open():
		return
	if hud.chat_open():
		if event.is_action_pressed("pause"):
			hud.close_chat()
			_end_chat()
		return
	if (event.is_action_pressed("blink_right") or event.is_action_pressed("reply_ok")) and wild.sit_down():
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("phone"):
		_open_phone()
	elif event.is_action_pressed("map"):
		_toggle_big_map()
	elif event.is_action_pressed("notebook"):
		screens.show_notebook()
		_menu_pause(true)
	elif event.is_action_pressed("pause"):
		if hud.minimap.big:
			_toggle_big_map()
		else:
			screens.show_pause()
			_menu_pause(true)
	elif event.is_action_pressed("pin"):
		var ll: Dictionary = hud.last_line
		if ll.text != "":
			Game.pin(ll.text, ll.who, ll.tags)
	elif event.is_action_pressed("chat"):
		_start_chat()
	elif event.is_action_pressed("assist"):
		bike.assist = not bike.assist
		hud.toast("Hỗ trợ giữ làn: " + ("bật" if bike.assist else "tắt"))
	elif event.is_action_pressed("camera"):
		cam.mode = 1 - cam.mode
	elif event.is_action_pressed("reset"):
		if bike.speed < 3.0:
			# có tuyến thì dựng xe quay luôn về hướng cần đi
			bike.back_to_road(gps.route_heading())
			cam.snap()
		else:
			hud.toast("Dừng lại rồi mới dựng xe được")
	elif event.is_action_pressed("debug"):
		hud.debug_label.visible = not hud.debug_label.visible
	elif event is InputEventKey and event.pressed and event.keycode == KEY_F9:
		_report_line()

func _open_phone() -> void:
	if director.state != "idle":
		hud.toast("Đang có cuốc: %s" % director.ride.get("name", ""))
		return
	screens.show_phone(not Game.s.get("free", false))
	_menu_pause(true)

func _toggle_big_map() -> void:
	var mm := hud.minimap
	mm.big = not mm.big
	if mm.big:
		mm.anchor_left = 0.5
		mm.anchor_right = 0.5
		mm.anchor_top = 0.5
		mm.anchor_bottom = 0.5
		mm.offset_left = -500
		mm.offset_right = 500
		mm.offset_top = -480
		mm.offset_bottom = 480
	else:
		mm.anchor_left = 1.0
		mm.anchor_right = 1.0
		mm.anchor_top = 0.0
		mm.anchor_bottom = 0.0
		mm.offset_left = -300
		mm.offset_right = -24
		mm.offset_top = 24
		mm.offset_bottom = 300
	mm.queue_redraw()

func _report_line() -> void:
	var f := FileAccess.open("user://bao_loi_thoai.txt", FileAccess.READ_WRITE if FileAccess.file_exists("user://bao_loi_thoai.txt") else FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_line("%s %s | %s: %s" % [Game.day_label(), Game.clock_text(), hud.last_line.who, hud.last_line.text])
		f.close()
	hud.toast("Đã đánh dấu câu thoại để báo lỗi")

# ------------------------------------------------------------------ chat tự do
func _start_chat() -> void:
	if director.state != "riding" and director.state != "detour":
		hud.toast("Chỉ trò chuyện được khi đang chở khách")
		return
	if hud.choices_open() and not director._talk_open:
		return
	if director.try_open_chat():
		_chat_active = true
		Engine.time_scale = 0.35
		bike.forced_assist = true
		cam.cinematic = true

func _on_chat_submitted(text: String) -> void:
	text = text.strip_edges()
	hud.close_chat()
	_end_chat()
	if text != "":
		director.submit_chat(text)

func _end_chat() -> void:
	_chat_active = false
	Engine.time_scale = _test_ts
	bike.forced_assist = false
	cam.cinematic = false

# ------------------------------------------------------------------ kết quả
func _on_ride_finished(res: Dictionary) -> void:
	wild.good_ride(res)
	_end_chat()
	_last_result = res
	Sfx.play("coin", -6.0)
	screens.show_result(res)
	_menu_pause(true)

func _on_result_closed(waited: bool) -> void:
	if not waited:
		return
	Game.advance(1.0)
	var r: Dictionary = _last_result.get("ride", {})
	if r.get("id", "") == "hung_1" and Game.flag("hung_phone"):
		Game.set_flag("hung_busstop")
		Game.log_history("Ông Hưng không vào nhà. Ông ra bến xe buýt bên kia đường, ngồi một mình, mở cái điện thoại cũ.")
		hud.narrate(Narr.FIXED.wait_hung, ["hung", "busstop"])
	elif r.get("id", "") == "linh_1" and Game.flag("linh_t"):
		Game.set_flag("linh_saw_man")
		hud.narrate(Narr.FIXED.wait_linh, ["linh", "T"])
	else:
		hud.narrate(Narr.FIXED.wait)

# ------------------------------------------------------------------ buổi trong ngày
func _end_phase() -> void:
	if director.state != "idle":
		director.cancel()
	_scene("end")
	var earned: int = Game.s.earned_total - _phase_money
	var rides: int = Game.s.rides - _phase_rides
	var lines: Array = ["Buổi %s: %d cuốc, kiếm được %s." % [Game.phase_name().to_lower(), rides, Game.fmt_money(earned)]]
	if rides == 0 and Game.s.clock >= Game.phase_end() - 30:
		var met: int = int(Game.s.get("phase_roam", 0))
		lines.append(ContentWild.IDLE_ROAM % met if met > 0 else ContentWild.IDLE)
		Game.inc("idle_phases")
	elif rides > 0:
		Game.s.flags.erase("idle_phases")
	match Game.s.phase:
		"sang":
			homelife.meal(lines, _next_phase)
			return
		"chieu":
			if Game.s.day >= 7:
				_show_ending()
				return
			homelife.meal(lines, _next_phase)
			return
		"toi":
			if Game.s.get("night_extended", false):
				lines.append(Narr.FIXED.four)
				screens.show_choice("Hết ca đêm", lines, ["Về phòng ngủ"], func(_i): _room_end())
			elif Game.s.get("drank_tonight", false):
				screens.show_choice("Hết buổi tối", lines, ["Về phòng trọ"], func(_i): _room_end())
			else:
				lines.append(Narr.FIXED.late)
				screens.show_choice("Hết buổi tối", lines, ["Về phòng trọ", "Chạy ca đêm tới 4 giờ sáng"], func(i):
					if i == 1:
						_start_night()
					else:
						_room_end())
			_menu_pause(true)

func _start_night() -> void:
	Game.s.night_extended = true
	Game.inc("nights")
	Game.s.clock = max(Game.s.clock, 24 * 60 + 15)
	_phase_money = Game.s.earned_total
	_phase_rides = Game.s.rides
	board.clear()
	Game.s.phase_from = [_phase_money, _phase_rides]
	_scene("")
	hud.toast("Ca đêm: giá cao hơn, tới 4 giờ sáng")

func _room_end() -> void:
	## Cuối ngày ở phòng trọ: góp tiền nhà, rồi các cảnh có lựa chọn, rồi đi ngủ.
	var share := 100000
	if Game.s.money > 300000 and Game.s.rent_debt > 0:
		share = min(share, Game.s.rent_debt)
		Game.s.rent_debt -= share
		Game.add_money(-share, "Góp tiền nhà (còn nợ %s)" % Game.fmt_money(Game.s.rent_debt))
	_play_events(Week.events(Game.s.day, "toi", "end"), func(): homelife.sleep(_next_phase))

func _play_events(list: Array, done: Callable) -> void:
	if list.is_empty():
		done.call()
		return
	var ev: Dictionary = list.pop_front()
	Game.set_flag("ev_" + ev.id)
	var opts: Array = ev.options.filter(func(o): return not o.has("if") or Story.cond(o["if"]))
	if opts.is_empty():
		opts = ev.options      # không bao giờ để bảng trống nút
	var title: String = Story.fill(ev.title)
	var sc: Dictionary = HomeLife.scene(ev)
	var lines: Array = Story.fill_list(ev.lines)
	if sc.get("at", [""])[0] == "phong" and Game.s.phase == "toi" and ev.id in ["d0_room", "d1_room", "d3_room", "d5_medat", "d6_room"]:
		var rl := ContentDeep.room_line()
		if rl != "":
			lines.append(rl)
	var texts: Array = Story.fill_list(opts.map(func(o): return o.t))
	var caller: String = {"d2_video": Game.s.mom.capitalize(), "d5_video": "Em gái"}.get(ev.id, Game.s.dad.capitalize()) if sc.get("view", "") == "call" else ""
	var picked := func(i: int) -> void:
		var o: Dictionary = opts[i]
		var fx: Dictionary = o.get("fx", {})
		_week_fx(fx)
		var go := _show_ending if fx.has("end") else func(): _play_events(list, done)
		if not o.has("after"):
			go.call()
			return
		var next = null
		if sc.has("after"):
			var k: int = ev.options.find(o)
			next = sc.after[k] if k < sc.after.size() else null
		if next != null:
			stage.open(next[0], next[1])
		var btns: Array = ["Về phòng nghỉ luôn", "Vẫn dắt xe đi chạy"] if fx.has("drank") else ["Tiếp"]
		if o.has("hang"):      # cảnh có việc để làm trước rồi mới kể tiếp
			hangouts.run(o.hang, Story.fill_list(o.get("open", [])), func():
				screens.show_choice(title, Story.fill_list(o.after), btns, func(k):
					if fx.has("drank") and k == 0:
						_room_end()
					else:
						_play_events(list, done))
				_menu_pause(true))
			return
		screens.show_choice("" if caller != "" or sc.get("view", "") == "chat" else title, Story.fill_list(o.after), btns, func(k):
			if fx.has("drank") and k == 0:
				_room_end()
			else:
				_play_events(list, done), caller)
		_menu_pause(true)
	if sc.has("at") and caller == "":
		stage.open(sc.at[0], sc.at[1])
	if sc.has("shots"):
		screens.cues = sc.shots.map(func(k): return func(): stage.shot(k))
	if caller != "":
		screens.show_incoming(caller, func():
			stage.open(sc.at[0], sc.at[1])
			screens.show_choice("", lines, texts, picked, caller)
			_menu_pause(true))
	elif sc.get("view", "") == "chat":
		# tin nhắn thật trên màn hình điện thoại
		var msgs: Array = []
		for l in lines:
			var sm: Array = HomeLife.split_msg(l)
			msgs.append([sm[0], sm[1], l])
			if sm[0] == "": continue
			Game.s.messages.append({"from": sm[0] if not title.contains("“") else "Nhóm " + title.get_slice("“", 1).trim_suffix("”"), "text": sm[1] if not title.contains("“") or sm[0] == "" else "%s: %s" % sm, "day": Game.s.day, "clock": Game.clock_text(), "app": "tin_nha", "read": true})
		screens.show_chat(title.trim_prefix("Tin nhắn ").trim_prefix("từ ").capitalize() if not title.contains("“") else title.trim_prefix("Tin nhắn ").replace("nhóm", "Nhóm"), msgs, texts, picked)
	else:
		screens.show_choice(title, lines, texts, picked)
	_menu_pause(true)

func _week_fx(fx: Dictionary) -> void:
	if fx.has("money"):
		Game.add_money(fx.money, fx.get("reason", "Chi tiêu"))
		Game.s.earned_total -= maxi(0, fx.money)      # không phải tiền chạy xe
	for k in fx.get("rel", {}):
		Game.add_rel(k, fx.rel[k])
	if fx.has("flag"):
		for f in (fx.flag if fx.flag is Array else [fx.flag]):
			Game.set_flag(f)
	if fx.has("energy"):
		Game.add_energy(fx.energy)
	if fx.has("skip_to"):
		Game.s.clock = max(Game.s.clock, float(fx.skip_to))
	if fx.has("drank"):
		Game.s.drank_tonight = true
	if fx.has("helped"):
		Game.s.helped += 1
	if fx.has("refund"):
		Game.add_money(-3500000 if Game.flag("t_carry2") else -1500000, "Nộp lại tiền của T.")
	if fx.has("rent_cut"):
		var cut: int = mini(fx.rent_cut, Game.s.rent_debt)
		Game.s.rent_debt -= cut
		if fx.rent_cut > cut:
			Game.add_money(fx.rent_cut - cut, "Bạn cùng phòng góp bù tiền nhà")
	if fx.has("item") and not (fx.item in Game.s.items):
		Game.s.items.append(fx.item)
	if fx.has("rent"):
		Game.add_money(-Game.s.rent_debt + 50000, "Tiền nhà")
		Game.s.rent_debt = 0
	if fx.has("history"):
		Game.log_history(Story.fill(fx.history))
	if fx.has("alleys"):
		var left: int = fx.alleys
		var order := range(map.edges.size())
		order.shuffle()
		for e in order:
			if left > 0 and map.edges[e].hidden and Game.know_alley(e):
				left -= 1

func _next_phase() -> void:
	if not playing:
		return
	match Game.s.phase:
		"sang":
			Game.s.phase = "chieu"
			Game.s.clock = 13 * 60
		"chieu":
			Game.s.phase = "toi"
			Game.s.clock = 18 * 60 + 30
		"toi":
			var night: bool = Game.s.get("night_extended", false)
			Game.s.night_extended = false
			Game.s.drank_tonight = false
			Game.s.day += 1
			Game.s.phase = "sang"
			Game.s.clock = 6 * 60 + 30
			Game.s.energy = 45.0 if night else 70.0
			Game.s.ai_turns_day = 0
			wild.night()
			if night and Game.count("nights") == 3:
				Game.add_message("Đạt", "Ba đêm rồi mày không ngủ. Thêm đêm nữa là ngã đấy, tao nói thật.")
			var gas: int = clampi(Game.s.money, 0, 40000)
			if gas > 0:
				Game.add_money(-gas, "Đổ xăng")
			_place_at("phongtro")
			await _load(Game.day_label())
			loader.done()
			cam.snap()
	_phase_money = Game.s.earned_total
	_phase_rides = Game.s.rides
	board.clear()
	wild.new_phase()
	if Game.count("idle_phases") >= 2:      # mải rong chơi: có người đang tìm mình
		var wait_ := Story.available_encounters()
		if not wait_.is_empty():
			Game.s.flags.erase("idle_phases")
			homelife.later(12.0, ContentWild.IDLE_MSG[0], ContentWild.IDLE_MSG[1].replace("{khach}", Story.chars()[wait_[0].char].name))
	police.place_for_phase(Game.s.day, Game.s.phase)
	street.clear()
	Game.phase_changed.emit(Game.s.day, Game.s.phase)
	hud.toast("%s · %s" % [Game.day_label(), Game.phase_name()])
	_menu_pause(false)
	Game.s.phase_from = [_phase_money, _phase_rides]
	if Game.s.phase == "sang":
		_scene("morning")
		homelife.morning(_start_events)
	else:
		_start_events()

func _start_events() -> void:
	_scene("start")
	_play_events(Week.events(Game.s.day, Game.s.phase, "start"), func(): _scene(""))

func _on_pulled_over(reason: String, fine: int, lines: Array) -> void:
	Sfx.play("whistle", -4.0)
	bike.speed = 0.0
	if fine > 0 and reason != "alcohol":
		streets.police_scene(reason, fine, lines, func(): pass)
		return
	if fine > 0:
		Game.add_money(-fine, "Nộp phạt")
		Game.s.fines += 1
		Game.advance(8.0)
	else:
		Game.advance(1.0)
	screens.show_choice("Cảnh sát giao thông", lines, ["Nộp phạt" if fine > 0 else "Đi tiếp"], func(_i):
		if reason == "alcohol":
			director.cancel()
			_room_end())
	_menu_pause(true)

func _show_ending() -> void:
	playing = false
	var e := Week.ending()
	ContentLink.remember(e.title)
	screens.cues = e.scenes.map(func(q): return null if q == null else func(): stage.open(q[0], q[1]))
	screens.show_ending(e, func():
		Game.clear_save()
		get_tree().reload_current_scene())
	get_tree().paused = true

# ------------------------------------------------------------------ mỗi khung hình
func _build_near() -> void:
	if not _bot:
		city.build_all_near(bike.position)

func _apply_gfx() -> void:
	Gfx.refill()
	city.load_r = Gfx.q("view")
	cam.far = Gfx.q("far")
	city.shade.resize()
	for n in get_tree().get_nodes_in_group("tam"):
		CityBuilder.set_range(n, n.get_meta("loai"))
	for n in get_tree().get_nodes_in_group("fine"):
		n.visibility_range_end = Gfx.q("fine")
	sky.apply_gfx()
	lamps.setup()

func _apply_time() -> void:
	sky.weather(Game.s.day, Game.s.phase if playing and not Game.s.get("free", false) else "")
	sky.update_time(Game.s.clock, Game.s.day)
	city.set_night(sky.night, sky.wet)
	if not loader.busy:      # đang che màn tải thì chờ dựng xong phố đã
		city.shade.tick(bike.position, sky.sun.basis.z)
	bike.set_night(sky.night)
	waypoint.set_night(sky.night)
	street.set_night(sky.night)
	Sfx.set_rain(sky.rain_amount)

func _process(delta: float) -> void:
	if bike == null or hud == null:
		return
	if not _bot:
		city.update_stream(bike.position)
		city.build_next(5.0)
		city.tet.tick(2.0)
	_apply_time()
	lamps.tick(delta, sky.night)
	if Gfx.note != "" and playing:
		hud.toast(Gfx.note)
		Gfx.note = ""
	Sfx.set_engine(clamp(abs(bike.speed) / Bike.MAX_SPEED, 0.0, 1.0), Inputs.drive("throttle"), playing)
	if not playing or get_tree().paused:
		return
	bike.wobble = 0.0 if Game.s.energy > 20.0 else (20.0 - Game.s.energy) / 20.0
	if bike.bot:
		# chế độ tự lái để kiểm thử: dừng hẳn khi tới điểm đón / trả
		var tgt: Vector3 = director.ride.get("pickup_pos", Vector3.ZERO) if director.state == "to_pickup" else director.ride.get("drop_pos", Vector3.ZERO)
		bike.autopilot_speed = 0.0 if (director.state != "idle" and bike.position.distance_to(tgt) < 9.0) else 10.0
	_save_t -= delta
	if _save_t <= 0.0:
		_save_t = 8.0
		_autosave()
	streets.enabled = bike.input_enabled
	streets.tick(delta)
	if get_tree().paused:
		return
	if streets.enabled:
		wild.tick(delta)
		if get_tree().paused:
			return
	if Game.s.get("free", false):
		_free_phase()
	_check_road_rules(delta)
	if get_tree().paused:
		return
	_update_status()
	# hết giờ buổi
	if Game.s.clock >= Game.phase_end() and director.state == "idle" and not screens.is_open():
		_end_phase()
		return
	if director.state == "idle":
		board.tick(delta)
	if hud.debug_label.visible:
		hud.debug_label.text = "fps %d · xe %d · khối %d · điểm %.0f · %s" % [Engine.get_frames_per_second(), traffic.vehicles.size(), city.chunks.size(), director.score_now(), str(director.components())]

var _red := {}      # đang qua nút lúc đèn của mình đỏ: {n, dir}, xem rẽ đi đâu rồi mới kết luận

var _hint_node := -1

func _hint_right(n: int, p: Vector3) -> void:
	## Sắp rẽ phải mà gặp đèn đỏ: nhắc nút này có được rẽ không, mỗi lần tới nút nhắc một lần.
	var d := map.nodes[n].distance_to(p)
	if d > 60.0:
		_hint_node = -1
	if n == _hint_node or d > 38.0 or not gps.active or gps.next_turn_dir != 1 or gps.next_turn_dist > 45.0:
		return
	if traffic.light_state(n, bike.forward()) == "red" and (map.nodes[n] - p).dot(bike.forward()) > 0.0:
		_hint_node = n
		if traffic.right_on_red(n):
			hud.toast("Có mũi tên xanh: đèn đỏ vẫn được rẽ phải, nhường người đi ngang", UIKit.TEAL)
		else:
			hud.toast("Nút này không có mũi tên xanh: chờ đèn xanh mới rẽ phải", UIKit.GOLD)

func _red_verdict(p: Vector3, inside: bool) -> String:
	## "" chưa biết, "ok" đèn đã xanh hoặc chưa đi, "right" rẽ phải đúng luật, "red" vượt đèn đỏ.
	var dir: Vector3 = _red.dir
	if traffic.light_state(_red.n, dir) != "red":
		return "ok"
	var turn := bike.forward().dot(dir.cross(Vector3.UP))      # 1 là đã quay hẳn sang phải
	var along: float = (p - map.nodes[_red.n]).dot(dir)
	if not inside:
		if bike.forward().dot(dir) > 0.5 and along < 0.0 or bike.speed < 0.0:
			return "ok"      # lùi lại sau vạch
		return "right" if turn > 0.6 and traffic.right_on_red(_red.n) else "red"
	if along > 1.5 and turn < 0.6 or turn < -0.6:
		return "red"      # đi thẳng qua giữa nút, hoặc rẽ trái
	return ""

func _check_road_rules(delta: float) -> void:
	var p := bike.position
	var n := map.nearest_node(p)
	if n >= 0:
		var r := city.node_radius(n) + 1.0
		_hint_right(n, p)
		var inside := map.nodes[n].distance_to(p) < r
		if inside and n != _last_node:
			_last_node = n
			_red = {}
			var ce := bike.current_edge
			var dir := bike.forward()
			if ce >= 0:      # lấy hướng của con đường, xe có đang chéo thì vẫn đúng đèn của mình
				var ed := map.edge_dir(ce)
				if absf(ed.dot(dir)) > 0.5:
					dir = ed * signf(ed.dot(dir))
			if bike.speed > 0.0 and (map.nodes[n] - p).dot(dir) > 0.0 and traffic.light_state(n, dir) == "red":
				_red = {"n": n, "dir": dir}
		if not _red.is_empty() and _red.n == n:
			var what := _red_verdict(p, inside)
			var rd: Vector3 = _red.dir
			if what == "right":
				_red = {}
				hud.toast("Rẽ phải khi đèn đỏ: có mũi tên xanh, đúng luật", UIKit.TEAL)
			elif what == "ok":
				_red = {}
			elif what == "red":
				_red = {}
				director.on_red_light()
				if police.on_red_light():
					return
				wild.add(1.5, "red")
				hud.toast("Nút này không có mũi tên xanh: đèn đỏ không được rẽ phải" if bike.forward().dot(rd.cross(Vector3.UP)) > 0.6 else "Vượt đèn đỏ!", UIKit.RED)
				streets.shout("vuot_den", p + bike.forward() * 6.0)
				Sfx.play("whistle", -14.0)
		if not inside and n == _last_node and map.nodes[n].distance_to(p) > r + 6.0:
			_last_node = -1
	var e := bike.current_edge
	if e >= 0:
		if map.is_wrong_way(e, bike.forward()) and abs(bike.speed) > 2.0:
			director.on_wrong_way(delta)
			if _wrong_edge != e:
				_wrong_edge = e
				if police.on_wrong_way():
					return
				hud.toast("Đường một chiều: bạn đang đi ngược chiều", UIKit.RED)
		elif _wrong_edge == e and not map.is_wrong_way(e, bike.forward()):
			_wrong_edge = -1
		if map.edges[e].hidden and Game.know_alley(e):
			hud.toast("Bạn vừa đi qua một ngõ tắt: %s" % map.edges[e].name, UIKit.TEAL)
			Sfx.play("ding", -8.0)
			if gps.active:
				gps.compute()

func _update_status() -> void:
	var t := ""
	match director.state:
		"idle":
			t = "Đang rảnh · nhấn P để nhận cuốc"
			if WildDirector.locked():
				t = "Tài khoản bị khóa · P xem việc lặt vặt"
		"to_pickup":
			t = "Đi đón %s · %s · còn %d m" % [director.ride.name, director.ride.pickup_label, int(gps.remaining)]
		"riding":
			t = "Đang chở %s → %s" % [director.ride.name, director.ride.drop_label]
		"detour":
			t = "Ghé %s" % director.ride.get("detour", {}).get("label", "")
	if director.chat_locked:
		t += " · chưa nói chuyện được"
	hud.status_label.text = t
