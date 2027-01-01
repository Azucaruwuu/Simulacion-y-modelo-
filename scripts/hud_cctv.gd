class_name HudCctv
extends CanvasLayer

const COLOR_BG_PANEL: Color = Color(0.06, 0.08, 0.12, 0.88)
const COLOR_BORDER: Color = Color(0.22, 0.34, 0.52, 0.85)
const COLOR_BTN_NORMAL: Color = Color(0.11, 0.15, 0.22, 0.92)
const COLOR_BTN_HOVER: Color = Color(0.18, 0.26, 0.38, 0.96)
const COLOR_BTN_ACTIVE: Color = Color(0.09, 0.42, 0.82, 0.98)
const COLOR_BTN_TOGGLE_ON: Color = Color(0.08, 0.54, 0.46, 0.96)
const COLOR_TEXT_MAIN: Color = Color(0.94, 0.96, 0.99, 1.0)
const COLOR_TEXT_MUTED: Color = Color(0.68, 0.75, 0.84, 1.0)

const PORTS_PER_RACK: int = 48
const POE_WATTS_PER_CAMERA: float = 12.0
const SLACK_FACTOR: float = 1.10
const TIA_PERMANENT_LIMIT_M: float = 90.0
const TIA_CHANNEL_LIMIT_M: float = 100.0

var _cameras: Array[SecurityCamera] = []
var _camera_buttons: Dictionary = {}
var _selected_camera: SecurityCamera = null
var _active_camera: SecurityCamera = null
var _is_pov_mode: bool = false
var _auto_pov_on_click: bool = true
var _free_camera: FreeOrbitCamera = null
var _is_panel_collapsed: bool = false
var _blink_timer: float = 0.0

var _panel: PanelContainer
var _body_container: VBoxContainer
var _collapse_button: Button
var _free_view_button: Button
var _xray_button: Button
var _cables_button: Button
var _coverage_button: Button
var _metrics_button: Button
var _auto_pov_button: Button
var _camera_list: VBoxContainer

var _metrics_panel: PanelContainer
var _metrics_text_label: RichTextLabel
var _export_status_label: Label

var _pov_bar: PanelContainer
var _rec_dot: Label
var _pov_info_label: Label
var _prev_button: Button
var _next_button: Button
var _exit_button: Button

var _style_btn_normal: StyleBoxFlat
var _style_btn_hover: StyleBoxFlat
var _style_btn_active: StyleBoxFlat
var _style_btn_toggle_on: StyleBoxFlat


func _ready() -> void:
	_build_styles()
	_build_ui()
	_discover_cameras()
	_connect_simulation_state()
	_refresh_button_states()


func _process(delta: float) -> void:
	if _active_camera != null and _rec_dot != null:
		_blink_timer += delta
		_rec_dot.modulate.a = 1.0 if fmod(_blink_timer, 1.0) < 0.6 else 0.25


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	if key_event.keycode == KEY_ESCAPE and _active_camera != null:
		get_viewport().set_input_as_handled()
		_activate_free_view()
	elif key_event.keycode == KEY_LEFT and _active_camera != null:
		get_viewport().set_input_as_handled()
		_cycle_camera(-1)
	elif key_event.keycode == KEY_RIGHT and _active_camera != null:
		get_viewport().set_input_as_handled()
		_cycle_camera(1)


func _build_styles() -> void:
	_style_btn_normal = _make_box_style(COLOR_BTN_NORMAL, Color(0.20, 0.28, 0.40, 0.8), 6)
	_style_btn_hover = _make_box_style(COLOR_BTN_HOVER, Color(0.32, 0.48, 0.68, 0.95), 6)
	_style_btn_active = _make_box_style(COLOR_BTN_ACTIVE, Color(0.45, 0.72, 1.0, 1.0), 6)
	_style_btn_toggle_on = _make_box_style(COLOR_BTN_TOGGLE_ON, Color(0.35, 0.88, 0.78, 1.0), 6)


func _make_box_style(p_bg: Color, p_border: Color, p_radius: int) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = p_bg
	style.border_color = p_border
	style.set_border_width_all(1)
	style.set_corner_radius_all(p_radius)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	return style


func _build_ui() -> void:
	# Panel lateral izquierdo
	_panel = PanelContainer.new()
	_panel.name = "PanelCCTV"
	_panel.position = Vector2(14.0, 14.0)
	_panel.custom_minimum_size = Vector2(280.0, 0.0)
	_panel.add_theme_stylebox_override("panel", _make_box_style(COLOR_BG_PANEL, COLOR_BORDER, 10))
	add_child(_panel)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 8)
	_panel.add_child(root_vbox)

	# Encabezado
	var header_hbox: HBoxContainer = HBoxContainer.new()
	root_vbox.add_child(header_hbox)

	var title_label: Label = Label.new()
	title_label.text = "SISTEMA DE CÁMARAS"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	title_label.add_theme_font_size_override("font_size", 14)
	header_hbox.add_child(title_label)

	_collapse_button = Button.new()
	_collapse_button.text = "−"
	_collapse_button.custom_minimum_size = Vector2(28.0, 26.0)
	_collapse_button.tooltip_text = "Ocultar / mostrar panel"
	_apply_button_style(_collapse_button, _style_btn_normal)
	_collapse_button.pressed.connect(_on_collapse_pressed)
	header_hbox.add_child(_collapse_button)

	# Cuerpo colapsable
	_body_container = VBoxContainer.new()
	_body_container.add_theme_constant_override("separation", 6)
	root_vbox.add_child(_body_container)

	_free_view_button = Button.new()
	_free_view_button.text = "Cámara Libre (Orbital)"
	_free_view_button.alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_LEFT
	_apply_button_style(_free_view_button, _style_btn_active)
	_free_view_button.pressed.connect(_activate_free_view)
	_body_container.add_child(_free_view_button)

	var toggles_hbox: HBoxContainer = HBoxContainer.new()
	toggles_hbox.add_theme_constant_override("separation", 6)
	_body_container.add_child(toggles_hbox)

	_xray_button = Button.new()
	_xray_button.text = "Rayos X"
	_xray_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_button_style(_xray_button, _style_btn_normal)
	_xray_button.pressed.connect(_on_xray_pressed)
	toggles_hbox.add_child(_xray_button)

	_cables_button = Button.new()
	_cables_button.text = "Cables"
	_cables_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_button_style(_cables_button, _style_btn_normal)
	_cables_button.pressed.connect(_on_cables_pressed)
	toggles_hbox.add_child(_cables_button)

	var toggles_hbox2: HBoxContainer = HBoxContainer.new()
	toggles_hbox2.add_theme_constant_override("separation", 6)
	_body_container.add_child(toggles_hbox2)

	_coverage_button = Button.new()
	_coverage_button.text = "Cobertura: OFF"
	_coverage_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_coverage_button.tooltip_text = "Mostrar conos de visión FOV para detectar puntos ciegos"
	_apply_button_style(_coverage_button, _style_btn_normal)
	_coverage_button.pressed.connect(_on_coverage_pressed)
	toggles_hbox2.add_child(_coverage_button)

	_metrics_button = Button.new()
	_metrics_button.text = "Red / Métricas"
	_metrics_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_metrics_button.tooltip_text = "Resumen de cableado UTP Cat6A, norma TIA/EIA-568 y puertos por rack"
	_apply_button_style(_metrics_button, _style_btn_normal)
	_metrics_button.pressed.connect(_on_metrics_pressed)
	toggles_hbox2.add_child(_metrics_button)

	_auto_pov_button = Button.new()
	_auto_pov_button.text = "POV al hacer clic: ON"
	_auto_pov_button.tooltip_text = "Al hacer clic en una cámara 3D, abrir su vista POV y número directamente"
	_apply_button_style(_auto_pov_button, _style_btn_toggle_on)
	_auto_pov_button.pressed.connect(_on_auto_pov_pressed)
	_body_container.add_child(_auto_pov_button)

	var sep: HSeparator = HSeparator.new()
	_body_container.add_child(sep)

	var list_label: Label = Label.new()
	list_label.text = "Cámaras (POV en vivo):"
	list_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	list_label.add_theme_font_size_override("font_size", 12)
	_body_container.add_child(list_label)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(258.0, 410.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body_container.add_child(scroll)

	_camera_list = VBoxContainer.new()
	_camera_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_camera_list.add_theme_constant_override("separation", 5)
	scroll.add_child(_camera_list)

	# Barra inferior cuando hay una cámara POV activa
	_pov_bar = PanelContainer.new()
	_pov_bar.name = "BarraPOV"
	_pov_bar.visible = false
	_pov_bar.anchor_left = 0.5
	_pov_bar.anchor_right = 0.5
	_pov_bar.anchor_top = 1.0
	_pov_bar.anchor_bottom = 1.0
	_pov_bar.offset_left = -410.0
	_pov_bar.offset_right = 410.0
	_pov_bar.offset_top = -62.0
	_pov_bar.offset_bottom = -14.0
	_pov_bar.add_theme_stylebox_override("panel", _make_box_style(COLOR_BG_PANEL, COLOR_BORDER, 10))
	add_child(_pov_bar)

	var bar_hbox: HBoxContainer = HBoxContainer.new()
	bar_hbox.add_theme_constant_override("separation", 10)
	bar_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_pov_bar.add_child(bar_hbox)

	_prev_button = Button.new()
	_prev_button.text = "◀"
	_apply_button_style(_prev_button, _style_btn_normal)
	_prev_button.pressed.connect(func() -> void: _cycle_camera(-1))
	bar_hbox.add_child(_prev_button)

	_rec_dot = Label.new()
	_rec_dot.text = "● REC"
	_rec_dot.add_theme_color_override("font_color", Color(1.0, 0.24, 0.24, 1.0))
	_rec_dot.add_theme_font_size_override("font_size", 13)
	bar_hbox.add_child(_rec_dot)

	_pov_info_label = Label.new()
	_pov_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pov_info_label.horizontal_alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_CENTER
	_pov_info_label.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	_pov_info_label.add_theme_font_size_override("font_size", 13)
	bar_hbox.add_child(_pov_info_label)

	_next_button = Button.new()
	_next_button.text = "▶"
	_apply_button_style(_next_button, _style_btn_normal)
	_next_button.pressed.connect(func() -> void: _cycle_camera(1))
	bar_hbox.add_child(_next_button)

	_exit_button = Button.new()
	_exit_button.text = "Salir (ESC)"
	_apply_button_style(_exit_button, _style_btn_normal)
	_exit_button.pressed.connect(_on_bar_action_pressed)
	bar_hbox.add_child(_exit_button)

	# Panel flotante derecho: Métricas de red y cableado estructurado (TIA/EIA-568)
	_metrics_panel = PanelContainer.new()
	_metrics_panel.name = "PanelMetricasRed"
	_metrics_panel.visible = false
	_metrics_panel.anchor_left = 1.0
	_metrics_panel.anchor_right = 1.0
	_metrics_panel.offset_left = -355.0
	_metrics_panel.offset_right = -14.0
	_metrics_panel.offset_top = 14.0
	_metrics_panel.offset_bottom = 445.0
	_metrics_panel.add_theme_stylebox_override("panel", _make_box_style(COLOR_BG_PANEL, COLOR_BORDER, 10))
	add_child(_metrics_panel)

	var m_vbox: VBoxContainer = VBoxContainer.new()
	m_vbox.add_theme_constant_override("separation", 8)
	_metrics_panel.add_child(m_vbox)

	var m_header: HBoxContainer = HBoxContainer.new()
	m_vbox.add_child(m_header)

	var m_title: Label = Label.new()
	m_title.text = "RED Y CABLEADO · TIA/EIA-568"
	m_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_title.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	m_title.add_theme_font_size_override("font_size", 13)
	m_header.add_child(m_title)

	var m_close: Button = Button.new()
	m_close.text = "×"
	m_close.custom_minimum_size = Vector2(28.0, 26.0)
	_apply_button_style(m_close, _style_btn_normal)
	m_close.pressed.connect(_on_metrics_pressed)
	m_header.add_child(m_close)

	_metrics_text_label = RichTextLabel.new()
	_metrics_text_label.bbcode_enabled = true
	_metrics_text_label.fit_content = false
	_metrics_text_label.scroll_active = true
	_metrics_text_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_metrics_text_label.add_theme_color_override("default_color", COLOR_TEXT_MAIN)
	_metrics_text_label.add_theme_font_size_override("normal_font_size", 12)
	m_vbox.add_child(_metrics_text_label)

	var export_btn: Button = Button.new()
	export_btn.text = "Exportar Reporte CSV"
	_apply_button_style(export_btn, _style_btn_active)
	export_btn.pressed.connect(_export_csv_report)
	m_vbox.add_child(export_btn)

	_export_status_label = Label.new()
	_export_status_label.text = ""
	_export_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_export_status_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	_export_status_label.add_theme_font_size_override("font_size", 11)
	m_vbox.add_child(_export_status_label)


func _apply_button_style(p_btn: Button, p_style: StyleBoxFlat) -> void:
	p_btn.add_theme_stylebox_override("normal", p_style)
	p_btn.add_theme_stylebox_override("hover", _style_btn_hover)
	p_btn.add_theme_stylebox_override("pressed", _style_btn_active)
	p_btn.add_theme_stylebox_override("focus", p_style)
	p_btn.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	p_btn.add_theme_font_size_override("font_size", 12)


func _discover_cameras() -> void:
	var root_parent: Node = get_parent()
	if root_parent == null:
		return

	_cameras.clear()
	_camera_buttons.clear()

	for child: Node in root_parent.get_children():
		if child is FreeOrbitCamera:
			_free_camera = child as FreeOrbitCamera
		elif child is SecurityCamera:
			_cameras.append(child as SecurityCamera)

	_cameras.sort_custom(func(a: SecurityCamera, b: SecurityCamera) -> bool:
		return a.camera_id < b.camera_id
	)

	for cam: SecurityCamera in _cameras:
		var btn: Button = Button.new()
		var short_name: String = cam.nombre_camara.replace("Cámara ", "")
		btn.text = "%s · %s" % [cam.camera_id, short_name]
		btn.alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_LEFT
		btn.clip_text = true
		btn.tooltip_text = "%s (%s - %s, %.1f m)" % [cam.nombre_camara, cam.bloque_unefa, cam.tipo_cable, cam.cable_length_meters]
		_apply_button_style(btn, _style_btn_normal)
		btn.pressed.connect(func() -> void: _activate_camera_pov(cam))
		_camera_list.add_child(btn)
		_camera_buttons[cam] = btn


func _connect_simulation_state() -> void:
	var sim_state: Node = get_node_or_null("/root/SimulationState")
	if sim_state == null:
		return
	sim_state.connect("xray_mode_toggled", Callable(self, "_on_xray_mode_toggled"))
	sim_state.connect("all_cables_toggled", Callable(self, "_on_all_cables_toggled"))
	if sim_state.has_signal("coverage_toggled"):
		sim_state.connect("coverage_toggled", Callable(self, "_on_coverage_toggled"))
	sim_state.connect("camera_selected", Callable(self, "_on_3d_camera_selected"))
	sim_state.connect("camera_deselected", Callable(self, "_on_3d_camera_deselected"))


func _on_3d_camera_selected(p_camera: Node) -> void:
	if not (p_camera is SecurityCamera):
		return
	var cam: SecurityCamera = p_camera as SecurityCamera
	_selected_camera = cam
	if _auto_pov_on_click:
		if _active_camera != null and _active_camera != cam:
			_active_camera.set_pov_active(false)
		_active_camera = cam
		_is_pov_mode = true
		_blink_timer = 0.0
		cam.set_pov_active(true)
	elif _active_camera != cam:
		_is_pov_mode = false
		_active_camera = null
	_update_pov_bar(cam)
	_refresh_button_states()


func _on_3d_camera_deselected(_p_camera: Node) -> void:
	if _is_pov_mode:
		return
	_selected_camera = null
	_active_camera = null
	_pov_bar.visible = false
	_refresh_button_states()


func _on_bar_action_pressed() -> void:
	if _is_pov_mode:
		_activate_free_view()
	elif _selected_camera != null:
		_activate_camera_pov(_selected_camera)


func _update_pov_bar(p_cam: SecurityCamera) -> void:
	_pov_bar.visible = true
	if _is_pov_mode:
		_rec_dot.text = "● REC"
		_rec_dot.add_theme_color_override("font_color", Color(1.0, 0.24, 0.24, 1.0))
		_exit_button.text = "Salir (ESC)"
	else:
		_rec_dot.text = "● SEL"
		_rec_dot.modulate.a = 1.0
		_rec_dot.add_theme_color_override("font_color", Color(1.0, 0.85, 0.15, 1.0))
		_exit_button.text = "Ver POV"
	var cam_num: String = p_cam.camera_id.replace("CAM-", "")
	_pov_info_label.text = "Cámara #%s (%s) · %s | %s | %s (%.1f m)" % [
		cam_num,
		p_cam.camera_id,
		p_cam.nombre_camara,
		p_cam.target_rack,
		p_cam.tipo_cable,
		p_cam.cable_length_meters
	]


func _activate_camera_pov(p_cam: SecurityCamera) -> void:
	if p_cam == null:
		return

	if _active_camera != null and _active_camera != p_cam:
		_active_camera.set_pov_active(false)

	_selected_camera = p_cam
	_active_camera = p_cam
	_is_pov_mode = true
	_blink_timer = 0.0

	var sim_state: Node = get_node_or_null("/root/SimulationState")
	if sim_state != null:
		sim_state.call("select_camera", p_cam)

	p_cam.set_pov_active(true)
	_update_pov_bar(p_cam)
	_refresh_button_states()


func _activate_free_view() -> void:
	if _active_camera != null:
		_active_camera.set_pov_active(false)
		_active_camera = null
	_selected_camera = null
	_is_pov_mode = false

	var sim_state: Node = get_node_or_null("/root/SimulationState")
	if sim_state != null:
		sim_state.call("deselect_camera")

	if _free_camera != null:
		_free_camera.activate_free_view()

	_pov_bar.visible = false
	_refresh_button_states()


func _cycle_camera(p_step: int) -> void:
	if _cameras.is_empty():
		return
	var current_cam: SecurityCamera = _active_camera if _active_camera != null else _selected_camera
	var idx: int = _cameras.find(current_cam)
	if idx == -1:
		_activate_camera_pov(_cameras[0])
		return
	var next_idx: int = (idx + p_step + _cameras.size()) % _cameras.size()
	_activate_camera_pov(_cameras[next_idx])


func _on_collapse_pressed() -> void:
	_is_panel_collapsed = not _is_panel_collapsed
	_body_container.visible = not _is_panel_collapsed
	_collapse_button.text = "+" if _is_panel_collapsed else "−"


func _on_xray_pressed() -> void:
	var sim_state: Node = get_node_or_null("/root/SimulationState")
	if sim_state != null:
		sim_state.call("toggle_view_mode")


func _on_cables_pressed() -> void:
	var sim_state: Node = get_node_or_null("/root/SimulationState")
	if sim_state != null:
		var visible_now: bool = bool(sim_state.call("is_all_cables_visible"))
		sim_state.call("toggle_all_cables", not visible_now)


func _on_auto_pov_pressed() -> void:
	_auto_pov_on_click = not _auto_pov_on_click
	_refresh_button_states()


func _on_coverage_pressed() -> void:
	var sim_state: Node = get_node_or_null("/root/SimulationState")
	if sim_state != null and sim_state.has_method("is_coverage_visible"):
		var visible_now: bool = bool(sim_state.call("is_coverage_visible"))
		sim_state.call("toggle_coverage", not visible_now)


func _on_coverage_toggled(_p_enabled: bool) -> void:
	_refresh_button_states()


func _on_metrics_pressed() -> void:
	if _metrics_panel == null:
		return
	_metrics_panel.visible = not _metrics_panel.visible
	if _metrics_panel.visible:
		_refresh_metrics_summary()
	_refresh_button_states()


func _compute_network_metrics() -> Dictionary:
	var total_ext: int = 0
	var total_int: int = 0
	var net_meters: float = 0.0
	var longest_m: float = 0.0
	var longest_id: String = ""
	var alerts_90: int = 0
	var alerts_100: int = 0
	var per_rack: Dictionary = {}

	for cam: SecurityCamera in _cameras:
		if cam.is_interior:
			total_int += 1
		else:
			total_ext += 1
		var len_m: float = cam.cable_length_meters
		net_meters += len_m
		if len_m > longest_m:
			longest_m = len_m
			longest_id = cam.camera_id
		if len_m > TIA_CHANNEL_LIMIT_M:
			alerts_100 += 1
		elif len_m > TIA_PERMANENT_LIMIT_M:
			alerts_90 += 1

		var rname: String = cam.target_rack
		if not per_rack.has(rname):
			per_rack[rname] = {"count": 0, "meters": 0.0}
		per_rack[rname]["count"] = int(per_rack[rname]["count"]) + 1
		per_rack[rname]["meters"] = float(per_rack[rname]["meters"]) + len_m

	return {
		"total": _cameras.size(),
		"ext": total_ext,
		"int": total_int,
		"net_m": net_meters,
		"slack_m": net_meters * (SLACK_FACTOR - 1.0),
		"gross_m": net_meters * SLACK_FACTOR,
		"longest_m": longest_m,
		"longest_id": longest_id,
		"alerts_90": alerts_90,
		"alerts_100": alerts_100,
		"per_rack": per_rack,
		"poe_watts": float(_cameras.size()) * POE_WATTS_PER_CAMERA
	}


func _refresh_metrics_summary() -> void:
	if _metrics_text_label == null:
		return
	var m: Dictionary = _compute_network_metrics()
	var total_ports: int = PORTS_PER_RACK * 3
	var status_str: String = "[color=#4ade80]OK (≤ 90 m)[/color]"
	if int(m["alerts_100"]) > 0:
		status_str = "[color=#f87171]EXCEDE 100 m (%d enlaces)[/color]" % int(m["alerts_100"])
	elif int(m["alerts_90"]) > 0:
		status_str = "[color=#fbbf24]ALERTA 90–100 m (%d enlaces)[/color]" % int(m["alerts_90"])

	var txt: String = ""
	txt += "[b]Cámaras instaladas:[/b] %d (%d ext. / %d int.)\n" % [int(m["total"]), int(m["ext"]), int(m["int"])]
	txt += "[b]Cableado:[/b] UTP Cat6A\n"
	txt += "[b]Longitud neta:[/b] %.1f m\n" % float(m["net_m"])
	txt += "[b]Holgura (+10%%):[/b] %.1f m\n" % float(m["slack_m"])
	txt += "[b]Total estimado:[/b] [color=#60a5fa]%.1f m[/color]\n" % float(m["gross_m"])
	txt += "[b]Enlace más largo:[/b] %s (%.1f m)\n" % [String(m["longest_id"]), float(m["longest_m"])]
	txt += "[b]Norma TIA/EIA-568:[/b] %s\n" % status_str
	txt += "[b]Puertos PoE totales:[/b] %d / %d usados\n" % [int(m["total"]), total_ports]
	txt += "[b]Presupuesto PoE est.:[/b] %.0f W (12 W/cám)\n\n" % float(m["poe_watts"])
	txt += "[b]Distribución por Rack:[/b]\n"

	var rack_names: Array = (m["per_rack"] as Dictionary).keys()
	rack_names.sort()
	for rname_var: Variant in rack_names:
		var rname: String = String(rname_var)
		var rd: Dictionary = m["per_rack"][rname] as Dictionary
		var used: int = int(rd["count"])
		var rm: float = float(rd["meters"])
		txt += "• [color=#e2e8f0]%s[/color]: %d/%d puertos · %.1f m (+10%%: %.1f m)\n" % [rname, used, PORTS_PER_RACK, rm, rm * SLACK_FACTOR]

	_metrics_text_label.text = txt


func _export_csv_report() -> String:
	var path: String = "user://reporte_cctv_unefa.csv"
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		if _export_status_label != null:
			_export_status_label.text = "Error al guardar reporte CSV."
		return ""

	file.store_line("ID,Nombre,Sector,Tipo,Rack,Cable,Longitud_Neta_m,Con_Holgura_10pct_m,Norma_TIA_568,Conexion")
	for cam: SecurityCamera in _cameras:
		var len_m: float = cam.cable_length_meters
		var tia_ok: String = "OK" if len_m <= TIA_PERMANENT_LIMIT_M else ("ALERTA_90_100" if len_m <= TIA_CHANNEL_LIMIT_M else "EXCEDE_100")
		var tipo_cam: String = "Interior" if cam.is_interior else "Exterior"
		var conn: String = "En linea" if cam.estado_conexion else "Sin senal"
		file.store_line("%s,\"%s\",\"%s\",%s,\"%s\",%s,%.1f,%.1f,%s,%s" % [
			cam.camera_id,
			cam.nombre_camara,
			cam.bloque_unefa,
			tipo_cam,
			cam.target_rack,
			cam.tipo_cable,
			len_m,
			len_m * SLACK_FACTOR,
			tia_ok,
			conn
		])
	file.close()

	var abs_path: String = ProjectSettings.globalize_path(path)
	if _export_status_label != null:
		_export_status_label.text = "Guardado en: %s" % abs_path
	return abs_path


func _on_xray_mode_toggled(_p_enabled: bool) -> void:
	_refresh_button_states()


func _on_all_cables_toggled(_p_enabled: bool) -> void:
	_refresh_button_states()


func _refresh_button_states() -> void:
	if _free_view_button != null:
		_apply_button_style(_free_view_button, _style_btn_active if not _is_pov_mode and _selected_camera == null else _style_btn_normal)

	for cam: SecurityCamera in _cameras:
		var btn: Button = _camera_buttons.get(cam, null) as Button
		if btn != null:
			var is_highlighted: bool = (cam == _active_camera) or (cam == _selected_camera)
			_apply_button_style(btn, _style_btn_active if is_highlighted else _style_btn_normal)

	var sim_state: Node = get_node_or_null("/root/SimulationState")
	var is_xray: bool = sim_state != null and bool(sim_state.call("is_xray_mode"))
	var show_cables: bool = sim_state != null and bool(sim_state.call("is_all_cables_visible"))
	var show_cov: bool = sim_state != null and sim_state.has_method("is_coverage_visible") and bool(sim_state.call("is_coverage_visible"))

	if _xray_button != null:
		_xray_button.text = "Rayos X: ON" if is_xray else "Rayos X: OFF"
		_apply_button_style(_xray_button, _style_btn_toggle_on if is_xray else _style_btn_normal)

	if _cables_button != null:
		_cables_button.text = "Cables: ON" if show_cables else "Cables: OFF"
		_apply_button_style(_cables_button, _style_btn_toggle_on if show_cables else _style_btn_normal)

	if _coverage_button != null:
		_coverage_button.text = "Cobertura: ON" if show_cov else "Cobertura: OFF"
		_apply_button_style(_coverage_button, _style_btn_toggle_on if show_cov else _style_btn_normal)

	if _metrics_button != null:
		var metrics_open: bool = _metrics_panel != null and _metrics_panel.visible
		_apply_button_style(_metrics_button, _style_btn_toggle_on if metrics_open else _style_btn_normal)

	if _auto_pov_button != null:
		_auto_pov_button.text = "POV al hacer clic: ON" if _auto_pov_on_click else "POV al hacer clic: OFF"
		_apply_button_style(_auto_pov_button, _style_btn_toggle_on if _auto_pov_on_click else _style_btn_normal)
