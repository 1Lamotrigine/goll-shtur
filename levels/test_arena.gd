extends Node3D

@onready var body := $Polygon
@onready var view := $View
@onready var hud: Label = $Overlay/Hud

var fragments: Array[RigidBody3D] = []
var wind_course: Node3D
var banner_text := ""
var banner_until := 0
var start_ms := 0

func _ready() -> void:
	start_ms = Time.get_ticks_msec()
	preload("res://levels/graphics.gd").enhance_scene($Daylight, [$Sun, $Fill])
	$SkyCourse.explosion.connect(break_chain.bind(true))
	if $SkyCourse.has_method("wind_at"):
		wind_course = $SkyCourse
	if "spawn_position" in $SkyCourse:
		body.spawn = Transform3D(Basis.IDENTITY, $SkyCourse.spawn_position)
		body.global_transform = body.spawn
	if "kill_y" in $SkyCourse:
		body.kill_y = float($SkyCourse.kill_y)
	if $SkyCourse.has_signal("checkpoint_reached"):
		$SkyCourse.checkpoint_reached.connect(func(pos: Vector3, title: String):
			body.spawn = Transform3D(Basis.IDENTITY, pos + Vector3.UP * 1.5)
			banner_text = "Чекпоинт: %s" % title
			banner_until = Time.get_ticks_msec() + 3200
		)
	if $SkyCourse.has_signal("finish_reached"):
		$SkyCourse.finish_reached.connect(func(title: String):
			var elapsed := (Time.get_ticks_msec() - start_ms) / 1000.0
			banner_text = "★ %s · Время: %.1f с ★" % [title, elapsed]
			banner_until = Time.get_ticks_msec() + 8000
		)
	if $SkyCourse.has_signal("boost_triggered"):
		$SkyCourse.boost_triggered.connect(func(target: Node3D, impulse: Vector3, kind: String):
			if target == body and fragments.is_empty():
				if kind == "bounce":
					body.linear_velocity = Vector3(body.linear_velocity.x * 0.45, 0.0, body.linear_velocity.z * 0.45) + impulse
				else:
					body.linear_velocity += impulse
				body.sleeping = false
		)
	body.control_yaw = true
	view.add_excluded_object(body.get_rid())
	view.follow(body.position, body.radius, 0.0)

func _physics_process(delta: float) -> void:
	var focus: Vector3 = body.position if fragments.is_empty() else fragments[0].position
	view.follow(focus, body.radius if fragments.is_empty() else 0.0, delta)
	if not fragments.is_empty():
		if Input.is_action_just_pressed("reset"):
			var dt := get_tree().root.get_node_or_null("DevTools")
			if dt and dt.in_editor_playtest:
				dt.playtest_from_editor(dt.editor_state.get("data", {}), dt.editor_state.get("path", ""), false, 0)
			else:
				reset_fragments()
		return
	if wind_course:
		var wind: Vector3 = wind_course.wind_at(body.position)
		if wind != Vector3.ZERO:
			body.apply_central_force(wind * body.mass)
	body.turn_votes = int(Input.is_physical_key_pressed(KEY_A)) - int(Input.is_physical_key_pressed(KEY_D))
	if body.turn_votes != 0:
		body.sleeping = false

func reset_fragments() -> void:
	for piece in fragments:
		if is_instance_valid(piece):
			piece.queue_free()
	fragments.clear()
	body.global_transform = body.spawn
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.turn_rate = 0.0
	body.cooldown.fill(0)
	body.counts.fill(0)
	body.collision_layer = 1
	body.collision_mask = 1
	body.freeze = false
	body.set_physics_process(true)
	body.show()

func _process(_delta: float) -> void:
	var dt := get_tree().root.get_node_or_null("DevTools")
	var editor_hint := "\nF9 — вернуться в редактор уровней" if (dt and dt.in_editor_playtest) else ""
	if not fragments.is_empty():
		hud.text = "Цепочка разорвана   •   R — начать заново" + editor_hint
		return
	hud.text = "Тренировка   ·   Удерживайте H для подсказок"
	if Input.is_physical_key_pressed(KEY_H):
		var tilt := rad_to_deg(Vector3.UP.angle_to(body.global_basis.y))
		hud.text = "Мышь — обзор   •   A/D — поворот    •    X — разорвать    •    R — сброс    •    Esc — %s\n1  Space/Q → 2      2  W → 3      3  O → 4      4  P → 1\nРывки %s    Высота %.1f м    Скорость %.1f м/с    Крен %.0f°" % [
			"редактор" if (dt and dt.in_editor_playtest) else "меню", str(body.counts), body.position.y, body.linear_velocity.length(), tilt]
	if not banner_text.is_empty() and Time.get_ticks_msec() < banner_until:
		hud.text += "\n" + banner_text
	hud.text += editor_hint


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_X:
		break_chain(body.position)
	elif event.is_action_pressed("ui_cancel", false):
		var dt := get_tree().root.get_node_or_null("DevTools")
		if dt and dt.in_editor_playtest:
			dt.return_to_editor()
		else:
			get_tree().change_scene_to_file("res://ui/main_menu.tscn")

func break_chain(origin: Vector3, blasted := false) -> void:
	if not fragments.is_empty():
		return
	for i in body.slots.size():
		var piece := RigidBody3D.new()
		piece.gravity_scale = body.UNLINKED_GRAVITY_SCALE
		add_child(piece)
		piece.position = body.to_global(body.slots[i])
		var hit := CollisionShape3D.new()
		hit.shape = CapsuleShape3D.new()
		piece.add_child(hit)
		var avatar = body.PLAYER.instantiate()
		piece.add_child(avatar)
		var color := StandardMaterial3D.new()
		color.albedo_color = body.COLORS[body.color_slots[i]]
		avatar.paint(color)
		avatar.get_node("Number").text = str(i + 1)
		piece.linear_velocity = body.linear_velocity + (piece.position - origin).normalized() * 4 + Vector3.UP * 2
		if blasted:
			piece.linear_velocity = body.linear_velocity
			piece.apply_central_impulse($SkyCourse.blast_velocity(piece.position, origin) * piece.mass)
		view.add_excluded_object(piece.get_rid())
		fragments.append(piece)
	body.freeze = true
	body.set_physics_process(false)
	body.collision_layer = 0
	body.collision_mask = 0
	body.hide()
