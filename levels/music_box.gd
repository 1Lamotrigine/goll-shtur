extends "res://levels/sky_course.gd"

# Stations lie on a lattice. Only chosen edges receive a playable surface.
const GRID := Vector2i(5, 4)
const SPACING := 17.0
const STATION_RADIUS := 4.8
var layout_seed: int
var route: Array[Vector2i] = []
var shortcuts: Array[Vector2i] = [] # Pairs of indices into route.
var drums: Array[Node3D] = []
var chime: AudioStreamPlayer
var notes: Array[AudioStreamWAV] = []
var last_station := -1

func _ready() -> void:
	chime = AudioStreamPlayer.new()
	add_child(chime)
	chime.volume_db = -12
	for semitone in [0, 2, 4, 7, 9, 12]:
		notes.append(make_note(261.63 * pow(2.0, float(semitone) / 12.0)))
	build_plan(layout_seed)
	var ivory := material(Color("#f3dcae"))
	var lacquer := material(Color("#783449"))
	var brass := material(Color("#d99849"))
	var enamel := material(Color("#27877d"))
	for i in route.size():
		var at := station(i)
		var drum := CylinderMesh.new()
		drum.top_radius = STATION_RADIUS
		drum.bottom_radius = STATION_RADIUS
		drum.height = 1.0
		drum.material = lacquer
		var shape := CylinderShape3D.new()
		shape.radius = STATION_RADIUS
		shape.height = 1.0
		solid(at + Vector3.DOWN * 0.5, drum, shape)
		var wheel := Node3D.new()
		add_child(wheel)
		wheel.position = at + Vector3.DOWN * 1.35
		drums.append(wheel)
		for tooth in 12:
			var key := BoxMesh.new()
			key.size = Vector3(1.1, 0.5, 1.1)
			key.material = brass
			var angle := TAU * tooth / 12
			visual(wheel, key, Vector3(cos(angle), 0, sin(angle)) * 4.6).rotation.y = -angle
		if i > 0:
			bridge(station(i - 1), at, 5.8, ivory)
	for pair in shortcuts:
		var a := station(pair.x)
		var b := station(pair.y)
		var middle := a.lerp(b, 0.5) + Vector3.UP * 2.2
		bridge(a.lerp(middle, 0.7), b.lerp(middle, 0.7), 4.4, enamel)
	signboard(Vector3(-2, 0, 2), "Шкатулка приливов\nПо клавишам — к финалу\nБирюзовые — срезки")
	var finish := station(route.size() - 1)
	var crown := TorusMesh.new()
	crown.inner_radius = 1.35
	crown.outer_radius = 1.6
	crown.material = brass
	visual(self, crown, finish + Vector3.UP * 5).rotation.x = PI / 2
	signboard(finish, "Кода\nКонец мелодии")

func build_plan(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	# Grow a spanning tree, then take its diameter as the main phrase.
	var tree := {}
	var stack: Array[Vector2i] = [Vector2i.ZERO]
	tree[Vector2i.ZERO] = []
	while not stack.is_empty():
		var cell := stack.back() as Vector2i
		var options: Array[Vector2i] = []
		for delta: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := cell + delta
			if Rect2i(Vector2i.ZERO, GRID).has_point(next) and not tree.has(next):
				options.append(next)
		if options.is_empty():
			stack.pop_back()
			continue
		var next := options[rng.randi_range(0, options.size() - 1)]
		tree[cell].append(next)
		tree[next] = [cell]
		stack.append(next)
	var first := longest_path(tree, Vector2i.ZERO)
	route = longest_path(tree, first.back())
	shortcuts.clear()
	# Only connect physically adjacent stations far apart along the score.
	# Keep successive shortcuts disjoint so the entire course cannot be skipped at once.
	var i := 0
	while i < route.size():
		var choices: Array[int] = []
		for j in range(i + 3, mini(route.size(), i + 8)):
			if route[i].distance_squared_to(route[j]) == 1:
				choices.append(j)
		if choices.is_empty():
			i += 1
		else:
			var end := choices[rng.randi_range(0, choices.size() - 1)]
			shortcuts.append(Vector2i(i, end))
			i = end + 1

func longest_path(tree: Dictionary, start: Vector2i) -> Array[Vector2i]:
	var queue: Array[Vector2i] = [start]
	var parent := {}
	parent[start] = start
	var cursor := 0
	while cursor < queue.size():
		var cell := queue[cursor]
		cursor += 1
		for next: Vector2i in tree[cell]:
			if not parent.has(next):
				parent[next] = cell
				queue.append(next)
	var path: Array[Vector2i] = [queue.back()]
	while path.back() != start:
		path.append(parent[path.back()])
	path.reverse()
	return path

func station(i: int) -> Vector3:
	var cell := route[i] - route[0]
	return Vector3(cell.x * SPACING, 0, cell.y * SPACING)

func bridge(a: Vector3, b: Vector3, width: float, tint: Material) -> void:
	var size := Vector3(width, 0.55, a.distance_to(b))
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = tint
	var shape := BoxShape3D.new()
	shape.size = size
	var key := solid(a.lerp(b, 0.5) + Vector3.DOWN * 0.32, mesh, shape)
	key.rotation.y = atan2(b.x - a.x, b.z - a.z)

func solid(at: Vector3, mesh: Mesh, shape: Shape3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 3
	add_child(body)
	body.position = at
	visual(body, mesh, Vector3.ZERO)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	return body

func _process(delta: float) -> void:
	for i in drums.size():
		drums[i].rotate_y(delta * (0.3 if i % 2 == 0 else -0.3))
	# The spring arm pivot follows the local player in both play modes.
	var focus: Vector3 = get_node("../View").position
	for i in drums.size():
		var offset := focus - station(i)
		if absf(offset.y) < 4.0 and Vector2(offset.x, offset.z).length() < STATION_RADIUS:
			if last_station != i:
				last_station = i
				chime.stream = notes[-1] if i == route.size() - 1 else notes[i % 5]
				chime.play()
			break

func make_note(frequency: float) -> AudioStreamWAV:
	var note := AudioStreamWAV.new()
	note.format = AudioStreamWAV.FORMAT_16_BITS
	note.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(note.mix_rate * 2)
	for i in note.mix_rate:
		var time := float(i) / note.mix_rate
		var phase := TAU * frequency * time
		var sample := sin(phase) + 0.24 * sin(phase * 3.01) * exp(-8 * time)
		var envelope := minf(time * 180, 1.0) * exp(-6 * time)
		data.encode_s16(i * 2, roundi(22000 * sample * envelope))
	note.data = data
	return note
