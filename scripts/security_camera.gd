class_name SecurityCamera
extends Node3D

signal clicked(camera: SecurityCamera)
signal selection_changed(is_selected: bool)
signal hovered(is_hovering: bool)

@export_group("Identificación")
@export var camera_id: String = "CAM-01"
@export var camera_name: String = "Cámara Entrada Principal":
	set(val):
		if camera_name == val:
			return
		camera_name = val
		nombre_camara = val
@export var nombre_camara: String = "Cámara Entrada Principal":
	set(val):
		if nombre_camara == val:
			return
		nombre_camara = val
		camera_name = val

@export var sector_unefa: String = "Edificio Administrativo":
	set(val):
		if sector_unefa == val:
			return
		sector_unefa = val
		bloque_unefa = val
@export var bloque_unefa: String = "Edificio Administrativo":
	set(val):
		if bloque_unefa == val:
			return
		bloque_unefa = val
		sector_unefa = val

@export_group("Cableado e Infraestructura")
@export var cable_type: String = "UTP Cat6A":
	set(val):
		if cable_type == val:
			return
		cable_type = val
		tipo_cable = val
@export var tipo_cable: String = "UTP Cat6A":
	set(val):
		if tipo_cable == val:
			return
		tipo_cable = val
		cable_type = val

@export var cable_length_meters: float = 25.0:
	set(val):
		if cable_length_meters == val:
			return
		cable_length_meters = val
		longitud_metros = val
@export var longitud_metros: float = 25.0:
	set(val):
		if longitud_metros == val:
			return
		longitud_metros = val
		cable_length_meters = val

@export var target_rack: String = "Rack 1 - Principal"
@export var estado_conexion: bool = true
@export var is_interior: bool = false
@export var fov_range_meters: float = 16.0

@export_group("Ruta de Cableado")
@export var puntos_cableado: PackedVector3Array = PackedVector3Array()
@export var destino_nvr: Vector3 = Vector3(0.0, 0.0, 0.0)

var is_selected: bool = false
var is_hovered: bool = false

@onready var selection_area: Area3D = $AreaSeleccion
@onready var selection_ring: MeshInstance3D = $AnilloSeleccion
@onready var cable_path: Path3D = $RutaCable
@onready var cable_mesh_node: MeshInstance3D = $MallaCable
@onready var status_led: MeshInstance3D = $ModeloCamara/LedEstado
@onready var pov_camera: Camera3D = $CamaraPOV

var _is_pov_active: bool = false
var _coverage_cone: MeshInstance3D = null
var _coverage_edges: MeshInstance3D = null

var _normal_cable_material: StandardMaterial3D
var _xray_cable_material: StandardMaterial3D
var _selected_cable_material: StandardMaterial3D
var _status_led_material: StandardMaterial3D

func _ready() -> void:
	_setup_materials()
	_setup_coverage_cone()
	_setup_signals()
	_update_status_led()
	rebuild_cable()
	update_cable_visibility()
	update_coverage_visibility()
	_update_selection_visuals()

func _setup_materials() -> void:
	var base_cable_color: Color = Color(0.12, 0.50, 0.96)

	_normal_cable_material = StandardMaterial3D.new()
	_normal_cable_material.albedo_color = base_cable_color
	_normal_cable_material.roughness = 0.4

	_selected_cable_material = StandardMaterial3D.new()
	_selected_cable_material.albedo_color = Color(1.0, 0.8, 0.2)
	_selected_cable_material.emission_enabled = true
	_selected_cable_material.emission = Color(1.0, 0.7, 0.1)
	_selected_cable_material.emission_energy_multiplier = 1.5

	_xray_cable_material = StandardMaterial3D.new()
	_xray_cable_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_xray_cable_material.no_depth_test = true
	_xray_cable_material.albedo_color = base_cable_color

	_status_led_material = StandardMaterial3D.new()
	_status_led_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

func _setup_signals() -> void:
	if selection_area != null:
		selection_area.input_event.connect(_on_area_3d_input_event)
		selection_area.mouse_entered.connect(_on_area_3d_mouse_entered)
		selection_area.mouse_exited.connect(_on_area_3d_mouse_exited)

	var sim_state: Node = get_node_or_null("/root/SimulationState")
	if sim_state != null:
		sim_state.connect("camera_selected", Callable(self, "_on_simulation_camera_selected"))
		sim_state.connect("camera_deselected", Callable(self, "_on_simulation_camera_deselected"))
		sim_state.connect("view_mode_changed", Callable(self, "_on_simulation_view_mode_changed"))
		sim_state.connect("all_cables_toggled", Callable(self, "_on_simulation_all_cables_toggled"))
		if sim_state.has_signal("coverage_toggled"):
			sim_state.connect("coverage_toggled", Callable(self, "_on_simulation_coverage_toggled"))

func _on_area_3d_input_event(_viewport_cam: Node, event: InputEvent, _pos: Vector3, _normal: Vector3, _shape_idx: int) -> void:
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
			get_viewport().set_input_as_handled()
			toggle_selection()

func _on_area_3d_mouse_entered() -> void:
	is_hovered = true
	hovered.emit(true)
	_update_selection_visuals()

func _on_area_3d_mouse_exited() -> void:
	is_hovered = false
	hovered.emit(false)
	_update_selection_visuals()

func toggle_selection() -> void:
	var sim_state: Node = get_node_or_null("/root/SimulationState")
	if is_selected:
		if sim_state != null:
			sim_state.deselect_camera()
		else:
			set_selected(false)
	else:
		if sim_state != null:
			sim_state.select_camera(self)
		else:
			set_selected(true)

func set_selected(p_selected: bool) -> void:
	if is_selected == p_selected:
		return
	is_selected = p_selected
	selection_changed.emit(is_selected)
	if is_selected:
		clicked.emit(self)
	update_cable_visibility()
	_update_selection_visuals()

func _update_selection_visuals() -> void:
	if selection_ring != null:
		selection_ring.visible = (is_selected or is_hovered) and not _is_pov_active
		var ring_mat: StandardMaterial3D = selection_ring.get_surface_override_material(0) as StandardMaterial3D
		if ring_mat == null:
			ring_mat = StandardMaterial3D.new()
			ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			selection_ring.set_surface_override_material(0, ring_mat)

		if is_selected:
			ring_mat.albedo_color = Color(1.0, 0.85, 0.1)
		elif is_hovered:
			ring_mat.albedo_color = Color(0.2, 0.8, 1.0)

func _update_status_led() -> void:
	if status_led == null:
		return
	if _status_led_material == null:
		_status_led_material = StandardMaterial3D.new()
		_status_led_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if estado_conexion:
		_status_led_material.albedo_color = Color(0.1, 0.95, 0.2)
	else:
		_status_led_material.albedo_color = Color(0.95, 0.1, 0.1)
	status_led.set_surface_override_material(0, _status_led_material)

func update_cable_visibility() -> void:
	if cable_mesh_node == null:
		return

	var sim_state: Node = get_node_or_null("/root/SimulationState")
	var is_xray: bool = sim_state != null and sim_state.is_xray_mode()
	var show_all: bool = sim_state != null and sim_state.is_all_cables_visible()

	var should_show: bool = (is_selected or show_all or is_xray) and not _is_pov_active
	cable_mesh_node.visible = should_show

	if is_selected:
		if is_xray:
			var mat: StandardMaterial3D = _xray_cable_material.duplicate() as StandardMaterial3D
			mat.albedo_color = Color(1.0, 0.85, 0.2)
			cable_mesh_node.material_override = mat
		else:
			cable_mesh_node.material_override = _selected_cable_material
	elif is_xray:
		cable_mesh_node.material_override = _xray_cable_material
	else:
		cable_mesh_node.material_override = _normal_cable_material

func rebuild_cable() -> void:
	var effective_points: PackedVector3Array = _get_cable_points()
	if effective_points.size() < 2:
		return

	if cable_path != null:
		var curve: Curve3D = Curve3D.new()
		for pt: Vector3 in effective_points:
			curve.add_point(pt)
		cable_path.curve = curve

	if cable_mesh_node != null:
		cable_mesh_node.mesh = _build_cable_mesh(effective_points, 0.024)
		cable_mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var total_len: float = 0.0
	for i: int in range(effective_points.size() - 1):
		total_len += effective_points[i].distance_to(effective_points[i + 1])
	cable_length_meters = snappedf(total_len, 0.1)


func _build_cable_mesh(p_points: PackedVector3Array, p_half_width: float) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i: int in range(p_points.size() - 1):
		var a: Vector3 = p_points[i]
		var b: Vector3 = p_points[i + 1]
		var seg: Vector3 = b - a
		var seg_len: float = seg.length()
		if seg_len < 0.001:
			continue

		var dir: Vector3 = seg / seg_len
		var ref_up: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
		var side: Vector3 = dir.cross(ref_up).normalized() * p_half_width
		var up: Vector3 = side.cross(dir).normalized() * p_half_width
		var ext: Vector3 = dir * p_half_width

		var p0: Vector3 = a - ext - side - up
		var p1: Vector3 = a - ext + side - up
		var p2: Vector3 = a - ext + side + up
		var p3: Vector3 = a - ext - side + up
		var q0: Vector3 = b + ext - side - up
		var q1: Vector3 = b + ext + side - up
		var q2: Vector3 = b + ext + side + up
		var q3: Vector3 = b + ext - side + up

		_add_quad(st, p0, p1, q1, q0)
		_add_quad(st, p1, p2, q2, q1)
		_add_quad(st, p2, p3, q3, q2)
		_add_quad(st, p3, p0, q0, q3)
		_add_quad(st, p3, p2, p1, p0)
		_add_quad(st, q0, q1, q2, q3)

	return st.commit()


func _add_quad(p_st: SurfaceTool, p_a: Vector3, p_b: Vector3, p_c: Vector3, p_d: Vector3) -> void:
	p_st.add_vertex(p_a)
	p_st.add_vertex(p_b)
	p_st.add_vertex(p_c)
	p_st.add_vertex(p_a)
	p_st.add_vertex(p_c)
	p_st.add_vertex(p_d)

func get_pov_camera() -> Camera3D:
	return pov_camera


func set_pov_active(p_active: bool) -> void:
	_is_pov_active = p_active
	if pov_camera != null and p_active:
		pov_camera.make_current()
	update_cable_visibility()
	update_coverage_visibility()
	_update_selection_visuals()


func _setup_coverage_cone() -> void:
	if pov_camera == null:
		return

	var range_m: float = maxf(fov_range_meters, 2.0)
	var origin_w: Vector3 = pov_camera.global_position
	var fwd_3d: Vector3 = -pov_camera.global_transform.basis.z
	var fwd_xz: Vector3 = Vector3(fwd_3d.x, 0.0, fwd_3d.z)
	if fwd_xz.length_squared() < 0.0001:
		fwd_xz = Vector3(0.0, 0.0, 1.0)
	fwd_xz = fwd_xz.normalized()

	var base_angle: float = atan2(fwd_xz.z, fwd_xz.x)
	var half_angle: float = deg_to_rad(28.0 if is_interior else 38.0)
	var segments: int = 20

	# Altura exacta del piso/suelo de esta cámara (nunca atraviesa techos)
	var floor_y: float = 0.24
	if is_interior:
		floor_y = 3.86 if origin_w.y >= 5.0 else 0.22

	var fan_origin_w: Vector3 = Vector3(origin_w.x, floor_y, origin_w.z)
	var arc_world_pts: Array[Vector3] = []

	for i: int in range(segments + 1):
		var t: float = float(i) / float(segments)
		var ang: float = base_angle - half_angle + t * (half_angle * 2.0)
		var dir_xz: Vector3 = Vector3(cos(ang), 0.0, sin(ang))
		var dist: float = _clip_coverage_ray(origin_w, dir_xz, range_m)
		arc_world_pts.append(Vector3(origin_w.x + dir_xz.x * dist, floor_y, origin_w.z + dir_xz.z * dist))

	# Malla plana de cobertura sobre el piso/terreno (cero intrusión en techos)
	var st_fill: SurfaceTool = SurfaceTool.new()
	st_fill.begin(Mesh.PRIMITIVE_TRIANGLES)
	var local_origin: Vector3 = to_local(fan_origin_w)
	for i: int in range(segments):
		var p1: Vector3 = to_local(arc_world_pts[i])
		var p2: Vector3 = to_local(arc_world_pts[i + 1])
		st_fill.add_vertex(local_origin)
		st_fill.add_vertex(p1)
		st_fill.add_vertex(p2)
	var fill_mesh: ArrayMesh = st_fill.commit()

	var fill_mat: StandardMaterial3D = StandardMaterial3D.new()
	fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fill_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fill_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	fill_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	fill_mat.albedo_color = Color(0.08, 0.70, 1.0, 0.24) if not is_interior else Color(0.10, 0.88, 0.56, 0.26)

	_coverage_cone = MeshInstance3D.new()
	_coverage_cone.name = "ConoVision"
	_coverage_cone.mesh = fill_mesh
	_coverage_cone.material_override = fill_mat
	_coverage_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_coverage_cone.visible = false
	add_child(_coverage_cone)

	# Contorno nítido en el piso + 2 líneas guía descendentes desde el lente (nunca hacia arriba)
	var st_edges: SurfaceTool = SurfaceTool.new()
	st_edges.begin(Mesh.PRIMITIVE_LINES)
	var local_lens: Vector3 = to_local(origin_w)
	var left_pt: Vector3 = to_local(arc_world_pts[0])
	var right_pt: Vector3 = to_local(arc_world_pts[segments])
	st_edges.add_vertex(local_origin)
	st_edges.add_vertex(left_pt)
	st_edges.add_vertex(local_origin)
	st_edges.add_vertex(right_pt)
	st_edges.add_vertex(local_lens)
	st_edges.add_vertex(left_pt)
	st_edges.add_vertex(local_lens)
	st_edges.add_vertex(right_pt)
	for i: int in range(segments):
		st_edges.add_vertex(to_local(arc_world_pts[i]))
		st_edges.add_vertex(to_local(arc_world_pts[i + 1]))
	var edge_mesh: ArrayMesh = st_edges.commit()

	var edge_mat: StandardMaterial3D = StandardMaterial3D.new()
	edge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	edge_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	edge_mat.albedo_color = Color(0.32, 0.90, 1.0, 0.78) if not is_interior else Color(0.32, 1.0, 0.72, 0.78)

	_coverage_edges = MeshInstance3D.new()
	_coverage_edges.name = "BordesConoVision"
	_coverage_edges.mesh = edge_mesh
	_coverage_edges.material_override = edge_mat
	_coverage_edges.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_coverage_edges.visible = false
	add_child(_coverage_edges)


func _clip_coverage_ray(p_origin: Vector3, p_dir_xz: Vector3, p_max_dist: float) -> float:
	var best: float = p_max_dist

	if is_interior:
		# Delimitación exacta al pasillo o cuarto interior donde está montada la cámara
		var min_x: float = -19.0
		var max_x: float = 20.6
		var min_z: float = -2.70
		var max_z: float = -0.30
		if p_origin.z >= 7.0:
			min_x = -14.70
			max_x = 20.60
			min_z = 9.35
			max_z = 11.50
		elif p_origin.x >= 13.55 and p_origin.z >= -0.15:
			# Cuarto de Telecomunicaciones (ServidorSala)
			min_x = 13.62
			max_x = 20.70
			min_z = -0.08
			max_z = 4.68
		elif p_origin.z < -2.85:
			# Vestíbulo de Entrada Principal PB
			min_x = -4.92
			max_x = -1.08
			min_z = -7.70
			max_z = -0.30

		if p_dir_xz.x > 0.0001:
			best = minf(best, (max_x - p_origin.x) / p_dir_xz.x)
		elif p_dir_xz.x < -0.0001:
			best = minf(best, (min_x - p_origin.x) / p_dir_xz.x)
		if p_dir_xz.z > 0.0001:
			best = minf(best, (max_z - p_origin.z) / p_dir_xz.z)
		elif p_dir_xz.z < -0.0001:
			best = minf(best, (min_z - p_origin.z) / p_dir_xz.z)
		return maxf(best, 0.25)

	# Cámaras exteriores: recorta cada rayo contra las fachadas sólidas del campus
	var obstacles: Array[Rect2] = [
		Rect2(-21.0, -8.0, 42.0, 13.0),   # PrincipalEdificio
		Rect2(-15.0, 9.0, 36.0, 8.0),     # SurAla
		Rect2(-23.4, -6.5, 2.4, 6.0),     # EscaleraTorre
		Rect2(-23.5, -0.5, 2.5, 5.5)      # AnexoOeste
	]
	var ox: float = p_origin.x
	var oz: float = p_origin.z
	for box: Rect2 in obstacles:
		var hit_t: float = _ray_rect_intersect(ox, oz, p_dir_xz.x, p_dir_xz.z, box)
		if hit_t > 0.05 and hit_t < best:
			best = hit_t
	return maxf(best, 0.4)


func _ray_rect_intersect(p_ox: float, p_oz: float, p_dx: float, p_dz: float, p_rect: Rect2) -> float:
	var t_min: float = 0.0
	var t_max: float = 9999.0
	var x0: float = p_rect.position.x
	var x1: float = p_rect.end.x
	var z0: float = p_rect.position.y
	var z1: float = p_rect.end.y

	if absf(p_dx) < 0.0001:
		if p_ox < x0 or p_ox > x1:
			return -1.0
	else:
		var inv_x: float = 1.0 / p_dx
		var tx1: float = (x0 - p_ox) * inv_x
		var tx2: float = (x1 - p_ox) * inv_x
		t_min = maxf(t_min, minf(tx1, tx2))
		t_max = minf(t_max, maxf(tx1, tx2))

	if absf(p_dz) < 0.0001:
		if p_oz < z0 or p_oz > z1:
			return -1.0
	else:
		var inv_z: float = 1.0 / p_dz
		var tz1: float = (z0 - p_oz) * inv_z
		var tz2: float = (z1 - p_oz) * inv_z
		t_min = maxf(t_min, minf(tz1, tz2))
		t_max = minf(t_max, maxf(tz1, tz2))

	if t_max >= t_min and t_min > 0.0:
		return t_min
	return -1.0


func update_coverage_visibility() -> void:
	var sim_state: Node = get_node_or_null("/root/SimulationState")
	var show_cov: bool = sim_state != null and sim_state.has_method("is_coverage_visible") and bool(sim_state.call("is_coverage_visible"))
	var visible_now: bool = show_cov and not _is_pov_active
	if _coverage_cone != null:
		_coverage_cone.visible = visible_now
	if _coverage_edges != null:
		_coverage_edges.visible = visible_now


func _get_cable_points() -> PackedVector3Array:
	if puntos_cableado.size() >= 2:
		return puntos_cableado

	var dest_w: Vector3 = destino_nvr
	if dest_w.length_squared() < 0.1:
		dest_w = Vector3(18.5, 1.33, 2.6)

	var start_w: Vector3 = global_position
	var tray_y: float = 3.30
	var route_y: float = 3.48 if start_w.y < 5.0 else 7.28
	var world_pts: Array[Vector3] = []
	world_pts.append(start_w)

	if start_w.z >= 7.0:
		# Ala Sur: sube/entra a la bandeja norte del pasillo sur y cruza hacia ServidorSala
		var cor_z_sur: float = 9.60
		if absf(route_y - start_w.y) > 0.05:
			world_pts.append(Vector3(start_w.x, route_y, start_w.z))
		world_pts.append(Vector3(start_w.x, route_y, cor_z_sur))
		world_pts.append(Vector3(dest_w.x, route_y, cor_z_sur))
		world_pts.append(Vector3(dest_w.x, tray_y, cor_z_sur))
		world_pts.append(Vector3(dest_w.x, tray_y, dest_w.z))
	else:
		# Edificio Principal / Pórtico / Torre: entra a la bandeja del pasillo central (z = -2.45)
		var cor_z: float = -2.45
		var entry_x: float = clampf(start_w.x, -19.0, 19.4)
		if absf(route_y - start_w.y) > 0.05:
			world_pts.append(Vector3(start_w.x, route_y, start_w.z))
		if absf(entry_x - start_w.x) > 0.1:
			world_pts.append(Vector3(entry_x, route_y, start_w.z))
		world_pts.append(Vector3(entry_x, route_y, cor_z))
		world_pts.append(Vector3(dest_w.x, route_y, cor_z))
		world_pts.append(Vector3(dest_w.x, tray_y, cor_z))
		world_pts.append(Vector3(dest_w.x, tray_y, dest_w.z))

	world_pts.append(dest_w)

	var local_pts: PackedVector3Array = PackedVector3Array()
	for wp: Vector3 in world_pts:
		var lp: Vector3 = to_local(wp)
		if local_pts.is_empty() or local_pts[local_pts.size() - 1].distance_squared_to(lp) > 0.0004:
			local_pts.append(lp)
	return local_pts

func _on_simulation_camera_selected(p_camera: Node) -> void:
	if p_camera == self:
		set_selected(true)
	else:
		set_selected(false)

func _on_simulation_camera_deselected(p_camera: Node) -> void:
	if p_camera == self:
		set_selected(false)

func _on_simulation_view_mode_changed(_mode: SimulationState.ViewMode) -> void:
	update_cable_visibility()

func _on_simulation_all_cables_toggled(_enabled: bool) -> void:
	update_cable_visibility()

func _on_simulation_coverage_toggled(_enabled: bool) -> void:
	update_coverage_visibility()
