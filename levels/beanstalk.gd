extends "res://levels/only_up.gd"

## Only Up: Стебель (Sky Beanstalk) — 200m vertical co-op & solo climb around
## a colossal twisting emerald beanstalk through 5 fairytale & clockwork zones:
##   Zone 1 (0–40 m):   Теплица и корни
##   Zone 2 (40–84 m):  Листья гиганта
##   Zone 3 (84–128 m): Небесный механизм
##   Zone 4 (128–168 m): Облачный замок
##   Zone 5 (168–200 m): Золотая корона великана

const BEANSTALK_SUMMIT_Y := 200.0

const BEANSTALK_ZONES := [
	{"y": 0.0,   "name": "Теплица и корни",    "color": Color("#52e89c")},
	{"y": 39.0,  "name": "Листья гиганта",     "color": Color("#8cf562")},
	{"y": 83.0,  "name": "Небесный механизм",  "color": Color("#ffbe55")},
	{"y": 127.0, "name": "Облачный замок",     "color": Color("#80d4ff")},
	{"y": 167.0, "name": "Золотая корона",     "color": Color("#ffe66d")},
	{"y": 198.0, "name": "Трон великана",      "color": Color("#fff29c")},
]

func _init() -> void:
	summit_y = BEANSTALK_SUMMIT_Y
	zones = BEANSTALK_ZONES
	hud_title = "СТЕБЕЛЬ"

# --- Dynamic Vertical Atmosphere (Lush Morning -> Golden Canopy -> Azure Dusk -> Aurora Gold) ---

func update_dynamic_sky(altitude: float) -> void:
	if not sky_mat_ref or not env_ref:
		return
	var t := clampf(altitude / summit_y, 0.0, 1.0)
	if absf(t - current_sky_t) < 0.002:
		return
	current_sky_t = t

	var top_c: Color
	var hor_c: Color
	var fog_c: Color
	var sun_c: Color
	var amb_c: Color
	var sun_e: float

	if t < 0.35:
		var k := t / 0.35
		top_c = Color(0.36, 0.72, 0.96).lerp(Color(0.24, 0.58, 0.88), k)
		hor_c = Color(0.62, 0.88, 0.96).lerp(Color(0.84, 0.92, 0.78), k)
		fog_c = Color(0.56, 0.84, 0.94).lerp(Color(0.76, 0.88, 0.78), k)
		sun_c = Color(1.00, 0.97, 0.88).lerp(Color(1.00, 0.92, 0.72), k)
		amb_c = Color(0.82, 0.95, 0.92).lerp(Color(0.92, 0.94, 0.82), k)
		sun_e = lerpf(1.36, 1.46, k)
	elif t < 0.70:
		var k := (t - 0.35) / 0.35
		top_c = Color(0.24, 0.58, 0.88).lerp(Color(0.16, 0.32, 0.68), k)
		hor_c = Color(0.84, 0.92, 0.78).lerp(Color(0.98, 0.74, 0.58), k)
		fog_c = Color(0.76, 0.88, 0.78).lerp(Color(0.88, 0.72, 0.68), k)
		sun_c = Color(1.00, 0.92, 0.72).lerp(Color(1.00, 0.82, 0.62), k)
		amb_c = Color(0.92, 0.94, 0.82).lerp(Color(0.90, 0.82, 0.90), k)
		sun_e = lerpf(1.46, 1.52, k)
	else:
		var k := (t - 0.70) / 0.30
		top_c = Color(0.16, 0.32, 0.68).lerp(Color(0.05, 0.14, 0.30), k)
		hor_c = Color(0.98, 0.74, 0.58).lerp(Color(0.32, 0.76, 0.72), k)
		fog_c = Color(0.88, 0.72, 0.68).lerp(Color(0.24, 0.54, 0.58), k)
		sun_c = Color(1.00, 0.82, 0.62).lerp(Color(1.00, 0.94, 0.76), k)
		amb_c = Color(0.90, 0.82, 0.90).lerp(Color(0.72, 0.94, 0.88), k)
		sun_e = lerpf(1.52, 1.32, k)

	sky_mat_ref.sky_top_color = top_c
	sky_mat_ref.sky_horizon_color = hor_c
	sky_mat_ref.ground_horizon_color = hor_c.darkened(0.12)
	sky_mat_ref.ground_bottom_color = top_c.darkened(0.38)
	env_ref.fog_light_color = fog_c
	env_ref.ambient_light_color = amb_c
	env_ref.glow_intensity = lerpf(0.46, 0.78, t)
	Graphics.sync_dynamic_atmosphere(env_ref, sky_mat_ref)
	if sun_ref:
		sun_ref.light_color = sun_c
		sun_ref.light_energy = sun_e

# --- Themed Architecture Builders -------------------------------------------

func cached_gloss(hex: String, roughness := 0.14, metallic := 0.25) -> StandardMaterial3D:
	var key := "GL_%s_%.2f_%.2f" % [hex, roughness, metallic]
	if mat_cache.has(key):
		return mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.html(hex)
	m.roughness = roughness
	m.metallic = metallic
	m.metallic_specular = 0.85
	m.rim_enabled = true
	m.rim = 0.28
	m.rim_tint = 0.5
	mat_cache[key] = m
	return m

func add_giant_mushroom(top_center: Vector3, radius: float, cap_hex: String, spot_hex := "#fff4d9", stem_h := 5.5) -> StaticBody3D:
	var body := add_solid_cyl(top_center, radius, 1.25, cap_hex, "", true)
	var stem_mat := cached_mat("#ebe0c8", 0.82)
	var gill_mat := cached_mat("#d8c29e", 0.86)
	var spot_mat := cached_glow(spot_hex, spot_hex, 0.35)
	# Stem & fluted gills beneath the cap
	add_decor_cyl(body, Vector3(0.0, -0.62 - stem_h * 0.5, 0.0), radius * 0.34, radius * 0.44, stem_h, stem_mat, Vector3.ZERO, 12)
	add_decor_cyl(body, Vector3(0.0, -0.78, 0.0), radius * 0.92, radius * 0.36, 0.65, gill_mat, Vector3.ZERO, 16)
	# Glowing spots scattered on cap rim
	for i in 6:
		var ang := TAU * float(i) / 6.0 + top_center.y * 0.2
		var rr := radius * 0.62
		add_decor_cyl(body, Vector3(cos(ang) * rr, 0.64, sin(ang) * rr), 0.42, 0.48, 0.08, spot_mat, Vector3.ZERO, 8)
	return body

func add_giant_leaf(top_center: Vector3, size: Vector3, hex := "#2f9452", rot_y := 0.0) -> StaticBody3D:
	var body := add_solid_box(top_center - Vector3.UP * (size.y * 0.5), size, hex, Vector3(0.0, rot_y, 0.0), 0.62, 0.05)
	var vein := cached_mat("#65d46e", 0.55)
	var dark := cached_mat("#1e6939", 0.72)
	# Central leaf vein + angled ribs + pointed leaf tip
	add_decor_box(body, Vector3(0.0, size.y * 0.5 + 0.04, 0.0), Vector3(0.32, 0.08, size.z * 0.92), vein)
	for vz in [-size.z * 0.25, 0.0, size.z * 0.25]:
		add_decor_box(body, Vector3(-size.x * 0.22, size.y * 0.5 + 0.03, vz), Vector3(size.x * 0.44, 0.06, 0.18), vein, Vector3(0.0, 22.0, 0.0))
		add_decor_box(body, Vector3(size.x * 0.22, size.y * 0.5 + 0.03, vz), Vector3(size.x * 0.44, 0.06, 0.18), vein, Vector3(0.0, -22.0, 0.0))
	add_decor_cyl(body, Vector3(0.0, -size.y * 0.5 - 0.32, 0.0), minf(size.x, size.z) * 0.46, minf(size.x, size.z) * 0.18, 0.7, dark, Vector3.ZERO, 8)
	route_nodes.append({"pos": top_center, "r": minf(size.x, size.z) * 0.5, "kind": "leaf"})
	return body

func add_blossom_pad(top_center: Vector3, radius: float, petal_hex := "#ff8fa3", core_hex := "#ffe275") -> StaticBody3D:
	var body := add_solid_cyl(top_center, radius, 1.15, "#2b7a48", "", true)
	var petal := cached_mat(petal_hex, 0.58)
	var core := cached_glow(core_hex, core_hex, 0.65)
	add_decor_cyl(body, Vector3(0.0, 0.59, 0.0), radius * 0.45, radius * 0.45, 0.10, core, Vector3.ZERO, 16)
	for i in 8:
		var ang := TAU * float(i) / 8.0
		var pos := Vector3(cos(ang) * radius * 0.85, 0.50, sin(ang) * radius * 0.85)
		add_decor_box(body, pos, Vector3(radius * 0.48, 0.22, radius * 0.62), petal, Vector3(0.0, -rad_to_deg(ang), 0.0))
	return body

func add_clockwork_gear(top_center: Vector3, radius: float, hex := "#c9963e") -> StaticBody3D:
	var body := add_solid_cyl(top_center, radius, 1.2, hex, "#e8be66", true)
	var brass := cached_gloss("#b37f2e", 0.28, 0.78)
	var hub := cached_gloss("#475563", 0.35, 0.72)
	var glow := cached_glow("#ffcf66", "#ff9d2b", 0.75)
	# Perimeter gear teeth + underside axle hub
	for i in 12:
		var ang := TAU * float(i) / 12.0
		var p := Vector3(cos(ang) * (radius + 0.28), 0.0, sin(ang) * (radius + 0.28))
		add_decor_box(body, p, Vector3(0.72, 1.05, 0.68), brass, Vector3(0.0, -rad_to_deg(ang), 0.0))
	add_decor_cyl(body, Vector3(0.0, 0.62, 0.0), radius * 0.30, radius * 0.30, 0.10, glow, Vector3.ZERO, 14)
	add_decor_cyl(body, Vector3(0.0, -1.6, 0.0), radius * 0.42, radius * 0.22, 2.2, hub, Vector3.ZERO, 12)
	return body

func add_castle_turret(top_center: Vector3, radius: float, shaft_h := 8.5, roof_hex := "#3e78b5") -> StaticBody3D:
	var body := add_solid_cyl(top_center, radius, 1.6, "#ede8dc", "#d6ccb8", true)
	var stone := cached_mat("#dfd8c8", 0.78)
	var blue := cached_gloss(roof_hex, 0.36, 0.18)
	var win := cached_glow("#ffe99c", "#ffba42", 0.85)
	# Cylindrical stone tower shaft + decorative blue corbel + stained-glass lantern slots
	add_decor_cyl(body, Vector3(0.0, -0.8 - shaft_h * 0.5, 0.0), radius * 0.84, radius * 0.68, shaft_h, stone, Vector3.ZERO, 14)
	add_decor_cyl(body, Vector3(0.0, -0.8 - shaft_h - 1.1, 0.0), radius * 0.68, 0.25, 2.4, blue, Vector3.ZERO, 12)
	for i in 4:
		var ang := TAU * float(i) / 4.0 + 0.4
		add_decor_box(body, Vector3(cos(ang) * (radius * 0.85), -3.2, sin(ang) * (radius * 0.85)), Vector3(0.65, 1.6, 0.18), win, Vector3(0.0, -rad_to_deg(ang) + 90.0, 0.0))
	return body

func add_golden_prism(top_center: Vector3, size: Vector3, hex := "#468a78", glow_hex := "#ffe275", rot_y := 0.0) -> StaticBody3D:
	var body := add_solid_box(top_center - Vector3.UP * (size.y * 0.5), size, hex, Vector3(0.0, rot_y, 0.0), 0.22, 0.38)
	var edge := cached_glow(glow_hex, glow_hex, 1.05)
	var crystal := cached_gloss(hex, 0.14, 0.45)
	add_decor_box(body, Vector3(0.0, size.y * 0.5 + 0.03, 0.0), Vector3(size.x - 0.32, 0.07, size.z - 0.32), edge)
	add_decor_cyl(body, Vector3(0.0, -size.y * 0.5 - 1.5, 0.0), minf(size.x, size.z) * 0.44, 0.15, 3.0, crystal, Vector3.ZERO, 6)
	route_nodes.append({"pos": top_center, "r": minf(size.x, size.z) * 0.5, "kind": "prism"})
	return body

# --- World Construction -----------------------------------------------------

func build_world() -> void:
	build_central_beanstalk()
	build_zone1_greenhouse_roots()
	build_zone2_giant_leaves()
	build_zone3_sky_clockwork()
	build_zone4_cloud_castle()
	build_zone5_golden_crown()
	build_beanstalk_atmosphere()

# ============================================================================
# Colossal Central Helical Beanstalk (0 m -> 200 m)
# ============================================================================
func build_central_beanstalk() -> void:
	var stalk_a := cached_mat("#267542", 0.72)
	var stalk_b := cached_mat("#34914f", 0.68)
	var vine_glow := cached_glow("#7eff9e", "#3de070", 0.55)
	var bark := cached_mat("#4e3b2b", 0.88)

	# 3 massive arched root buttresses framing the spawn garden without blocking (0, 0, 0)
	for i in 3:
		var ang := TAU * float(i) / 3.0 + 0.55
		var root_base := Vector3(cos(ang) * 11.0, 2.0, sin(ang) * 11.0)
		var root_top := Vector3(cos(ang) * 3.0, 18.0, sin(ang) * 3.0)
		var mid := (root_base + root_top) * 0.5
		var axis := (root_top - root_base).normalized()
		var seg := add_decor_cyl(self, mid, 1.5, 2.5, root_base.distance_to(root_top), bark if i == 0 else stalk_a, Vector3.ZERO, 10)
		seg.quaternion = Quaternion(Vector3.UP, axis)

	# Double-helix twisting central vine from y = 16 m up to y = 192 m
	var steps := 36
	var prev_a := Vector3(3.4, 16.0, 0.0)
	var prev_b := Vector3(-3.4, 16.0, 0.0)
	for i in range(1, steps + 1):
		var f := float(i) / float(steps)
		var y := lerpf(16.0, 192.0, f)
		var ang := f * TAU * 4.5
		var rad := lerpf(3.4, 2.2, f)
		var cur_a := Vector3(cos(ang) * rad, y, sin(ang) * rad)
		var cur_b := Vector3(cos(ang + PI) * rad, y, sin(ang + PI) * rad)
		var thick := lerpf(1.65, 1.15, f)
		for pair in [[prev_a, cur_a, stalk_a], [prev_b, cur_b, stalk_b]]:
			var p0: Vector3 = pair[0]
			var p1: Vector3 = pair[1]
			var len := p0.distance_to(p1) + 0.5
			var seg := add_decor_cyl(self, (p0 + p1) * 0.5, thick * 0.95, thick, len, pair[2], Vector3.ZERO, 9)
			seg.quaternion = Quaternion(Vector3.UP, (p1 - p0).normalized())
		# Periodic glowing sap-rings & outward curling tendrils along the trunk
		if i % 4 == 0:
			add_decor_cyl(self, Vector3(0.0, y, 0.0), rad + 0.45, rad + 0.45, 0.45, vine_glow, Vector3.ZERO, 14)
		prev_a = cur_a
		prev_b = cur_b

# ============================================================================
# ZONE 1 (0 m -> 40.0 m): Enchanted Greenhouse & Giant Roots
# ============================================================================
func build_zone1_greenhouse_roots() -> void:
	# Lush floating garden island at the base of the beanstalk
	var garden := add_platform(Vector3(0.0, 0.0, 0.0), Vector3(52.0, 3.0, 52.0), "#3f7d48", 0.0, "#529e58", false)
	add_decor_cyl(garden, Vector3(0.0, -7.8, 0.0), 26.0, 7.2, 12.6, cached_mat("#4a5861", 0.92), Vector3.ZERO, 12)
	# Glossy reflective garden pond (showcases SSR + SSIL!)
	add_decor_cyl(garden, Vector3(-13.5, 1.56, 7.5), 7.2, 7.2, 0.08, cached_gloss("#36b8c9", 0.05, 0.22), Vector3.ZERO, 24)
	add_decor_cyl(garden, Vector3(-13.5, 1.52, 7.5), 7.8, 7.8, 0.06, cached_mat("#9ea8a0", 0.85), Vector3.ZERO, 24)
	# Warm timber greenhouse walkway leading toward the first steps
	add_decor_box(garden, Vector3(0.0, 1.56, -6.0), Vector3(7.6, 0.12, 20.0), cached_mat("#8c613b", 0.84))
	# Decorative sunlit greenhouse glass arches framing the spawn promenade
	var frame_mat := cached_gloss("#dce6e8", 0.32, 0.45)
	var lantern_mat := cached_glow("#fff1a8", "#ffc44d", 1.25)
	for gz in [-4.0, -10.0]:
		for side in [-1.0, 1.0]:
			add_decor_box(garden, Vector3(side * 4.6, 4.4, gz), Vector3(0.32, 5.8, 0.32), frame_mat)
			add_decor_cyl(garden, Vector3(side * 4.6, 7.5, gz), 0.35, 0.35, 0.45, lantern_mat, Vector3.ZERO, 10)
		add_decor_box(garden, Vector3(0.0, 7.3, gz), Vector3(9.6, 0.32, 0.32), frame_mat)

	route_nodes.append({"pos": Vector3(0.0, 0.0, 0.0), "r": 12.0, "kind": "spawn"})
	place_sign(Vector3(-4.8, 0.0, -3.5), Vector3(0.0, 26.0, 0.0), "ONLY UP · БОБОВЫЙ СТЕБЕЛЬ\nПокорите вершину 200 м!\nE — связка · Space — прыжок/рывок")
	place_sign(Vector3(4.8, 0.0, -3.5), Vector3(0.0, -26.0, 0.0), "F10 — качество графики\nСправа — поток для связки\nПрямо — путь по грибам и корням")

	# Step-by-step climb 0 m -> 40 m
	add_platform(Vector3(0.0, 1.5, -12.0), Vector3(6.4, 1.5, 5.2), "#8c613b", 0.0, "#b58454")
	add_ramp_between(Vector3(0.0, 1.5, -14.6), Vector3(0.0, 5.0, -23.0), 5.8, "#7d5533")
	add_platform(Vector3(0.0, 6.4, -27.2), Vector3(8.4, 1.4, 6.4), "#4c7864", 0.0, "#75bd88")
	add_giant_mushroom(Vector3(7.6, 8.0, -27.2), 3.5, "#d64949", "#fff4d9", 6.0)
	add_giant_mushroom(Vector3(14.2, 9.6, -24.4), 3.5, "#e08e36", "#fff4d9", 7.0)
	add_platform(Vector3(19.0, 11.2, -18.4), Vector3(6.4, 1.2, 8.0), "#7d5533", -16.0, "#4ea65e")
	add_giant_mushroom(Vector3(21.2, 12.8, -10.4), 3.5, "#32a898", "#d6fff9", 6.5)
	add_platform(Vector3(21.2, 14.4, -2.0), Vector3(7.6, 1.4, 8.0), "#4c7864", 0.0, "#75bd88")
	add_ramp_between(Vector3(21.2, 14.4, 2.0), Vector3(21.2, 18.2, 10.8), 5.8, "#8c613b")
	add_platform(Vector3(19.2, 19.6, 15.6), Vector3(9.0, 1.4, 8.2), "#4c7864", 0.0, "#a8e68c")
	place_bounce(Vector3(16.6, 19.6, 17.4), Vector3(0.0, 0.0, 16.0), 17.5, 2.5, "#52f0b0")

	add_giant_leaf(Vector3(12.2, 21.3, 19.2), Vector3(6.0, 1.0, 6.0), "#2f9452", 24.0)
	add_giant_mushroom(Vector3(5.2, 23.0, 20.6), 3.4, "#d64949", "#fff4d9", 5.5)
	add_giant_mushroom(Vector3(-2.0, 24.7, 20.6), 3.4, "#9d56c4", "#f0d6ff", 5.5)
	add_platform(Vector3(-9.2, 26.4, 18.8), Vector3(7.0, 1.2, 6.4), "#7d5533", 14.0, "#b58454")
	add_giant_mushroom(Vector3(-15.4, 28.1, 14.6), 3.5, "#e08e36", "#fff4d9", 6.0)
	add_platform(Vector3(-19.6, 29.8, 8.2), Vector3(6.4, 1.2, 7.6), "#7d5533", 0.0, "#4ea65e")
	add_ramp_between(Vector3(-20.4, 29.8, 4.4), Vector3(-20.4, 33.6, -4.4), 5.8, "#7d5533")
	add_giant_mushroom(Vector3(-19.8, 35.2, -9.2), 3.5, "#32a898", "#d6fff9", 6.0)
	add_platform(Vector3(-17.8, 36.8, -15.6), Vector3(6.4, 1.2, 6.4), "#4c7864", 0.0, "#75bd88")
	add_giant_mushroom(Vector3(-14.0, 38.4, -20.6), 3.5, "#d64949", "#fff4d9", 5.5)

	# Zone 2 Checkpoint Deck
	add_platform(Vector3(-7.2, 40.0, -21.8), Vector3(12.4, 1.8, 11.4), "#38784c", 0.0, "#8cf562")
	place_checkpoint(Vector3(-7.2, 40.0, -21.8), "Зона 2 · Листья гиганта (40 м)")

	# Zone 1 Co-op Shortcut: Garden Root Updraft -> 2 Boost Rings up to 40 m
	add_solid_cyl(Vector3(9.5, 1.2, -13.0), 3.2, 1.2, "#395e4c", "#52f0b0", false)
	place_vent(Vector3(9.5, 1.3, -13.0), Vector3(0.0, 0.0, 16.0), 22.0, 20.0, 3.2)
	place_ring(Vector3(1.5, 16.5, -16.5), Vector3(36.0, 72.0, 0.0), 4.5, 11.0, "#52f0b0")
	place_ring(Vector3(-4.5, 30.0, -19.5), Vector3(30.0, 62.0, 0.0), 4.5, 11.0, "#ffd859")
	place_mine(Vector3(-1.5, 23.5, -14.0), 1.0)

# ============================================================================
# ZONE 2 (40.0 m -> 84.0 m): Giant Beanstalk Leaves & Blossoms
# ============================================================================
func build_zone2_giant_leaves() -> void:
	place_sign(Vector3(-3.2, 40.0, -18.6), Vector3(0.0, -150.0, 0.0), "Листья гиганта · 40 м\nПрыгайте по гигантским листьям\nи цветкам вокруг стебля!")

	add_giant_leaf(Vector3(1.6, 41.7, -21.6), Vector3(7.6, 1.0, 6.4), "#2f9452", -12.0)
	add_ramp_between(Vector3(5.4, 41.7, -21.0), Vector3(13.2, 45.5, -17.4), 5.6, "#6e5236")
	add_blossom_pad(Vector3(17.0, 47.0, -13.6), 3.6, "#ff8fa3", "#ffe275")
	place_bounce(Vector3(17.6, 47.0, -11.8), Vector3(-14.0, 0.0, 0.0), 17.5, 2.4, "#ff99b0")

	add_giant_leaf(Vector3(20.2, 48.7, -6.8), Vector3(6.8, 1.0, 7.6), "#35a35a", 8.0)
	add_giant_leaf(Vector3(21.0, 50.4, 1.2), Vector3(6.8, 1.0, 7.6), "#2c8a4c", -6.0)
	add_blossom_pad(Vector3(19.0, 52.1, 8.8), 3.6, "#ffb36b", "#fff09c")
	add_ramp_between(Vector3(16.6, 52.1, 11.4), Vector3(10.0, 55.9, 17.4), 5.6, "#6e5236")
	add_giant_leaf(Vector3(5.0, 57.5, 20.0), Vector3(7.8, 1.0, 6.4), "#35a35a", 16.0)
	add_giant_leaf(Vector3(-2.8, 59.2, 20.6), Vector3(7.8, 1.0, 6.4), "#2c8a4c", -8.0)
	add_blossom_pad(Vector3(-10.2, 60.9, 18.6), 3.6, "#a98cff", "#fff09c")
	add_giant_leaf(Vector3(-16.4, 62.6, 13.8), Vector3(7.0, 1.0, 7.0), "#35a35a", 32.0)
	add_ramp_between(Vector3(-18.6, 62.6, 10.6), Vector3(-20.4, 66.4, 1.8), 5.6, "#6e5236")

	add_platform(Vector3(-20.0, 68.0, -3.6), Vector3(8.2, 1.2, 8.2), "#3a7d50", 0.0, "#75e898")
	place_vent(Vector3(-20.0, 68.1, -3.6), Vector3(14.0, 0.0, -14.0), 17.0, 18.5, 2.8)
	add_giant_leaf(Vector3(-18.2, 69.7, -11.4), Vector3(6.8, 1.0, 6.8), "#2c8a4c", -20.0)
	add_blossom_pad(Vector3(-13.2, 71.4, -17.4), 3.5, "#ff8fa3", "#ffe275")
	add_giant_leaf(Vector3(-6.2, 73.1, -20.6), Vector3(7.2, 1.0, 6.2), "#35a35a", 12.0)
	add_ramp_between(Vector3(-2.6, 73.1, -21.0), Vector3(6.0, 77.0, -19.6), 5.6, "#6e5236")
	add_blossom_pad(Vector3(10.6, 78.7, -16.8), 3.5, "#6be5ff", "#fff09c")
	add_giant_leaf(Vector3(15.4, 80.4, -11.4), Vector3(6.6, 1.0, 6.6), "#2f9452", -28.0)
	add_giant_leaf(Vector3(17.6, 82.1, -4.4), Vector3(6.6, 1.0, 6.6), "#35a35a", 10.0)

	# Zone 3 Checkpoint Deck: Clockwork Platform
	add_platform(Vector3(16.8, 84.0, 4.6), Vector3(12.6, 1.8, 12.0), "#5e4c3a", 0.0, "#e8b44c")
	place_checkpoint(Vector3(16.8, 84.0, 4.6), "Зона 3 · Небесный механизм (84 м)")

	# Zone 2 Co-op Shortcut: Canopy Thermal Shaft -> 2 Rings up toward Clockwork
	add_solid_cyl(Vector3(10.5, 45.0, -6.0), 3.0, 1.0, "#2b6e42", "#8cf562", false)
	place_vent(Vector3(10.5, 45.1, -6.0), Vector3(0.0, 0.0, 0.0), 22.0, 20.5, 3.2)
	place_ring(Vector3(12.0, 60.0, -2.5), Vector3(76.0, 0.0, 0.0), 4.5, 11.0, "#52f0b0")
	place_ring(Vector3(14.0, 74.0, 1.5), Vector3(72.0, 0.0, 0.0), 4.5, 11.0, "#ffd859")
	place_mine(Vector3(8.5, 67.0, -0.5), 1.0)
	place_mine(Vector3(16.5, 67.0, -0.5), 1.0)

# ============================================================================
# ZONE 3 (84.0 m -> 128.0 m): Sky Clockwork Conservatory
# ============================================================================
func build_zone3_sky_clockwork() -> void:
	place_sign(Vector3(12.6, 84.0, 1.2), Vector3(0.0, 40.0, 0.0), "Небесный механизм · 84 м\nЛатунные шестерни и пар\nДальше — облачный замок!")

	add_clockwork_gear(Vector3(13.8, 85.7, 12.8), 3.8, "#c9963e")
	add_ramp_between(Vector3(11.0, 85.7, 15.2), Vector3(3.4, 89.5, 19.6), 5.6, "#8c5c34", true)
	add_clockwork_gear(Vector3(-2.0, 91.2, 20.4), 3.8, "#b87a38")
	place_bounce(Vector3(-4.2, 91.2, 20.0), Vector3(0.0, 0.0, 16.0), 18.0, 2.5, "#ffbe55")

	add_platform(Vector3(-9.6, 92.9, 18.6), Vector3(7.4, 1.1, 6.2), "#475866", 14.0, "#75e6ff")
	add_clockwork_gear(Vector3(-15.6, 94.6, 14.0), 3.8, "#c9963e")
	add_clockwork_gear(Vector3(-19.4, 96.3, 7.2), 3.8, "#b87a38")
	add_ramp_between(Vector3(-20.2, 96.3, 3.4), Vector3(-19.8, 100.1, -5.6), 5.6, "#8c5c34", true)

	add_platform(Vector3(-17.8, 101.8, -11.0), Vector3(8.4, 1.4, 8.0), "#54473c", 0.0, "#e8b44c")
	place_vent(Vector3(-17.8, 101.9, -11.0), Vector3(-14.0, 0.0, -16.0), 17.0, 19.0, 2.8)
	add_clockwork_gear(Vector3(-12.8, 103.5, -17.2), 3.7, "#c9963e")
	add_platform(Vector3(-5.6, 105.2, -20.2), Vector3(7.4, 1.1, 6.2), "#475866", -12.0, "#75e6ff")
	add_clockwork_gear(Vector3(2.0, 106.9, -20.4), 3.7, "#b87a38")
	add_ramp_between(Vector3(5.6, 106.9, -19.8), Vector3(13.2, 110.7, -15.4), 5.6, "#8c5c34", true)

	add_clockwork_gear(Vector3(17.2, 112.4, -11.2), 3.8, "#c9963e")
	place_bounce(Vector3(18.0, 112.4, -9.2), Vector3(-15.0, 0.0, 0.0), 18.0, 2.5, "#36e0b8")
	add_platform(Vector3(19.6, 114.1, -3.8), Vector3(6.2, 1.1, 7.6), "#475866", 0.0, "#75e6ff")
	add_clockwork_gear(Vector3(19.4, 115.8, 4.0), 3.7, "#b87a38")
	add_clockwork_gear(Vector3(16.4, 117.5, 11.2), 3.7, "#c9963e")
	add_ramp_between(Vector3(14.0, 117.5, 14.0), Vector3(6.8, 121.3, 18.8), 5.6, "#8c5c34", true)
	add_clockwork_gear(Vector3(1.4, 123.0, 19.6), 3.7, "#c9963e")
	add_platform(Vector3(-6.0, 124.7, 18.6), Vector3(7.0, 1.1, 6.2), "#475866", 12.0, "#75e6ff")
	add_clockwork_gear(Vector3(-12.6, 126.4, 15.0), 3.7, "#b87a38")

	# Giant decorative vertical spinning brass clockwork wheels flanking Zone 3!
	for wheel_def in [
		{"pos": Vector3(-28.0, 104.0, 2.0), "r": 9.5, "rot": Vector3(0, 90, 0), "rate": 0.35},
		{"pos": Vector3(28.0, 116.0, -6.0), "r": 10.5, "rot": Vector3(0, 90, 0), "rate": -0.28},
		{"pos": Vector3(0.0, 98.0, -29.0), "r": 8.5, "rot": Vector3(0, 0, 0), "rate": 0.42},
	]:
		build_decorative_gear_wheel(wheel_def.pos, float(wheel_def.r), wheel_def.rot, float(wheel_def.rate))

	# Zone 4 Checkpoint Courtyard: Cloud Castle Gate
	add_platform(Vector3(-16.8, 128.0, 6.8), Vector3(12.8, 2.0, 12.6), "#e8e2d5", 0.0, "#5fa8e8")
	place_checkpoint(Vector3(-16.8, 128.0, 6.8), "Зона 4 · Облачный замок (128 м)")

	# Zone 3 Co-op Shortcut: Brass Steam Chimney -> Rings to Cloud Castle
	place_vent(Vector3(-10.5, 93.0, 8.0), Vector3(0.0, 0.0, 0.0), 22.0, 20.5, 3.2)
	place_ring(Vector3(-12.5, 108.0, 7.5), Vector3(76.0, 0.0, 0.0), 4.6, 11.5, "#4ae8d8")
	place_ring(Vector3(-14.5, 121.0, 7.0), Vector3(72.0, 0.0, 0.0), 4.6, 11.5, "#ffd859")
	place_mine(Vector3(-9.5, 114.5, 4.5), 1.0)

# ============================================================================
# ZONE 4 (128.0 m -> 168.0 m): Cloud Citadel & Floating Towers
# ============================================================================
func build_zone4_cloud_castle() -> void:
	place_sign(Vector3(-12.8, 128.0, 10.5), Vector3(0.0, -140.0, 0.0), "Облачный замок · 128 м\nВыше облаков! Осталось 72 м\nк золотой короне великана")

	# Grand fairytale castle gate arch framing the entry courtyard
	var white_stone := cached_mat("#f0ebe0", 0.72)
	var azure_roof := cached_gloss("#3c7ec2", 0.32, 0.22)
	for side in [-1.0, 1.0]:
		add_decor_cyl(self, Vector3(-16.8 + side * 5.2, 132.4, 1.2), 1.1, 1.25, 8.8, white_stone, Vector3.ZERO, 12)
		add_decor_cyl(self, Vector3(-16.8 + side * 5.2, 138.4, 1.2), 0.15, 1.55, 3.4, azure_roof, Vector3.ZERO, 12)
	add_decor_box(self, Vector3(-16.8, 135.8, 1.2), Vector3(11.4, 1.1, 1.6), white_stone)

	add_castle_turret(Vector3(-17.8, 129.7, -2.0), 3.8, 9.0, "#3e78b5")
	add_ramp_between(Vector3(-17.2, 129.7, -5.8), Vector3(-13.8, 133.5, -14.0), 5.6, "#8c6540")
	add_platform(Vector3(-9.2, 135.2, -17.8), Vector3(8.4, 1.6, 7.6), "#ede8dc", 0.0, "#5fa8e8")
	place_bounce(Vector3(-6.8, 135.2, -18.4), Vector3(0.0, 0.0, -14.0), 18.5, 2.5, "#6be5ff")

	add_castle_turret(Vector3(-1.6, 136.9, -19.2), 3.7, 9.5, "#4a89c7")
	add_castle_turret(Vector3(6.0, 138.6, -17.6), 3.7, 10.0, "#3e78b5")
	add_platform(Vector3(12.6, 140.3, -13.2), Vector3(7.2, 1.4, 7.0), "#ede8dc", -22.0, "#e8c866")
	add_ramp_between(Vector3(15.0, 140.3, -10.2), Vector3(17.6, 144.1, -1.6), 5.6, "#8c6540")

	add_platform(Vector3(17.6, 145.8, 4.2), Vector3(8.6, 1.6, 8.6), "#ede8dc", 0.0, "#6be5ff")
	place_vent(Vector3(17.6, 145.9, 4.2), Vector3(-16.0, 0.0, 10.0), 18.0, 19.5, 3.0)
	add_castle_turret(Vector3(14.6, 147.5, 11.8), 3.7, 9.5, "#3e78b5")
	add_castle_turret(Vector3(8.8, 149.2, 16.8), 3.7, 10.5, "#4a89c7")
	add_platform(Vector3(1.4, 150.9, 18.6), Vector3(7.4, 1.4, 6.2), "#ede8dc", 0.0, "#5fa8e8")
	add_ramp_between(Vector3(-2.2, 150.9, 18.4), Vector3(-10.2, 154.7, 14.8), 5.6, "#8c6540")

	add_castle_turret(Vector3(-14.6, 156.4, 10.6), 3.8, 9.5, "#3e78b5")
	place_bounce(Vector3(-15.4, 156.4, 8.8), Vector3(14.0, 0.0, 0.0), 18.5, 2.5, "#36e0b8")
	add_castle_turret(Vector3(-17.4, 158.1, 3.4), 3.7, 10.0, "#4a89c7")
	add_platform(Vector3(-16.8, 159.8, -4.4), Vector3(6.6, 1.4, 7.6), "#ede8dc", 0.0, "#e8c866")
	add_castle_turret(Vector3(-13.2, 161.5, -11.4), 3.7, 10.0, "#3e78b5")
	add_ramp_between(Vector3(-10.4, 161.5, -13.8), Vector3(-2.4, 165.3, -17.4), 5.6, "#8c6540")
	add_castle_turret(Vector3(3.2, 166.7, -17.6), 3.8, 11.0, "#d9ae45")

	# Zone 5 Checkpoint Sanctuary: Golden Crown Threshold
	add_platform(Vector3(11.2, 168.0, -13.0), Vector3(12.6, 2.0, 12.2), "#2f4f54", 0.0, "#ffe66d")
	place_checkpoint(Vector3(11.2, 168.0, -13.0), "Зона 5 · Золотая корона (168 м)")

	# Zone 4 Co-op Shortcut: Courtyard Sky Shaft -> Rings straight to Zone 5
	place_vent(Vector3(6.0, 138.7, -9.0), Vector3(0.0, 0.0, 0.0), 22.0, 21.0, 3.2)
	place_ring(Vector3(8.5, 151.0, -10.5), Vector3(76.0, 0.0, 0.0), 4.6, 11.5, "#6be5ff")
	place_ring(Vector3(10.0, 162.5, -12.0), Vector3(74.0, 0.0, 0.0), 4.6, 11.5, "#ffd859")
	place_mine(Vector3(5.0, 156.5, -11.5), 1.0)
	place_mine(Vector3(13.0, 156.5, -11.5), 1.0)

# ============================================================================
# ZONE 5 (168.0 m -> 200.0 m): Giant's Golden Crown & Astral Harp
# ============================================================================
func build_zone5_golden_crown() -> void:
	place_sign(Vector3(7.6, 168.0, -9.8), Vector3(0.0, 135.0, 0.0), "Золотая корона · 168 м\nФинальные 32 метра!\nТрон великана ждёт наверху")

	add_golden_prism(Vector3(15.2, 169.7, -4.4), Vector3(6.2, 1.1, 6.2), "#367d6c", "#ffe66d")
	add_golden_prism(Vector3(15.4, 171.4, 3.2), Vector3(6.2, 1.1, 6.2), "#3a8775", "#7cf5c4")
	add_ramp_between(Vector3(14.2, 171.4, 6.2), Vector3(9.6, 175.2, 13.8), 5.6, "#b89038")

	add_golden_prism(Vector3(4.4, 176.9, 15.8), Vector3(8.4, 1.3, 7.6), "#346e78", "#ffe66d")
	place_bounce(Vector3(2.0, 176.9, 15.8), Vector3(0.0, 0.0, 14.0), 19.0, 2.5, "#ffe66d")

	add_golden_prism(Vector3(-3.2, 178.6, 15.6), Vector3(6.2, 1.1, 6.2), "#367d6c", "#7cf5c4")
	add_golden_prism(Vector3(-10.0, 180.3, 12.2), Vector3(6.2, 1.1, 6.2), "#3c8a72", "#ffe66d")
	add_golden_prism(Vector3(-14.2, 182.0, 6.0), Vector3(6.2, 1.1, 6.2), "#429478", "#7cf5c4")
	add_ramp_between(Vector3(-15.0, 182.0, 2.8), Vector3(-14.6, 185.8, -6.0), 5.6, "#c79d3e")

	# Flanking aerial mines beside the golden ascent
	place_mine(Vector3(-10.0, 185.5, -1.6), 1.0)
	place_mine(Vector3(-19.4, 185.5, -1.6), 1.0)

	add_golden_prism(Vector3(-11.8, 187.5, -11.0), Vector3(6.4, 1.1, 6.4), "#3a8775", "#ffe66d")
	add_golden_prism(Vector3(-5.6, 189.2, -14.6), Vector3(6.2, 1.1, 6.2), "#367d6c", "#7cf5c4")
	add_golden_prism(Vector3(1.8, 190.9, -15.2), Vector3(6.2, 1.1, 6.2), "#3c8a72", "#ffe66d")
	add_golden_prism(Vector3(8.8, 192.6, -12.4), Vector3(6.2, 1.1, 6.2), "#429478", "#7cf5c4")
	add_golden_prism(Vector3(13.2, 194.3, -6.4), Vector3(6.2, 1.1, 6.2), "#4aa382", "#ffe66d")
	add_golden_prism(Vector3(13.6, 196.0, 1.0), Vector3(6.4, 1.1, 6.4), "#52b08a", "#ffe66d")

	# Grand Final Golden Ramp leading right onto the 200m Giant's Crown!
	add_ramp_between(Vector3(11.2, 196.0, 3.6), Vector3(4.6, 200.0, 7.6), 6.0, "#e0b648")

	# Co-op Chain Finale: Central Emerald-Gold Thermal Launching straight to 200 m
	add_solid_cyl(Vector3(0.0, 176.0, 0.0), 3.4, 1.2, "#2a544a", "#ffe66d", false)
	place_vent(Vector3(0.0, 176.1, 0.0), Vector3(0.0, 0.0, 0.0), 24.0, 21.5, 3.2)
	place_ring(Vector3(0.0, 188.0, 0.0), Vector3(90.0, 0.0, 0.0), 4.8, 12.5, "#ffe66d")

	# THE 200m SUMMIT — Giant's Golden Crown & Leaf Calyx
	var summit := add_solid_cyl(Vector3(0.0, BEANSTALK_SUMMIT_Y, 0.0), 11.4, 2.4, "#284c47", "#ffe66d")
	# Colossal emerald calyx petals cradling the underside of the summit
	add_decor_cyl(summit, Vector3(0.0, -4.6, 0.0), 10.8, 2.6, 6.8, cached_mat("#267542", 0.68), Vector3.ZERO, 12)
	# 8 towering golden crown spikes + glowing emerald orbs around the outer perimeter
	var gold := cached_gloss("#f0c44d", 0.22, 0.82)
	var orb_glow := cached_glow("#7dffb8", "#3de88c", 1.15)
	for i in 8:
		var ang := TAU * float(i) / 8.0 + 0.39
		var p := Vector3(cos(ang) * 10.4, 4.4, sin(ang) * 10.4)
		add_decor_cyl(summit, p, 0.12, 0.72, 6.8, gold, Vector3.ZERO, 6)
		add_decor_cyl(summit, p + Vector3.UP * 3.6, 0.52, 0.52, 0.52, orb_glow, Vector3.ZERO, 10)

	place_finish(Vector3(0.0, BEANSTALK_SUMMIT_Y, 0.0), "★ ВЕРШИНА СТЕБЛЯ · 200 М! ★", 4.4)
	place_sign(Vector3(-5.6, BEANSTALK_SUMMIT_Y, 5.2), Vector3(0.0, 135.0, 0.0), "ТРОН ВЕЛИКАНА ПОКОРЁН!\nВысота: 200 метров\nВзгляните вниз на весь стебель!")

	# Rotating Celestial Sun-Crown Rings framing the 200m Summit
	for spec in [
		{"r": 15.6, "tube": 0.44, "rot": Vector3(20, 0, 18), "axis": Vector3.UP, "rate": 0.26, "col": "#ffe66d", "emit": "#ffae24"},
		{"r": 19.2, "tube": 0.36, "rot": Vector3(-36, 35, -14), "axis": Vector3.RIGHT, "rate": -0.20, "col": "#62f5b4", "emit": "#2be08c"},
		{"r": 22.8, "tube": 0.32, "rot": Vector3(55, -28, 25), "axis": Vector3.FORWARD, "rate": 0.15, "col": "#80d4ff", "emit": "#3db4f2"},
	]:
		var holder := Node3D.new()
		holder.position = Vector3(0.0, BEANSTALK_SUMMIT_Y + 3.8, 0.0)
		holder.rotation_degrees = spec.rot
		add_child(holder)
		var torus := TorusMesh.new()
		torus.inner_radius = float(spec.r) - float(spec.tube)
		torus.outer_radius = float(spec.r)
		torus.rings = 40
		torus.ring_segments = 10
		torus.material = cached_glow(str(spec.col), str(spec.emit), 1.10)
		add_mesh(holder, torus)
		spinners.append({"node": holder, "axis": spec.axis, "rate": float(spec.rate)})

# ============================================================================
# Landmarks & Atmosphere (Spinning Clockwork Wheels, Floating Crystal Spores, Cloud Sea)
# ============================================================================
func build_decorative_gear_wheel(pos: Vector3, radius: float, rot_deg: Vector3, spin_rate: float) -> void:
	var wheel := Node3D.new()
	wheel.position = pos
	wheel.rotation_degrees = rot_deg
	add_child(wheel)
	var brass := cached_gloss("#c9963e", 0.28, 0.78)
	var core := cached_glow("#ffd670", "#ff9e2b", 0.75)
	var rim := TorusMesh.new()
	rim.inner_radius = radius - 0.9
	rim.outer_radius = radius
	rim.rings = 28
	rim.ring_segments = 8
	rim.material = brass
	var rm := add_mesh(wheel, rim)
	rm.rotation.x = PI * 0.5
	for i in 6:
		var ang := TAU * float(i) / 6.0
		add_decor_box(wheel, Vector3.ZERO, Vector3(radius * 1.9, 0.65, 0.55), brass, Vector3(0.0, 0.0, rad_to_deg(ang)))
	for i in 14:
		var ang := TAU * float(i) / 14.0
		add_decor_box(wheel, Vector3(cos(ang) * (radius + 0.55), sin(ang) * (radius + 0.55), 0.0), Vector3(1.1, 0.9, 0.7), brass, Vector3(0.0, 0.0, rad_to_deg(ang)))
	add_decor_cyl(wheel, Vector3.ZERO, 1.4, 1.4, 1.1, core, Vector3(90.0, 0.0, 0.0), 12)
	spinners.append({"node": wheel, "axis": Vector3.FORWARD, "rate": spin_rate})

func build_beanstalk_atmosphere() -> void:
	# Floating glowing lantern-spores hovering outside the beanstalk spiral
	var spore_a := cached_glow("#b8ffd6", "#45f09a", 1.15)
	var spore_b := cached_glow("#fff0a6", "#ffbe42", 1.15)
	for i in 12:
		var f := float(i) / 11.0
		var y := lerpf(18.0, 186.0, f)
		var ang := f * TAU * 3.0 + 0.7
		var rad := 26.0 + sin(f * PI * 3.0) * 4.5
		var sp := Node3D.new()
		sp.position = Vector3(cos(ang) * rad, y, sin(ang) * rad)
		add_child(sp)
		var orb := SphereMesh.new()
		orb.radius = 0.85
		orb.height = 1.7
		orb.radial_segments = 10
		orb.rings = 6
		orb.material = spore_a if i % 2 == 0 else spore_b
		add_mesh(sp, orb)
		obelisks.append({"node": sp, "base_y": y, "phase": float(i) * 0.9})

	# 4-band multi-altitude cloud sea framing the 200 m climb
	var rng := RandomNumberGenerator.new()
	rng.seed = 77319
	var cloud_mint := cached_mat("#f2fbf8", 0.96)
	var cloud_gold := cached_mat("#fcf0dc", 0.96)
	var cloud_azure := cached_mat("#dceeff", 0.95)
	var bands := [
		{"y_min": 48.0,  "y_max": 76.0,  "r_min": 36.0, "r_max": 68.0, "count": 10, "scale": 3.2, "mat": cloud_mint},
		{"y_min": 106.0, "y_max": 126.0, "r_min": 30.0, "r_max": 66.0, "count": 16, "scale": 4.0, "mat": cloud_gold},
		{"y_min": 154.0, "y_max": 182.0, "r_min": 34.0, "r_max": 70.0, "count": 12, "scale": 3.4, "mat": cloud_azure},
	]
	for band in bands:
		for i in int(band.count):
			var ang := TAU * float(i) / float(band.count) + rng.randf_range(-0.2, 0.2)
			var rad := rng.randf_range(float(band.r_min), float(band.r_max))
			var y := rng.randf_range(float(band.y_min), float(band.y_max))
			var scl := float(band.scale) * rng.randf_range(0.8, 1.35)
			var cl := Node3D.new()
			cl.position = Vector3(cos(ang) * rad, y, sin(ang) * rad)
			add_child(cl)
			for puff in [
				{"o": Vector3(-1.35, -0.10, 0.0), "r": 1.12},
				{"o": Vector3(0.0, 0.26, 0.0), "r": 1.54},
				{"o": Vector3(1.38, -0.05, 0.14), "r": 1.08},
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
