extends "res://levels/sky_course.gd"

signal checkpoint_reached(pos: Vector3, title: String)
signal finish_reached(title: String)
signal boost_triggered(target: Node3D, impulse: Vector3, kind: String)

const Graphics := preload("res://levels/graphics.gd")
const BUILTIN_DIR := "res://levels/maps"
const USER_DIR := "user://maps"
const FORMAT_VERSION := 1

const SKY_PRESETS := {
	"day": {
		"label": "Ясный день",
		"top": Color(0.50, 0.80, 0.98),
		"horizon": Color(0.50, 0.80, 0.98),
		"ground_horizon": Color(0.50, 0.80, 0.98),
		"ground_bottom": Color(0.50, 0.80, 0.98),
		"sky_curve": 0.12,
		"ground_curve": 0.04,
		"sun_angle_max": 26.0,
		"sun_curve": 0.09,
		"sky_energy": 1.08,
		"ambient": Color(0.84, 0.93, 1.0),
		"ambient_sky": 0.82,
		"energy": 0.72,
		"exposure": 1.06,
		"agx_contrast": 1.22,
		"fog_color": Color(0.50, 0.80, 0.98),
		"fog_energy": 1.05,
		"fog_sun_scatter": 0.28,
		"fog_aerial": 0.65,
		"fog_sky_affect": 0.22,
		"fog_begin": 52.0,
		"fog_end": 270.0,
		"glow_intensity": 0.42,
		"glow_bloom": 0.06,
		"glow_threshold": 1.05,
		"brightness": 1.02,
		"contrast": 1.04,
		"saturation": 1.10,
		"sun_rot": Vector3(-56.0, -25.0, 0.0),
		"sun_color": Color(1.0, 0.96, 0.88),
		"sun_energy": 1.32,
		"fill_rot": Vector3(-24.0, 140.0, 0.0),
		"fill_color": Color(0.68, 0.84, 1.0),
		"fill_energy": 0.32,
	},
	"dawn": {
		"label": "Золотой рассвет",
		"top": Color(0.20, 0.36, 0.72),
		"horizon": Color(0.99, 0.75, 0.56),
		"ground_horizon": Color(0.86, 0.68, 0.64),
		"ground_bottom": Color(0.26, 0.24, 0.40),
		"sky_curve": 0.14,
		"ground_curve": 0.045,
		"sun_angle_max": 32.0,
		"sun_curve": 0.11,
		"sky_energy": 1.12,
		"ambient": Color(0.98, 0.86, 0.80),
		"ambient_sky": 0.85,
		"energy": 0.74,
		"exposure": 1.08,
		"agx_contrast": 1.22,
		"fog_color": Color(0.96, 0.78, 0.66),
		"fog_energy": 1.05,
		"fog_sun_scatter": 0.45,
		"fog_aerial": 0.72,
		"fog_sky_affect": 0.25,
		"fog_begin": 46.0,
		"fog_end": 250.0,
		"glow_intensity": 0.52,
		"glow_bloom": 0.09,
		"glow_threshold": 1.0,
		"brightness": 1.03,
		"contrast": 1.05,
		"saturation": 1.12,
		"sun_rot": Vector3(-26.0, -40.0, 0.0),
		"sun_color": Color(1.0, 0.84, 0.66),
		"sun_energy": 1.45,
		"fill_rot": Vector3(-28.0, 140.0, 0.0),
		"fill_color": Color(0.56, 0.70, 0.98),
		"fill_energy": 0.36,
	},
	"sunset": {
		"label": "Закат",
		"top": Color(0.18, 0.14, 0.38),
		"horizon": Color(0.98, 0.48, 0.30),
		"ground_horizon": Color(0.70, 0.38, 0.36),
		"ground_bottom": Color(0.16, 0.11, 0.24),
		"sky_curve": 0.16,
		"ground_curve": 0.05,
		"sun_angle_max": 36.0,
		"sun_curve": 0.12,
		"sky_energy": 1.10,
		"ambient": Color(0.92, 0.68, 0.68),
		"ambient_sky": 0.84,
		"energy": 0.68,
		"exposure": 1.08,
		"agx_contrast": 1.25,
		"fog_color": Color(0.90, 0.52, 0.42),
		"fog_energy": 1.0,
		"fog_sun_scatter": 0.55,
		"fog_aerial": 0.70,
		"fog_sky_affect": 0.28,
		"fog_begin": 42.0,
		"fog_end": 240.0,
		"glow_intensity": 0.58,
		"glow_bloom": 0.10,
		"glow_threshold": 0.98,
		"brightness": 1.02,
		"contrast": 1.06,
		"saturation": 1.14,
		"sun_rot": Vector3(-18.0, -58.0, 0.0),
		"sun_color": Color(1.0, 0.66, 0.42),
		"sun_energy": 1.55,
		"fill_rot": Vector3(-30.0, 122.0, 0.0),
		"fill_color": Color(0.46, 0.52, 0.88),
		"fill_energy": 0.38,
	},
	"twilight": {
		"label": "Сумерки",
		"top": Color(0.05, 0.09, 0.22),
		"horizon": Color(0.22, 0.40, 0.60),
		"ground_horizon": Color(0.16, 0.28, 0.42),
		"ground_bottom": Color(0.05, 0.08, 0.16),
		"sky_curve": 0.18,
		"ground_curve": 0.05,
		"sun_angle_max": 18.0,
		"sun_curve": 0.07,
		"sky_energy": 0.95,
		"ambient": Color(0.56, 0.76, 1.0),
		"ambient_sky": 0.78,
		"energy": 0.76,
		"exposure": 1.10,
		"agx_contrast": 1.20,
		"fog_color": Color(0.24, 0.40, 0.58),
		"fog_energy": 0.95,
		"fog_sun_scatter": 0.22,
		"fog_aerial": 0.65,
		"fog_sky_affect": 0.28,
		"fog_begin": 40.0,
		"fog_end": 220.0,
		"glow_intensity": 0.68,
		"glow_bloom": 0.12,
		"glow_threshold": 0.92,
		"brightness": 1.04,
		"contrast": 1.05,
		"saturation": 1.12,
		"sun_rot": Vector3(-42.0, 32.0, 0.0),
		"sun_color": Color(0.76, 0.88, 1.0),
		"sun_energy": 1.05,
		"fill_rot": Vector3(-30.0, -148.0, 0.0),
		"fill_color": Color(0.38, 0.58, 0.84),
		"fill_energy": 0.42,
	},
}

var layout_seed := 0
var map_path := ""
var map_json := ""
var map_data := {}
var spawn_position := Vector3(0, 2, 0)
var kill_y := -18.0

var vents: Array[Dictionary] = []
var checkpoints: Array[Dictionary] = []
var rings: Array[Dictionary] = []
var bounces: Array[Dictionary] = []
var finish_nodes: Array[Node3D] = []
var active_checkpoint := -1
var finish_done := false
var boost_until := {}
var chime: AudioStreamPlayer
var sounds := {}

func _ready() -> void:
	if map_data.is_empty():
		if not map_json.is_empty():
			map_data = parse_map_json(map_json)
		elif not map_path.is_empty():
			map_data = load_map_data(map_path)
	if map_data.is_empty():
		map_data = default_map_data()
	setup_audio()
	build_from_data(map_data)

func setup_audio() -> void:
	chime = AudioStreamPlayer.new()
	chime.volume_db = -10.0
	add_child(chime)
	sounds["checkpoint"] = make_chord([523.25, 659.25, 783.99], 0.45)
	sounds["ring"] = make_chord([587.33, 880.0], 0.32)
	sounds["bounce"] = make_sweep(210.0, 540.0, 0.22)
	sounds["finish"] = make_chord([523.25, 659.25, 783.99, 1046.5], 0.85)

func play_sound(key: String) -> void:
	if chime and sounds.has(key):
		chime.stream = sounds[key]
		chime.play()

func build_from_data(data: Dictionary) -> void:
	spawn_position = vec3_from(data.get("spawn", [0.0, 2.0, 0.0]), Vector3(0, 2, 0))
	kill_y = float(data.get("kill_y", -18.0))
	var env_node := get_node_or_null("../Daylight") as WorldEnvironment
	var sun_node := get_node_or_null("../Sun") as DirectionalLight3D
	var fill_node := get_node_or_null("../Fill") as DirectionalLight3D
	if env_node:
		apply_sky(env_node, str(data.get("sky", "day")), sun_node, fill_node, false)
	var objects: Array = data.get("objects", [])
	for raw in objects:
		if not raw is Dictionary:
			continue
		spawn_object(raw)

func spawn_object(item: Dictionary) -> void:
	var kind := str(item.get("type", "block"))
	var pos := vec3_from(item.get("pos", [0, 0, 0]))
	var rot := vec3_from(item.get("rot", [0, 0, 0]))
	match kind:
		"block":
			var size := vec3_from(item.get("size", [8, 1, 8]), Vector3(8, 1, 8))
			var col := color_from(item.get("color", "#4b8f6a"))
			var body := StaticBody3D.new()
			body.collision_layer = 3
			add_child(body)
			body.position = pos
			body.rotation_degrees = rot
			var mesh := BoxMesh.new()
			mesh.size = size
			mesh.material = make_mat(col)
			visual(body, mesh, Vector3.ZERO)
			var shape := BoxShape3D.new()
			shape.size = size
			var hit := CollisionShape3D.new()
			hit.shape = shape
			body.add_child(hit)
		"ramp":
			var size := vec3_from(item.get("size", [6, 3, 8]), Vector3(6, 3, 8))
			var col := color_from(item.get("color", "#5f937a"))
			var body := StaticBody3D.new()
			body.collision_layer = 3
			add_child(body)
			body.position = pos
			body.rotation_degrees = rot
			visual(body, make_ramp_mesh(size, make_mat(col)), Vector3.ZERO)
			var hit := CollisionShape3D.new()
			hit.shape = make_ramp_shape(size)
			body.add_child(hit)
		"cylinder":
			var radius := maxf(0.3, float(item.get("radius", 4.0)))
			var height := maxf(0.2, float(item.get("height", 1.5)))
			var col := color_from(item.get("color", "#527fa8"))
			var body := StaticBody3D.new()
			body.collision_layer = 3
			add_child(body)
			body.position = pos
			body.rotation_degrees = rot
			var mesh := CylinderMesh.new()
			mesh.top_radius = radius
			mesh.bottom_radius = radius
			mesh.height = height
			mesh.radial_segments = 24
			mesh.material = make_mat(col)
			visual(body, mesh, Vector3.ZERO)
			var shape := CylinderShape3D.new()
			shape.radius = radius
			shape.height = height
			var hit := CollisionShape3D.new()
			hit.shape = shape
			body.add_child(hit)
		"vent":
			var reach := maxf(2.0, float(item.get("reach", 14.0)))
			var strength := maxf(1.0, float(item.get("strength", 14.0)))
			var radius := maxf(0.8, float(item.get("radius", 2.2)))
			var vent := build_vent_node(pos, rot, reach, radius)
			add_child(vent)
			vents.append({"node": vent, "reach": reach, "strength": strength, "radius": radius})
		"mine":
			var radius := maxf(0.5, float(item.get("radius", 1.0)))
			create_mine(pos)
			if not mines.is_empty():
				mines[-1].scale = Vector3.ONE * radius
		"bounce":
			var radius := maxf(0.8, float(item.get("radius", 2.6)))
			var power := maxf(4.0, float(item.get("power", 15.0)))
			var col := color_from(item.get("color", "#36e0b8"))
			var pad := build_bounce_node(pos, rot, radius, col, false)
			add_child(pad)
			var area := pad.get_node("Trigger") as Area3D
			area.monitoring = is_authority_active()
			var idx := bounces.size()
			bounces.append({"node": pad, "power": power})
			area.body_entered.connect(on_bounce_entered.bind(idx))
		"ring":
			var radius := maxf(1.8, float(item.get("radius", 4.2)))
			var boost := maxf(0.0, float(item.get("boost", 9.0)))
			var col := color_from(item.get("color", "#4ae8d8"))
			var ring := build_ring_node(pos, rot, radius, col, false)
			add_child(ring)
			var area := ring.get_node("Trigger") as Area3D
			area.monitoring = is_authority_active()
			var idx := rings.size()
			rings.append({"node": ring, "boost": boost, "lit": false})
			area.body_entered.connect(on_ring_entered.bind(idx))
		"checkpoint":
			var radius := maxf(1.2, float(item.get("radius", 2.8)))
			var title := str(item.get("text", "Чекпоинт %d" % (checkpoints.size() + 1)))
			var node := build_checkpoint_node(pos, radius, title, false)
			add_child(node)
			var area := node.get_node("Trigger") as Area3D
			area.monitoring = is_authority_active()
			var idx := checkpoints.size()
			checkpoints.append({"node": node, "pos": pos, "title": title})
			area.body_entered.connect(on_checkpoint_entered.bind(idx))
		"sign":
			var text := str(item.get("text", "Подсказка"))
			var board := build_sign_node(pos, rot, text)
			add_child(board)
		"finish":
			var radius := maxf(1.5, float(item.get("radius", 3.6)))
			var title := str(item.get("text", "Финиш!"))
			var node := build_finish_node(pos, radius, title, false)
			add_child(node)
			finish_nodes.append(node)
			var area := node.get_node("Trigger") as Area3D
			area.monitoring = is_authority_active()
			area.body_entered.connect(on_finish_entered.bind(title))

func is_authority_active() -> bool:
	if multiplayer.multiplayer_peer == null or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return true
	return multiplayer.is_server()

func is_player_body(body: Node3D) -> bool:
	return body is CharacterBody3D or body == get_node_or_null("../Polygon")

func _process(delta: float) -> void:
	for node in finish_nodes:
		var crown := node.get_node_or_null("Crown") as Node3D
		if crown:
			crown.rotate_y(delta * 1.1)
			crown.position.y = 3.8 + sin(Time.get_ticks_msec() * 0.0028) * 0.25
	for entry in rings:
		var halo := entry.node.get_node_or_null("Halo") as Node3D
		if halo:
			halo.rotate_z(delta * (1.8 if entry.lit else 0.5))

func wind_at(point: Vector3) -> Vector3:
	var push := Vector3.ZERO
	for entry in vents:
		var vent: Node3D = entry.node
		var offset := point - vent.global_position
		var axis := vent.global_basis.y.normalized()
		var along := offset.dot(axis)
		var reach: float = entry.reach
		var rad: float = entry.radius
		if along >= -0.2 and along < reach:
			var radial_sq := (offset - axis * along).length_squared()
			if radial_sq < rad * rad:
				push += axis * float(entry.strength) * (1.0 - maxf(0.0, along) / reach)
	return push

func camera_pivot(focus: Vector3, _clearance: float) -> Vector3:
	return focus

# --- Trigger handlers -------------------------------------------------------

func can_boost(body: Node3D, tag: String, cooldown_ms := 380) -> bool:
	var key := "%d:%s" % [body.get_instance_id(), tag]
	var now := Time.get_ticks_msec()
	if boost_until.get(key, 0) > now:
		return false
	boost_until[key] = now + cooldown_ms
	return true

func on_bounce_entered(body: Node3D, idx: int) -> void:
	if not is_player_body(body) or not can_boost(body, "bounce:%d" % idx, 320):
		return
	var entry: Dictionary = bounces[idx]
	var axis: Vector3 = entry.node.global_basis.y.normalized()
	var impulse := axis * float(entry.power)
	boost_triggered.emit(body, impulse, "bounce")
	if multiplayer.get_peers().is_empty():
		fx_bounce(idx)
	else:
		fx_bounce.rpc(idx)

@rpc("authority", "call_local", "reliable")
func fx_bounce(idx: int) -> void:
	if idx < 0 or idx >= bounces.size():
		return
	play_sound("bounce")
	var pad: Node3D = bounces[idx].node
	var cap := pad.get_node_or_null("Cap") as Node3D
	if cap:
		var tw := create_tween()
		tw.tween_property(cap, "position:y", 0.58, 0.08)
		tw.tween_property(cap, "position:y", 0.24, 0.22)

func on_ring_entered(body: Node3D, idx: int) -> void:
	if not is_player_body(body) or not can_boost(body, "ring:%d" % idx, 450):
		return
	var entry: Dictionary = rings[idx]
	var ring_node: Node3D = entry.node
	var forward := -ring_node.global_basis.z.normalized()
	# Boost along whichever direction the player is crossing the ring.
	var vel := Vector3.ZERO
	if body is RigidBody3D:
		vel = body.linear_velocity
	elif body is CharacterBody3D:
		vel = body.velocity
	if vel.dot(forward) < -0.5:
		forward = -forward
	var impulse := (forward * 0.85 + Vector3.UP * 0.35).normalized() * float(entry.boost)
	if float(entry.boost) > 0.01:
		boost_triggered.emit(body, impulse, "ring")
	if multiplayer.get_peers().is_empty():
		fx_ring(idx)
	else:
		fx_ring.rpc(idx)

@rpc("authority", "call_local", "reliable")
func fx_ring(idx: int) -> void:
	if idx < 0 or idx >= rings.size():
		return
	play_sound("ring")
	rings[idx].lit = true
	var halo := rings[idx].node.get_node_or_null("Halo") as MeshInstance3D
	if halo:
		var gold := make_emissive_mat(Color("#ffd859"), Color("#ffae2b"), 0.8)
		halo.material_override = gold
		var tw := create_tween()
		tw.tween_property(halo, "scale", Vector3.ONE * 1.18, 0.14)
		tw.tween_property(halo, "scale", Vector3.ONE, 0.22)

func on_checkpoint_entered(body: Node3D, idx: int) -> void:
	if not is_player_body(body) or active_checkpoint == idx:
		return
	active_checkpoint = idx
	var entry: Dictionary = checkpoints[idx]
	checkpoint_reached.emit(entry.pos, entry.title)
	if multiplayer.get_peers().is_empty():
		fx_checkpoint(idx)
	else:
		fx_checkpoint.rpc(idx)

@rpc("authority", "call_local", "reliable")
func fx_checkpoint(idx: int) -> void:
	active_checkpoint = idx
	play_sound("checkpoint")
	for i in checkpoints.size():
		var beacon := checkpoints[i].node.get_node_or_null("Beacon") as MeshInstance3D
		if beacon:
			var col := Color("#3de88c") if i == idx else Color("#53b5e8")
			beacon.material_override = make_emissive_mat(col, col, 0.9 if i == idx else 0.35)

func on_finish_entered(body: Node3D, title: String) -> void:
	if finish_done or not is_player_body(body):
		return
	finish_done = true
	finish_reached.emit(title)
	if multiplayer.get_peers().is_empty():
		fx_finish()
	else:
		fx_finish.rpc()

@rpc("authority", "call_local", "reliable")
func fx_finish() -> void:
	finish_done = true
	play_sound("finish")

# --- Shared visual builders (used by both gameplay and Level Editor) --------

static func make_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.78
	return m

static func make_emissive_mat(color: Color, emit: Color, energy := 0.55) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = emit
	m.emission_energy_multiplier = energy
	m.roughness = 0.35
	return m

static func add_mesh(parent: Node3D, mesh: Mesh, at := Vector3.ZERO) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	parent.add_child(part)
	part.position = at
	return part

static func make_ramp_vertices(size: Vector3) -> PackedVector3Array:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	# Bottom 4 corners + top back edge (slopes up towards -Z).
	return PackedVector3Array([
		Vector3(-hx, -hy, hz),   # 0 front-left-bottom
		Vector3(hx, -hy, hz),    # 1 front-right-bottom
		Vector3(hx, -hy, -hz),   # 2 back-right-bottom
		Vector3(-hx, -hy, -hz),  # 3 back-left-bottom
		Vector3(-hx, hy, -hz),   # 4 back-left-top
		Vector3(hx, hy, -hz),    # 5 back-right-top
	])

static func make_ramp_mesh(size: Vector3, mat: Material) -> ArrayMesh:
	var v := make_ramp_vertices(size)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	var faces := [
		# Slope (facing +Y, +Z)
		[0, 4, 5], [0, 5, 1],
		# Bottom (facing -Y)
		[0, 1, 2], [0, 2, 3],
		# Back vertical (facing -Z)
		[3, 2, 5], [3, 5, 4],
		# Left triangle (facing -X)
		[0, 3, 4],
		# Right triangle (facing +X)
		[1, 5, 2],
	]
	for tri in faces:
		var a: Vector3 = v[tri[0]]
		var b: Vector3 = v[tri[1]]
		var c: Vector3 = v[tri[2]]
		var n := (c - a).cross(b - a).normalized()
		st.set_normal(n)
		st.add_vertex(a)
		st.set_normal(n)
		st.add_vertex(b)
		st.set_normal(n)
		st.add_vertex(c)
	return st.commit()

static func make_ramp_shape(size: Vector3) -> ConvexPolygonShape3D:
	var shape := ConvexPolygonShape3D.new()
	shape.points = make_ramp_vertices(size)
	return shape

static func build_vent_node(pos: Vector3, rot: Vector3, reach: float, radius: float) -> Node3D:
	var vent := Node3D.new()
	vent.position = pos
	vent.rotation_degrees = rot
	var disc := CylinderMesh.new()
	disc.top_radius = maxf(0.8, radius * 0.72)
	disc.bottom_radius = maxf(0.9, radius * 0.8)
	disc.height = 0.34
	disc.material = make_mat(Color("#1e2330"))
	add_mesh(vent, disc)
	var rim := TorusMesh.new()
	rim.inner_radius = maxf(0.55, radius * 0.56)
	rim.outer_radius = maxf(0.78, radius * 0.72)
	rim.material = make_emissive_mat(Color("#6ae6ff"), Color("#38c7f0"), 0.5)
	var rim_mesh := add_mesh(vent, rim, Vector3.UP * 0.14)
	rim_mesh.rotation.x = PI * 0.5
	var air := CPUParticles3D.new()
	vent.add_child(air)
	air.position.y = 0.25
	air.amount = 36
	air.lifetime = clampf(reach / 8.5, 0.5, 2.8)
	air.preprocess = air.lifetime
	air.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	air.emission_ring_radius = radius * 0.65
	air.emission_ring_inner_radius = 0.15
	air.emission_ring_height = 0.1
	air.emission_ring_axis = Vector3.UP
	air.direction = Vector3.UP
	air.spread = 3.0
	air.gravity = Vector3.ZERO
	air.initial_velocity_min = 7.5
	air.initial_velocity_max = 9.0
	air.local_coords = true
	var streak := BoxMesh.new()
	streak.size = Vector3(0.06, 0.75, 0.06)
	streak.material = make_emissive_mat(Color("#d8f6ff"), Color("#7be4ff"), 0.4)
	air.mesh = streak
	return vent

static func build_bounce_node(pos: Vector3, rot: Vector3, radius: float, col: Color, editor_mode: bool) -> Node3D:
	var pad := Node3D.new()
	pad.position = pos
	pad.rotation_degrees = rot
	var base := CylinderMesh.new()
	base.top_radius = radius
	base.bottom_radius = radius * 1.08
	base.height = 0.28
	base.radial_segments = 20
	base.material = make_mat(Color("#25303b"))
	add_mesh(pad, base, Vector3.UP * 0.14)
	var cap_mesh := CylinderMesh.new()
	cap_mesh.top_radius = radius * 0.84
	cap_mesh.bottom_radius = radius * 0.84
	cap_mesh.height = 0.18
	cap_mesh.radial_segments = 20
	cap_mesh.material = make_emissive_mat(col, col, 0.7)
	var cap := add_mesh(pad, cap_mesh, Vector3.UP * 0.28)
	cap.name = "Cap"
	if not editor_mode:
		var solid := StaticBody3D.new()
		solid.collision_layer = 3
		pad.add_child(solid)
		var bs := CylinderShape3D.new()
		bs.radius = radius
		bs.height = 0.28
		var bc := CollisionShape3D.new()
		bc.shape = bs
		bc.position.y = 0.14
		solid.add_child(bc)
		var trigger := Area3D.new()
		trigger.name = "Trigger"
		trigger.collision_layer = 0
		pad.add_child(trigger)
		var ts := CylinderShape3D.new()
		ts.radius = radius * 0.95
		ts.height = 1.0
		var tc := CollisionShape3D.new()
		tc.shape = ts
		tc.position.y = 0.65
		trigger.add_child(tc)
	return pad

static func build_ring_node(pos: Vector3, rot: Vector3, radius: float, col: Color, editor_mode: bool) -> Node3D:
	var ring := Node3D.new()
	ring.position = pos
	ring.rotation_degrees = rot
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.4, radius - 0.34)
	torus.outer_radius = radius
	torus.rings = 28
	torus.ring_segments = 12
	torus.material = make_emissive_mat(col, col, 0.55)
	var halo := add_mesh(ring, torus)
	halo.name = "Halo"
	halo.rotation.x = PI * 0.5
	if not editor_mode:
		var trigger := Area3D.new()
		trigger.name = "Trigger"
		trigger.collision_layer = 0
		ring.add_child(trigger)
		var ts := CylinderShape3D.new()
		ts.radius = maxf(0.8, radius - 0.15)
		ts.height = 1.4
		var tc := CollisionShape3D.new()
		tc.shape = ts
		tc.rotation.x = PI * 0.5
		trigger.add_child(tc)
	return ring

static func build_checkpoint_node(pos: Vector3, radius: float, title: String, editor_mode: bool) -> Node3D:
	var node := Node3D.new()
	node.position = pos
	var base := CylinderMesh.new()
	base.top_radius = radius
	base.bottom_radius = radius * 1.06
	base.height = 0.22
	base.radial_segments = 24
	base.material = make_mat(Color("#2a3642"))
	add_mesh(node, base, Vector3.UP * 0.11)
	var ring := TorusMesh.new()
	ring.inner_radius = radius * 0.72
	ring.outer_radius = radius * 0.9
	ring.material = make_emissive_mat(Color("#53b5e8"), Color("#53b5e8"), 0.45)
	var beacon := add_mesh(node, ring, Vector3.UP * 0.24)
	beacon.name = "Beacon"
	beacon.rotation.x = PI * 0.5
	var pole := CylinderMesh.new()
	pole.top_radius = 0.08
	pole.bottom_radius = 0.12
	pole.height = 2.4
	pole.material = make_mat(Color("#ced8e0"))
	add_mesh(node, pole, Vector3(radius * 0.85, 1.2, 0))
	var label := Label3D.new()
	label.text = title
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 34
	label.pixel_size = 0.007
	label.modulate = Color("#c8f5ff")
	node.add_child(label)
	label.position = Vector3(0, 2.7, 0)
	if not editor_mode:
		var trigger := Area3D.new()
		trigger.name = "Trigger"
		trigger.collision_layer = 0
		node.add_child(trigger)
		var ts := CylinderShape3D.new()
		ts.radius = radius + 0.5
		ts.height = 4.2
		var tc := CollisionShape3D.new()
		tc.shape = ts
		tc.position.y = 2.0
		trigger.add_child(tc)
	return node

static func build_finish_node(pos: Vector3, radius: float, title: String, editor_mode: bool) -> Node3D:
	var node := Node3D.new()
	node.position = pos
	var base := CylinderMesh.new()
	base.top_radius = radius
	base.bottom_radius = radius * 1.1
	base.height = 0.36
	base.radial_segments = 28
	base.material = make_mat(Color("#3a2f44"))
	add_mesh(node, base, Vector3.UP * 0.18)
	var inner := CylinderMesh.new()
	inner.top_radius = radius * 0.84
	inner.bottom_radius = radius * 0.84
	inner.height = 0.08
	inner.radial_segments = 28
	inner.material = make_emissive_mat(Color("#ffd859"), Color("#ffae2b"), 0.75)
	add_mesh(node, inner, Vector3.UP * 0.38)
	var crown := TorusMesh.new()
	crown.inner_radius = 1.15
	crown.outer_radius = 1.5
	crown.material = make_emissive_mat(Color("#ffe26a"), Color("#ffaa22"), 0.85)
	var crown_node := add_mesh(node, crown, Vector3.UP * 3.8)
	crown_node.name = "Crown"
	crown_node.rotation.x = PI * 0.5
	var label := Label3D.new()
	label.text = title
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 42
	label.pixel_size = 0.008
	label.modulate = Color("#fff09c")
	node.add_child(label)
	label.position = Vector3(0, 5.7, 0)
	if not editor_mode:
		var trigger := Area3D.new()
		trigger.name = "Trigger"
		trigger.collision_layer = 0
		node.add_child(trigger)
		var ts := CylinderShape3D.new()
		ts.radius = radius + 0.6
		ts.height = 5.5
		var tc := CollisionShape3D.new()
		tc.shape = ts
		tc.position.y = 2.7
		trigger.add_child(tc)
	return node

static func build_sign_node(pos: Vector3, rot: Vector3, caption: String) -> Node3D:
	var board := Node3D.new()
	board.position = pos
	board.rotation_degrees = rot
	var lines := maxi(1, caption.count("\n") + 1)
	var h := maxf(1.25, 0.48 * lines + 0.45)
	var post := BoxMesh.new()
	post.size = Vector3(0.16, 1.7, 0.16)
	post.material = make_mat(Color("#8c5933"))
	add_mesh(board, post, Vector3.UP * 0.85)
	var panel := BoxMesh.new()
	panel.size = Vector3(4.2, h, 0.16)
	panel.material = make_mat(Color("#1f4d47"))
	add_mesh(board, panel, Vector3.UP * (1.2 + h * 0.5))
	var label := Label3D.new()
	label.text = caption
	label.font_size = 36
	label.pixel_size = 0.0062
	label.outline_size = 6
	board.add_child(label)
	label.position = Vector3(0, 1.2 + h * 0.5, 0.095)
	return board

static func build_mine_preview(pos: Vector3, radius: float) -> Node3D:
	var mine := Node3D.new()
	mine.position = pos
	mine.scale = Vector3.ONE * radius
	var shell := SphereMesh.new()
	shell.radius = 0.7
	shell.height = 1.4
	shell.material = make_mat(Color("#881e42"))
	add_mesh(mine, shell)
	var spike := CylinderMesh.new()
	spike.top_radius = 0.0
	spike.bottom_radius = 0.14
	spike.height = 0.42
	spike.radial_segments = 6
	spike.material = make_mat(Color("#aeb8bf"))
	for i in 16:
		var y := 1.0 - (i + 0.5) / 8.0
		var radial := sqrt(maxf(0.0, 1.0 - y * y))
		var axis := Vector3(cos(i * 2.4) * radial, y, sin(i * 2.4) * radial)
		add_mesh(mine, spike, axis * 0.84).quaternion = Quaternion(Vector3.UP, axis)
	return mine

static func apply_sky(env_node: WorldEnvironment, sky_id: String, sun: DirectionalLight3D = null, fill: DirectionalLight3D = null, editor_mode := false) -> void:
	var preset: Dictionary = SKY_PRESETS.get(sky_id, SKY_PRESETS["day"])
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = preset.top
	sky_mat.sky_horizon_color = preset.horizon
	sky_mat.sky_curve = float(preset.sky_curve)
	sky_mat.ground_horizon_color = preset.ground_horizon
	sky_mat.ground_bottom_color = preset.ground_bottom
	sky_mat.ground_curve = float(preset.ground_curve)
	sky_mat.sun_angle_max = float(preset.sun_angle_max)
	sky_mat.sun_curve = float(preset.sun_curve)
	sky_mat.energy_multiplier = float(preset.sky_energy)
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = preset.ambient
	env.ambient_light_sky_contribution = float(preset.ambient_sky)
	env.ambient_light_energy = float(preset.energy)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = float(preset.exposure)
	env.tonemap_agx_contrast = float(preset.agx_contrast)

	env.ssao_enabled = true
	env.ssao_radius = 1.15
	env.ssao_intensity = 1.35
	env.ssao_power = 1.45
	env.ssao_detail = 0.45
	env.ssao_horizon = 0.08
	env.ssao_light_affect = 0.22

	env.glow_enabled = true
	env.glow_normalized = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_intensity = float(preset.glow_intensity)
	env.glow_strength = 0.82
	env.glow_bloom = float(preset.glow_bloom)
	env.glow_hdr_threshold = float(preset.glow_threshold)
	env.glow_hdr_scale = 1.8
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.75)
	env.set_glow_level(2, 0.55)
	env.set_glow_level(3, 0.28)
	env.set_glow_level(4, 0.12)

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = preset.fog_color
	env.fog_light_energy = float(preset.fog_energy)
	env.fog_sun_scatter = float(preset.fog_sun_scatter)
	env.fog_aerial_perspective = float(preset.fog_aerial)
	env.fog_sky_affect = float(preset.fog_sky_affect)
	env.fog_depth_curve = 1.25
	env.fog_depth_begin = 110.0 if editor_mode else float(preset.fog_begin)
	env.fog_depth_end = 480.0 if editor_mode else float(preset.fog_end)

	env.adjustment_enabled = true
	env.adjustment_brightness = float(preset.brightness)
	env.adjustment_contrast = float(preset.contrast)
	env.adjustment_saturation = float(preset.saturation)

	env_node.environment = env

	if sun:
		sun.rotation_degrees = preset.sun_rot
		sun.light_color = preset.sun_color
		sun.light_energy = float(preset.sun_energy)
		sun.light_angular_distance = 0.75
		sun.shadow_enabled = true
		sun.shadow_bias = 0.04
		sun.shadow_normal_bias = 1.5
		sun.shadow_blur = 1.6
		sun.directional_shadow_blend_splits = true
		sun.directional_shadow_fade_start = 0.82
		sun.directional_shadow_max_distance = 220.0 if editor_mode else 180.0
		sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
	if fill:
		fill.rotation_degrees = preset.fill_rot
		fill.light_color = preset.fill_color
		fill.light_energy = float(preset.fill_energy)
		fill.shadow_enabled = false
		fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	Graphics.enhance_scene(env_node, [sun, fill], editor_mode)

# --- Audio synthesis --------------------------------------------------------

func make_chord(freqs: Array, duration: float) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var samples := int(wav.mix_rate * duration)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var scale := 18000.0 / maxf(1.0, float(freqs.size()))
	for i in samples:
		var t := float(i) / wav.mix_rate
		var env := minf(t * 90.0, 1.0) * exp(-5.0 * t / duration)
		var v := 0.0
		for f in freqs:
			v += sin(TAU * float(f) * t)
		data.encode_s16(i * 2, clampi(roundi(v * scale * env), -32767, 32767))
	wav.data = data
	return wav

func make_sweep(start_hz: float, end_hz: float, duration: float) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var samples := int(wav.mix_rate * duration)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var phase := 0.0
	for i in samples:
		var t := float(i) / wav.mix_rate
		var f := lerpf(start_hz, end_hz, t / duration)
		phase += TAU * f / wav.mix_rate
		var env := minf(t * 140.0, 1.0) * exp(-8.0 * t / duration)
		data.encode_s16(i * 2, clampi(roundi(sin(phase) * 19000.0 * env), -32767, 32767))
	wav.data = data
	return wav

# --- Serialization & Discovery API -----------------------------------------

static func vec3_from(val: Variant, fallback := Vector3.ZERO) -> Vector3:
	if val is Vector3:
		return val
	if val is Array and val.size() >= 3:
		return Vector3(float(val[0]), float(val[1]), float(val[2]))
	return fallback

static func vec3_to(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]

static func color_from(val: Variant, fallback := Color("#4b8f6a")) -> Color:
	if val is Color:
		return val
	if val is String and Color.html_is_valid(val):
		return Color.html(val)
	return fallback

static func default_map_data(title := "Новый уровень") -> Dictionary:
	return {
		"version": FORMAT_VERSION,
		"name": title,
		"sky": "day",
		"kill_y": -18.0,
		"spawn": [0.0, 2.0, 0.0],
		"objects": [
			{"type": "block", "pos": [0.0, -0.5, 0.0], "rot": [0.0, 0.0, 0.0], "size": [14.0, 1.0, 14.0], "color": "#4f8d63"},
			{"type": "sign", "pos": [-4.0, 0.0, -4.5], "rot": [0.0, 25.0, 0.0], "text": title + "\nE — соединиться\nSpace — рывок"},
			{"type": "block", "pos": [0.0, 3.0, -24.0], "rot": [0.0, 0.0, 0.0], "size": [12.0, 1.0, 12.0], "color": "#468980"},
			{"type": "ring", "pos": [0.0, 4.5, -12.0], "rot": [0.0, 0.0, 0.0], "radius": 4.2, "boost": 9.0, "color": "#4ae8d8"},
			{"type": "finish", "pos": [0.0, 3.5, -24.0], "radius": 3.2, "text": "Финиш!"},
		],
	}

static func default_item(kind: String, pos := Vector3.ZERO) -> Dictionary:
	var p := vec3_to(pos)
	match kind:
		"block":
			return {"type": "block", "pos": p, "rot": [0.0, 0.0, 0.0], "size": [8.0, 1.0, 8.0], "color": "#4f8d63"}
		"ramp":
			return {"type": "ramp", "pos": p, "rot": [0.0, 0.0, 0.0], "size": [6.0, 3.0, 8.0], "color": "#5d9379"}
		"cylinder":
			return {"type": "cylinder", "pos": p, "rot": [0.0, 0.0, 0.0], "radius": 4.5, "height": 1.5, "color": "#4d7ea8"}
		"vent":
			return {"type": "vent", "pos": p, "rot": [0.0, 0.0, 0.0], "reach": 15.0, "strength": 15.0, "radius": 2.4}
		"mine":
			return {"type": "mine", "pos": p, "radius": 1.0}
		"bounce":
			return {"type": "bounce", "pos": p, "rot": [0.0, 0.0, 0.0], "radius": 2.6, "power": 16.0, "color": "#36e0b8"}
		"ring":
			return {"type": "ring", "pos": p, "rot": [0.0, 0.0, 0.0], "radius": 4.4, "boost": 9.5, "color": "#4ae8d8"}
		"checkpoint":
			return {"type": "checkpoint", "pos": p, "radius": 2.8, "text": "Чекпоинт"}
		"sign":
			return {"type": "sign", "pos": p, "rot": [0.0, 0.0, 0.0], "text": "Табличка"}
		"finish":
			return {"type": "finish", "pos": p, "radius": 3.6, "text": "Финиш!"}
		_:
			return {"type": "block", "pos": p, "rot": [0.0, 0.0, 0.0], "size": [6.0, 1.0, 6.0], "color": "#4f8d63"}

static func parse_map_json(text: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}

static func serialize_map_data(data: Dictionary) -> String:
	return JSON.stringify(data, "  ", false)

static func load_map_data(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if not f:
		return {}
	return parse_map_json(f.get_as_text())

static func save_map_data(path: String, data: Dictionary) -> int:
	var dir_path := path.get_base_dir()
	var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	if err != OK and err != ERR_ALREADY_EXISTS:
		return err
	var f := FileAccess.open(path, FileAccess.WRITE)
	if not f:
		return FileAccess.get_open_error()
	f.store_string(serialize_map_data(data))
	f.close()
	return OK

static func slugify(title: String) -> String:
	var translit := {
		"а":"a","б":"b","в":"v","г":"g","д":"d","е":"e","ё":"e","ж":"zh","з":"z","и":"i","й":"y",
		"к":"k","л":"l","м":"m","н":"n","о":"o","п":"p","р":"r","с":"s","т":"t","у":"u","ф":"f",
		"х":"h","ц":"ts","ч":"ch","ш":"sh","щ":"sch","ъ":"","ы":"y","ь":"","э":"e","ю":"yu","я":"ya",
	}
	var out := ""
	for ch in title.to_lower():
		if translit.has(ch):
			out += translit[ch]
		elif (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
		elif ch in [" ", "-", "_"] and not out.ends_with("_") and not out.is_empty():
			out += "_"
	out = out.trim_suffix("_")
	return out if not out.is_empty() else "custom_level"

static func list_maps() -> Array[Dictionary]:
	var found := {}
	for entry in [[BUILTIN_DIR, true], [USER_DIR, false]]:
		var dir_path: String = entry[0]
		var builtin: bool = entry[1]
		var dir := DirAccess.open(dir_path)
		if not dir:
			continue
		dir.list_dir_begin()
		var fname := dir.get_next()
		while not fname.is_empty():
			if not dir.current_is_dir() and fname.ends_with(".json"):
				var full := dir_path.path_join(fname)
				var data := load_map_data(full)
				if not data.is_empty():
					var id := fname.get_basename()
					if not found.has(id) or not builtin:
						found[id] = {
							"id": id,
							"name": str(data.get("name", id)),
							"path": full,
							"builtin": builtin,
							"sky": str(data.get("sky", "day")),
						}
			fname = dir.get_next()
		dir.list_dir_end()
	var result: Array[Dictionary] = []
	for item in found.values():
		result.append(item)
	result.sort_custom(func(a: Dictionary, b: Dictionary):
		if a.id == "coop_archipelago":
			return true
		if b.id == "coop_archipelago":
			return false
		if a.builtin != b.builtin:
			return a.builtin
		return str(a.name).naturalnocasecmp_to(str(b.name)) < 0
	)
	return result
