extends SpringArm3D

const SENSITIVITY := 0.0025
var initialized := false
var zoom := 1.0
var previous_mouse_mode := Input.MOUSE_MODE_VISIBLE
@onready var course := $"../SkyCourse"

func _ready() -> void:
	add_to_group(&"orbit_camera")
	var sphere := SphereShape3D.new()
	sphere.radius = 0.24
	shape = sphere
	margin = 0.08
	rotation.x = deg_to_rad(-17)
	previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _exit_tree() -> void:
	Input.mouse_mode = previous_mouse_mode

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotation.y = wrapf(rotation.y - event.screen_relative.x * SENSITIVITY, -PI, PI)
		rotation.x = clampf(rotation.x - event.screen_relative.y * SENSITIVITY, deg_to_rad(-72), deg_to_rad(55))
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = maxf(0.7, zoom - 0.1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = minf(1.5, zoom + 0.1)

func follow(focus: Vector3, group_radius: float, delta: float) -> void:
	var target := focus + Vector3.UP * (0.65 if group_radius > 0 else 0.55)
	var distance := (4.0 + group_radius * 1.8) * zoom
	var weight := 1.0 - exp(-12.0 * delta)
	if not initialized or position.distance_squared_to(target) > 144.0:
		weight = 1.0
		initialized = true
	position = position.lerp(target, weight)
	if course.has_method("camera_pivot"):
		position = course.camera_pivot(position, 0.24 + margin)
	spring_length = lerpf(spring_length, distance, weight)
