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
@export var cable_type: String = "UTP Cat6":
	set(val):
		if cable_type == val:
			return
		cable_type = val
		tipo_cable = val
@export var tipo_cable: String = "UTP Cat6":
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

@export var target_rack: String = "Rack Principal Telecom"
@export var estado_conexion: bool = true

@export_group("Ruta de Cableado")
@export var puntos_cableado: PackedVector3Array = PackedVector3Array()
@export var destino_nvr: Vector3 = Vector3(0.0, 0.0, 0.0)

var is_selected: bool = false
var is_hovered: bool = false

@onready var selection_area: Area3D = $AreaSeleccion
@onready var selection_ring: MeshInstance3D = $AnilloSeleccion
@onready var cable_path: Path3D = $RutaCable
@onready var cable_polygon: CSGPolygon3D = $PoligonoCable
@onready var status_led: MeshInstance3D = $ModeloCamara/LedEstado

var _normal_cable_material: StandardMaterial3D
var _xray_cable_material: StandardMaterial3D
var _selected_cable_material: StandardMaterial3D
var _status_led_material: StandardMaterial3D

func _ready() -> void:
	_setup_materials()
	_setup_signals()
	_update_status_led()
	rebuild_cable()
	update_cable_visibility()
	_update_selection_visuals()

func _setup_materials() -> void:
	var base_cable_color: Color = Color(0.15, 0.5, 0.95)
	if (cable_type + tipo_cable).to_lower().contains("fibra"):
		base_cable_color = Color(0.1, 0.85, 0.75)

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
		selection_ring.visible = is_selected or is_hovered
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
	if cable_polygon == null:
		return

	var sim_state: Node = get_node_or_null("/root/SimulationState")
	var is_xray: bool = sim_state != null and sim_state.is_xray_mode()
	var show_all: bool = sim_state != null and sim_state.is_all_cables_visible()

	var should_show: bool = is_selected or show_all or is_xray
	cable_polygon.visible = should_show

	if is_selected:
		if is_xray:
			var mat: StandardMaterial3D = _xray_cable_material.duplicate() as StandardMaterial3D
			mat.albedo_color = Color(1.0, 0.85, 0.2)
			cable_polygon.material_override = mat
		else:
			cable_polygon.material_override = _selected_cable_material
	elif is_xray:
		cable_polygon.material_override = _xray_cable_material
	else:
		cable_polygon.material_override = _normal_cable_material

func rebuild_cable() -> void:
	var effective_points: PackedVector3Array = _get_cable_points()
	if effective_points.size() < 2:
		return

	if cable_path != null:
		var curve: Curve3D = Curve3D.new()
		for pt: Vector3 in effective_points:
			curve.add_point(pt)
		cable_path.curve = curve
		if cable_polygon != null:
			cable_polygon.mode = CSGPolygon3D.MODE_PATH
			cable_polygon.path_node = cable_polygon.get_path_to(cable_path)

	var total_len: float = 0.0
	for i: int in range(effective_points.size() - 1):
		total_len += effective_points[i].distance_to(effective_points[i + 1])
	cable_length_meters = snappedf(total_len, 0.1)

func _get_cable_points() -> PackedVector3Array:
	if puntos_cableado.size() >= 2:
		return puntos_cableado

	if cable_path != null and cable_path.curve != null and cable_path.curve.point_count >= 2:
		var pts: PackedVector3Array = PackedVector3Array()
		for i: int in range(cable_path.curve.point_count):
			pts.append(cable_path.curve.get_point_position(i))
		return pts

	var default_points: PackedVector3Array = PackedVector3Array()
	var start_pos: Vector3 = Vector3.ZERO
	var up_to_ceiling: Vector3 = Vector3(0.0, 0.4, 0.0)
	var local_dest: Vector3 = to_local(destino_nvr)

	if local_dest.length_squared() < 0.1:
		local_dest = Vector3(15.0, 1.0, -15.0)

	var corner_pos: Vector3 = Vector3(local_dest.x, up_to_ceiling.y, local_dest.z)

	default_points.append(start_pos)
	default_points.append(up_to_ceiling)
	default_points.append(corner_pos)
	default_points.append(local_dest)
	return default_points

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
