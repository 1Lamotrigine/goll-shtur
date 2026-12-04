extends Node3D
## 3D Menu & Multiplayer Lobby Stage (PUBG / Lethal Company style).
## Displays a sunlit floating meadow hub with 6 glowing pedestals where
## real 3D player models spawn, react to Ready toggles, and orbit smoothly.

const PLAYER_SCENE := preload("res://player/player_visual.tscn")
const CustomCourse := preload("res://levels/custom_course.gd")
const PolygonController := preload("res://physics/polygon_controller.gd")

const FOOT_OFFSET := 0.57
const PEDESTAL_TOP_Y := 0.22

# Curved 6-player squad semicircle facing the camera (+Z).
# Slot 0 is center-front (Host / solo hero), flanking pairs step slightly back.
const SLOT_TRANSFORMS := [
	{"pos": Vector3(0.0, 0.0, 0.95), "yaw": 0.0},
	{"pos": Vector3(-2.15, 0.0, 0.25), "yaw": 0.24},
	{"pos": Vector3(2.15, 0.0, 0.25), "yaw": -0.24},
	{"pos": Vector3(-4.05, 0.0, -0.95), "yaw": 0.44},
	{"pos": Vector3(4.05, 0.0, -0.95), "yaw": -0.44},
	{"pos": Vector3(0.0, 0.0, -1.75), "yaw": 0.0},
]

@onready var env_node: WorldEnvironment = $Environment
@onready var sun_light: DirectionalLight3D = $Sun
@onready var fill_light: DirectionalLight3D = $Fill
@onready var cam_rig: Node3D = $CameraRig
@onready var camera: Camera3D = $CameraRig/Camera
@onready var pedestals_root: Node3D = $Pedestals
@onready var decor_root: Node3D = $Decor

var in_room := false
var current_sky := ""
var time_sec := 0.0

# Camera framing & interactive orbit
var orbit_yaw := 0.0
var target_orbit_yaw := 0.0
var parallax_offset := Vector2.ZERO

# Per-slot state (0..5)
var slot_pads: Array[Dictionary] = []
var slot_entries: Array[Dictionary] = [] # current occupant metadata & 3D nodes

# Animated ambient props
var floating_isles: Array[Dictionary] = []
var clouds: Array[Dictionary] = []
var showcase_ring: Node3D

func _ready() -> void:
	build_island()
	build_pedestals()
	build_background_scenery()
	set_sky_preset("day")
	slot_entries.resize(SLOT_TRANSFORMS.size())
	for i in slot_entries.size():
		slot_entries[i] = {}
	show_solo_preview("Вы")
	# Snap camera immediately on first frame
	apply_camera(1.0)

# --- Scenery construction ---------------------------------------------------

static func make_mat(color: Color, roughness := 0.82, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m

static func make_glow_mat(color: Color, emit: Color, energy := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = emit
	m.emission_energy_multiplier = energy
	m.roughness = 0.35
	return m

func add_part(parent: Node3D, mesh: Mesh, pos := Vector3.ZERO, rot_deg := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	parent.add_child(mi)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	return mi

func build_island() -> void:
	# Main floating hub island: rocky cliff underside + lush grass cap + stone plaza
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	decor_root.add_child(floor_body)
	var floor_col := CollisionShape3D.new()
	var floor_shape := CylinderShape3D.new()
	floor_shape.radius = 9.5
	floor_shape.height = 1.0
	floor_col.shape = floor_shape
	floor_col.position = Vector3(0, -0.5, 0)
	floor_body.add_child(floor_col)

	var rock_dark := make_mat(Color("#475866"), 0.92)
	var rock_mid := make_mat(Color("#5a6d78"), 0.88)
	var grass_mat := make_mat(Color("#459444"), 0.86)
	var plaza_mat := make_mat(Color("#7a8680"), 0.80)
	var trim_mat := make_mat(Color("#556368"), 0.78)

	# Upper stone rim
	var rim := CylinderMesh.new()
	rim.top_radius = 9.4
	rim.bottom_radius = 8.4
	rim.height = 1.4
	rim.radial_segments = 20
	rim.material = rock_mid
	add_part(decor_root, rim, Vector3(0, -0.78, -0.4))

	# Tapered floating cliff underside
	var underside := CylinderMesh.new()
	underside.top_radius = 8.2
	underside.bottom_radius = 2.1
	underside.height = 5.4
	underside.radial_segments = 14
	underside.material = rock_dark
	add_part(decor_root, underside, Vector3(0, -4.1, -0.4))

	# Lush meadow grass top
	var grass := CylinderMesh.new()
	grass.top_radius = 9.55
	grass.bottom_radius = 9.35
	grass.height = 0.28
	grass.radial_segments = 24
	grass.material = grass_mat
	add_part(decor_root, grass, Vector3(0, -0.14, -0.4))

	# Central curved stone plaza under pedestals
	var plaza := CylinderMesh.new()
	plaza.top_radius = 6.2
	plaza.bottom_radius = 6.5
	plaza.height = 0.14
	plaza.radial_segments = 28
	plaza.material = plaza_mat
	add_part(decor_root, plaza, Vector3(0, 0.01, -0.2))

	var outer_ring := TorusMesh.new()
	outer_ring.inner_radius = 6.08
	outer_ring.outer_radius = 6.32
	outer_ring.rings = 32
	outer_ring.ring_segments = 10
	outer_ring.material = trim_mat
	add_part(decor_root, outer_ring, Vector3(0, 0.06, -0.2), Vector3(90, 0, 0))

	# Cozy stylized trees & boulders framing the back edges of the hub
	var trunk_mat := make_mat(Color("#694025"), 0.9)
	var crown_a := make_mat(Color("#2a6f35"), 0.85)
	var crown_b := make_mat(Color("#368641"), 0.85)
	var boulder_mat := make_mat(Color("#6e7a78"), 0.9)

	var tree_spots := [
		{"pos": Vector3(-6.8, 0.0, -3.4), "s": 1.15},
		{"pos": Vector3(-5.5, 0.0, -5.8), "s": 0.92},
		{"pos": Vector3(6.4, 0.0, -3.8), "s": 1.08},
		{"pos": Vector3(4.9, 0.0, -6.2), "s": 0.86},
		{"pos": Vector3(-7.4, 0.0, 1.4), "s": 0.78},
		{"pos": Vector3(7.3, 0.0, 1.1), "s": 0.82},
	]
	for idx in tree_spots.size():
		var t: Dictionary = tree_spots[idx]
		var s: float = t.s
		var base: Vector3 = t.pos
		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.18 * s
		trunk.bottom_radius = 0.30 * s
		trunk.height = 2.1 * s
		trunk.radial_segments = 8
		trunk.material = trunk_mat
		add_part(decor_root, trunk, base + Vector3.UP * (1.0 * s))
		for j in 3:
			var ang := j * TAU / 3.0 + idx * 0.7
			var crown := SphereMesh.new()
			crown.radius = (1.15 - j * 0.12) * s
			crown.height = (1.85 - j * 0.15) * s
			crown.radial_segments = 9
			crown.rings = 4
			crown.material = crown_a if (j + idx) % 2 == 0 else crown_b
			add_part(decor_root, crown, base + Vector3(cos(ang) * 0.55 * s, (2.35 + j * 0.32) * s, sin(ang) * 0.55 * s))

	var rock_spots := [
		{"pos": Vector3(-5.8, 0.25, 2.5), "scl": Vector3(0.9, 0.55, 0.75)},
		{"pos": Vector3(5.9, 0.22, 2.2), "scl": Vector3(0.75, 0.48, 0.85)},
		{"pos": Vector3(-2.6, 0.28, -6.6), "scl": Vector3(1.15, 0.65, 0.9)},
		{"pos": Vector3(2.9, 0.25, -6.4), "scl": Vector3(0.95, 0.55, 0.8)},
	]
	for r in rock_spots:
		var rock := SphereMesh.new()
		rock.radius = 0.85
		rock.height = 1.35
		rock.radial_segments = 7
		rock.rings = 3
		rock.material = boulder_mat
		add_part(decor_root, rock, r.pos, Vector3(0, r.pos.x * 17.0, 0), r.scl)

	# Stylized meadow grass tufts scattered around the outer rim
	var rng := RandomNumberGenerator.new()
	rng.seed = 40921
	var blade := CylinderMesh.new()
	blade.top_radius = 0.0
	blade.bottom_radius = 0.075
	blade.height = 0.42
	blade.radial_segments = 3
	blade.material = make_mat(Color("#69b832"), 0.82)
	var grass_mm := MultiMesh.new()
	grass_mm.transform_format = MultiMesh.TRANSFORM_3D
	grass_mm.mesh = blade
	var transforms: Array[Transform3D] = []
	for i in 180:
		var ang := rng.randf() * TAU
		var rad := rng.randf_range(6.45, 9.0)
		var pt := Vector3(cos(ang) * rad, 0.15, sin(ang) * rad - 0.3)
		var sc := rng.randf_range(0.7, 1.35)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc))
		transforms.append(Transform3D(b, pt))
	grass_mm.instance_count = transforms.size()
	for i in transforms.size():
		grass_mm.set_instance_transform(i, transforms[i])
	var grass_view := MultiMeshInstance3D.new()
	grass_view.multimesh = grass_mm
	decor_root.add_child(grass_view)

	# Subtle warm lantern pillars flanking the back of the plaza
	var lantern_post := make_mat(Color("#3a4854"), 0.7)
	var lantern_orb := make_glow_mat(Color("#fff2b2"), Color("#ffc857"), 1.35)
	for side in [-1, 1]:
		var lp := Vector3(side * 3.1, 0.0, -4.3)
		var post := CylinderMesh.new()
		post.top_radius = 0.09
		post.bottom_radius = 0.14
		post.height = 2.35
		post.radial_segments = 8
		post.material = lantern_post
		add_part(decor_root, post, lp + Vector3.UP * 1.18)
		var orb := SphereMesh.new()
		orb.radius = 0.24
		orb.height = 0.48
		orb.radial_segments = 12
		orb.rings = 6
		orb.material = lantern_orb
		add_part(decor_root, orb, lp + Vector3.UP * 2.48)

func build_pedestals() -> void:
	var stone_base := make_mat(Color("#394854"), 0.75)
	var stone_top := make_mat(Color("#4c5d69"), 0.72)
	for i in SLOT_TRANSFORMS.size():
		var cfg: Dictionary = SLOT_TRANSFORMS[i]
		var holder := Node3D.new()
		holder.name = "Slot%d" % i
		holder.position = cfg.pos
		pedestals_root.add_child(holder)

		var pad := CylinderMesh.new()
		pad.top_radius = 0.88
		pad.bottom_radius = 1.02
		pad.height = PEDESTAL_TOP_Y
		pad.radial_segments = 24
		pad.material = stone_base
		add_part(holder, pad, Vector3(0, PEDESTAL_TOP_Y * 0.5, 0))

		var cap := CylinderMesh.new()
		cap.top_radius = 0.74
		cap.bottom_radius = 0.74
		cap.height = 0.04
		cap.radial_segments = 24
		cap.material = stone_top
		add_part(holder, cap, Vector3(0, PEDESTAL_TOP_Y + 0.01, 0))

		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = 0.75
		ring_mesh.outer_radius = 0.87
		ring_mesh.rings = 28
		ring_mesh.ring_segments = 10
		var ring_mat := make_glow_mat(Color("#34454f"), Color("#23333d"), 0.2)
		ring_mesh.material = ring_mat
		var ring_node := add_part(holder, ring_mesh, Vector3(0, PEDESTAL_TOP_Y + 0.025, 0), Vector3(90, 0, 0))

		slot_pads.append({
			"root": holder,
			"ring": ring_node,
			"ring_mat": ring_mat,
		})

func build_background_scenery() -> void:
	# Distant floating islands drifting gently in the sky (echoing SkyCourse & Archipelago)
	var rock_mat := make_mat(Color("#546775"), 0.9)
	var top_mat := make_mat(Color("#47935d"), 0.85)
	var isle_defs := [
		{"pos": Vector3(-19.0, 4.5, -24.0), "r": 4.2, "phase": 0.2, "amp": 0.55},
		{"pos": Vector3(17.5, 6.2, -28.0), "r": 5.0, "phase": 1.8, "amp": 0.45},
		{"pos": Vector3(2.5, 10.5, -39.0), "r": 6.4, "phase": 3.4, "amp": 0.65},
		{"pos": Vector3(-28.0, -1.5, -14.0), "r": 3.2, "phase": 2.5, "amp": 0.40},
		{"pos": Vector3(25.0, 1.2, -16.0), "r": 3.5, "phase": 4.9, "amp": 0.50},
	]
	for d in isle_defs:
		var isle := Node3D.new()
		isle.position = d.pos
		decor_root.add_child(isle)
		var r: float = d.r
		var cone := CylinderMesh.new()
		cone.top_radius = r
		cone.bottom_radius = r * 0.22
		cone.height = r * 1.15
		cone.radial_segments = 10
		cone.material = rock_mat
		add_part(isle, cone, Vector3(0, -r * 0.58, 0))
		var cap := CylinderMesh.new()
		cap.top_radius = r * 1.04
		cap.bottom_radius = r * 0.98
		cap.height = 0.42
		cap.radial_segments = 12
		cap.material = top_mat
		add_part(isle, cap, Vector3(0, 0.12, 0))
		floating_isles.append({"node": isle, "base_y": d.pos.y, "phase": d.phase, "amp": d.amp})

	# Iconic spinning cyan/gold boost ring floating above the central distant island
	showcase_ring = Node3D.new()
	showcase_ring.position = Vector3(2.5, 15.2, -37.0)
	showcase_ring.rotation_degrees = Vector3(0, 18, 0)
	decor_root.add_child(showcase_ring)
	var torus := TorusMesh.new()
	torus.inner_radius = 2.65
	torus.outer_radius = 3.05
	torus.rings = 28
	torus.ring_segments = 12
	torus.material = make_glow_mat(Color("#54f0df"), Color("#36e0d0"), 1.15)
	add_part(showcase_ring, torus, Vector3.ZERO, Vector3(90, 0, 0))

	# Soft stylized low-poly clouds drifting slowly across the sky
	var cloud_mat := make_mat(Color("#f4f9f7"), 0.95)
	var cloud_defs := [
		{"pos": Vector3(-22, 14, -46), "s": 2.3, "speed": 0.28},
		{"pos": Vector3(14, 17, -54), "s": 2.9, "speed": 0.22},
		{"pos": Vector3(34, 11, -36), "s": 1.8, "speed": 0.34},
		{"pos": Vector3(-38, 10, -32), "s": 2.1, "speed": 0.25},
	]
	for c in cloud_defs:
		var cl := Node3D.new()
		cl.position = c.pos
		decor_root.add_child(cl)
		var s: float = c.s
		for puff in [
			{"o": Vector3(-1.3, -0.1, 0), "r": 1.1},
			{"o": Vector3(0, 0.28, 0), "r": 1.5},
			{"o": Vector3(1.4, -0.05, 0.15), "r": 1.05},
		]:
			var sp := SphereMesh.new()
			sp.radius = puff.r * s
			sp.height = puff.r * 1.45 * s
			sp.radial_segments = 10
			sp.rings = 5
			sp.material = cloud_mat
			add_part(cl, sp, puff.o * s)
		clouds.append({"node": cl, "base_x": c.pos.x, "speed": c.speed})

# --- Public API called by MainMenu ------------------------------------------

func set_sky_preset(sky_id: String) -> void:
	if sky_id == current_sky:
		return
	current_sky = sky_id
	if sky_id == "stairs":
		CustomCourse.apply_sky(env_node, "twilight", sun_light, fill_light, false)
		if env_node.environment:
			env_node.environment.fog_light_color = Color(0.42, 0.34, 0.62)
			env_node.environment.ambient_light_color = Color(0.76, 0.72, 0.98)
			env_node.environment.ambient_light_energy = 0.82
		if sun_light:
			sun_light.light_color = Color(0.92, 0.84, 1.0)
			sun_light.light_energy = 1.25
		return
	CustomCourse.apply_sky(env_node, sky_id, sun_light, fill_light, false)

func set_mouse_parallax(norm_xy: Vector2) -> void:
	parallax_offset = norm_xy.clamp(Vector2(-1, -1), Vector2(1, 1))

func add_orbit_drag(delta_x: float) -> void:
	target_orbit_yaw = clampf(target_orbit_yaw - delta_x * 0.0055, -0.68, 0.68)

func reset_orbit() -> void:
	target_orbit_yaw = 0.0

func show_solo_preview(nickname: String) -> void:
	in_room = false
	var clean := nickname.strip_edges().left(24)
	var fake_members := {
		1: {
			"slot": 0,
			"name": clean if not clean.is_empty() else "Вы",
			"ready": false,
			"bot": false,
			"preview": true,
		}
	}
	sync_members(fake_members, false)

func sync_members(members: Dictionary, room_active: bool) -> void:
	in_room = room_active
	var by_slot := {}
	for id in members:
		var m: Dictionary = members[id]
		var slot := int(m.get("slot", -1))
		if slot >= 0 and slot < SLOT_TRANSFORMS.size():
			by_slot[slot] = {
				"id": id,
				"slot": slot,
				"name": str(m.get("name", "Игрок %d" % (slot + 1))),
				"ready": bool(m.get("ready", false)),
				"bot": bool(m.get("bot", false)),
				"host": int(id) == 1 and room_active,
				"preview": bool(m.get("preview", false)),
			}

	for slot in SLOT_TRANSFORMS.size():
		var want: Dictionary = by_slot.get(slot, {})
		var cur: Dictionary = slot_entries[slot]
		var pad: Dictionary = slot_pads[slot]

		# Hide extra empty pedestals in solo menu so the hero stands on a clean stage
		pad.root.visible = room_active or slot == 0

		if want.is_empty():
			if not cur.is_empty():
				remove_slot_model(slot)
			update_pedestal_ring(slot, false, false, false)
			continue

		var need_spawn := cur.is_empty() or int(cur.get("id", -9999)) != int(want.id) or bool(cur.get("preview", false)) != bool(want.preview)
		if need_spawn:
			if not cur.is_empty():
				remove_slot_model(slot)
			spawn_slot_model(slot, want)
		else:
			var was_ready := bool(cur.get("ready", false))
			var now_ready := bool(want.ready)
			cur["name"] = want.name
			cur["ready"] = now_ready
			cur["bot"] = want.bot
			cur["host"] = want.host
			update_slot_labels(slot, cur)
			if now_ready and not was_ready:
				play_ready_celebration(slot)
		update_pedestal_ring(slot, true, bool(want.ready), bool(want.preview))

func spawn_slot_model(slot: int, info: Dictionary) -> void:
	var pad_root: Node3D = slot_pads[slot].root
	var holder := Node3D.new()
	holder.name = "Occupant"
	pad_root.add_child(holder)

	var avatar := PLAYER_SCENE.instantiate() as Node3D
	holder.add_child(avatar)
	avatar.rotation.y = float(SLOT_TRANSFORMS[slot].yaw)
	avatar.position = Vector3(0, PEDESTAL_TOP_Y + FOOT_OFFSET, 0)
	avatar.grounded = true
	avatar.speed = Vector3.ZERO
	avatar.sway_phase = float(slot) * 1.15

	var col: Color = PolygonController.COLORS[slot % PolygonController.COLORS.size()]
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = col
	body_mat.roughness = 0.58
	avatar.paint(body_mat)

	# Replace default numeric label with a richer 3D lobby nameplate
	var num_lbl := avatar.get_node_or_null("Number") as Label3D
	if num_lbl:
		num_lbl.visible = false

	var name_lbl := Label3D.new()
	name_lbl.name = "NameTag"
	name_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_lbl.font_size = 42
	name_lbl.outline_size = 10
	name_lbl.pixel_size = 0.0052
	name_lbl.position = Vector3(0, PEDESTAL_TOP_Y + 2.02, 0)
	holder.add_child(name_lbl)

	var status_lbl := Label3D.new()
	status_lbl.name = "StatusTag"
	status_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	status_lbl.font_size = 30
	status_lbl.outline_size = 8
	status_lbl.pixel_size = 0.0046
	status_lbl.position = Vector3(0, PEDESTAL_TOP_Y + 1.76, 0)
	holder.add_child(status_lbl)

	var entry := info.duplicate()
	entry["holder"] = holder
	entry["avatar"] = avatar
	entry["name_lbl"] = name_lbl
	entry["status_lbl"] = status_lbl
	entry["base_y"] = PEDESTAL_TOP_Y + FOOT_OFFSET
	entry["hop_y"] = 0.0
	slot_entries[slot] = entry
	update_slot_labels(slot, entry)

	# Juicy drop-in arrival animation (skip drop on initial solo menu preview)
	if not bool(info.get("preview", false)):
		avatar.position.y = PEDESTAL_TOP_Y + FOOT_OFFSET + 2.1
		var tw := avatar.create_tween()
		tw.tween_property(avatar, "position:y", PEDESTAL_TOP_Y + FOOT_OFFSET, 0.36).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_callback(func():
			if is_instance_valid(avatar):
				avatar.flick_arm()
		)

func remove_slot_model(slot: int) -> void:
	var cur: Dictionary = slot_entries[slot]
	var holder: Node3D = cur.get("holder")
	if is_instance_valid(holder):
		holder.queue_free()
	slot_entries[slot] = {}

func update_slot_labels(slot: int, entry: Dictionary) -> void:
	var name_lbl: Label3D = entry.get("name_lbl")
	var status_lbl: Label3D = entry.get("status_lbl")
	if not is_instance_valid(name_lbl) or not is_instance_valid(status_lbl):
		return
	var prefix := "★ " if bool(entry.get("host", false)) else ""
	var suffix := " [бот]" if bool(entry.get("bot", false)) else ""
	name_lbl.text = "%s%s%s" % [prefix, str(entry.get("name", "")), suffix]
	name_lbl.modulate = Color("#fff4c4") if bool(entry.get("host", false)) else Color.WHITE

	if bool(entry.get("preview", false)):
		status_lbl.text = ""
	elif bool(entry.get("ready", false)):
		status_lbl.text = "✓ ГОТОВ"
		status_lbl.modulate = Color("#5bffa8")
	else:
		status_lbl.text = "ожидание…"
		status_lbl.modulate = Color("#b8cdd8")

func play_ready_celebration(slot: int) -> void:
	var entry: Dictionary = slot_entries[slot]
	var avatar: Node3D = entry.get("avatar")
	if not is_instance_valid(avatar):
		return
	avatar.flick_arm()
	var base_y := float(entry.get("base_y", PEDESTAL_TOP_Y + FOOT_OFFSET))
	var tw := avatar.create_tween()
	tw.tween_property(avatar, "position:y", base_y + 0.55, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(avatar, "position:y", base_y, 0.22).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

func update_pedestal_ring(slot: int, occupied: bool, ready: bool, preview: bool) -> void:
	var mat: StandardMaterial3D = slot_pads[slot].ring_mat
	if not occupied:
		mat.albedo_color = Color("#34454f")
		mat.emission = Color("#243640")
		mat.emission_energy_multiplier = 0.22
	elif ready:
		mat.albedo_color = Color("#5effa6")
		mat.emission = Color("#2ce888")
		mat.emission_energy_multiplier = 1.65
	else:
		var col: Color = PolygonController.COLORS[slot % PolygonController.COLORS.size()]
		mat.albedo_color = col.lightened(0.15)
		mat.emission = col
		mat.emission_energy_multiplier = 0.85 if preview else 1.05

# --- Per-frame ambient & camera motion --------------------------------------

func _process(delta: float) -> void:
	time_sec += delta
	for entry in floating_isles:
		var n: Node3D = entry.node
		n.position.y = float(entry.base_y) + sin(time_sec * 0.75 + float(entry.phase)) * float(entry.amp)
	if is_instance_valid(showcase_ring):
		showcase_ring.rotate_z(delta * 0.45)
	for c in clouds:
		var cn: Node3D = c.node
		cn.position.x = float(c.base_x) + sin(time_sec * 0.08 * float(c.speed)) * 6.0

	# Gentle alive look-around sway for lobby characters
	for slot in slot_entries.size():
		var entry: Dictionary = slot_entries[slot]
		if entry.is_empty():
			continue
		var avatar: Node3D = entry.get("avatar")
		if is_instance_valid(avatar):
			var base_yaw := float(SLOT_TRANSFORMS[slot].yaw)
			var sway := sin(time_sec * 1.05 + float(slot) * 1.7) * 0.09
			avatar.rotation.y = base_yaw + sway

	apply_camera(1.0 - exp(-5.5 * delta))

func apply_camera(weight: float) -> void:
	orbit_yaw = lerpf(orbit_yaw, target_orbit_yaw, weight)

	# Frame the island on the right side of the screen so the left sidebar stays unobstructed.
	var target_pivot := Vector3(-1.95, 1.30, -0.35) if in_room else Vector3(-1.15, 1.25, 0.75)
	var target_cam_pos := Vector3(0.0, 2.55, 10.6) if in_room else Vector3(0.0, 1.15, 5.4)
	var target_cam_rot := Vector3(deg_to_rad(-13.0), 0.0, 0.0) if in_room else Vector3(deg_to_rad(-9.0), 0.0, 0.0)

	cam_rig.position = cam_rig.position.lerp(target_pivot, weight)
	var desired_rig_yaw := orbit_yaw + parallax_offset.x * 0.055
	var desired_rig_pitch := -parallax_offset.y * 0.032
	cam_rig.rotation.y = lerpf(cam_rig.rotation.y, desired_rig_yaw, weight)
	cam_rig.rotation.x = lerpf(cam_rig.rotation.x, desired_rig_pitch, weight)

	camera.position = camera.position.lerp(target_cam_pos, weight)
	camera.rotation = camera.rotation.lerp(target_cam_rot, weight)
