class_name ChaseCamera
extends Camera3D
## Camera sau lưng xe: theo mềm, nhìn trước theo tốc độ, rung khi xóc.

var target: Bike
var mode := 0          # 0 xa, 1 gần
var _shake := 0.0
var _pos := Vector3.ZERO
var _look := Vector3.ZERO
var cinematic := false # cảnh chậm khi chat
var _yaw_smooth := 0.0

func _ready() -> void:
	fov = 68.0
	near = 0.1
	far = 900.0
	current = true

func shake(amount: float) -> void:
	_shake = max(_shake, amount)

func snap() -> void:
	if target == null:
		return
	target.sync_view()
	_yaw_smooth = target.view_yaw
	_pos = _desired_pos()
	_look = target.view_pos + target.forward() * 6.0 + Vector3.UP * 1.2
	global_position = _pos
	look_at(_look, Vector3.UP)

func _desired_pos() -> Vector3:
	var back := 4.6 if mode == 0 else 3.0
	var up := 2.15 if mode == 0 else 1.75
	if cinematic:
		back = 3.6
		up = 1.6
	var fwd := Vector3(sin(_yaw_smooth), 0, cos(_yaw_smooth))
	var side := fwd.cross(Vector3.UP)
	var at := target.view_pos      # vị trí đã bù theo khung hình, xem Bike
	var p := at - fwd * back + Vector3.UP * up
	if cinematic:
		p += side * 1.4
	# lưng quay vào tường (vừa leo vỉa hè): kéo máy quay lại gần, không cho chui vào trong nhà
	elif target.map != null and not target.map.is_drivable(p, 0.35):
		var flat := p - at
		flat.y = 0.0
		for i in 8:
			flat *= 0.8
			if target.map.is_drivable(at + flat, 0.35):
				break
		p = at + flat + Vector3.UP * (up + (back - flat.length()) * 0.18)
	return p

func _process(delta: float) -> void:
	if target == null:
		return
	var d: float = min(delta, 0.05)
	_yaw_smooth = lerp_angle(_yaw_smooth, target.view_yaw, 1.0 - exp(-d * 5.5))
	var want := _desired_pos()
	_pos = _pos.lerp(want, 1.0 - exp(-d * 13.0))
	var ahead: float = 5.0 + abs(target.speed) * 0.45
	var look_want := target.view_pos + Vector3(sin(target.view_yaw), 0, cos(target.view_yaw)) * ahead + Vector3.UP * 1.25
	_look = _look.lerp(look_want, 1.0 - exp(-d * 12.0))
	var sh := Vector3.ZERO
	if _shake > 0.0:
		sh = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake * 0.12
		_shake = move_toward(_shake, 0.0, d * 2.5)
	global_position = _pos + sh
	look_at(_look, Vector3.UP)
	var fov_want = 66.0 + clamp(target.speed / Bike.MAX_SPEED, 0.0, 1.0) * 12.0
	if cinematic:
		fov_want = 58.0
	fov = lerp(fov, fov_want, 1.0 - exp(-d * 3.0))
