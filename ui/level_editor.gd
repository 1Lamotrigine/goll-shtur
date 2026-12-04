extends Node3D
## Developer 3D Level Editor for Gooner's Polygon.
## Saves/loads JSON maps compatible with CustomCourse (res://levels/maps & user://maps).

const CustomCourse := preload("res://levels/custom_course.gd")

const ACCENT := Color(0.43, 0.91, 0.81)
const BG_PANEL := Color(0.06, 0.085, 0.115, 0.94)
const BG_CARD := Color(0.095, 0.13, 0.17, 0.96)
const BORDER_SUBTLE := Color(0.22, 0.30, 0.38, 0.9)

const PALETTE := [
	{"id": "block", "label": "Блок", "key": "1", "color": Color("#4f8d63")},
	{"id": "ramp", "label": "Рампа", "key": "2", "color": Color("#5d9379")},
	{"id": "cylinder", "label": "Цилиндр", "key": "3", "color": Color("#4d7ea8")},
	{"id": "vent", "label": "Ветродуй", "key": "4", "color": Color("#6ae6ff")},
	{"id": "mine", "label": "Мина", "key": "5", "color": Color("#c4335e")},
	{"id": "bounce", "label": "Батут", "key": "6", "color": Color("#36e0b8")},
	{"id": "ring", "label": "Кольцо", "key": "7", "color": Color("#4ae8d8")},
	{"id": "checkpoint", "label": "Чекпоинт", "key": "8", "color": Color("#53b5e8")},
	{"id": "sign", "label": "Табличка", "key": "9", "color": Color("#915d36")},
	{"id": "finish", "label": "Финиш", "key": "0", "color": Color("#ffd859")},
]

const SWATCHES := [
	"#489668", "#43947c", "#4f6573", "#586778", "#4c7f99",
	"#c9b38c", "#d6a469", "#b88a58", "#80529f", "#36e0b8", "#ffd859", "#d45555",
]

const SNAP_STEPS := [0.5, 1.0, 2.0, 4.0]
const MAX_UNDO := 60

enum ToolMode { MOVE, ROTATE, SCALE, PLACE }

var initial_state := {}

# Level data & history
var map_data := {}
var current_path := ""
var dirty := false
var undo_stack: Array[Dictionary] = []
var redo_stack: Array[Dictionary] = []

# Selection (-2 = none, -1 = spawn, 0..N-1 = objects[index])
var selected := -2
var tool_mode := ToolMode.MOVE
var place_kind := "block"
var snap_enabled := true
var snap_step := 1.0
var angle_snap := 15.0
var show_helpers := true
var show_polygon_ghost := false

# 3D scene nodes
var env_node: WorldEnvironment
var cam: Camera3D
var objects_root: Node3D
var spawn_node: Node3D
var item_nodes: Array[Node3D] = []
var pick_bodies := {} # StaticBody3D instance_id -> index (-1 for spawn, >=0 for object)
var grid_mesh: MeshInstance3D
var overlay_mesh: MeshInstance3D
var gizmo_mesh: MeshInstance3D
var ghost_mesh: MeshInstance3D

# Camera navigation
var cam_yaw := 0.35
var cam_pitch := -0.45
var fly_speed := 18.0
var flying := false
var orbiting := false
var panning := false
var orbit_pivot := Vector3(0, 2, -10)

# Gizmo dragging
var hover_axis := -1 # 0=X, 1=Y, 2=Z, 3=XZ plane
var drag_axis := -1
var drag_start_item := {}
var drag_start_spawn := Vector3.ZERO
var drag_start_hit := Vector3.ZERO
var drag_start_mouse := Vector2.ZERO
var drag_changed := false
var place_preview_pos := Vector3.ZERO
var place_preview_valid := false

# UI references
var ui: CanvasLayer
var name_edit: LineEdit
var dirty_label: Label
var open_menu_btn: MenuButton
var undo_btn: Button
var redo_btn: Button
var mode_buttons := {}
var snap_check: CheckBox
var snap_pick: OptionButton
var helpers_btn: Button
var ghost_btn: Button
var play_mode_pick: OptionButton
var outliner_search: LineEdit
var outliner_list: ItemList
var outliner_indices: Array[int] = []
var palette_buttons := {}
var inspector_scroll: ScrollContainer
var inspector_box: VBoxContainer
var status_left: Label
var status_right: Label
var toast_until := 0
var toast_text := ""
var rebuilding_inspector := false

func _ready() -> void:
	name = "LevelEditor"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	build_world()
	build_ui()
	if not initial_state.is_empty():
		map_data = initial_state.get("data", CustomCourse.default_map_data()).duplicate(true)
		current_path = str(initial_state.get("path", ""))
		dirty = bool(initial_state.get("dirty", false))
		cam.position = CustomCourse.vec3_from(initial_state.get("cam_pos", [16, 14, 18]), Vector3(16, 14, 18))
		cam_yaw = float(initial_state.get("cam_yaw", 0.35))
		cam_pitch = float(initial_state.get("cam_pitch", -0.45))
		apply_cam_rotation()
		rebuild_scene()
		set_toast("Возврат из плейтеста")
	else:
		var maps := CustomCourse.list_maps()
		if not maps.is_empty():
			open_map_file(str(maps[0].path))
		else:
			new_level()

# --- 3D World construction --------------------------------------------------

func build_world() -> void:
	env_node = WorldEnvironment.new()
	add_child(env_node)
	CustomCourse.apply_sky(env_node, "day")

	var sun := DirectionalLight3D.new()
	sun.transform = Transform3D(Basis(Vector3(0.906, 0, 0.422), Vector3(0.366, 0.5, -0.785), Vector3(-0.211, 0.866, 0.453)).orthonormalized(), Vector3.ZERO)
	sun.shadow_enabled = true
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.transform = Transform3D(Basis(Vector3(-0.766, 0, -0.643), Vector3(-0.261, 0.914, 0.312), Vector3(0.587, 0.407, -0.700)).orthonormalized(), Vector3.ZERO)
	fill.light_energy = 0.65
	add_child(fill)

	cam = Camera3D.new()
	cam.current = true
	cam.far = 600.0
	cam.position = Vector3(18, 15, 20)
	add_child(cam)
	apply_cam_rotation()

	objects_root = Node3D.new()
	objects_root.name = "Objects"
	add_child(objects_root)

	grid_mesh = make_line_mesh(false)
	add_child(grid_mesh)
	build_grid()

	overlay_mesh = make_line_mesh(false)
	add_child(overlay_mesh)

	ghost_mesh = make_line_mesh(true)
	add_child(ghost_mesh)

	gizmo_mesh = make_line_mesh(true)
	add_child(gizmo_mesh)

func make_line_mesh(always_on_top: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = always_on_top
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat
	return mi

func build_grid() -> void:
	var im := grid_mesh.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	var half := 80
	for i in range(-half, half + 1, 2):
		var major := i % 8 == 0
		var col_x := Color(0.85, 0.25, 0.25, 0.85) if i == 0 else (Color(0.55, 0.65, 0.72, 0.38) if major else Color(0.45, 0.55, 0.62, 0.16))
		var col_z := Color(0.28, 0.55, 0.95, 0.85) if i == 0 else (Color(0.55, 0.65, 0.72, 0.38) if major else Color(0.45, 0.55, 0.62, 0.16))
		im.surface_set_color(col_z)
		im.surface_add_vertex(Vector3(i, 0.01, -half))
		im.surface_add_vertex(Vector3(i, 0.01, half))
		im.surface_set_color(col_x)
		im.surface_add_vertex(Vector3(-half, 0.01, i))
		im.surface_add_vertex(Vector3(half, 0.01, i))
	im.surface_end()

# --- Studio UI construction -------------------------------------------------

func styled_panel(bg := BG_PANEL, radius := 8, border := BORDER_SUBTLE) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(8)
	return s

func build_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 10
	add_child(ui)

	# --- Top Toolbar ---
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", styled_panel(BG_PANEL, 0))
	top.anchor_right = 1.0
	top.offset_bottom = 46
	ui.add_child(top)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	top.add_child(top_row)

	var brand := Label.new()
	brand.text = "Редактор"
	brand.add_theme_font_size_override("font_size", 16)
	brand.add_theme_color_override("font_color", ACCENT)
	top_row.add_child(brand)

	name_edit = LineEdit.new()
	name_edit.placeholder_text = "Название уровня"
	name_edit.custom_minimum_size.x = 165
	name_edit.text_changed.connect(func(txt: String):
		map_data["name"] = txt
		mark_dirty()
	)
	top_row.add_child(name_edit)

	dirty_label = Label.new()
	dirty_label.text = ""
	dirty_label.add_theme_color_override("font_color", Color("#ffd859"))
	top_row.add_child(dirty_label)

	top_row.add_child(VSeparator.new())
	add_btn(top_row, "Новый", new_level, "Создать новый пустой уровень")
	open_menu_btn = MenuButton.new()
	open_menu_btn.text = "Открыть ▾"
	open_menu_btn.flat = false
	open_menu_btn.focus_mode = Control.FOCUS_NONE
	open_menu_btn.about_to_popup.connect(populate_open_menu)
	top_row.add_child(open_menu_btn)
	add_btn(top_row, "Сохранить", save_level, "Сохранить JSON в levels/maps/ (Ctrl+S)")
	add_btn(top_row, "JSON", copy_json, "Скопировать JSON карты в буфер обмена")

	top_row.add_child(VSeparator.new())
	undo_btn = add_btn(top_row, "↶", undo, "Отменить (Ctrl+Z)")
	redo_btn = add_btn(top_row, "↷", redo, "Повторить (Ctrl+Y)")

	top_row.add_child(VSeparator.new())
	mode_buttons[ToolMode.MOVE] = add_btn(top_row, "Перем (W)", func(): set_tool_mode(ToolMode.MOVE), "Перемещение осями (W)")
	mode_buttons[ToolMode.ROTATE] = add_btn(top_row, "Повор (E)", func(): set_tool_mode(ToolMode.ROTATE), "Поворот осями (E)")
	mode_buttons[ToolMode.SCALE] = add_btn(top_row, "Масшт (R)", func(): set_tool_mode(ToolMode.SCALE), "Масштаб осями (R)")
	mode_buttons[ToolMode.PLACE] = add_btn(top_row, "Кисть (P)", func(): set_tool_mode(ToolMode.PLACE), "Ставить выбранный объект кликом по поверхности (P)")

	top_row.add_child(VSeparator.new())
	snap_check = CheckBox.new()
	snap_check.text = "Шаг"
	snap_check.button_pressed = snap_enabled
	snap_check.focus_mode = Control.FOCUS_NONE
	snap_check.toggled.connect(func(on: bool): snap_enabled = on)
	top_row.add_child(snap_check)

	snap_pick = OptionButton.new()
	snap_pick.focus_mode = Control.FOCUS_NONE
	for s in SNAP_STEPS:
		snap_pick.add_item("%.1fм" % s if s < 1.0 else "%dм" % int(s))
	snap_pick.select(1)
	snap_pick.item_selected.connect(func(idx: int): snap_step = SNAP_STEPS[idx])
	top_row.add_child(snap_pick)

	helpers_btn = add_btn(top_row, "Зоны (H)", toggle_helpers, "Сетка, векторы ветра, радиусы мин (H)")
	ghost_btn = add_btn(top_row, "Полигон (V)", toggle_ghost, "Показать масштаб связанного Полигона Ø4.8м и радиус связки 4.5м (V)")

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(spacer)

	play_mode_pick = OptionButton.new()
	play_mode_pick.focus_mode = Control.FOCUS_NONE
	play_mode_pick.add_item("Пешком + 3 бота")
	play_mode_pick.add_item("Пешком + 1 бот")
	play_mode_pick.add_item("Полигон (соло)")
	top_row.add_child(play_mode_pick)

	var play_btn := add_btn(top_row, "▶ Тест (F5)", launch_playtest, "Запустить уровень на тест (F5). F9 вернёт обратно в редактор.")
	var play_style := styled_panel(Color("#1d7a64"), 6, ACCENT)
	play_btn.add_theme_stylebox_override("normal", play_style)
	play_btn.add_theme_stylebox_override("hover", styled_panel(Color("#25967b"), 6, ACCENT))

	add_btn(top_row, "Меню", exit_to_menu, "Выйти в главное меню")

	# --- Left Sidebar (Palette + Presets + Outliner) ---
	var left := PanelContainer.new()
	left.add_theme_stylebox_override("panel", styled_panel(BG_PANEL, 8))
	left.anchor_bottom = 1.0
	left.offset_left = 8
	left.offset_top = 54
	left.offset_right = 256
	left.offset_bottom = -36
	ui.add_child(left)

	var left_v := VBoxContainer.new()
	left_v.add_theme_constant_override("separation", 6)
	left.add_child(left_v)

	left_v.add_child(make_header("ПАЛИТРА ОБЪЕКТОВ (1–0)"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	left_v.add_child(grid)
	for entry in PALETTE:
		var kind: String = entry.id
		var b := Button.new()
		b.text = "[%s] %s" % [entry.key, entry.label]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = "Клик — создать перед камерой; в режиме «Кисть (P)» — выбрать для штамповки"
		b.pressed.connect(func(): on_palette_clicked(kind))
		b.add_theme_color_override("font_color", Color(0.92, 0.96, 0.98))
		grid.add_child(b)
		palette_buttons[kind] = b

	add_btn(left_v, "◎ Выбрать точку Старта (Spawn)", func(): select_index(-1), "Переместить начальную точку спавна игроков")

	left_v.add_child(HSeparator.new())
	left_v.add_child(make_header("БЫСТРЫЕ ПРЕСЕТЫ"))
	var presets := GridContainer.new()
	presets.columns = 2
	presets.add_theme_constant_override("h_separation", 5)
	presets.add_theme_constant_override("v_separation", 5)
	left_v.add_child(presets)
	add_btn(presets, "Остров 14×14", func(): spawn_preset("island"), "Каменное основание + зелёный верх")
	add_btn(presets, "Узкий мост", func(): spawn_preset("bridge"), "Мост 2.2м для прохода пешком")
	add_btn(presets, "Арка (разрыв X)", func(): spawn_preset("arch"), "Стена с проёмом 2.4м — Полигон не пройдёт, нужно разорваться!")
	add_btn(presets, "Опора + Ветер", func(): spawn_preset("vent_pillar"), "Колонна с восходящим потоком")

	left_v.add_child(HSeparator.new())
	left_v.add_child(make_header("СПИСОК ОБЪЕКТОВ"))
	outliner_search = LineEdit.new()
	outliner_search.placeholder_text = "Фильтр по типу / тексту..."
	outliner_search.text_changed.connect(func(_t): refresh_outliner())
	left_v.add_child(outliner_search)

	outliner_list = ItemList.new()
	outliner_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outliner_list.focus_mode = Control.FOCUS_NONE
	outliner_list.item_selected.connect(func(i: int):
		if i >= 0 and i < outliner_indices.size():
			select_index(outliner_indices[i])
	)
	outliner_list.item_activated.connect(func(i: int):
		if i >= 0 and i < outliner_indices.size():
			select_index(outliner_indices[i])
			focus_selected()
	)
	left_v.add_child(outliner_list)

	# --- Right Sidebar (Inspector) ---
	var right := PanelContainer.new()
	right.add_theme_stylebox_override("panel", styled_panel(BG_PANEL, 8))
	right.anchor_left = 1.0
	right.anchor_right = 1.0
	right.anchor_bottom = 1.0
	right.offset_left = -296
	right.offset_top = 54
	right.offset_right = -8
	right.offset_bottom = -36
	ui.add_child(right)

	inspector_scroll = ScrollContainer.new()
	inspector_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(inspector_scroll)

	inspector_box = VBoxContainer.new()
	inspector_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspector_box.add_theme_constant_override("separation", 6)
	inspector_scroll.add_child(inspector_box)

	# --- Bottom Status Bar ---
	var bottom := PanelContainer.new()
	bottom.add_theme_stylebox_override("panel", styled_panel(BG_PANEL, 0))
	bottom.anchor_top = 1.0
	bottom.anchor_right = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_top = -28
	ui.add_child(bottom)

	var bot_row := HBoxContainer.new()
	bottom.add_child(bot_row)

	status_left = Label.new()
	status_left.text = "ПКМ+WASD/QE полёт · СКМ орбита · ЛКМ выбор · W/E/R гизмо · Ctrl+D дубл · G на пол · F фокус · V полигон · F5 тест"
	status_left.add_theme_font_size_override("font_size", 12)
	status_left.add_theme_color_override("font_color", Color(0.72, 0.80, 0.86))
	status_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_row.add_child(status_left)

	status_right = Label.new()
	status_right.add_theme_font_size_override("font_size", 12)
	status_right.add_theme_color_override("font_color", ACCENT)
	bot_row.add_child(status_right)

	refresh_toolbar()

func make_header(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", ACCENT)
	return l

func add_btn(parent: Control, text: String, cb: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL if parent is GridContainer or parent is VBoxContainer else Control.SIZE_SHRINK_CENTER
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func populate_open_menu() -> void:
	var pop := open_menu_btn.get_popup()
	pop.clear()
	var maps := CustomCourse.list_maps()
	for i in maps.size():
		var m := maps[i]
		var tag := "" if m.builtin else " [user]"
		pop.add_item("%s%s" % [m.name, tag], i)
		pop.set_item_metadata(i, m.path)
	if not pop.id_pressed.is_connected(on_open_selected):
		pop.id_pressed.connect(on_open_selected)

func on_open_selected(id: int) -> void:
	var pop := open_menu_btn.get_popup()
	var idx := pop.get_item_index(id)
	if idx >= 0:
		open_map_file(str(pop.get_item_metadata(idx)))

# --- Level lifecycle & Undo/Redo --------------------------------------------

func new_level() -> void:
	map_data = CustomCourse.default_map_data("Новый уровень")
	current_path = ""
	undo_stack.clear()
	redo_stack.clear()
	selected = -2
	dirty = false
	rebuild_scene()
	jump_to_spawn()
	set_toast("Создан новый уровень")

func open_map_file(path: String) -> void:
	var loaded := CustomCourse.load_map_data(path)
	if loaded.is_empty():
		set_toast("Не удалось открыть: " + path)
		return
	map_data = loaded
	current_path = path
	undo_stack.clear()
	redo_stack.clear()
	selected = -2
	dirty = false
	rebuild_scene()
	jump_to_spawn()
	set_toast("Открыт: " + str(map_data.get("name", path.get_file())))

func save_level() -> String:
	var title := str(map_data.get("name", "Новый уровень")).strip_edges()
	if title.is_empty():
		title = "Новый уровень"
		map_data["name"] = title
	var path := current_path
	if path.is_empty():
		path = CustomCourse.BUILTIN_DIR.path_join(CustomCourse.slugify(title) + ".json")
	var err := CustomCourse.save_map_data(path, map_data)
	if err != OK and path.begins_with("res://"):
		path = CustomCourse.USER_DIR.path_join(path.get_file())
		err = CustomCourse.save_map_data(path, map_data)
	if err == OK:
		current_path = path
		dirty = false
		refresh_toolbar()
		set_toast("Сохранено: " + path)
		return path
	set_toast("Ошибка сохранения (код %d)" % err)
	return ""

func copy_json() -> void:
	DisplayServer.clipboard_set(CustomCourse.serialize_map_data(map_data))
	set_toast("JSON скопирован в буфер")

func push_undo() -> void:
	undo_stack.append(map_data.duplicate(true))
	if undo_stack.size() > MAX_UNDO:
		undo_stack.pop_front()
	redo_stack.clear()
	mark_dirty()

func mark_dirty() -> void:
	dirty = true
	refresh_toolbar()

func undo() -> void:
	if undo_stack.is_empty():
		return
	redo_stack.append(map_data.duplicate(true))
	map_data = undo_stack.pop_back()
	selected = clampi(selected, -2, objects().size() - 1)
	dirty = true
	rebuild_scene()
	set_toast("Отменено")

func redo() -> void:
	if redo_stack.is_empty():
		return
	undo_stack.append(map_data.duplicate(true))
	map_data = redo_stack.pop_back()
	selected = clampi(selected, -2, objects().size() - 1)
	dirty = true
	rebuild_scene()
	set_toast("Повторено")

func objects() -> Array:
	if not map_data.has("objects") or not map_data["objects"] is Array:
		map_data["objects"] = []
	return map_data["objects"]

# --- 3D Scene rebuild & picking colliders -----------------------------------

func rebuild_scene() -> void:
	CustomCourse.apply_sky(env_node, str(map_data.get("sky", "day")))
	if name_edit.text != str(map_data.get("name", "")):
		name_edit.text = str(map_data.get("name", ""))
	for child in objects_root.get_children():
		child.queue_free()
	item_nodes.clear()
	pick_bodies.clear()

	# Spawn marker
	spawn_node = build_spawn_marker(CustomCourse.vec3_from(map_data.get("spawn", [0, 2, 0]), Vector3(0, 2, 0)))
	objects_root.add_child(spawn_node)

	var list := objects()
	for i in list.size():
		var item: Dictionary = list[i]
		var node := build_editor_object(item, i)
		objects_root.add_child(node)
		item_nodes.append(node)

	refresh_toolbar()
	refresh_outliner()
	rebuild_inspector()

func rebuild_single(idx: int) -> void:
	if idx == -1:
		if is_instance_valid(spawn_node):
			spawn_node.position = CustomCourse.vec3_from(map_data.get("spawn", [0, 2, 0]), Vector3(0, 2, 0))
		return
	var list := objects()
	if idx < 0 or idx >= list.size() or idx >= item_nodes.size():
		rebuild_scene()
		return
	var old := item_nodes[idx]
	if is_instance_valid(old):
		for child in old.find_children("*", "StaticBody3D", true, false):
			pick_bodies.erase(child.get_instance_id())
		old.queue_free()
	var fresh := build_editor_object(list[idx], idx)
	objects_root.add_child(fresh)
	item_nodes[idx] = fresh
	refresh_outliner()

func build_spawn_marker(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	var ring := TorusMesh.new()
	ring.inner_radius = 1.85
	ring.outer_radius = 2.08
	ring.material = CustomCourse.make_emissive_mat(Color("#5bff9c"), Color("#2be070"), 0.7)
	var m := CustomCourse.add_mesh(root, ring)
	m.rotation.x = PI * 0.5
	var pill := CapsuleMesh.new()
	pill.radius = 0.35
	pill.height = 1.4
	pill.material = CustomCourse.make_emissive_mat(Color("#5bff9c"), Color("#2be070"), 0.4)
	CustomCourse.add_mesh(root, pill)
	var lbl := Label3D.new()
	lbl.text = "СТАРТ (Spawn)"
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 34
	lbl.pixel_size = 0.007
	lbl.modulate = Color("#7affb4")
	root.add_child(lbl)
	lbl.position.y = 1.7
	attach_pick_box(root, Vector3(3.0, 2.0, 3.0), Vector3.ZERO, -1)
	return root

func build_editor_object(item: Dictionary, idx: int) -> Node3D:
	var kind := str(item.get("type", "block"))
	var pos := CustomCourse.vec3_from(item.get("pos", [0, 0, 0]))
	var rot := CustomCourse.vec3_from(item.get("rot", [0, 0, 0]))
	var node: Node3D
	match kind:
		"block":
			var sz := CustomCourse.vec3_from(item.get("size", [8, 1, 8]), Vector3(8, 1, 8))
			node = Node3D.new()
			node.position = pos
			node.rotation_degrees = rot
			var bm := BoxMesh.new()
			bm.size = sz
			bm.material = CustomCourse.make_mat(CustomCourse.color_from(item.get("color", "#4f8d63")))
			CustomCourse.add_mesh(node, bm)
			attach_pick_box(node, sz, Vector3.ZERO, idx)
		"ramp":
			var sz := CustomCourse.vec3_from(item.get("size", [6, 3, 8]), Vector3(6, 3, 8))
			node = Node3D.new()
			node.position = pos
			node.rotation_degrees = rot
			CustomCourse.add_mesh(node, CustomCourse.make_ramp_mesh(sz, CustomCourse.make_mat(CustomCourse.color_from(item.get("color", "#5d9379")))))
			attach_pick_shape(node, CustomCourse.make_ramp_shape(sz), Vector3.ZERO, idx)
		"cylinder":
			var r := maxf(0.3, float(item.get("radius", 4.5)))
			var h := maxf(0.2, float(item.get("height", 1.5)))
			node = Node3D.new()
			node.position = pos
			node.rotation_degrees = rot
			var cm := CylinderMesh.new()
			cm.top_radius = r
			cm.bottom_radius = r
			cm.height = h
			cm.radial_segments = 24
			cm.material = CustomCourse.make_mat(CustomCourse.color_from(item.get("color", "#4d7ea8")))
			CustomCourse.add_mesh(node, cm)
			var cs := CylinderShape3D.new()
			cs.radius = r
			cs.height = h
			attach_pick_shape(node, cs, Vector3.ZERO, idx)
		"vent":
			var reach := maxf(2.0, float(item.get("reach", 14.0)))
			var r := maxf(0.8, float(item.get("radius", 2.2)))
			node = CustomCourse.build_vent_node(pos, rot, reach, r)
			attach_pick_box(node, Vector3(r * 1.8, 1.2, r * 1.8), Vector3.UP * 0.4, idx)
		"mine":
			var r := maxf(0.5, float(item.get("radius", 1.0)))
			node = CustomCourse.build_mine_preview(pos, r)
			var ss := SphereShape3D.new()
			ss.radius = 1.1
			attach_pick_shape(node, ss, Vector3.ZERO, idx)
		"bounce":
			var r := maxf(0.8, float(item.get("radius", 2.6)))
			node = CustomCourse.build_bounce_node(pos, rot, r, CustomCourse.color_from(item.get("color", "#36e0b8")), true)
			attach_pick_box(node, Vector3(r * 2.0, 0.9, r * 2.0), Vector3.UP * 0.35, idx)
		"ring":
			var r := maxf(1.8, float(item.get("radius", 4.2)))
			node = CustomCourse.build_ring_node(pos, rot, r, CustomCourse.color_from(item.get("color", "#4ae8d8")), true)
			attach_pick_box(node, Vector3(r * 2.1, r * 2.1, 1.1), Vector3.ZERO, idx)
		"checkpoint":
			var r := maxf(1.2, float(item.get("radius", 2.8)))
			node = CustomCourse.build_checkpoint_node(pos, r, str(item.get("text", "Чекпоинт")), true)
			attach_pick_box(node, Vector3(r * 2.0, 2.4, r * 2.0), Vector3.UP * 1.1, idx)
		"sign":
			node = CustomCourse.build_sign_node(pos, rot, str(item.get("text", "Табличка")))
			attach_pick_box(node, Vector3(4.2, 2.6, 0.8), Vector3.UP * 1.5, idx)
		"finish":
			var r := maxf(1.5, float(item.get("radius", 3.6)))
			node = CustomCourse.build_finish_node(pos, r, str(item.get("text", "Финиш!")), true)
			attach_pick_box(node, Vector3(r * 2.0, 4.4, r * 2.0), Vector3.UP * 2.0, idx)
		_:
			node = Node3D.new()
			node.position = pos
			attach_pick_box(node, Vector3(2, 2, 2), Vector3.ZERO, idx)
	return node

func attach_pick_box(parent: Node3D, size: Vector3, offset: Vector3, idx: int) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	attach_pick_shape(parent, shape, offset, idx)

func attach_pick_shape(parent: Node3D, shape: Shape3D, offset: Vector3, idx: int) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = offset
	body.add_child(col)
	pick_bodies[body.get_instance_id()] = idx

# --- Object operations ------------------------------------------------------

func on_palette_clicked(kind: String) -> void:
	place_kind = kind
	refresh_toolbar()
	if tool_mode == ToolMode.PLACE:
		set_toast("Кисть: %s — кликайте по сцене" % label_for_kind(kind))
		return
	var spawn_at := snap_vec(cam.global_position + (-cam.global_basis.z) * 14.0)
	add_item(CustomCourse.default_item(kind, spawn_at))

func add_item(item: Dictionary) -> int:
	push_undo()
	objects().append(item)
	var idx := objects().size() - 1
	rebuild_scene()
	select_index(idx)
	set_toast("Добавлено: " + label_for_kind(str(item.get("type", "block"))))
	return idx

func spawn_preset(preset_id: String) -> void:
	var base := snap_vec(cam.global_position + (-cam.global_basis.z) * 18.0)
	push_undo()
	var created: Array[Dictionary] = []
	match preset_id:
		"island":
			created.append({"type": "block", "pos": CustomCourse.vec3_to(base + Vector3(0, -1.0, 0)), "rot": [0, 0, 0], "size": [14.0, 2.0, 14.0], "color": "#4f6573"})
			created.append({"type": "block", "pos": CustomCourse.vec3_to(base + Vector3(0, -0.08, 0)), "rot": [0, 0, 0], "size": [13.2, 0.16, 13.2], "color": "#489668"})
		"bridge":
			created.append({"type": "block", "pos": CustomCourse.vec3_to(base), "rot": [0, 0, 0], "size": [2.2, 0.8, 12.0], "color": "#c9b38c"})
		"arch":
			created.append({"type": "block", "pos": CustomCourse.vec3_to(base + Vector3(-6.2, 3.5, 0)), "rot": [0, 0, 0], "size": [10.0, 7.0, 2.0], "color": "#586778"})
			created.append({"type": "block", "pos": CustomCourse.vec3_to(base + Vector3(6.2, 3.5, 0)), "rot": [0, 0, 0], "size": [10.0, 7.0, 2.0], "color": "#586778"})
			created.append({"type": "block", "pos": CustomCourse.vec3_to(base + Vector3(0, 5.2, 0)), "rot": [0, 0, 0], "size": [2.6, 3.6, 2.0], "color": "#7b8a9c"})
		"vent_pillar":
			created.append({"type": "cylinder", "pos": CustomCourse.vec3_to(base + Vector3(0, -1.5, 0)), "rot": [0, 0, 0], "radius": 3.0, "height": 3.0, "color": "#506475"})
			created.append({"type": "vent", "pos": CustomCourse.vec3_to(base + Vector3(0, 0.15, 0)), "rot": [0, 0, 0], "reach": 18.0, "strength": 18.0, "radius": 3.0})
	for it in created:
		objects().append(it)
	rebuild_scene()
	if not objects().is_empty():
		select_index(objects().size() - 1)
	set_toast("Добавлен пресет (%d шт.)" % created.size())

func duplicate_selected() -> void:
	if selected < 0 or selected >= objects().size():
		return
	push_undo()
	var copy: Dictionary = objects()[selected].duplicate(true)
	var pos := CustomCourse.vec3_from(copy.get("pos", [0, 0, 0]))
	pos.x += maxf(2.0, snap_step * 2.0)
	copy["pos"] = CustomCourse.vec3_to(pos)
	objects().append(copy)
	rebuild_scene()
	select_index(objects().size() - 1)
	set_toast("Дублировано")

func delete_selected() -> void:
	if selected < 0 or selected >= objects().size():
		return
	push_undo()
	objects().remove_at(selected)
	selected = -2
	rebuild_scene()
	set_toast("Удалено")

func drop_selected_to_surface() -> void:
	if selected < -1 or selected >= objects().size():
		return
	var pos := selected_world_pos()
	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	var node := selected_node()
	if node:
		for b in node.find_children("*", "StaticBody3D", true, false):
			exclude.append(b.get_rid())
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.2, pos + Vector3.DOWN * 120.0)
	q.exclude = exclude
	var hit := space.intersect_ray(q)
	var floor_y := float(hit.position.y) if not hit.is_empty() else 0.0
	var half_h := item_bottom_offset(selected)
	push_undo()
	set_selected_pos(Vector3(pos.x, floor_y + half_h, pos.z))
	rebuild_single(selected)
	rebuild_inspector()
	set_toast("Опущено на поверхность (Y = %.2f)" % (floor_y + half_h))

func item_bottom_offset(idx: int) -> float:
	if idx == -1:
		return 1.2
	var item: Dictionary = objects()[idx]
	match str(item.get("type", "block")):
		"block", "ramp":
			return CustomCourse.vec3_from(item.get("size", [8, 1, 8])).y * 0.5
		"cylinder":
			return float(item.get("height", 1.5)) * 0.5
		"mine":
			return float(item.get("radius", 1.0))
		"ring":
			return float(item.get("radius", 4.2))
		_:
			return 0.0

func select_index(idx: int) -> void:
	selected = idx
	if idx >= 0:
		var out_i := outliner_indices.find(idx)
		if out_i >= 0:
			outliner_list.select(out_i)
			outliner_list.ensure_current_is_visible()
	else:
		outliner_list.deselect_all()
	rebuild_inspector()

func selected_node() -> Node3D:
	if selected == -1:
		return spawn_node
	if selected >= 0 and selected < item_nodes.size():
		return item_nodes[selected]
	return null

func selected_world_pos() -> Vector3:
	if selected == -1:
		return CustomCourse.vec3_from(map_data.get("spawn", [0, 2, 0]), Vector3(0, 2, 0))
	if selected >= 0 and selected < objects().size():
		return CustomCourse.vec3_from(objects()[selected].get("pos", [0, 0, 0]))
	return Vector3.ZERO

func set_selected_pos(pos: Vector3) -> void:
	if selected == -1:
		map_data["spawn"] = CustomCourse.vec3_to(pos)
		if is_instance_valid(spawn_node):
			spawn_node.position = pos
	elif selected >= 0 and selected < objects().size():
		objects()[selected]["pos"] = CustomCourse.vec3_to(pos)
		if selected < item_nodes.size() and is_instance_valid(item_nodes[selected]):
			item_nodes[selected].position = pos

func focus_selected() -> void:
	var target := selected_world_pos() if selected >= -1 else CustomCourse.vec3_from(map_data.get("spawn", [0, 2, 0]))
	orbit_pivot = target
	var dist := 16.0
	if selected >= 0 and selected < objects().size():
		var bb := item_half_extents(objects()[selected])
		dist = clampf(bb.length() * 2.4 + 6.0, 9.0, 42.0)
	cam.position = target + cam.global_basis.z * dist

func jump_to_spawn() -> void:
	var sp := CustomCourse.vec3_from(map_data.get("spawn", [0, 2, 0]), Vector3(0, 2, 0))
	orbit_pivot = sp
	cam_yaw = 0.35
	cam_pitch = -0.42
	apply_cam_rotation()
	cam.position = sp + cam.global_basis.z * 22.0 + Vector3.UP * 3.0

func set_tool_mode(mode: ToolMode) -> void:
	tool_mode = mode
	refresh_toolbar()

func toggle_helpers() -> void:
	show_helpers = not show_helpers
	grid_mesh.visible = show_helpers
	refresh_toolbar()

func toggle_ghost() -> void:
	show_polygon_ghost = not show_polygon_ghost
	refresh_toolbar()
	set_toast("Масштаб Полигона: " + ("ВКЛ (Ø4.8м + связка 4.5м)" if show_polygon_ghost else "ВЫКЛ"))

func snap_val(v: float) -> float:
	if not snap_enabled or Input.is_key_pressed(KEY_ALT):
		return snappedf(v, 0.05)
	return snappedf(v, snap_step)

func snap_vec(v: Vector3) -> Vector3:
	return Vector3(snap_val(v.x), snap_val(v.y), snap_val(v.z))

# --- Toolbar, Outliner & Inspector UI updates -------------------------------

func refresh_toolbar() -> void:
	dirty_label.text = "•" if dirty else ""
	undo_btn.disabled = undo_stack.is_empty()
	undo_btn.text = "↶ %d" % undo_stack.size() if not undo_stack.is_empty() else "↶"
	redo_btn.disabled = redo_stack.is_empty()
	redo_btn.text = "↷ %d" % redo_stack.size() if not redo_stack.is_empty() else "↷"
	for mode in mode_buttons:
		var btn: Button = mode_buttons[mode]
		var active: bool = (mode == tool_mode)
		btn.add_theme_color_override("font_color", ACCENT if active else Color(0.86, 0.9, 0.94))
	helpers_btn.add_theme_color_override("font_color", ACCENT if show_helpers else Color(0.6, 0.65, 0.7))
	ghost_btn.add_theme_color_override("font_color", Color("#ffd859") if show_polygon_ghost else Color(0.75, 0.8, 0.85))
	for kind in palette_buttons:
		var pb: Button = palette_buttons[kind]
		var picked: bool = (kind == place_kind and tool_mode == ToolMode.PLACE)
		pb.add_theme_color_override("font_color", Color("#ffd859") if picked else Color(0.92, 0.96, 0.98))

func refresh_outliner() -> void:
	outliner_list.clear()
	outliner_indices.clear()
	var query := outliner_search.text.strip_edges().to_lower()
	var list := objects()
	for i in list.size():
		var item: Dictionary = list[i]
		var kind := str(item.get("type", "block"))
		var label := label_for_kind(kind)
		var pos := CustomCourse.vec3_from(item.get("pos", [0, 0, 0]))
		var extra := ""
		if item.has("text"):
			extra = " «%s»" % str(item.text).get_slice("\n", 0).left(14)
		var line := "#%d %s%s (%.0f,%.0f,%.0f)" % [i + 1, label, extra, pos.x, pos.y, pos.z]
		if not query.is_empty() and not line.to_lower().contains(query) and not kind.contains(query):
			continue
		outliner_list.add_item(line)
		outliner_indices.append(i)
		if i == selected:
			outliner_list.select(outliner_indices.size() - 1)

func rebuild_inspector() -> void:
	rebuilding_inspector = true
	for c in inspector_box.get_children():
		c.queue_free()

	if selected == -2:
		build_map_inspector()
	elif selected == -1:
		build_spawn_inspector()
	elif selected >= 0 and selected < objects().size():
		build_item_inspector(selected)
	rebuilding_inspector = false

func build_map_inspector() -> void:
	inspector_box.add_child(make_header("НАСТРОЙКИ КАРТЫ"))
	var sky_row := HBoxContainer.new()
	inspector_box.add_child(sky_row)
	var sl := Label.new()
	sl.text = "Небо"
	sl.custom_minimum_size.x = 76
	sky_row.add_child(sl)
	var sky_pick := OptionButton.new()
	sky_pick.focus_mode = Control.FOCUS_NONE
	sky_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var keys := CustomCourse.SKY_PRESETS.keys()
	var cur_sky := str(map_data.get("sky", "day"))
	for i in keys.size():
		var k: String = keys[i]
		sky_pick.add_item(str(CustomCourse.SKY_PRESETS[k].label))
		if k == cur_sky:
			sky_pick.select(i)
	sky_pick.item_selected.connect(func(idx: int):
		push_undo()
		map_data["sky"] = keys[idx]
		CustomCourse.apply_sky(env_node, keys[idx])
	)
	sky_row.add_child(sky_pick)

	add_spin_row(inspector_box, "Уровень сброса Y", float(map_data.get("kill_y", -18.0)), -200.0, 200.0, 1.0, func(v: float):
		if rebuilding_inspector: return
		push_undo()
		map_data["kill_y"] = v
	)

	var list := objects()
	var counts := {}
	for it in list:
		var k := str(it.get("type", "block"))
		counts[k] = counts.get(k, 0) + 1
	inspector_box.add_child(HSeparator.new())
	inspector_box.add_child(make_header("СТАТИСТИКА"))
	var stats := Label.new()
	stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats.add_theme_font_size_override("font_size", 13)
	stats.text = "Всего объектов: %d\nБлоки: %d · Рампы: %d · Цилиндры: %d\nВетродуи: %d · Батуты: %d · Кольца: %d\nМины: %d · Чекпоинты: %d · Финиши: %d\nФайл: %s" % [
		list.size(), counts.get("block", 0), counts.get("ramp", 0), counts.get("cylinder", 0),
		counts.get("vent", 0), counts.get("bounce", 0), counts.get("ring", 0),
		counts.get("mine", 0), counts.get("checkpoint", 0), counts.get("finish", 0),
		current_path if not current_path.is_empty() else "(не сохранён)",
	]
	inspector_box.add_child(stats)

	inspector_box.add_child(HSeparator.new())
	inspector_box.add_child(make_header("ПОДСКАЗКИ"))
	var tip := Label.new()
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_font_size_override("font_size", 12)
	tip.add_theme_color_override("font_color", Color(0.7, 0.78, 0.84))
	tip.text = "• Кликните по объекту в 3D или в списке слева, чтобы редактировать.\n• Нажмите V, чтобы видеть масштаб Полигона (Ø 4.8 м) и дистанцию связки (4.5 м).\n• Удерживайте Alt при перетаскивании осей для плавного шага без сетки.\n• F5 запускает мгновенный тест с ботами; F9 возвращает сюда."
	inspector_box.add_child(tip)

func build_spawn_inspector() -> void:
	inspector_box.add_child(make_header("ТОЧКА СТАРТА (SPAWN)"))
	var sp := CustomCourse.vec3_from(map_data.get("spawn", [0, 2, 0]), Vector3(0, 2, 0))
	add_vec3_editor(inspector_box, "Позиция", sp, -500.0, 500.0, 0.5, func(v: Vector3):
		if rebuilding_inspector: return
		push_undo()
		set_selected_pos(v)
	)
	var row := HBoxContainer.new()
	inspector_box.add_child(row)
	add_btn(row, "Фокус (F)", focus_selected)
	add_btn(row, "На пол (G)", drop_selected_to_surface)
	add_btn(inspector_box, "Снять выделение", func(): select_index(-2))

func build_item_inspector(idx: int) -> void:
	var item: Dictionary = objects()[idx]
	var kind := str(item.get("type", "block"))
	inspector_box.add_child(make_header("#%d · %s" % [idx + 1, label_for_kind(kind).to_upper()]))

	var act1 := HBoxContainer.new()
	act1.add_theme_constant_override("separation", 4)
	inspector_box.add_child(act1)
	add_btn(act1, "Дубл", duplicate_selected, "Ctrl+D")
	add_btn(act1, "Фокус", focus_selected, "F")
	add_btn(act1, "На пол", drop_selected_to_surface, "G")
	var del_btn := add_btn(act1, "Удал", delete_selected, "Del")
	del_btn.add_theme_color_override("font_color", Color("#ff7b7b"))

	# Position
	var pos := CustomCourse.vec3_from(item.get("pos", [0, 0, 0]))
	add_vec3_editor(inspector_box, "Позиция", pos, -500.0, 500.0, 0.5, func(v: Vector3):
		if rebuilding_inspector: return
		push_undo()
		objects()[idx]["pos"] = CustomCourse.vec3_to(v)
		rebuild_single(idx)
	)

	# Rotation (for types that support rotation)
	if kind in ["block", "ramp", "cylinder", "vent", "bounce", "ring", "sign"]:
		var rot := CustomCourse.vec3_from(item.get("rot", [0, 0, 0]))
		add_vec3_editor(inspector_box, "Поворот (°)", rot, -360.0, 360.0, 5.0, func(v: Vector3):
			if rebuilding_inspector: return
			push_undo()
			objects()[idx]["rot"] = CustomCourse.vec3_to(v)
			rebuild_single(idx)
		)
		var qrot := HBoxContainer.new()
		qrot.add_theme_constant_override("separation", 4)
		inspector_box.add_child(qrot)
		for deg in [-90, -45, 45, 90]:
			var d: int = deg
			add_btn(qrot, "%+d°" % d, func():
				push_undo()
				var r := CustomCourse.vec3_from(objects()[idx].get("rot", [0, 0, 0]))
				r.y = wrapf(r.y + d, -180.0, 180.0)
				objects()[idx]["rot"] = CustomCourse.vec3_to(r)
				rebuild_single(idx)
				rebuild_inspector()
			)
		add_btn(qrot, "0°", func():
			push_undo()
			objects()[idx]["rot"] = [0.0, 0.0, 0.0]
			rebuild_single(idx)
			rebuild_inspector()
		)

	# Geometry & type-specific properties
	inspector_box.add_child(HSeparator.new())
	match kind:
		"block", "ramp":
			var sz := CustomCourse.vec3_from(item.get("size", [8, 1, 8]), Vector3(8, 1, 8))
			add_vec3_editor(inspector_box, "Размер (Ш/В/Г)", sz, 0.2, 200.0, 0.5, func(v: Vector3):
				if rebuilding_inspector: return
				push_undo()
				objects()[idx]["size"] = CustomCourse.vec3_to(v)
				rebuild_single(idx)
			)
		"cylinder":
			add_spin_row(inspector_box, "Радиус", float(item.get("radius", 4.5)), 0.3, 80.0, 0.5, func(v: float):
				if rebuilding_inspector: return
				push_undo()
				objects()[idx]["radius"] = v
				rebuild_single(idx)
			)
			add_spin_row(inspector_box, "Высота", float(item.get("height", 1.5)), 0.2, 120.0, 0.5, func(v: float):
				if rebuilding_inspector: return
				push_undo()
				objects()[idx]["height"] = v
				rebuild_single(idx)
			)
		"vent":
			add_spin_row(inspector_box, "Дальность (м)", float(item.get("reach", 15.0)), 2.0, 60.0, 1.0, func(v: float):
				if rebuilding_inspector: return
				push_undo()
				objects()[idx]["reach"] = v
				rebuild_single(idx)
			)
			add_spin_row(inspector_box, "Сила потока", float(item.get("strength", 15.0)), 2.0, 40.0, 1.0, func(v: float):
				if rebuilding_inspector: return
				push_undo()
				objects()[idx]["strength"] = v
			)
			add_spin_row(inspector_box, "Радиус потока", float(item.get("radius", 2.4)), 0.8, 12.0, 0.2, func(v: float):
				if rebuilding_inspector: return
				push_undo()
				objects()[idx]["radius"] = v
				rebuild_single(idx)
			)
			var vr := HBoxContainer.new()
			inspector_box.add_child(vr)
			add_btn(vr, "↑ Вверх", func(): set_vent_pitch(idx, 0.0))
			add_btn(vr, "↗ 25°", func(): set_vent_pitch(idx, -25.0))
			add_btn(vr, "↗ 45°", func(): set_vent_pitch(idx, -45.0))
			add_btn(vr, "→ Бок", func(): set_vent_pitch(idx, -85.0))
		"bounce":
			add_spin_row(inspector_box, "Сила прыжка", float(item.get("power", 16.0)), 5.0, 40.0, 1.0, func(v: float):
				if rebuilding_inspector: return
				push_undo()
				objects()[idx]["power"] = v
			)
			add_spin_row(inspector_box, "Радиус", float(item.get("radius", 2.6)), 0.8, 10.0, 0.2, func(v: float):
				if rebuilding_inspector: return
				push_undo()
				objects()[idx]["radius"] = v
				rebuild_single(idx)
			)
		"ring":
			add_spin_row(inspector_box, "Радиус кольца", float(item.get("radius", 4.4)), 2.0, 14.0, 0.2, func(v: float):
				if rebuilding_inspector: return
				push_undo()
				objects()[idx]["radius"] = v
				rebuild_single(idx)
			)
			add_spin_row(inspector_box, "Ускорение", float(item.get("boost", 9.5)), 0.0, 30.0, 0.5, func(v: float):
				if rebuilding_inspector: return
				push_undo()
				objects()[idx]["boost"] = v
			)
		"mine":
			add_spin_row(inspector_box, "Масштаб мины", float(item.get("radius", 1.0)), 0.5, 4.0, 0.1, func(v: float):
				if rebuilding_inspector: return
				push_undo()
				objects()[idx]["radius"] = v
				rebuild_single(idx)
			)
		"checkpoint", "finish":
			add_spin_row(inspector_box, "Радиус зоны", float(item.get("radius", 3.0)), 1.2, 12.0, 0.2, func(v: float):
				if rebuilding_inspector: return
				push_undo()
				objects()[idx]["radius"] = v
				rebuild_single(idx)
			)

	# Text field for signs, checkpoints, finish
	if kind in ["sign", "checkpoint", "finish"]:
		inspector_box.add_child(make_header("ТЕКСТ"))
		if kind == "sign":
			var te := TextEdit.new()
			te.text = str(item.get("text", ""))
			te.custom_minimum_size.y = 86
			te.text_changed.connect(func():
				if rebuilding_inspector: return
				objects()[idx]["text"] = te.text
				mark_dirty()
				rebuild_single(idx)
			)
			inspector_box.add_child(te)
		else:
			var le := LineEdit.new()
			le.text = str(item.get("text", ""))
			le.text_changed.connect(func(t: String):
				if rebuilding_inspector: return
				objects()[idx]["text"] = t
				mark_dirty()
				rebuild_single(idx)
			)
			inspector_box.add_child(le)

	# Color palette + picker
	if kind in ["block", "ramp", "cylinder", "bounce", "ring"]:
		inspector_box.add_child(make_header("ЦВЕТ"))
		var sw_grid := GridContainer.new()
		sw_grid.columns = 6
		sw_grid.add_theme_constant_override("h_separation", 4)
		sw_grid.add_theme_constant_override("v_separation", 4)
		inspector_box.add_child(sw_grid)
		for hex in SWATCHES:
			var c_hex: String = hex
			var b := Button.new()
			b.custom_minimum_size = Vector2(34, 22)
			b.focus_mode = Control.FOCUS_NONE
			var st := StyleBoxFlat.new()
			st.bg_color = Color.html(c_hex)
			st.set_corner_radius_all(4)
			b.add_theme_stylebox_override("normal", st)
			b.add_theme_stylebox_override("hover", st)
			b.pressed.connect(func():
				push_undo()
				objects()[idx]["color"] = c_hex
				rebuild_single(idx)
				rebuild_inspector()
			)
			sw_grid.add_child(b)
		var cp := ColorPickerButton.new()
		cp.color = CustomCourse.color_from(item.get("color", "#4f8d63"))
		cp.edit_alpha = false
		cp.focus_mode = Control.FOCUS_NONE
		cp.color_changed.connect(func(c: Color):
			if rebuilding_inspector: return
			objects()[idx]["color"] = "#" + c.to_html(false)
			mark_dirty()
			rebuild_single(idx)
		)
		inspector_box.add_child(cp)

	inspector_box.add_child(HSeparator.new())
	add_btn(inspector_box, "Настройки карты (снять выбор)", func(): select_index(-2))

func set_vent_pitch(idx: int, pitch: float) -> void:
	push_undo()
	var r := CustomCourse.vec3_from(objects()[idx].get("rot", [0, 0, 0]))
	r.x = pitch
	objects()[idx]["rot"] = CustomCourse.vec3_to(r)
	rebuild_single(idx)
	rebuild_inspector()

func add_spin_row(parent: Control, label_text: String, value: float, lo: float, hi: float, step: float, cb: Callable) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label_text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 13)
	row.add_child(l)
	var sp := SpinBox.new()
	sp.min_value = lo
	sp.max_value = hi
	sp.step = step
	sp.value = value
	sp.custom_minimum_size.x = 96
	sp.value_changed.connect(cb)
	row.add_child(sp)

func add_vec3_editor(parent: Control, title: String, value: Vector3, lo: float, hi: float, step: float, cb: Callable) -> void:
	parent.add_child(make_header(title))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	var current := [value.x, value.y, value.z]
	var labels := [["X", Color("#ff7070")], ["Y", Color("#64e87c")], ["Z", Color("#66a8ff")]]
	for axis in 3:
		var ax: int = axis
		var sp := SpinBox.new()
		sp.prefix = labels[ax][0] + " "
		sp.min_value = lo
		sp.max_value = hi
		sp.step = step
		sp.value = current[ax]
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sp.value_changed.connect(func(v: float):
			current[ax] = v
			cb.call(Vector3(current[0], current[1], current[2]))
		)
		row.add_child(sp)

# --- Camera, Gizmo & Viewport Interaction -----------------------------------

func apply_cam_rotation() -> void:
	cam_pitch = clampf(cam_pitch, deg_to_rad(-88.0), deg_to_rad(88.0))
	cam.rotation = Vector3(cam_pitch, cam_yaw, 0.0)

func is_text_focused() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f is LineEdit or f is TextEdit

func release_text_focus() -> void:
	var f := get_viewport().gui_get_focus_owner()
	if f:
		f.release_focus()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			flying = mb.pressed
			if flying:
				release_text_focus()
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			else:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			if mb.pressed:
				release_text_focus()
				if mb.shift_pressed:
					panning = true
				else:
					orbiting = true
					if selected >= -1:
						orbit_pivot = selected_world_pos()
			else:
				orbiting = false
				panning = false
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if flying:
				fly_speed = clampf(fly_speed * 1.25, 3.0, 90.0)
				set_toast("Скорость камеры: %.0f м/с" % fly_speed)
			else:
				cam.position += -cam.global_basis.z * 2.5
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if flying:
				fly_speed = clampf(fly_speed / 1.25, 3.0, 90.0)
				set_toast("Скорость камеры: %.0f м/с" % fly_speed)
			else:
				cam.position += cam.global_basis.z * 2.5
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				release_text_focus()
				on_left_down(mb.position, mb.shift_pressed, mb.alt_pressed)
			else:
				on_left_up()

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if flying:
			cam_yaw = wrapf(cam_yaw - mm.relative.x * 0.0032, -PI, PI)
			cam_pitch -= mm.relative.y * 0.0032
			apply_cam_rotation()
		elif orbiting:
			var dist := maxf(3.0, cam.position.distance_to(orbit_pivot))
			cam_yaw = wrapf(cam_yaw - mm.relative.x * 0.005, -PI, PI)
			cam_pitch -= mm.relative.y * 0.005
			apply_cam_rotation()
			cam.position = orbit_pivot + cam.global_basis.z * dist
		elif panning:
			var scale := maxf(0.01, cam.position.distance_to(orbit_pivot) * 0.0018)
			var delta_p := -cam.global_basis.x * mm.relative.x * scale + cam.global_basis.y * mm.relative.y * scale
			cam.position += delta_p
			orbit_pivot += delta_p
		elif drag_axis >= 0:
			update_gizmo_drag(mm.position)
		else:
			hover_axis = pick_gizmo_axis(mm.position)
			if tool_mode == ToolMode.PLACE:
				update_place_preview(mm.position)

	elif event is InputEventKey and event.pressed and not event.echo:
		handle_key(event)

func handle_key(event: InputEventKey) -> void:
	var ctrl := event.ctrl_pressed or event.meta_pressed
	if ctrl:
		match event.physical_keycode:
			KEY_S:
				save_level()
				get_viewport().set_input_as_handled()
			KEY_Z:
				if event.shift_pressed:
					redo()
				else:
					undo()
				get_viewport().set_input_as_handled()
			KEY_Y:
				redo()
				get_viewport().set_input_as_handled()
			KEY_D:
				duplicate_selected()
				get_viewport().set_input_as_handled()
		return
	if event.physical_keycode == KEY_F5:
		launch_playtest()
		get_viewport().set_input_as_handled()
		return
	if event.physical_keycode == KEY_ESCAPE:
		if tool_mode == ToolMode.PLACE:
			set_tool_mode(ToolMode.MOVE)
		else:
			select_index(-2)
		release_text_focus()
		return
	if is_text_focused() or flying:
		return
	match event.physical_keycode:
		KEY_W: set_tool_mode(ToolMode.MOVE)
		KEY_E: set_tool_mode(ToolMode.ROTATE)
		KEY_R: set_tool_mode(ToolMode.SCALE)
		KEY_P: set_tool_mode(ToolMode.PLACE if tool_mode != ToolMode.PLACE else ToolMode.MOVE)
		KEY_F: focus_selected()
		KEY_G: drop_selected_to_surface()
		KEY_H: toggle_helpers()
		KEY_V: toggle_ghost()
		KEY_HOME: jump_to_spawn()
		KEY_DELETE, KEY_BACKSPACE: delete_selected()
		KEY_1: on_palette_clicked("block")
		KEY_2: on_palette_clicked("ramp")
		KEY_3: on_palette_clicked("cylinder")
		KEY_4: on_palette_clicked("vent")
		KEY_5: on_palette_clicked("mine")
		KEY_6: on_palette_clicked("bounce")
		KEY_7: on_palette_clicked("ring")
		KEY_8: on_palette_clicked("checkpoint")
		KEY_9: on_palette_clicked("sign")
		KEY_0: on_palette_clicked("finish")

func on_left_down(mouse: Vector2, shift: bool, alt: bool) -> void:
	if alt:
		orbiting = true
		if selected >= -1:
			orbit_pivot = selected_world_pos()
		return
	if tool_mode == ToolMode.PLACE:
		update_place_preview(mouse)
		if place_preview_valid:
			var it := CustomCourse.default_item(place_kind, place_preview_pos)
			# Lift item so its bottom sits cleanly on the surface.
			var p := CustomCourse.vec3_from(it.pos)
			p.y += item_bottom_offset_dict(it)
			it["pos"] = CustomCourse.vec3_to(p)
			add_item(it)
		return
	# First check gizmo handle if something is selected
	if selected >= -1:
		var axis := pick_gizmo_axis(mouse)
		if axis >= 0 or shift:
			start_gizmo_drag(3 if (shift and axis < 0) else axis, mouse)
			return
	# Raycast pick object in 3D
	var hit := raycast_scene(mouse)
	if not hit.is_empty():
		var collider: Object = hit.collider
		var idx: int = pick_bodies.get(collider.get_instance_id(), -2)
		if idx >= -1:
			select_index(idx)
			return
	select_index(-2)

func on_left_up() -> void:
	orbiting = false
	if drag_axis >= 0:
		if drag_changed:
			# Already mutated map_data live; push pre-drag snapshot to undo stack!
			undo_stack.append(drag_start_item.duplicate(true))
			if undo_stack.size() > MAX_UNDO:
				undo_stack.pop_front()
			redo_stack.clear()
			mark_dirty()
			rebuild_single(selected)
			rebuild_inspector()
		drag_axis = -1
		drag_changed = false

func start_gizmo_drag(axis: int, mouse: Vector2) -> void:
	drag_axis = axis
	drag_start_mouse = mouse
	drag_start_item = map_data.duplicate(true)
	drag_start_spawn = selected_world_pos()
	drag_changed = false
	if axis == 3:
		drag_start_hit = ray_plane_hit(mouse, Plane(Vector3.UP, drag_start_spawn.y))
	else:
		drag_start_hit = closest_point_on_axis(mouse, drag_start_spawn, axis_dir(axis))

func update_gizmo_drag(mouse: Vector2) -> void:
	if selected < -1:
		return
	drag_changed = true
	if drag_axis == 3:
		var now_hit := ray_plane_hit(mouse, Plane(Vector3.UP, drag_start_spawn.y))
		var target := drag_start_spawn + (now_hit - drag_start_hit)
		target.x = snap_val(target.x)
		target.z = snap_val(target.z)
		set_selected_pos(target)
		return
	var dir := axis_dir(drag_axis)
	if tool_mode == ToolMode.MOVE or selected == -1:
		var now_pt := closest_point_on_axis(mouse, drag_start_spawn, dir)
		var delta := (now_pt - drag_start_hit).dot(dir)
		var target := drag_start_spawn + dir * delta
		if drag_axis == 0: target.x = snap_val(target.x)
		elif drag_axis == 1: target.y = snap_val(target.y)
		else: target.z = snap_val(target.z)
		set_selected_pos(target)
	elif tool_mode == ToolMode.ROTATE:
		var orig_rot := CustomCourse.vec3_from(drag_start_item["objects"][selected].get("rot", [0, 0, 0]))
		var delta_deg := (mouse.x - drag_start_mouse.x) * 0.65
		if snap_enabled and not Input.is_key_pressed(KEY_ALT):
			delta_deg = snappedf(delta_deg, angle_snap)
		if drag_axis == 0: orig_rot.x = wrapf(orig_rot.x + delta_deg, -180.0, 180.0)
		elif drag_axis == 1: orig_rot.y = wrapf(orig_rot.y + delta_deg, -180.0, 180.0)
		else: orig_rot.z = wrapf(orig_rot.z + delta_deg, -180.0, 180.0)
		objects()[selected]["rot"] = CustomCourse.vec3_to(orig_rot)
		if selected < item_nodes.size() and is_instance_valid(item_nodes[selected]):
			item_nodes[selected].rotation_degrees = orig_rot
	elif tool_mode == ToolMode.SCALE:
		var now_pt := closest_point_on_axis(mouse, drag_start_spawn, dir)
		var delta := (now_pt - drag_start_hit).dot(dir)
		var orig: Dictionary = drag_start_item["objects"][selected]
		var kind := str(orig.get("type", "block"))
		if kind in ["block", "ramp"]:
			var sz := CustomCourse.vec3_from(orig.get("size", [8, 1, 8]))
			if drag_axis == 0: sz.x = maxf(0.4, snap_val(sz.x + delta * 2.0))
			elif drag_axis == 1: sz.y = maxf(0.2, snap_val(sz.y + delta * 2.0))
			else: sz.z = maxf(0.4, snap_val(sz.z + delta * 2.0))
			objects()[selected]["size"] = CustomCourse.vec3_to(sz)
			rebuild_single(selected)
		elif kind == "cylinder":
			if drag_axis == 1:
				objects()[selected]["height"] = maxf(0.3, snap_val(float(orig.get("height", 1.5)) + delta * 2.0))
			else:
				objects()[selected]["radius"] = maxf(0.4, snap_val(float(orig.get("radius", 4.5)) + delta))
			rebuild_single(selected)
		elif orig.has("radius"):
			objects()[selected]["radius"] = maxf(0.5, snap_val(float(orig.get("radius", 2.0)) + delta))
			rebuild_single(selected)

func axis_dir(axis: int) -> Vector3:
	return [Vector3.RIGHT, Vector3.UP, Vector3.BACK][axis]

func gizmo_length() -> float:
	if selected < -1:
		return 3.0
	var d := cam.global_position.distance_to(selected_world_pos())
	return clampf(d * 0.18, 2.0, 14.0)

func pick_gizmo_axis(mouse: Vector2) -> int:
	if selected < -1:
		return -1
	var origin := selected_world_pos()
	if cam.is_position_behind(origin):
		return -1
	var p0 := cam.unproject_position(origin)
	var length := gizmo_length()
	var best_axis := -1
	var best_dist := 18.0
	for axis in 3:
		var tip := origin + axis_dir(axis) * length
		if cam.is_position_behind(tip):
			continue
		var p1 := cam.unproject_position(tip)
		var closest := Geometry2D.get_closest_point_to_segment(mouse, p0, p1)
		var d := mouse.distance_to(closest)
		if d < best_dist:
			best_dist = d
			best_axis = axis
	return best_axis

func raycast_scene(mouse: Vector2) -> Dictionary:
	var from := cam.project_ray_origin(mouse)
	var dir := cam.project_ray_normal(mouse)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 400.0)
	return get_world_3d().direct_space_state.intersect_ray(q)

func ray_plane_hit(mouse: Vector2, plane: Plane) -> Vector3:
	var from := cam.project_ray_origin(mouse)
	var dir := cam.project_ray_normal(mouse)
	var hit: Variant = plane.intersects_ray(from, dir)
	return hit if hit is Vector3 else drag_start_spawn

func closest_point_on_axis(mouse: Vector2, origin: Vector3, axis: Vector3) -> Vector3:
	var ray_o := cam.project_ray_origin(mouse)
	var ray_d := cam.project_ray_normal(mouse)
	var w0 := origin - ray_o
	var b := axis.dot(ray_d)
	var d := axis.dot(w0)
	var e := ray_d.dot(w0)
	var denom := 1.0 - b * b
	if absf(denom) < 0.0001:
		return origin
	var s := (b * e - d) / denom
	return origin + axis * s

func update_place_preview(mouse: Vector2) -> void:
	var hit := raycast_scene(mouse)
	if not hit.is_empty():
		place_preview_pos = snap_vec(hit.position)
		place_preview_valid = true
	else:
		var from := cam.project_ray_origin(mouse)
		var dir := cam.project_ray_normal(mouse)
		var p: Variant = Plane(Vector3.UP, 0.0).intersects_ray(from, dir)
		if p is Vector3:
			place_preview_pos = snap_vec(p)
			place_preview_valid = true
		else:
			place_preview_valid = false

func item_bottom_offset_dict(item: Dictionary) -> float:
	match str(item.get("type", "block")):
		"block", "ramp":
			return CustomCourse.vec3_from(item.get("size", [8, 1, 8])).y * 0.5
		"cylinder":
			return float(item.get("height", 1.5)) * 0.5
		"mine":
			return float(item.get("radius", 1.0))
		"ring":
			return float(item.get("radius", 4.2))
		_:
			return 0.0

# --- Per-frame update & Debug Overlays --------------------------------------

func _process(delta: float) -> void:
	if flying:
		var move := Vector3.ZERO
		if Input.is_physical_key_pressed(KEY_W): move -= cam.global_basis.z
		if Input.is_physical_key_pressed(KEY_S): move += cam.global_basis.z
		if Input.is_physical_key_pressed(KEY_A): move -= cam.global_basis.x
		if Input.is_physical_key_pressed(KEY_D): move += cam.global_basis.x
		if Input.is_physical_key_pressed(KEY_E): move += Vector3.UP
		if Input.is_physical_key_pressed(KEY_Q): move -= Vector3.UP
		if move.length_squared() > 0.0001:
			var mult := 2.8 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0
			cam.position += move.normalized() * fly_speed * mult * delta

	draw_overlays()
	draw_gizmo()
	draw_polygon_ghost()

	if Time.get_ticks_msec() < toast_until:
		status_right.text = toast_text
	else:
		status_right.text = "Объектов: %d · Сетка: %s" % [objects().size(), ("%.1fм" % snap_step) if snap_enabled else "выкл"]

func draw_overlays() -> void:
	var im := overlay_mesh.mesh as ImmediateMesh
	im.clear_surfaces()
	var need_draw := show_helpers or selected >= -1 or (tool_mode == ToolMode.PLACE and place_preview_valid)
	if not need_draw:
		return
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	if show_helpers:
		for i in objects().size():
			var item: Dictionary = objects()[i]
			var kind := str(item.get("type", ""))
			var pos := CustomCourse.vec3_from(item.get("pos", [0, 0, 0]))
			var rot := CustomCourse.vec3_from(item.get("rot", [0, 0, 0]))
			var basis := Basis.from_euler(Vector3(deg_to_rad(rot.x), deg_to_rad(rot.y), deg_to_rad(rot.z)))
			if kind == "vent":
				var reach := float(item.get("reach", 14.0))
				var r := float(item.get("radius", 2.2))
				var axis := basis.y.normalized()
				draw_arrow(im, pos, pos + axis * reach, Color(0.35, 0.9, 1.0, 0.85))
				draw_circle_basis(im, pos + axis * reach, basis, r, Color(0.35, 0.9, 1.0, 0.45), 18)
			elif kind == "bounce":
				var pwr := float(item.get("power", 16.0))
				var axis := basis.y.normalized()
				draw_arrow(im, pos + Vector3.UP * 0.3, pos + Vector3.UP * 0.3 + axis * (pwr * 0.55), Color(0.25, 1.0, 0.72, 0.9))
			elif kind == "ring":
				var fwd := -basis.z.normalized()
				draw_arrow(im, pos, pos + fwd * 5.0, Color(1.0, 0.85, 0.35, 0.75))
			elif kind == "mine" and i == selected:
				draw_circle_basis(im, pos, Basis.IDENTITY, 8.0, Color(1.0, 0.25, 0.35, 0.55), 28)

	# Selection wireframe
	if selected >= 0 and selected < objects().size():
		var item: Dictionary = objects()[selected]
		var pos := CustomCourse.vec3_from(item.get("pos", [0, 0, 0]))
		var rot := CustomCourse.vec3_from(item.get("rot", [0, 0, 0]))
		var basis := Basis.from_euler(Vector3(deg_to_rad(rot.x), deg_to_rad(rot.y), deg_to_rad(rot.z)))
		draw_box_wire(im, pos, basis, item_half_extents(item) + Vector3.ONE * 0.08, ACCENT)
	elif selected == -1:
		draw_box_wire(im, selected_world_pos(), Basis.IDENTITY, Vector3(2.2, 1.2, 2.2), Color("#5bff9c"))

	# Place brush preview
	if tool_mode == ToolMode.PLACE and place_preview_valid:
		var preview := CustomCourse.default_item(place_kind, place_preview_pos)
		var off := item_bottom_offset_dict(preview)
		draw_box_wire(im, place_preview_pos + Vector3.UP * off, Basis.IDENTITY, item_half_extents(preview), Color(1.0, 0.85, 0.35, 0.9))

	im.surface_end()

func draw_gizmo() -> void:
	var im := gizmo_mesh.mesh as ImmediateMesh
	im.clear_surfaces()
	if selected < -1:
		return
	var origin := selected_world_pos()
	var length := gizmo_length()
	var colors := [Color("#ff4747"), Color("#3ce86c"), Color("#4294ff")]
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for axis in 3:
		var active := (drag_axis == axis or (drag_axis < 0 and hover_axis == axis))
		var col: Color = Color("#ffe659") if active else colors[axis]
		var tip := origin + axis_dir(axis) * length
		draw_arrow(im, origin, tip, col)
	im.surface_end()

func draw_polygon_ghost() -> void:
	var im := ghost_mesh.mesh as ImmediateMesh
	im.clear_surfaces()
	if not show_polygon_ghost:
		return
	var center := selected_world_pos() if selected >= -1 else CustomCourse.vec3_from(map_data.get("spawn", [0, 2, 0]))
	if selected >= 0 and selected < objects().size():
		center.y += item_bottom_offset(selected) + 0.12
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	# Polygon center circle (radius 2.0m) + outer capsule footprint (radius 2.4m)
	draw_circle_basis(im, center, Basis.IDENTITY, 2.0, Color("#ffd859"), 32)
	draw_circle_basis(im, center, Basis.IDENTITY, 2.4, Color(1.0, 0.72, 0.25, 0.75), 32)
	# Link distance (4.5m diameter / radius 4.5m max pair distance)
	draw_circle_basis(im, center, Basis.IDENTITY, 4.5, Color(0.35, 0.92, 0.85, 0.65), 40)
	# 4 player height posts (1.5m tall)
	for i in 4:
		var a := TAU * i / 4.0
		var p := center + Vector3(cos(a), 0, sin(a)) * 2.0
		im.surface_set_color(Color("#ffd859"))
		im.surface_add_vertex(p)
		im.surface_add_vertex(p + Vector3.UP * 1.5)
	im.surface_end()

func draw_arrow(im: ImmediateMesh, a: Vector3, b: Vector3, col: Color) -> void:
	im.surface_set_color(col)
	im.surface_add_vertex(a)
	im.surface_add_vertex(b)
	var dir := (b - a)
	var len_d := dir.length()
	if len_d < 0.01:
		return
	var n := dir / len_d
	var side := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := side.cross(n).normalized()
	var head := minf(len_d * 0.22, 0.65)
	for v in [side, -side, up, -up]:
		im.surface_set_color(col)
		im.surface_add_vertex(b)
		im.surface_add_vertex(b - n * head + v * (head * 0.45))

func draw_circle_basis(im: ImmediateMesh, center: Vector3, basis: Basis, radius: float, col: Color, segs := 24) -> void:
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p0 := center + basis * Vector3(cos(a0) * radius, 0, sin(a0) * radius)
		var p1 := center + basis * Vector3(cos(a1) * radius, 0, sin(a1) * radius)
		im.surface_set_color(col)
		im.surface_add_vertex(p0)
		im.surface_add_vertex(p1)

func draw_box_wire(im: ImmediateMesh, center: Vector3, basis: Basis, half: Vector3, col: Color) -> void:
	var c := [
		Vector3(-half.x, -half.y, -half.z), Vector3(half.x, -half.y, -half.z),
		Vector3(half.x, -half.y, half.z), Vector3(-half.x, -half.y, half.z),
		Vector3(-half.x, half.y, -half.z), Vector3(half.x, half.y, -half.z),
		Vector3(half.x, half.y, half.z), Vector3(-half.x, half.y, half.z),
	]
	for i in 8:
		c[i] = center + basis * c[i]
	var edges := [[0,1],[1,2],[2,3],[3,0],[4,5],[5,6],[6,7],[7,4],[0,4],[1,5],[2,6],[3,7]]
	for e in edges:
		im.surface_set_color(col)
		im.surface_add_vertex(c[e[0]])
		im.surface_add_vertex(c[e[1]])

func item_half_extents(item: Dictionary) -> Vector3:
	match str(item.get("type", "block")):
		"block", "ramp":
			return CustomCourse.vec3_from(item.get("size", [8, 1, 8])) * 0.5
		"cylinder":
			var r := float(item.get("radius", 4.5))
			return Vector3(r, float(item.get("height", 1.5)) * 0.5, r)
		"vent", "bounce", "checkpoint", "finish":
			var r := float(item.get("radius", 2.6))
			return Vector3(r, 1.0, r)
		"ring":
			var r := float(item.get("radius", 4.2))
			return Vector3(r, r, 0.5)
		"mine":
			return Vector3.ONE * float(item.get("radius", 1.0))
		"sign":
			return Vector3(2.1, 1.4, 0.3)
		_:
			return Vector3.ONE

func label_for_kind(kind: String) -> String:
	for entry in PALETTE:
		if entry.id == kind:
			return str(entry.label)
	return kind

func set_toast(msg: String) -> void:
	toast_text = msg
	toast_until = Time.get_ticks_msec() + 3400
	if is_instance_valid(status_right):
		status_right.text = msg

# --- Playtest & Exit --------------------------------------------------------

func capture_state() -> Dictionary:
	return {
		"data": map_data.duplicate(true),
		"path": current_path,
		"dirty": dirty,
		"cam_pos": CustomCourse.vec3_to(cam.position),
		"cam_yaw": cam_yaw,
		"cam_pitch": cam_pitch,
	}

func launch_playtest() -> void:
	var dt := get_tree().root.get_node_or_null("DevTools")
	var mode := play_mode_pick.selected
	var with_bots := mode != 2
	var bots := 3 if mode == 0 else 1
	if dt and dt.has_method("playtest_from_editor"):
		dt.playtest_from_editor(map_data, current_path, with_bots, bots, capture_state())
	else:
		# Fallback if DevTools autoload isn't mounted (e.g. direct script test).
		var scene := preload("res://levels/test_arena.tscn").instantiate()
		for child_name in ["Meadow", "OuterMeadow", "Floor"]:
			scene.get_node(child_name).free()
		var course := scene.get_node("SkyCourse")
		course.set_script(CustomCourse)
		course.set("map_json", CustomCourse.serialize_map_data(map_data))
		get_tree().change_scene_to_node(scene)

func exit_to_menu() -> void:
	var dt := get_tree().root.get_node_or_null("DevTools")
	if dt:
		dt.in_editor_playtest = false
	get_tree().change_scene_to_file("res://ui/main_menu.tscn")
