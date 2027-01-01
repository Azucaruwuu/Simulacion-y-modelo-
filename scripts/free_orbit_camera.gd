class_name FreeOrbitCamera
extends Camera3D

@export var move_speed: float = 15.0
@export var fast_multiplier: float = 2.5
@export var mouse_sensitivity: float = 0.003
@export var zoom_speed: float = 5.0
@export var min_zoom: float = 2.0
@export var max_zoom: float = 50.0
@export var default_orbit_distance: float = 8.0
@export var smooth_speed: float = 8.0

var yaw: float = 0.0
var pitch: float = 0.0
var is_right_mouse_pressed: bool = false

var target_camera_node: Node3D = null
var current_orbit_distance: float = 8.0
var focus_offset: Vector3 = Vector3(0.0, 1.0, 0.0)

func _ready() -> void:
	var current_transform: Transform3D = global_transform
	var forward: Vector3 = -current_transform.basis.z
	yaw = atan2(-forward.x, -forward.z)
	pitch = asin(clamp(forward.y, -1.0, 1.0))
	current_orbit_distance = default_orbit_distance

	var sim_state: Node = get_node_or_null("/root/SimulationState")
	if sim_state != null:
		sim_state.connect("camera_selected", Callable(self, "_on_simulation_camera_selected"))
		sim_state.connect("camera_deselected", Callable(self, "_on_simulation_camera_deselected"))
		if sim_state.selected_camera != null:
			_on_simulation_camera_selected(sim_state.selected_camera)

func _unhandled_input(event: InputEvent) -> void:
	if not current:
		if is_right_mouse_pressed:
			is_right_mouse_pressed = false
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			is_right_mouse_pressed = mb.pressed
			if is_right_mouse_pressed:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			else:
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		elif mb.pressed:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				current_orbit_distance = clampf(current_orbit_distance - zoom_speed * 0.5, min_zoom, max_zoom)
				if target_camera_node == null:
					translate(Vector3(0.0, 0.0, -zoom_speed * 0.5))
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				current_orbit_distance = clampf(current_orbit_distance + zoom_speed * 0.5, min_zoom, max_zoom)
				if target_camera_node == null:
					translate(Vector3(0.0, 0.0, zoom_speed * 0.5))

	elif event is InputEventMouseMotion and is_right_mouse_pressed:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		yaw -= mm.relative.x * mouse_sensitivity
		pitch -= mm.relative.y * mouse_sensitivity
		pitch = clamp(pitch, deg_to_rad(-89.0), deg_to_rad(89.0))
		
		if target_camera_node == null:
			_update_free_rotation()

func _process(delta: float) -> void:
	if not current:
		return

	if target_camera_node != null and is_instance_valid(target_camera_node):
		_process_orbit_mode(delta)
	else:
		_process_free_flight_mode(delta)

func _update_free_rotation() -> void:
	basis = Basis.from_euler(Vector3(pitch, yaw, 0.0), EULER_ORDER_YXZ)

func _process_free_flight_mode(delta: float) -> void:
	var speed: float = move_speed
	if Input.is_key_pressed(KEY_SHIFT):
		speed *= fast_multiplier

	var dir: Vector3 = Vector3.ZERO
	var transform_basis: Basis = basis

	if Input.is_key_pressed(KEY_W):
		dir -= transform_basis.z
	if Input.is_key_pressed(KEY_S):
		dir += transform_basis.z
	if Input.is_key_pressed(KEY_A):
		dir -= transform_basis.x
	if Input.is_key_pressed(KEY_D):
		dir += transform_basis.x
	if Input.is_key_pressed(KEY_Q):
		dir -= Vector3.UP
	if Input.is_key_pressed(KEY_E):
		dir += Vector3.UP

	if dir != Vector3.ZERO:
		dir = dir.normalized()
		global_position += dir * speed * delta

func _process_orbit_mode(delta: float) -> void:
	if not is_instance_valid(target_camera_node):
		target_camera_node = null
		return

	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_E):
		var sim_state: Node = get_node_or_null("/root/SimulationState")
		if sim_state != null:
			sim_state.deselect_camera()
		return

	var focus_pos: Vector3 = target_camera_node.global_position + focus_offset
	
	var offset: Vector3 = Vector3(
		sin(yaw) * cos(pitch),
		sin(pitch),
		cos(yaw) * cos(pitch)
	) * current_orbit_distance

	var desired_pos: Vector3 = focus_pos + offset
	desired_pos.y = maxf(desired_pos.y, 0.35)
	var t: float = clampf(smooth_speed * delta, 0.0, 1.0)
	global_position = global_position.lerp(desired_pos, t)

	if global_position.distance_squared_to(focus_pos) > 0.001:
		var look_dir: Vector3 = (focus_pos - global_position).normalized()
		if absf(look_dir.dot(Vector3.UP)) < 0.999:
			var target_transform: Transform3D = global_transform.looking_at(focus_pos, Vector3.UP)
			global_transform = global_transform.interpolate_with(target_transform, t)

func activate_free_view() -> void:
	target_camera_node = null
	is_right_mouse_pressed = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	make_current()


func _on_simulation_camera_selected(camera: Node) -> void:
	if camera is Node3D:
		target_camera_node = camera as Node3D
		current_orbit_distance = default_orbit_distance
		var focus_pos: Vector3 = target_camera_node.global_position + focus_offset
		var dir: Vector3 = global_position - focus_pos
		if dir.length_squared() > 0.001:
			dir = dir.normalized()
			yaw = atan2(dir.x, dir.z)
			pitch = asin(clampf(dir.y, -1.0, 1.0))

func _on_simulation_camera_deselected(_camera: Node) -> void:
	target_camera_node = null
	var forward: Vector3 = -global_transform.basis.z
	yaw = atan2(-forward.x, -forward.z)
	pitch = asin(clampf(forward.y, -1.0, 1.0))
