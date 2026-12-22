class_name CampusController
extends Node3D

const GROUP_XRAY_WALLS: StringName = &"xray_walls"
const GROUP_XRAY_ROOFS: StringName = &"xray_roofs"
const XRAY_ALPHA: float = 0.20

const WALL_NAME_PREFIXES: Array[String] = [
	"Pared",
	"Dintel",
	"Antepecho",
	"Tabique",
	"Vidrio",
	"Pilastra",
	"Marco",
	"Parteluz"
]
const ROOF_NAME_PREFIXES: Array[String] = [
	"Techo",
	"Marquesina",
	"Fronton",
	"Cornisa",
	"Mensula",
	"Entrepiso"
]

@export var wall_nodes: Array[MeshInstance3D] = []
@export var roof_nodes: Array[MeshInstance3D] = []

var _xray_targets: Array[MeshInstance3D] = []
var _original_overrides: Dictionary = {}
var _xray_material_cache: Dictionary = {}


func _ready() -> void:
	_assign_xray_groups()
	_collect_and_cache_targets()

	var sim_state: Node = get_node_or_null("/root/SimulationState")
	if sim_state != null:
		var cb: Callable = Callable(self, "_on_xray_mode_toggled")
		if not sim_state.is_connected("xray_mode_toggled", cb):
			sim_state.connect("xray_mode_toggled", cb)
		var is_xray: bool = bool(sim_state.call("is_xray_mode"))
		_update_transparency(is_xray)


func _assign_xray_groups() -> void:
	_assign_groups_recursive(self)

	for wall_node: MeshInstance3D in wall_nodes:
		if wall_node != null and not wall_node.is_in_group(GROUP_XRAY_WALLS):
			wall_node.add_to_group(GROUP_XRAY_WALLS)

	for roof_node: MeshInstance3D in roof_nodes:
		if roof_node != null and not roof_node.is_in_group(GROUP_XRAY_ROOFS):
			roof_node.add_to_group(GROUP_XRAY_ROOFS)


func _assign_groups_recursive(p_node: Node) -> void:
	if p_node is MeshInstance3D:
		var mesh_node: MeshInstance3D = p_node as MeshInstance3D
		var node_name: String = String(mesh_node.name)
		if _matches_any_prefix(node_name, WALL_NAME_PREFIXES):
			if not mesh_node.is_in_group(GROUP_XRAY_WALLS):
				mesh_node.add_to_group(GROUP_XRAY_WALLS)
		elif _matches_any_prefix(node_name, ROOF_NAME_PREFIXES):
			if not mesh_node.is_in_group(GROUP_XRAY_ROOFS):
				mesh_node.add_to_group(GROUP_XRAY_ROOFS)

	for child: Node in p_node.get_children():
		_assign_groups_recursive(child)


func _matches_any_prefix(p_name: String, p_prefixes: Array[String]) -> bool:
	for prefix: String in p_prefixes:
		if p_name.begins_with(prefix):
			return true
	return false


func _collect_and_cache_targets() -> void:
	_xray_targets.clear()
	_original_overrides.clear()

	var tree: SceneTree = get_tree()
	if tree == null:
		return

	var seen: Dictionary = {}
	var group_nodes: Array[Node] = tree.get_nodes_in_group(GROUP_XRAY_WALLS) + tree.get_nodes_in_group(GROUP_XRAY_ROOFS)

	for node: Node in group_nodes:
		if not (node is MeshInstance3D):
			continue
		if not is_ancestor_of(node):
			continue
		if seen.has(node):
			continue
		seen[node] = true

		var mesh_node: MeshInstance3D = node as MeshInstance3D
		_xray_targets.append(mesh_node)
		_original_overrides[mesh_node] = mesh_node.get_surface_override_material(0)


func _on_xray_mode_toggled(p_enabled: bool) -> void:
	_update_transparency(p_enabled)


func _get_or_create_xray_material(p_source_mat: Material) -> StandardMaterial3D:
	var cache_key: Variant = p_source_mat if p_source_mat != null else &"default_xray"
	if _xray_material_cache.has(cache_key):
		return _xray_material_cache[cache_key] as StandardMaterial3D

	var xray_mat: StandardMaterial3D
	if p_source_mat is StandardMaterial3D:
		xray_mat = (p_source_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
	else:
		xray_mat = StandardMaterial3D.new()

	xray_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	xray_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var color: Color = xray_mat.albedo_color
	color.a = XRAY_ALPHA
	xray_mat.albedo_color = color

	_xray_material_cache[cache_key] = xray_mat
	return xray_mat


func _update_transparency(p_is_xray: bool) -> void:
	for mesh_node: MeshInstance3D in _xray_targets:
		if not is_instance_valid(mesh_node):
			continue

		if p_is_xray:
			var base_mat: Material = _original_overrides.get(mesh_node, null) as Material
			if base_mat == null and mesh_node.mesh != null and mesh_node.mesh.get_surface_count() > 0:
				base_mat = mesh_node.mesh.surface_get_material(0)
			mesh_node.set_surface_override_material(0, _get_or_create_xray_material(base_mat))
		else:
			var orig_override: Variant = _original_overrides.get(mesh_node, null)
			if orig_override is Material:
				mesh_node.set_surface_override_material(0, orig_override as Material)
			else:
				mesh_node.set_surface_override_material(0, null)
