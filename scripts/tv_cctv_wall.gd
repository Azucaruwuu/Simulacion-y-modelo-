class_name TvCctvWall
extends Node3D

const TARGET_CAMERA_IDS: Array[String] = ["CAM-01", "CAM-02", "CAM-04", "CAM-06"]
const TILE_SIZE: Vector2i = Vector2i(256, 144)
const REFRESH_INTERVAL: float = 0.15

var _screen_mesh: MeshInstance3D
var _master_viewport: SubViewport
var _tile_viewports: Array[SubViewport] = []
var _tile_cameras: Array[Camera3D] = []
var _source_cameras: Array[SecurityCamera] = []
var _timer: float = 0.0
var _round_robin_idx: int = 0


func _ready() -> void:
	_screen_mesh = get_node_or_null("PantallaTelevisorCCTV") as MeshInstance3D
	if _screen_mesh == null:
		return
	call_deferred("_setup_live_grid")


func _setup_live_grid() -> void:
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return

	var found_by_id: Dictionary = {}
	_collect_security_cameras(tree.root, found_by_id)

	var active_sources: Array[SecurityCamera] = []
	for cam_id: String in TARGET_CAMERA_IDS:
		if found_by_id.has(cam_id):
			active_sources.append(found_by_id[cam_id] as SecurityCamera)

	if active_sources.is_empty():
		return

	_source_cameras = active_sources

	_master_viewport = SubViewport.new()
	_master_viewport.name = "ViewportTvCCTV"
	_master_viewport.size = Vector2i(TILE_SIZE.x * 2, TILE_SIZE.y * 2)
	_master_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_master_viewport.gui_disable_input = true
	_master_viewport.transparent_bg = false
	add_child(_master_viewport)

	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.03, 0.04, 0.06, 1.0)
	bg.size = Vector2(_master_viewport.size)
	_master_viewport.add_child(bg)

	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.size = Vector2(_master_viewport.size)
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	_master_viewport.add_child(grid)

	for src_cam: SecurityCamera in _source_cameras:
		var cell: Control = Control.new()
		cell.custom_minimum_size = Vector2(TILE_SIZE.x - 2, TILE_SIZE.y - 2)
		cell.clip_contents = true
		grid.add_child(cell)

		var sub_vp: SubViewport = SubViewport.new()
		sub_vp.size = TILE_SIZE
		sub_vp.msaa_3d = Viewport.MSAA_DISABLED
		sub_vp.positional_shadow_atlas_size = 0
		sub_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		sub_vp.world_3d = get_viewport().world_3d
		sub_vp.gui_disable_input = true
		cell.add_child(sub_vp)

		var feed_cam: Camera3D = Camera3D.new()
		feed_cam.near = 0.08
		feed_cam.far = 160.0
		var pov: Camera3D = src_cam.get_pov_camera()
		if pov != null:
			feed_cam.fov = pov.fov
			feed_cam.global_transform = pov.global_transform
		sub_vp.add_child(feed_cam)
		feed_cam.make_current()

		var tex_rect: TextureRect = TextureRect.new()
		tex_rect.texture = sub_vp.get_texture()
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
		tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		cell.add_child(tex_rect)

		var badge: Label = Label.new()
		badge.text = "● %s" % src_cam.camera_id
		badge.position = Vector2(6.0, 4.0)
		badge.add_theme_color_override("font_color", Color(1.0, 0.92, 0.92, 0.95))
		badge.add_theme_font_size_override("font_size", 11)
		cell.add_child(badge)

		_tile_viewports.append(sub_vp)
		_tile_cameras.append(feed_cam)

	var screen_mat: StandardMaterial3D = StandardMaterial3D.new()
	screen_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	screen_mat.albedo_texture = _master_viewport.get_texture()
	_screen_mesh.set_surface_override_material(0, screen_mat)


func _process(delta: float) -> void:
	if _tile_viewports.is_empty():
		return
	_timer += delta
	if _timer < REFRESH_INTERVAL:
		return
	_timer = 0.0

	var idx: int = _round_robin_idx % _tile_viewports.size()
	_round_robin_idx += 1

	var src_cam: SecurityCamera = _source_cameras[idx]
	if is_instance_valid(src_cam):
		var pov: Camera3D = src_cam.get_pov_camera()
		if pov != null:
			_tile_cameras[idx].global_transform = pov.global_transform
			_tile_cameras[idx].fov = pov.fov
	_tile_viewports[idx].render_target_update_mode = SubViewport.UPDATE_ONCE


func _collect_security_cameras(p_node: Node, p_out: Dictionary) -> void:
	if p_node is SecurityCamera:
		var cam: SecurityCamera = p_node as SecurityCamera
		p_out[cam.camera_id] = cam
	for ch: Node in p_node.get_children():
		_collect_security_cameras(ch, p_out)
