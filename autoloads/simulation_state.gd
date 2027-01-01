extends Node

enum ViewMode {
	NORMAL,
	XRAY_CABLING
}

signal camera_selected(camera_node: Node)
signal camera_deselected(camera_node: Node)
signal view_mode_changed(new_mode: ViewMode)
signal xray_mode_toggled(enabled: bool)
signal all_cables_toggled(enabled: bool)
signal coverage_toggled(enabled: bool)

var selected_camera: Node = null
var current_view_mode: ViewMode = ViewMode.NORMAL
var all_cables_visible: bool = false
var coverage_visible: bool = false

func select_camera(camera: Node) -> void:
	if selected_camera == camera:
		return
	if selected_camera != null:
		var previous_camera: Node = selected_camera
		selected_camera = null
		camera_deselected.emit(previous_camera)
	selected_camera = camera
	if selected_camera != null:
		camera_selected.emit(selected_camera)

func deselect_camera() -> void:
	if selected_camera != null:
		var previous_camera: Node = selected_camera
		selected_camera = null
		camera_deselected.emit(previous_camera)

func set_view_mode(new_mode: ViewMode) -> void:
	if current_view_mode == new_mode:
		return
	current_view_mode = new_mode
	view_mode_changed.emit(current_view_mode)
	xray_mode_toggled.emit(current_view_mode == ViewMode.XRAY_CABLING)

func toggle_view_mode() -> void:
	if current_view_mode == ViewMode.NORMAL:
		set_view_mode(ViewMode.XRAY_CABLING)
	else:
		set_view_mode(ViewMode.NORMAL)

func toggle_xray_mode(enabled: bool) -> void:
	if enabled:
		set_view_mode(ViewMode.XRAY_CABLING)
	else:
		set_view_mode(ViewMode.NORMAL)

func is_xray_mode() -> bool:
	return current_view_mode == ViewMode.XRAY_CABLING

func toggle_all_cables(enabled: bool) -> void:
	if all_cables_visible == enabled:
		return
	all_cables_visible = enabled
	all_cables_toggled.emit(all_cables_visible)

func is_all_cables_visible() -> bool:
	return all_cables_visible

func toggle_coverage(enabled: bool) -> void:
	if coverage_visible == enabled:
		return
	coverage_visible = enabled
	coverage_toggled.emit(coverage_visible)

func is_coverage_visible() -> bool:
	return coverage_visible
