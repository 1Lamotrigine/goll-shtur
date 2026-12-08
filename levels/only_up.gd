extends "res://levels/custom_course.gd"

## Only Up! — 180m vertical co-op & solo climb across 5 distinct themed zones:
##   Zone 1 (0–34 m):   Портовый док и контейнеры
##   Zone 2 (34–74 m):  Башенный кран и небесные рельсы
##   Zone 3 (74–114 m): Парящий старый город
##   Zone 4 (114–152 m): Небесные руины и колоннада
##   Zone 5 (152–180 m): Стратосфера и небесный шпиль

const SUMMIT_Y := 180.0

const ZONES := [
	{"y": 0.0,   "name": "Портовый док",     "color": Color("#63e6c2")},
	{"y": 32.0,  "name": "Башенный кран",    "color": Color("#ffd15c")},
	{"y": 72.0,  "name": "Парящий город",    "color": Color("#ff9c6e")},
	{"y": 112.0, "name": "Небесные руины",   "color": Color("#b8d4ff")},
	{"y": 150.0, "name": "Стратосфера",      "color": Color("#c89cff")},
	{"y": 178.0, "name": "Небесная корона",  "color": Color("#ffe46b")},
]

var mat_cache := {}
# Overridable per-map settings (subclasses such as beanstalk.gd change these in _init).
var summit_y := SUMMIT_Y
var zones: Array = ZONES
var hud_title := "ONLY UP"
var clouds: Array[Dictionary] = []
var spinners: Array[Dictionary] = []
var obelisks: Array[Dictionary] = []

var sky_mat_ref: ProceduralSkyMaterial
var env_ref: Environment
var sun_ref: DirectionalLight3D
var current_sky_t := -1.0

var hud_layer: CanvasLayer
var alt_label: Label
var zone_label: Label
var record_label: Label
var alt_bar: ProgressBar
var max_altitude := 0.0
var fall_peak := 0.0
var fall_flash_until := 0
var time_sec := 0.0

# Waypoints stored for automated reachability verification in headless tests.
var route_nodes: Array[Dictionary] = []

func _ready() -> void:
	spawn_position = Vector3(0.0, 2.0, 0.0)
	kill_y = -24.0
	setup_audio()
	setup_environment()
	build_world()
	setup_altitude_hud()

# --- Environment & Dynamic Altitude Sky -------------------------------------

func setup_environment() -> void:
	var env_node := get_node_or_null("../Daylight") as WorldEnvironment
	sun_ref = get_node_or_null("../Sun") as DirectionalLight3D
	var fill_node := get_node_or_null("../Fill") as DirectionalLight3D
	if env_node:
		apply_sky(env_node, "day", sun_ref, fill_node, false)
		env_ref = env_node.environment
		if env_ref and env_ref.sky and env_ref.sky.sky_material is ProceduralSkyMaterial:
			sky_mat_ref = env_ref.sky.sky_material as ProceduralSkyMaterial
		if env_ref:
			env_ref.fog_depth_begin = 75.0
			env_ref.fog_depth_end = 360.0
		if sun_ref:
			sun_ref.directional_shadow_max_distance = 240.0
	update_dynamic_sky(0.0)

func update_dynamic_sky(altitude: float) -> void:
	if not sky_mat_ref or not env_ref:
		return
	var t := clampf(altitude / summit_y, 0.0, 1.0)
	if absf(t - current_sky_t) < 0.002:
		return
	current_sky_t = t

	# 4-stop vertical atmosphere gradient: Crisp Dock -> Golden Mid -> Sunset Ruins -> Cosmic Summit
	var top_c: Color
	var hor_c: Color
	var fog_c: Color
	var sun_c: Color
	var amb_c: Color
	var sun_e: float

	if t < 0.36:
		var k := t / 0.36
		top_c = Color(0.32, 0.66, 0.96).lerp(Color(0.20, 0.44, 0.80), k)
		hor_c = Color(0.70, 0.89, 1.00).lerp(Color(0.97, 0.78, 0.60), k)
		fog_c = Color(0.64, 0.84, 0.98).lerp(Color(0.92, 0.76, 0.65), k)
		sun_c = Color(1.00, 0.96, 0.88).lerp(Color(1.00, 0.86, 0.68), k)
		amb_c = Color(0.84, 0.93, 1.00).lerp(Color(0.95, 0.86, 0.80), k)
		sun_e = lerpf(1.32, 1.42, k)
	elif t < 0.72:
		var k := (t - 0.36) / 0.36
		top_c = Color(0.20, 0.44, 0.80).lerp(Color(0.14, 0.16, 0.40), k)
		hor_c = Color(0.97, 0.78, 0.60).lerp(Color(0.96, 0.54, 0.38), k)
		fog_c = Color(0.92, 0.76, 0.65).lerp(Color(0.84, 0.54, 0.48), k)
		sun_c = Color(1.00, 0.86, 0.68).lerp(Color(1.00, 0.70, 0.48), k)
		amb_c = Color(0.95, 0.86, 0.80).lerp(Color(0.86, 0.72, 0.78), k)
		sun_e = lerpf(1.42, 1.48, k)
	else:
		var k := (t - 0.72) / 0.28
		top_c = Color(0.14, 0.16, 0.40).lerp(Color(0.03, 0.05, 0.16), k)
		hor_c = Color(0.96, 0.54, 0.38).lerp(Color(0.20, 0.38, 0.64), k)
		fog_c = Color(0.84, 0.54, 0.48).lerp(Color(0.16, 0.28, 0.48), k)
		sun_c = Color(1.00, 0.70, 0.48).lerp(Color(0.84, 0.90, 1.00), k)
		amb_c = Color(0.86, 0.72, 0.78).lerp(Color(0.62, 0.78, 1.00), k)
		sun_e = lerpf(1.48, 1.18, k)

	sky_mat_ref.sky_top_color = top_c
	sky_mat_ref.sky_horizon_color = hor_c
	sky_mat_ref.ground_horizon_color = hor_c.darkened(0.15)
	sky_mat_ref.ground_bottom_color = top_c.darkened(0.45)
	env_ref.fog_light_color = fog_c
	env_ref.ambient_light_color = amb_c
	env_ref.glow_intensity = lerpf(0.42, 0.72, t)
	Graphics.sync_dynamic_atmosphere(env_ref, sky_mat_ref)
	if sun_ref:
		sun_ref.light_color = sun_c
		sun_ref.light_energy = sun_e

# --- Altitude HUD -----------------------------------------------------------

func setup_altitude_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 10
	add_child(hud_layer)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.09, 0.14, 0.78)
	style.border_color = Color(0.45, 0.92, 0.84, 0.55)
	style.set_border_width_all(1)
	style.border_width_left = 3
	style.set_corner_radius_all(12)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", style)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -268.0
	panel.offset_right = -16.0
	panel.offset_top = 42.0
	panel.offset_bottom = 136.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)

	alt_label = Label.new()
	alt_label.text = "%s · 0.0 м" % hud_title
	alt_label.add_theme_font_size_override("font_size", 18)
	alt_label.add_theme_color_override("font_color", Color(0.95, 0.99, 1.0))
	vbox.add_child(alt_label)

	zone_label = Label.new()
	zone_label.text = "Зона 1 · %s" % str(zones[0].name)
	zone_label.add_theme_font_size_override("font_size", 13)
	zone_label.add_theme_color_override("font_color", zones[0].color)
	vbox.add_child(zone_label)

	alt_bar = ProgressBar.new()
	alt_bar.min_value = 0.0
	alt_bar.max_value = summit_y
	alt_bar.value = 0.0
	alt_bar.show_percentage = false
	alt_bar.custom_minimum_size = Vector2(220, 8)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.12, 0.18, 0.25, 0.9)
	bg.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.38, 0.92, 0.80, 0.95)
	fill.set_corner_radius_all(4)
	alt_bar.add_theme_stylebox_override("background", bg)
	alt_bar.add_theme_stylebox_override("fill", fill)
	vbox.add_child(alt_bar)

	record_label = Label.new()
	record_label.text = "Рекорд: 0.0 м  ·  Цель: %d м" % int(summit_y)
	record_label.add_theme_font_size_override("font_size", 12)
	record_label.add_theme_color_override("font_color", Color(0.74, 0.84, 0.90))
	vbox.add_child(record_label)

func tracked_altitude() -> float:
	var arena := get_parent()
	if not arena:
		return 0.0
	if "joined" in arena and not arena.joined and "walkers" in arena and "local_slot" in arena:
		var slot: int = arena.local_slot
		if slot >= 0 and slot < arena.walkers.size() and is_instance_valid(arena.walkers[slot]):
			return maxf(0.0, arena.walkers[slot].global_position.y - 0.9)
	var poly := arena.get_node_or_null("Polygon") as Node3D
	if poly and is_instance_valid(poly):
		return maxf(0.0, poly.global_position.y - 0.9)
	return 0.0

func _process(delta: float) -> void:
	super._process(delta)
	time_sec += delta

	for c in clouds:
		var node: Node3D = c.node
		node.position.x = float(c.base_x) + sin(time_sec * float(c.speed) + float(c.phase)) * float(c.amp)
		node.position.y = float(c.base_y) + cos(time_sec * float(c.speed) * 0.7 + float(c.phase)) * 0.65
	for s in spinners:
		var node: Node3D = s.node
		var axis: Vector3 = s.axis
		node.rotate_object_local(axis, delta * float(s.rate))
	for ob in obelisks:
		var node: Node3D = ob.node
		node.position.y = float(ob.base_y) + sin(time_sec * 1.1 + float(ob.phase)) * 0.85

	var alt := tracked_altitude()
	update_dynamic_sky(alt)

	if alt > max_altitude:
		max_altitude = alt
	if alt > fall_peak:
		fall_peak = alt
	elif fall_peak - alt > 12.0:
		fall_flash_until = Time.get_ticks_msec() + 1800
		fall_peak = alt

	if alt_label:
		var pct := int(clampf(alt / summit_y * 100.0, 0.0, 100.0))
		alt_label.text = "%s · %.1f м (%d%%)" % [hud_title, alt, pct]
		var now := Time.get_ticks_msec()
		if now < fall_flash_until:
			alt_label.add_theme_color_override("font_color", Color("#ff6e6e"))
		else:
			alt_label.add_theme_color_override("font_color", Color(0.95, 0.99, 1.0))

		var z_idx := 0
		for i in zones.size():
			if alt >= float(zones[i].y):
				z_idx = i
		var z: Dictionary = zones[z_idx]
		var last := zones.size() - 1
		zone_label.text = "Зона %d · %s" % [z_idx + 1, str(z.name)] if z_idx < last else "★ %s ★" % str(z.name)
		zone_label.add_theme_color_override("font_color", z.color)
		alt_bar.value = clampf(alt, 0.0, summit_y)
		record_label.text = "Рекорд: %.1f м  ·  Цель: %d м" % [max_altitude, int(summit_y)]

# --- Cached Materials & Solid Builders --------------------------------------

func cached_mat(hex: String, roughness := 0.78, metallic := 0.0) -> StandardMaterial3D:
	var key := "%s_%.2f_%.2f" % [hex, roughness, metallic]
	if mat_cache.has(key):
		return mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.html(hex)
	m.roughness = roughness
	m.metallic = metallic
	mat_cache[key] = m
	return m

func cached_glow(hex: String, emit_hex: String, energy := 0.85) -> StandardMaterial3D:
	var key := "G_%s_%s_%.2f" % [hex, emit_hex, energy]
	if mat_cache.has(key):
		return mat_cache[key]
	var m := make_emissive_mat(Color.html(hex), Color.html(emit_hex), energy)
	mat_cache[key] = m
	return m

func add_decor_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var mi := add_mesh(parent, mesh, pos)
	mi.rotation_degrees = rot_deg
	return mi

func add_decor_cyl(parent: Node3D, pos: Vector3, r_top: float, r_bot: float, h: float, mat: Material, rot_deg := Vector3.ZERO, segs := 14) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = r_top
	mesh.bottom_radius = r_bot
	mesh.height = h
	mesh.radial_segments = segs
	mesh.material = mat
	var mi := add_mesh(parent, mesh, pos)
	mi.rotation_degrees = rot_deg
	return mi

func add_solid_box(center: Vector3, size: Vector3, hex: String, rot_deg := Vector3.ZERO, roughness := 0.78, metallic := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 3
	add_child(body)
	body.position = center
	body.rotation_degrees = rot_deg
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = cached_mat(hex, roughness, metallic)
	visual(body, mesh, Vector3.ZERO)
	var shape := BoxShape3D.new()
	shape.size = size
	var hit := CollisionShape3D.new()
	hit.shape = shape
	body.add_child(hit)
	return body

func add_platform(top_center: Vector3, size: Vector3, hex: String, rot_y := 0.0, trim_hex := "", record_route := true) -> StaticBody3D:
	var body := add_solid_box(top_center - Vector3.UP * (size.y * 0.5), size, hex, Vector3(0.0, rot_y, 0.0))
	if not trim_hex.is_empty():
		add_decor_box(body, Vector3(0, size.y * 0.5 + 0.04, 0), Vector3(size.x - 0.35, 0.08, size.z - 0.35), cached_mat(trim_hex, 0.7))
	if record_route:
		route_nodes.append({"pos": top_center, "r": minf(size.x, size.z) * 0.5, "kind": "platform"})
	return body

func add_solid_cyl(top_center: Vector3, radius: float, height: float, hex: String, trim_hex := "", record_route := true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 3
	add_child(body)
	body.position = top_center - Vector3.UP * (height * 0.5)
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 24
	mesh.material = cached_mat(hex, 0.72)
	visual(body, mesh, Vector3.ZERO)
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var hit := CollisionShape3D.new()
	hit.shape = shape
	body.add_child(hit)
	if not trim_hex.is_empty():
		add_decor_cyl(body, Vector3(0, height * 0.5 + 0.04, 0), radius * 0.92, radius * 0.94, 0.08, cached_mat(trim_hex, 0.65), Vector3.ZERO, 24)
	if record_route:
		route_nodes.append({"pos": top_center, "r": radius, "kind": "cylinder"})
	return body

## Builds a climbable wedge ramp whose bottom edge touches low_pt and whose top edge reaches high_pt.
func add_ramp_between(low_pt: Vector3, high_pt: Vector3, width: float, hex: String, rails := false) -> StaticBody3D:
	var delta := high_pt - low_pt
	var run := Vector2(delta.x, delta.z).length()
	var rise := maxf(0.4, delta.y)
	var mid := (low_pt + high_pt) * 0.5
	var yaw_rad := atan2(-delta.x, -delta.z)
	var size := Vector3(width, rise, run)

	var body := StaticBody3D.new()
	body.collision_layer = 3
	add_child(body)
	body.position = mid
	body.rotation.y = yaw_rad
	visual(body, make_ramp_mesh(size, cached_mat(hex, 0.74)), Vector3.ZERO)
	var hit := CollisionShape3D.new()
	hit.shape = make_ramp_shape(size)
	body.add_child(hit)

	if rails:
		var rail_mat := cached_mat("#343d48", 0.5, 0.6)
		var sleeper_mat := cached_mat("#6b4a32", 0.88)
		var slope_len := sqrt(run * run + rise * rise)
		var pitch := atan2(rise, run)
		for side in [-1.0, 1.0]:
			var r := add_decor_box(body, Vector3(side * (width * 0.34), 0.10, 0.0), Vector3(0.18, 0.16, slope_len), rail_mat)
			r.rotation.x = pitch
		var sleepers := maxi(4, int(run / 1.15))
		for i in sleepers:
			var f := (float(i) + 0.5) / float(sleepers)
			var lz := lerpf(run * 0.5, -run * 0.5, f)
			var ly := lerpf(-rise * 0.5, rise * 0.5, f)
			var sl := add_decor_box(body, Vector3(0.0, ly + 0.04, lz), Vector3(width * 0.92, 0.10, 0.36), sleeper_mat)
			sl.rotation.x = pitch

	route_nodes.append({"pos": low_pt, "r": width * 0.5, "kind": "ramp_low"})
	route_nodes.append({"pos": high_pt, "r": width * 0.5, "kind": "ramp_high"})
	return body

# --- Themed Architecture Builders -------------------------------------------

func add_shipping_container(top_center: Vector3, length: float, width: float, height: float, hex: String, rot_y := 0.0, cables_up := 0.0) -> StaticBody3D:
	var body := add_solid_box(top_center - Vector3.UP * (height * 0.5), Vector3(width, height, length), hex, Vector3(0.0, rot_y, 0.0), 0.62, 0.25)
	var rib_mat := cached_mat(Color.html(hex).darkened(0.18).to_html(false), 0.58, 0.3)
	var frame_mat := cached_mat(Color.html(hex).darkened(0.32).to_html(false), 0.52, 0.4)
	# Vertical corrugated steel ribs along both long sides
	var rib_count := maxi(4, int(length / 0.95))
	for i in rib_count:
		var z := lerpf(-length * 0.44, length * 0.44, float(i) / float(maxi(1, rib_count - 1)))
		for side in [-1.0, 1.0]:
			add_decor_box(body, Vector3(side * (width * 0.5 + 0.05), 0.0, z), Vector3(0.10, height - 0.36, 0.26), rib_mat)
	# Roof edge rails (visual trim)
	for side in [-1.0, 1.0]:
		add_decor_box(body, Vector3(side * (width * 0.5 - 0.08), height * 0.5 - 0.08, 0.0), Vector3(0.20, 0.20, length + 0.06), frame_mat)
	# Cargo doors at front/back
	var bar_mat := cached_mat("#c2cad0", 0.4, 0.75)
	for end_z in [-1.0, 1.0]:
		for bx in [-0.65, -0.25, 0.25, 0.65]:
			add_decor_box(body, Vector3(bx, 0.0, end_z * (length * 0.5 + 0.05)), Vector3(0.07, height - 0.45, 0.08), bar_mat)
	# Optional steel suspension cables going upward (for crane-suspended containers)
	if cables_up > 1.0:
		var cable_mat := cached_mat("#262d36", 0.45, 0.8)
		for cx in [-width * 0.42, width * 0.42]:
			for cz in [-length * 0.42, length * 0.42]:
				add_decor_cyl(body, Vector3(cx, height * 0.5 + cables_up * 0.5, cz), 0.06, 0.06, cables_up, cable_mat, Vector3.ZERO, 6)
	route_nodes.append({"pos": top_center, "r": minf(width, length) * 0.5, "kind": "container"})
	return body

func add_train_car(top_center: Vector3, length: float, width: float, height: float, hex: String, rot_y := 0.0) -> StaticBody3D:
	var body := add_solid_box(top_center - Vector3.UP * (height * 0.5), Vector3(width, height, length), hex, Vector3(0.0, rot_y, 0.0), 0.64, 0.28)
	var stripe_mat := cached_mat("#e8d39b", 0.65)
	var win_mat := cached_glow("#ffe9a6", "#ffb84d", 0.72)
	var dark_mat := cached_mat("#262c34", 0.55, 0.65)
	# Decorative side stripe + glowing cabin windows
	for side in [-1.0, 1.0]:
		add_decor_box(body, Vector3(side * (width * 0.5 + 0.04), -height * 0.18, 0.0), Vector3(0.08, 0.34, length - 0.2), stripe_mat)
		for w in 5:
			var wz := lerpf(-length * 0.36, length * 0.36, float(w) / 4.0)
			add_decor_box(body, Vector3(side * (width * 0.5 + 0.05), height * 0.12, wz), Vector3(0.08, 1.05, 1.35), win_mat)
	# Roof AC vents (low profile visual trim)
	for vz in [-length * 0.26, length * 0.26]:
		add_decor_box(body, Vector3(0.0, height * 0.5 + 0.09, vz), Vector3(width * 0.55, 0.18, 1.4), dark_mat)
	# Wheel bogies hanging underneath
	for bz in [-length * 0.32, length * 0.32]:
		add_decor_box(body, Vector3(0.0, -height * 0.5 - 0.45, bz), Vector3(width * 0.82, 0.7, 2.2), dark_mat)
		for wx in [-width * 0.45, width * 0.45]:
			add_decor_cyl(body, Vector3(wx, -height * 0.5 - 0.72, bz - 0.65), 0.46, 0.46, 0.22, dark_mat, Vector3(0, 0, 90), 12)
			add_decor_cyl(body, Vector3(wx, -height * 0.5 - 0.72, bz + 0.65), 0.46, 0.46, 0.22, dark_mat, Vector3(0, 0, 90), 12)
	route_nodes.append({"pos": top_center, "r": minf(width, length) * 0.5, "kind": "train"})
	return body

func add_floating_house(roof_top_center: Vector3, width: float, depth: float, wall_h: float, wall_hex: String, roof_hex: String, rot_y := 0.0) -> StaticBody3D:
	# Clean flat walkable rooftop terrace framed by a low cornice + cozy house walls underneath
	var body := add_solid_box(roof_top_center - Vector3.UP * (wall_h * 0.5), Vector3(width, wall_h, depth), wall_hex, Vector3(0.0, rot_y, 0.0), 0.84)
	var roof_mat := cached_mat(roof_hex, 0.78)
	var wood_mat := cached_mat("#6e472b", 0.86)
	var win_mat := cached_glow("#fff0b5", "#ffb647", 0.82)
	var rock_mat := cached_mat("#54626d", 0.90)
	# Rooftop tiled cap
	add_decor_box(body, Vector3(0.0, wall_h * 0.5 + 0.05, 0.0), Vector3(width + 0.55, 0.18, depth + 0.55), roof_mat)
	# Corner chimney on back corner (visual only)
	add_decor_box(body, Vector3(-width * 0.38, wall_h * 0.5 + 0.85, -depth * 0.38), Vector3(0.85, 1.7, 0.85), cached_mat("#8c4d3e", 0.88))
	# Glowing windows on all 4 facades
	for side in [-1.0, 1.0]:
		for wx in [-width * 0.24, width * 0.24]:
			add_decor_box(body, Vector3(wx, 0.35, side * (depth * 0.5 + 0.05)), Vector3(1.15, 1.35, 0.08), win_mat)
			add_decor_box(body, Vector3(wx, -0.38, side * (depth * 0.5 + 0.12)), Vector3(1.35, 0.16, 0.22), wood_mat)
		for wz in [-depth * 0.24, depth * 0.24]:
			add_decor_box(body, Vector3(side * (width * 0.5 + 0.05), 0.35, wz), Vector3(0.08, 1.35, 1.15), win_mat)
	# Floating rocky island underside beneath each house
	add_decor_cyl(body, Vector3(0.0, -wall_h * 0.5 - 1.5, 0.0), minf(width, depth) * 0.56, minf(width, depth) * 0.18, 3.0, rock_mat, Vector3.ZERO, 9)
	route_nodes.append({"pos": roof_top_center, "r": minf(width, depth) * 0.5, "kind": "house"})
	return body

func add_marble_column_platform(top_center: Vector3, radius: float, shaft_h := 9.0) -> StaticBody3D:
	var body := add_solid_cyl(top_center, radius, 1.6, "#ede7d9", "#d8cfb8")
	var marble := cached_mat("#e5decb", 0.72)
	var trim := cached_mat("#cfc4aa", 0.76)
	# Fluted ancient column shaft hanging beneath the capital
	add_decor_cyl(body, Vector3(0.0, -0.8 - shaft_h * 0.5, 0.0), radius * 0.62, radius * 0.52, shaft_h, marble, Vector3.ZERO, 12)
	add_decor_cyl(body, Vector3(0.0, -0.95, 0.0), radius * 0.92, radius * 0.70, 0.55, trim, Vector3.ZERO, 16)
	return body

func add_crystal_platform(top_center: Vector3, size: Vector3, hex: String, glow_hex: String, rot_y := 0.0) -> StaticBody3D:
	var body := add_solid_box(top_center - Vector3.UP * (size.y * 0.5), size, hex, Vector3(0.0, rot_y, 0.0), 0.38, 0.25)
	var edge := cached_glow(glow_hex, glow_hex, 0.95)
	# Glowing underside crystal point + thin perimeter trim
	add_decor_box(body, Vector3(0.0, size.y * 0.5 + 0.03, 0.0), Vector3(size.x - 0.3, 0.06, size.z - 0.3), edge)
	add_decor_cyl(body, Vector3(0.0, -size.y * 0.5 - 1.2, 0.0), minf(size.x, size.z) * 0.42, 0.18, 2.4, cached_mat(hex, 0.35, 0.3), Vector3.ZERO, 6)
	route_nodes.append({"pos": top_center, "r": minf(size.x, size.z) * 0.5, "kind": "crystal"})
	return body

# --- Interactive Helpers (using CustomCourse triggers & RPCs) ---------------

func place_checkpoint(pos: Vector3, title: String, radius := 3.0) -> void:
	spawn_object({"type": "checkpoint", "pos": vec3_to(pos), "radius": radius, "text": title})

func place_bounce(pos: Vector3, rot_deg: Vector3, power := 17.0, radius := 2.6, hex := "#36e0b8") -> void:
	spawn_object({"type": "bounce", "pos": vec3_to(pos), "rot": vec3_to(rot_deg), "radius": radius, "power": power, "color": hex})

func place_vent(pos: Vector3, rot_deg: Vector3, reach := 16.0, strength := 18.0, radius := 2.8) -> void:
	spawn_object({"type": "vent", "pos": vec3_to(pos), "rot": vec3_to(rot_deg), "reach": reach, "strength": strength, "radius": radius})

func place_ring(pos: Vector3, rot_deg: Vector3, radius := 4.4, boost := 10.0, hex := "#4ae8d8") -> void:
	spawn_object({"type": "ring", "pos": vec3_to(pos), "rot": vec3_to(rot_deg), "radius": radius, "boost": boost, "color": hex})

func place_mine(pos: Vector3, radius := 1.0) -> void:
	spawn_object({"type": "mine", "pos": vec3_to(pos), "radius": radius})

func place_sign(pos: Vector3, rot_deg: Vector3, caption: String) -> void:
	spawn_object({"type": "sign", "pos": vec3_to(pos), "rot": vec3_to(rot_deg), "text": caption})

func place_finish(pos: Vector3, title: String, radius := 4.2) -> void:
	spawn_object({"type": "finish", "pos": vec3_to(pos), "radius": radius, "text": title})

# --- World Construction -----------------------------------------------------

func build_world() -> void:
	build_zone1_harbor_dock()
	build_zone2_crane_and_railway()
	build_zone3_floating_town()
	build_zone4_sky_ruins()
	build_zone5_stratosphere_summit()
	build_landmarks_and_atmosphere()

# ============================================================================
# ZONE 1 (0 m -> 33.5 m): Harbor Dock & Shipping Containers
# ============================================================================
func build_zone1_harbor_dock() -> void:
	# Massive floating harbor pier directly below the tower so slips land dramatically on the dock
	var dock := add_platform(Vector3(0.0, 0.0, 0.0), Vector3(52.0, 3.0, 52.0), "#566470", 0.0, "#687884", false)
	# Tapered underside rock cliff beneath the dock
	add_decor_cyl(dock, Vector3(0.0, -7.5, 0.0), 26.0, 7.5, 12.0, cached_mat("#3b4652", 0.92), Vector3.ZERO, 12)
	# Warm timber pier promenade leading toward the container yard
	add_decor_box(dock, Vector3(0.0, 1.56, -8.0), Vector3(8.5, 0.12, 24.0), cached_mat("#946a42", 0.86))
	# Harbor bollards along edges
	var bollard_mat := cached_mat("#e0a838", 0.55, 0.35)
	for bx in [-22.0, -11.0, 11.0, 22.0]:
		for bz in [-22.0, 22.0]:
			add_decor_cyl(dock, Vector3(bx, 2.0, bz), 0.42, 0.52, 1.0, bollard_mat, Vector3.ZERO, 10)
	# Scenic decorative container stack on the dock's far right edge
	add_decor_box(dock, Vector3(-16.0, 3.5, 12.0), Vector3(5.0, 4.0, 10.0), cached_mat("#3b6e8c", 0.65, 0.2), Vector3(0, 14, 0))
	add_decor_box(dock, Vector3(-16.0, 7.5, 12.0), Vector3(4.8, 3.8, 9.6), cached_mat("#c95a3e", 0.65, 0.2), Vector3(0, -8, 0))

	route_nodes.append({"pos": Vector3(0.0, 0.0, 0.0), "r": 12.0, "kind": "spawn"})
	place_sign(Vector3(-4.8, 0.0, -4.5), Vector3(0.0, 24.0, 0.0), "ONLY UP · Башня в небо\nПоднимитесь на 180 м!\nE — связка · Space — прыжок/рывок")
	place_sign(Vector3(5.2, 0.0, -4.5), Vector3(0.0, -24.0, 0.0), "Справа — поток для связки\nПрямо — путь по контейнерам\nНе смотрите вниз!")

	# Approach: Wooden pallets -> cargo ramp -> Container 1
	add_platform(Vector3(0.0, 1.5, -10.5), Vector3(6.5, 1.5, 5.0), "#a87946", 0.0, "#c29258")
	add_ramp_between(Vector3(0.0, 1.5, -13.0), Vector3(0.0, 4.5, -21.0), 5.8, "#8c653c")
	add_shipping_container(Vector3(0.0, 4.5, -26.5), 11.0, 5.6, 4.5, "#c84b3e", 0.0)
	add_platform(Vector3(0.0, 6.0, -30.5), Vector3(5.2, 1.5, 4.2), "#b0824a", 0.0, "#c99a5d")

	# Spiral right (+X -> +Z) across colorful shipping containers & concrete pipe
	add_shipping_container(Vector3(7.5, 7.5, -31.0), 10.0, 5.4, 4.5, "#2d6f9e", 90.0)
	add_platform(Vector3(11.8, 9.0, -28.5), Vector3(4.8, 1.5, 4.8), "#b0824a", 0.0, "#c99a5d")
	add_shipping_container(Vector3(16.0, 10.5, -22.0), 11.0, 5.4, 4.5, "#d9a436", -22.0)

	# Giant concrete drainage pipe with flat top catwalk
	var pipe := add_platform(Vector3(19.5, 12.1, -13.0), Vector3(5.2, 1.8, 8.2), "#7e8991", -6.0, "#99a4ab")
	add_decor_cyl(pipe, Vector3(0.0, -1.2, 0.0), 2.1, 2.1, 8.0, cached_mat("#6d777f", 0.88), Vector3(90, 0, 0), 18)

	add_shipping_container(Vector3(20.5, 13.7, -3.5), 10.8, 5.6, 4.5, "#2f8a74", 0.0)
	add_ramp_between(Vector3(20.5, 13.7, 1.9), Vector3(20.5, 17.5, 10.5), 5.6, "#c9763c")
	add_platform(Vector3(18.5, 18.2, 14.8), Vector3(9.0, 1.2, 8.2), "#4e5c69", 0.0, "#d9a436")

	# Spring awning bounce pad + parallel steel girder stairs curving across +Z -> -X
	place_bounce(Vector3(15.5, 18.2, 16.5), Vector3(0.0, 0.0, 16.0), 17.5, 2.5, "#36e0b8")
	add_platform(Vector3(11.5, 19.8, 18.2), Vector3(5.6, 0.9, 5.4), "#5b6a78", 0.0, "#e0b044")
	add_platform(Vector3(5.2, 21.5, 19.6), Vector3(5.6, 0.9, 5.4), "#5b6a78", 0.0, "#e0b044")
	add_platform(Vector3(-1.2, 23.2, 20.0), Vector3(6.0, 0.9, 5.4), "#5b6a78", 0.0, "#e0b044")

	# Hanging orange cargo container suspended by 4 long steel cables from the crane jib above!
	add_shipping_container(Vector3(-8.8, 24.8, 18.4), 10.0, 5.4, 3.8, "#e06d38", 78.0, 48.0)

	add_platform(Vector3(-15.6, 26.5, 14.2), Vector3(5.6, 0.9, 5.6), "#5b6a78", 0.0, "#e0b044")
	add_shipping_container(Vector3(-19.5, 28.1, 6.6), 10.4, 5.6, 3.8, "#c84b3e", 0.0)
	add_ramp_between(Vector3(-19.5, 28.1, 1.4), Vector3(-19.5, 32.0, -7.2), 5.6, "#4d6b85")

	# Zone 2 Entry Deck: Crane Base
	add_platform(Vector3(-18.0, 33.5, -13.2), Vector3(13.0, 1.8, 11.8), "#4c5a67", 0.0, "#e8b339")
	place_checkpoint(Vector3(-18.0, 33.5, -13.2), "Зона 2 · Башенный кран (34 м)")

	# Zone 1 Co-op Chain Shortcut: Vent + 2 cyan boost rings from dock straight up toward Crane Deck
	add_solid_cyl(Vector3(9.5, 1.2, -14.0), 3.2, 1.2, "#3a4956", "", false)
	place_vent(Vector3(9.5, 1.3, -14.0), Vector3(0.0, 0.0, 18.0), 20.0, 19.5, 3.2)
	place_ring(Vector3(1.0, 14.0, -14.0), Vector3(32.0, 90.0, 0.0), 4.5, 11.0, "#4ae8d8")
	place_ring(Vector3(-9.5, 25.5, -13.5), Vector3(25.0, 90.0, 0.0), 4.5, 10.5, "#ffd859")
	place_mine(Vector3(-4.0, 20.5, -10.5), 1.0)

# ============================================================================
# ZONE 2 (33.5 m -> 73.8 m): Tower Crane & Floating Sky Railway
# ============================================================================
func build_zone2_crane_and_railway() -> void:
	place_sign(Vector3(-14.2, 33.5, -10.2), Vector3(0.0, -135.0, 0.0), "Башенный кран · 34 м\nВпереди небесные рельсы\nи парящие вагоны!")

	# Crane catwalk curving -Z -> +X
	add_platform(Vector3(-16.0, 35.2, -22.2), Vector3(6.6, 1.0, 6.4), "#596875", 0.0, "#e8b339")
	add_ramp_between(Vector3(-12.7, 35.2, -24.0), Vector3(-4.5, 38.8, -24.0), 5.6, "#cf9d2e")
	add_platform(Vector3(0.2, 40.0, -24.0), Vector3(7.4, 1.0, 5.6), "#4f5e6b", 0.0, "#e8b339")
	add_platform(Vector3(7.0, 41.7, -22.0), Vector3(6.2, 1.2, 6.0), "#c46c3b", -12.0, "#e08b55")
	add_platform(Vector3(13.6, 43.4, -18.0), Vector3(8.6, 1.4, 8.0), "#4a5a68", 0.0, "#e8b339")

	# Industrial bounce pad + parallel steel girder steps along +X
	place_bounce(Vector3(15.2, 43.4, -15.6), Vector3(-14.0, 0.0, 0.0), 17.5, 2.5, "#36e0b8")
	add_platform(Vector3(17.8, 45.1, -11.2), Vector3(5.6, 1.0, 5.6), "#526270", 0.0, "#e8b339")
	add_platform(Vector3(19.4, 46.8, -4.4), Vector3(5.6, 1.0, 5.6), "#526270", 0.0, "#e8b339")
	add_platform(Vector3(18.8, 48.5, 2.4), Vector3(6.6, 1.0, 6.4), "#526270", 0.0, "#e8b339")

	# Sky Railway Ramp 1 with rails & sleepers -> Floating Train Car 1 -> Bridge -> Train Car 2 -> Ramp 2
	add_ramp_between(Vector3(18.0, 48.5, 5.6), Vector3(15.0, 52.6, 15.8), 5.8, "#5d564e", true)
	add_train_car(Vector3(9.5, 54.1, 19.2), 11.4, 5.4, 4.2, "#2f6e5c", 76.0)
	add_platform(Vector3(0.6, 55.7, 20.6), Vector3(7.4, 1.0, 5.6), "#5d564e", 0.0, "#7a7064")
	add_train_car(Vector3(-8.4, 57.3, 19.4), 11.4, 5.4, 4.2, "#9e4438", 100.0)
	add_ramp_between(Vector3(-15.5, 57.3, 16.5), Vector3(-18.5, 61.5, 6.8), 5.8, "#5d564e", true)

	# Crane Counterweight & Jib Ascent back toward -Z -> +X
	add_platform(Vector3(-19.0, 63.1, 1.5), Vector3(7.2, 1.4, 7.2), "#5c6873", 0.0, "#e8b339")
	add_platform(Vector3(-19.0, 64.7, -5.8), Vector3(6.0, 1.0, 6.0), "#526270", 0.0, "#e8b339")
	add_platform(Vector3(-16.4, 66.3, -12.6), Vector3(6.0, 1.0, 6.0), "#526270", 0.0, "#e8b339")
	add_platform(Vector3(-12.0, 67.6, -17.6), Vector3(7.2, 1.2, 7.0), "#485866", 0.0, "#5ad9e8")

	# Updraft turbine + walkable crane-boom stepping stones
	place_vent(Vector3(-12.0, 67.7, -17.6), Vector3(0.0, 0.0, -24.0), 16.0, 18.5, 2.8)
	add_platform(Vector3(-5.8, 69.2, -19.5), Vector3(5.6, 1.0, 5.6), "#d9a436", 0.0, "#333c45")
	add_platform(Vector3(0.5, 70.8, -19.5), Vector3(5.6, 1.0, 5.6), "#d9a436", 0.0, "#333c45")
	add_platform(Vector3(6.6, 72.3, -17.2), Vector3(5.8, 1.0, 5.6), "#d9a436", 0.0, "#333c45")

	# Zone 3 Entry Plaza: Old Town Gate
	add_platform(Vector3(13.0, 73.8, -11.5), Vector3(13.0, 2.0, 12.6), "#7a807d", 0.0, "#5e9c6e")
	place_checkpoint(Vector3(13.0, 73.8, -11.5), "Зона 3 · Парящий город (74 м)")

	# Zone 2 Co-op Chain Shortcut: Vertical updraft column & boost rings from Operator Deck -> Old Town
	place_vent(Vector3(10.0, 43.5, -16.0), Vector3(0.0, 0.0, 0.0), 20.0, 20.0, 3.0)
	place_ring(Vector3(10.5, 55.5, -14.5), Vector3(75.0, 0.0, 0.0), 4.5, 11.0, "#4ae8d8")
	place_ring(Vector3(11.5, 66.5, -13.0), Vector3(70.0, 0.0, 0.0), 4.5, 11.0, "#ffd859")
	place_mine(Vector3(6.5, 61.0, -14.5), 1.0)
	place_mine(Vector3(15.0, 61.0, -14.5), 1.0)

# ============================================================================
# ZONE 3 (73.8 m -> 114.4 m): Floating Old Town & Rooftops
# ============================================================================
func build_zone3_floating_town() -> void:
	place_sign(Vector3(9.5, 73.8, -14.5), Vector3(0.0, 38.0, 0.0), "Парящий город · 74 м\nПрыгайте по крышам и тентам!\nДальше — за облака")

	# Rooftop climb spiraling +Z -> -X -> -Z
	add_floating_house(Vector3(16.8, 75.5, -2.0), 7.6, 7.6, 5.2, "#e8dcc4", "#c96b4b", 6.0)
	place_bounce(Vector3(16.8, 75.5, 0.2), Vector3(-14.0, 0.0, 0.0), 17.0, 2.4, "#ff7b54")
	add_platform(Vector3(16.8, 77.1, 5.8), Vector3(6.0, 0.9, 5.6), "#9c6d44", 0.0, "#b8875a")
	add_floating_house(Vector3(12.8, 78.8, 13.0), 8.2, 8.0, 5.4, "#678ba8", "#b85c44", -12.0)

	# Wooden rooftop ramp rising -X
	add_ramp_between(Vector3(8.6, 78.8, 16.4), Vector3(0.6, 82.4, 17.2), 5.6, "#9c6d44")
	add_floating_house(Vector3(-4.2, 83.9, 17.4), 8.6, 7.6, 5.4, "#e0b36a", "#a84c3e", 8.0)
	add_platform(Vector3(-11.6, 85.5, 14.8), Vector3(6.6, 1.2, 6.6), "#8a8e8a", 0.0, "#b59d74")
	add_floating_house(Vector3(-16.4, 87.2, 7.8), 7.8, 8.0, 5.4, "#749e7e", "#c96b4b", -8.0)
	add_ramp_between(Vector3(-17.8, 87.2, 3.6), Vector3(-17.8, 91.0, -5.4), 5.6, "#9c6d44")

	# Bell Tower Plaza with decorative stone archway framing the climb
	var bell_plaza := add_platform(Vector3(-16.2, 92.6, -11.4), Vector3(10.2, 1.6, 10.2), "#8c8f8a", 0.0, "#c9b592")
	var arch_mat := cached_mat("#d4c8b0", 0.82)
	var roof_mat := cached_mat("#b85842", 0.78)
	add_decor_box(bell_plaza, Vector3(-4.3, 4.8, 0.0), Vector3(1.1, 8.0, 1.4), arch_mat)
	add_decor_box(bell_plaza, Vector3(4.3, 4.8, 0.0), Vector3(1.1, 8.0, 1.4), arch_mat)
	add_decor_box(bell_plaza, Vector3(0.0, 9.2, 0.0), Vector3(10.2, 1.2, 2.0), arch_mat)
	add_decor_box(bell_plaza, Vector3(0.0, 10.2, 0.0), Vector3(11.0, 0.8, 2.6), roof_mat)

	add_floating_house(Vector3(-9.2, 94.3, -18.4), 8.0, 7.6, 5.6, "#deccb2", "#bd5c46", 15.0)
	add_platform(Vector3(-1.8, 96.0, -20.4), Vector3(6.0, 1.0, 6.0), "#9c6d44", 0.0, "#ba8b5e")
	add_platform(Vector3(5.0, 97.7, -19.2), Vector3(6.0, 1.0, 6.0), "#9c6d44", 0.0, "#ba8b5e")

	# Windmill Terrace + animated spinning wooden windmill beside it!
	add_platform(Vector3(11.5, 99.3, -15.2), Vector3(8.8, 1.4, 8.6), "#828a86", 0.0, "#5c966a")
	build_windmill(Vector3(18.5, 98.5, -18.5), -35.0)
	place_bounce(Vector3(13.0, 99.3, -12.6), Vector3(-16.0, 0.0, 0.0), 18.0, 2.5, "#ff7b54")

	# Sky Rooftop Stepping Stones -> Observatory Cottage -> Cloud Ramp
	add_platform(Vector3(15.4, 101.0, -7.8), Vector3(5.6, 1.0, 5.6), "#a8794b", 0.0, "#c79a69")
	add_platform(Vector3(16.4, 102.7, -1.2), Vector3(5.6, 1.0, 5.6), "#a8794b", 0.0, "#c79a69")
	add_platform(Vector3(14.8, 104.4, 5.2), Vector3(5.6, 1.0, 5.6), "#a8794b", 0.0, "#c79a69")
	add_floating_house(Vector3(9.8, 106.1, 11.4), 8.6, 8.0, 5.4, "#d9cfbe", "#4d7899", -18.0)
	add_ramp_between(Vector3(5.4, 106.1, 13.4), Vector3(-2.6, 109.7, 13.4), 5.6, "#9c6d44")
	add_platform(Vector3(-6.4, 111.3, 12.2), Vector3(6.2, 1.2, 6.0), "#b8b09c", 0.0, "#ded6c3")
	add_platform(Vector3(-12.2, 112.9, 7.6), Vector3(6.2, 1.2, 6.0), "#b8b09c", 0.0, "#ded6c3")

	# Zone 4 Entry Gate: Ancient Marble Ruins
	add_platform(Vector3(-14.0, 114.4, -1.2), Vector3(13.0, 2.0, 13.0), "#ded7c6", 0.0, "#f2ede0")
	place_checkpoint(Vector3(-14.0, 114.4, -1.2), "Зона 4 · Небесные руины (114 м)")

	# Zone 3 Co-op Chain Shortcut: Atrium spiral rings up through the village center
	place_vent(Vector3(3.0, 75.0, -4.0), Vector3(0.0, 0.0, 12.0), 22.0, 19.5, 3.2)
	place_ring(Vector3(-3.0, 90.0, -3.5), Vector3(65.0, 90.0, 0.0), 4.5, 11.0, "#4ae8d8")
	place_ring(Vector3(-8.5, 104.5, -2.5), Vector3(60.0, 90.0, 0.0), 4.5, 11.0, "#ffd859")
	place_mine(Vector3(-5.5, 97.0, 1.5), 1.0)

# ============================================================================
# ZONE 4 (114.4 m -> 152.2 m): Ancient Sky Ruins & Marble Colonnade
# ============================================================================
func build_zone4_sky_ruins() -> void:
	place_sign(Vector3(-10.5, 114.4, 2.5), Vector3(0.0, -145.0, 0.0), "Небесные руины · 114 м\nОблака остались внизу!\nВперёд по античным колоннам")

	# Decorative broken temple pillars flanking the Ruins Gate
	var ruins_mat := cached_mat("#ebe5d5", 0.74)
	for side in [-1.0, 1.0]:
		add_decor_cyl(self, Vector3(-14.0 + side * 5.6, 117.4, -6.5), 0.72, 0.82, 6.0, ruins_mat, Vector3.ZERO, 12)
	add_decor_box(self, Vector3(-14.0, 120.7, -6.5), Vector3(12.8, 0.9, 1.6), ruins_mat)

	# Marble Column Drums spiraling -Z -> +X -> +Z -> -X
	add_marble_column_platform(Vector3(-13.4, 116.1, -10.2), 3.4, 9.0)
	add_marble_column_platform(Vector3(-8.2, 117.8, -15.6), 3.3, 10.5)
	add_platform(Vector3(-0.8, 119.5, -17.0), Vector3(9.2, 1.2, 5.6), "#e5decb", 0.0, "#f5f0e1")
	add_marble_column_platform(Vector3(6.6, 121.2, -15.0), 3.3, 10.0)
	add_marble_column_platform(Vector3(12.0, 122.9, -9.4), 3.4, 9.5)

	# Marble Stair Ramp 1 rising +Z -> Sun Sanctuary Terrace
	add_ramp_between(Vector3(14.2, 122.9, -6.0), Vector3(14.2, 126.7, 2.8), 5.6, "#dfd7c3")
	add_platform(Vector3(12.2, 128.2, 9.0), Vector3(10.0, 1.6, 9.4), "#e5decb", 0.0, "#e6c773")
	place_bounce(Vector3(10.0, 128.2, 11.4), Vector3(0.0, 0.0, 14.0), 18.5, 2.5, "#36e0b8")

	# Back half of Marble Colonnade -> Updraft Ruin Fountain
	add_marble_column_platform(Vector3(5.2, 129.9, 14.4), 3.3, 10.0)
	add_marble_column_platform(Vector3(-2.2, 131.6, 15.4), 3.3, 11.0)
	add_platform(Vector3(-9.5, 133.3, 12.0), Vector3(8.6, 1.2, 6.4), "#e5decb", 26.0, "#f5f0e1")
	add_marble_column_platform(Vector3(-14.0, 135.0, 5.2), 3.3, 9.5)

	# Updraft Ruin Fountain + walkable ascending marble slabs
	add_solid_cyl(Vector3(-14.4, 136.7, -2.0), 4.0, 1.5, "#dfd7c3", "#64e8de")
	place_vent(Vector3(-14.4, 136.8, -2.0), Vector3(-16.0, 0.0, -14.0), 19.0, 19.5, 3.0)
	add_platform(Vector3(-11.4, 138.4, -9.0), Vector3(5.6, 1.1, 5.6), "#e8e1cf", 0.0, "#f7f3e8")
	add_platform(Vector3(-5.4, 140.1, -13.6), Vector3(5.6, 1.1, 5.6), "#e8e1cf", 0.0, "#f7f3e8")
	add_platform(Vector3(1.6, 141.8, -14.4), Vector3(5.6, 1.1, 5.6), "#e8e1cf", 0.0, "#f7f3e8")
	add_platform(Vector3(8.0, 143.5, -11.4), Vector3(5.6, 1.1, 5.6), "#e8e1cf", 0.0, "#f7f3e8")
	add_ramp_between(Vector3(11.4, 143.5, -8.4), Vector3(11.4, 147.3, 0.4), 5.6, "#dfd7c3")
	add_platform(Vector3(10.0, 148.9, 6.0), Vector3(6.2, 1.2, 6.0), "#e8e1cf", 0.0, "#75e6ff")
	add_platform(Vector3(4.4, 150.6, 11.0), Vector3(6.2, 1.2, 6.0), "#e8e1cf", 0.0, "#75e6ff")

	# Zone 5 Entry Pad: Stratosphere Launch Pad
	add_platform(Vector3(-4.0, 152.2, 12.2), Vector3(13.0, 2.0, 12.2), "#37466e", 0.0, "#6de6ff")
	place_checkpoint(Vector3(-4.0, 152.2, 12.2), "Зона 5 · Стратосфера (152 м)")

	# Floating decorative marble obelisks hovering outside the colonnade
	for ob_def in [
		{"pos": Vector3(-24.0, 126.0, -14.0), "phase": 0.4},
		{"pos": Vector3(24.0, 134.0, -4.0), "phase": 1.9},
		{"pos": Vector3(18.0, 144.0, 18.0), "phase": 3.5},
		{"pos": Vector3(-22.0, 146.0, 14.0), "phase": 5.0},
	]:
		var ob := Node3D.new()
		ob.position = ob_def.pos
		add_child(ob)
		add_decor_box(ob, Vector3.ZERO, Vector3(2.2, 11.0, 2.2), ruins_mat)
		add_decor_cyl(ob, Vector3(0.0, 6.6, 0.0), 0.05, 1.55, 2.4, cached_glow("#ffd86b", "#ffae2b", 0.75), Vector3.ZERO, 4)
		obelisks.append({"node": ob, "base_y": ob_def.pos.y, "phase": ob_def.phase})

	# Zone 4 Co-op Chain Shortcut: Center sky well boost rings
	place_ring(Vector3(0.0, 127.0, 0.0), Vector3(80.0, 0.0, 0.0), 4.6, 11.5, "#4ae8d8")
	place_ring(Vector3(-1.5, 140.0, 4.5), Vector3(72.0, 0.0, 0.0), 4.6, 11.5, "#ffd859")
	place_mine(Vector3(4.5, 134.0, 2.5), 1.0)
	place_mine(Vector3(-5.0, 134.0, 2.5), 1.0)

# ============================================================================
# ZONE 5 (152.2 m -> 180.0 m): Stratosphere & Celestial Summit
# ============================================================================
func build_zone5_stratosphere_summit() -> void:
	place_sign(Vector3(-0.5, 152.2, 8.2), Vector3(0.0, 180.0, 0.0), "Стратосфера · 152 м\nФинальные 28 метров!\nКорона неба уже рядом")

	# Shimmering crystal spiral climbing around the celestial spire
	add_crystal_platform(Vector3(-10.6, 153.8, 7.0), Vector3(5.6, 1.0, 5.6), "#3c548a", "#66e8ff")
	add_crystal_platform(Vector3(-12.8, 155.5, 0.0), Vector3(5.6, 1.0, 5.6), "#445896", "#66e8ff")
	add_ramp_between(Vector3(-11.8, 155.5, -2.8), Vector3(-9.2, 159.3, -11.0), 5.4, "#4b5ca0")
	add_crystal_platform(Vector3(-3.8, 160.8, -13.6), Vector3(8.6, 1.2, 7.6), "#4c549c", "#ffd86b")
	place_bounce(Vector3(-1.0, 160.8, -13.6), Vector3(0.0, 0.0, -14.0), 18.5, 2.5, "#ffd86b")

	add_crystal_platform(Vector3(3.8, 162.4, -12.4), Vector3(5.6, 1.0, 5.6), "#5456a6", "#7be8ff")
	add_crystal_platform(Vector3(9.4, 164.1, -7.8), Vector3(5.6, 1.0, 5.6), "#5e54ad", "#7be8ff")
	add_crystal_platform(Vector3(11.6, 165.8, -1.0), Vector3(5.6, 1.0, 5.6), "#6852b5", "#a98aff")
	add_crystal_platform(Vector3(10.0, 167.5, 5.8), Vector3(5.6, 1.0, 5.6), "#7052bd", "#a98aff")

	add_ramp_between(Vector3(7.2, 167.5, 8.6), Vector3(-1.4, 171.3, 10.2), 5.4, "#6757b8")
	# Flanking mines outside the bridge edge for atmosphere without blocking solo walkers
	place_mine(Vector3(3.0, 171.8, 4.4), 1.0)
	place_mine(Vector3(3.0, 171.8, 14.8), 1.0)

	add_crystal_platform(Vector3(-6.2, 172.8, 9.6), Vector3(5.8, 1.0, 5.6), "#6354b8", "#ffd86b")
	add_crystal_platform(Vector3(-11.4, 174.5, 4.4), Vector3(5.8, 1.0, 5.6), "#5c57ba", "#ffd86b")
	add_crystal_platform(Vector3(-13.2, 176.2, -2.4), Vector3(5.8, 1.0, 5.6), "#525ec2", "#66e8ff")
	add_crystal_platform(Vector3(-11.2, 177.9, -9.2), Vector3(6.0, 1.0, 5.8), "#4c66c9", "#66e8ff")

	# Grand Final Golden Ramp leading right onto the 180m Summit Observatory!
	add_ramp_between(Vector3(-8.4, 177.9, -11.4), Vector3(-2.0, 180.0, -9.8), 5.8, "#d9ae45")

	# Co-op Chain Rocket Finale: Central golden updraft & ring shaft straight to the Summit
	add_solid_cyl(Vector3(0.0, 158.0, 0.0), 3.4, 1.2, "#35456b", "#ffd86b", false)
	place_vent(Vector3(0.0, 158.1, 0.0), Vector3(0.0, 0.0, 0.0), 22.0, 21.0, 3.2)
	place_ring(Vector3(0.0, 168.5, 0.0), Vector3(90.0, 0.0, 0.0), 4.6, 12.0, "#ffd859")

	# THE SUMMIT — 180m Celestial Observatory Platform
	var summit := add_solid_cyl(Vector3(0.0, SUMMIT_Y, 0.0), 10.6, 2.4, "#2d3556", "#ffd86b")
	# Underside golden spire crystal cone
	add_decor_cyl(summit, Vector3(0.0, -4.8, 0.0), 9.6, 0.8, 7.2, cached_mat("#3b446e", 0.45, 0.35), Vector3.ZERO, 16)
	# 6 decorative golden observatory pillars around the outer rim (wide gaps between them)
	var gold_mat := cached_glow("#ffe27a", "#ffb432", 0.65)
	for i in 6:
		var ang := TAU * float(i) / 6.0 + 0.52
		var p := Vector3(cos(ang) * 9.5, 4.2, sin(ang) * 9.5)
		add_decor_cyl(summit, p, 0.35, 0.52, 6.2, cached_mat("#e8dfc8", 0.55), Vector3.ZERO, 10)
		add_decor_cyl(summit, p + Vector3.UP * 3.3, 0.55, 0.55, 0.55, gold_mat, Vector3.ZERO, 12)

	place_finish(Vector3(0.0, SUMMIT_Y, 0.0), "★ ВЕРШИНА ONLY UP · 180 М! ★", 4.2)
	place_sign(Vector3(5.2, SUMMIT_Y, 5.2), Vector3(0.0, -135.0, 0.0), "ВЕРШИНА ПОКОРЕНА!\nВысота: 180 метров\nОглянитесь вниз на весь путь!")

	# Giant rotating Celestial Astrolabe Rings surrounding the Summit (visible from the ground!)
	var ring_specs := [
		{"r": 14.5, "tube": 0.42, "rot": Vector3(22, 0, 15), "axis": Vector3.UP, "rate": 0.28, "col": "#ffd86b", "emit": "#ffaa24"},
		{"r": 17.8, "tube": 0.36, "rot": Vector3(-34, 40, -18), "axis": Vector3.RIGHT, "rate": -0.22, "col": "#62f0e6", "emit": "#32d4cc"},
		{"r": 21.2, "tube": 0.30, "rot": Vector3(60, -25, 30), "axis": Vector3.FORWARD, "rate": 0.16, "col": "#d6a4ff", "emit": "#9b5eff"},
	]
	for spec in ring_specs:
		var holder := Node3D.new()
		holder.position = Vector3(0.0, SUMMIT_Y + 3.5, 0.0)
		holder.rotation_degrees = spec.rot
		add_child(holder)
		var torus := TorusMesh.new()
		torus.inner_radius = float(spec.r) - float(spec.tube)
		torus.outer_radius = float(spec.r)
		torus.rings = 40
		torus.ring_segments = 10
		torus.material = cached_glow(str(spec.col), str(spec.emit), 1.05)
		add_mesh(holder, torus)
		spinners.append({"node": holder, "axis": spec.axis, "rate": float(spec.rate)})

# ============================================================================
# Landmarks & Atmosphere (Tower Crane, Sky Windmill, Multi-Layer Cloud Sea)
# ============================================================================
func build_landmarks_and_atmosphere() -> void:
	build_tower_crane(Vector3(-27.5, 0.0, -17.5), 76.0)
	build_cloud_layers()

func build_tower_crane(base_pos: Vector3, height: float) -> void:
	var crane := Node3D.new()
	crane.position = base_pos
	add_child(crane)

	var yellow := cached_mat("#e8b339", 0.52, 0.38)
	var dark := cached_mat("#2c343d", 0.58, 0.55)
	var glass := cached_glow("#9ce8ff", "#48b8e0", 0.55)
	var half := 1.45

	# Concrete crane footing
	add_decor_box(crane, Vector3(0.0, 1.2, 0.0), Vector3(6.2, 2.4, 6.2), cached_mat("#68727a", 0.90))
	# 4 corner steel mast columns
	for sx in [-half, half]:
		for sz in [-half, half]:
			add_decor_box(crane, Vector3(sx, height * 0.5, sz), Vector3(0.38, height, 0.38), yellow)
	# Cross-bracing rings every 4.5 meters
	var rungs := int(height / 4.5)
	for i in range(1, rungs):
		var y := float(i) * 4.5
		add_decor_box(crane, Vector3(0.0, y, half), Vector3(half * 2.0, 0.24, 0.24), yellow)
		add_decor_box(crane, Vector3(0.0, y, -half), Vector3(half * 2.0, 0.24, 0.24), yellow)
		add_decor_box(crane, Vector3(half, y, 0.0), Vector3(0.24, 0.24, half * 2.0), yellow)
		add_decor_box(crane, Vector3(-half, y, 0.0), Vector3(0.24, 0.24, half * 2.0), yellow)

	# Operator cab near top of crane
	add_decor_box(crane, Vector3(2.4, height - 3.0, 0.0), Vector3(2.8, 3.2, 2.8), yellow)
	add_decor_box(crane, Vector3(3.4, height - 2.6, 0.0), Vector3(1.1, 1.9, 2.4), glass)

	# Crane jib arm extending across the tower directly above the hanging orange container
	var jib := Node3D.new()
	jib.position = Vector3(0.0, height, 0.0)
	jib.rotation_degrees = Vector3(0.0, -62.5, 0.0)
	crane.add_child(jib)
	add_decor_box(jib, Vector3(18.0, 0.0, 0.0), Vector3(54.0, 2.0, 2.4), yellow)
	# Counterweight block at back of jib
	add_decor_box(jib, Vector3(-11.5, -0.4, 0.0), Vector3(6.5, 3.0, 3.4), dark)
	# Apex mast peak + stay cables
	add_decor_cyl(jib, Vector3(0.0, 5.2, 0.0), 0.25, 1.5, 9.0, yellow, Vector3.ZERO, 4)

func build_windmill(base_pos: Vector3, yaw_deg: float) -> void:
	var mill := Node3D.new()
	mill.position = base_pos
	mill.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	add_child(mill)

	add_decor_cyl(mill, Vector3(0.0, 5.0, 0.0), 2.1, 3.4, 10.5, cached_mat("#dfd4be", 0.85), Vector3.ZERO, 12)
	add_decor_cyl(mill, Vector3(0.0, 11.4, 0.0), 0.25, 2.5, 2.8, cached_mat("#b5553e", 0.78), Vector3.ZERO, 12)
	add_decor_cyl(mill, Vector3(0.0, -2.0, 0.0), 3.6, 0.9, 4.2, cached_mat("#54626d", 0.90), Vector3.ZERO, 9)

	var hub := Node3D.new()
	hub.position = Vector3(0.0, 8.8, 2.45)
	mill.add_child(hub)
	var wood := cached_mat("#6e472b", 0.85)
	var sail := cached_mat("#f5efe0", 0.90)
	add_decor_cyl(hub, Vector3.ZERO, 0.45, 0.45, 0.8, wood, Vector3(90, 0, 0), 10)
	for i in 4:
		var blade := Node3D.new()
		blade.rotation.z = float(i) * PI * 0.5
		hub.add_child(blade)
		add_decor_box(blade, Vector3(0.0, 3.4, 0.0), Vector3(0.28, 6.8, 0.18), wood)
		add_decor_box(blade, Vector3(0.55, 3.9, 0.05), Vector3(1.15, 5.2, 0.08), sail)
	spinners.append({"node": hub, "axis": Vector3.FORWARD, "rate": 0.65})

func build_cloud_layers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90421
	var cloud_light := cached_mat("#f4f8fc", 0.96)
	var cloud_warm := cached_mat("#fae6d8", 0.96)
	var cloud_dusk := cached_mat("#d4c8e6", 0.95)

	# 3 altitude bands of drifting stylized clouds framing the vertical climb
	var bands := [
		{"y_min": 42.0, "y_max": 68.0,  "r_min": 36.0, "r_max": 66.0, "count": 10, "scale": 3.0, "mat": cloud_light},
		{"y_min": 96.0, "y_max": 116.0, "r_min": 28.0, "r_max": 64.0, "count": 16, "scale": 3.8, "mat": cloud_warm},
		{"y_min": 144.0,"y_max": 166.0, "r_min": 32.0, "r_max": 68.0, "count": 10, "scale": 3.2, "mat": cloud_dusk},
	]
	for band in bands:
		for i in int(band.count):
			var ang := TAU * float(i) / float(band.count) + rng.randf_range(-0.22, 0.22)
			var rad := rng.randf_range(float(band.r_min), float(band.r_max))
			var y := rng.randf_range(float(band.y_min), float(band.y_max))
			var scl := float(band.scale) * rng.randf_range(0.75, 1.35)
			var cl := Node3D.new()
			cl.position = Vector3(cos(ang) * rad, y, sin(ang) * rad)
			add_child(cl)
			for puff in [
				{"o": Vector3(-1.35, -0.12, 0.0), "r": 1.12},
				{"o": Vector3(0.0, 0.25, 0.0), "r": 1.52},
				{"o": Vector3(1.38, -0.06, 0.16), "r": 1.08},
			]:
				var sp := SphereMesh.new()
				sp.radius = float(puff.r) * scl
				sp.height = float(puff.r) * 1.35 * scl
				sp.radial_segments = 8
				sp.rings = 4
				sp.material = band.mat
				add_mesh(cl, sp, puff.o * scl)
			clouds.append({
				"node": cl,
				"base_x": cl.position.x,
				"base_y": cl.position.y,
				"phase": rng.randf() * TAU,
				"speed": rng.randf_range(0.14, 0.28),
				"amp": rng.randf_range(3.5, 7.5),
			})
