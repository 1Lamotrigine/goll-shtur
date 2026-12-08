extends Node3D

var members: Dictionary
var walkers: Array[CharacterBody3D] = []
const WALK_SPEED := 5.5
const RUN_SPEED := 8.8
const JUMP_SPEED := 7.6
const COYOTE_TIME := 0.13
const JUMP_BUFFER_TIME := 0.13
const GROUND_ACCEL := 48.0
const GROUND_DECEL := 52.0
const AIR_ACCEL := 24.0
var running := PackedByteArray()
var directions := []
var horiz_vel: Array[Vector2] = []
var coyote_time := PackedFloat32Array()
var jump_buffer := PackedFloat32Array()
var peer_for_slot := {}
var client_auth_seq := PackedInt32Array()
var local_auth_seq := 0
var remote_velocities := PackedVector3Array()
var remote_grounded := PackedByteArray()
@export_range(1.0, 10.0, 0.1) var link_distance := 4.5
var votes := []
var joined := false
var prompts: Array[Label3D] = []
var conflicts: Array[Label3D] = []
var warn_until := PackedInt64Array()
# Two snapshot intervals absorb irregular arrivals on Wi-Fi.
const PLAYBACK_DELAY := 6.0
var frames: Array[Dictionary] = []
var playback_tick := 0.0
var sent_direction := Vector2.ZERO
var sent_sprint := false
var received := false
var last_snapshot_tick := -1
var last_sync_ms := 0
var local_slot: int
var tick := 0
var recoil := PackedVector3Array()
var view_angles := PackedFloat32Array()
var sent_angle := 0.0
@onready var view := $View
var wind_course: Node3D
@onready var body := $Polygon
var kill_y := -10.0
var banner_text := ""
var banner_until := 0
var start_ms := 0

# --- DevTools state (authoritative on the host, mirrored to guests) ---
var bot_slots := PackedInt32Array()
var bot_mode := "follow"
var bot_pull := "relay"
var bot_link := true
var relay_delay := 0.25
var auto_interval := 1.2
var leader_slot := 0
var pending_pulls := []
var debug_links := false
var link_mesh: MeshInstance3D

func _ready() -> void:
	start_ms = Time.get_ticks_msec()
	preload("res://levels/graphics.gd").enhance_scene($Daylight, [$Sun, $Fill])
	for id in members:
		if members[id].get("bot", false):
			bot_slots.append(members[id].slot)
	if members.has(1):
		leader_slot = members[1].slot
	if multiplayer.is_server():
		body.pull_accepted.connect(on_pull_accepted)
		publish_dev.call_deferred()
	if $SkyCourse.has_method("wind_at"):
		wind_course = $SkyCourse
	if "spawn_position" in $SkyCourse:
		body.spawn = Transform3D(Basis.IDENTITY, $SkyCourse.spawn_position)
		body.global_transform = body.spawn
	if "kill_y" in $SkyCourse:
		kill_y = float($SkyCourse.kill_y)
		body.kill_y = kill_y
	if $SkyCourse.has_signal("checkpoint_reached"):
		$SkyCourse.checkpoint_reached.connect(on_checkpoint)
	if $SkyCourse.has_signal("finish_reached"):
		$SkyCourse.finish_reached.connect(on_finish)
	if $SkyCourse.has_signal("boost_triggered"):
		$SkyCourse.boost_triggered.connect(on_boost)
	view.add_excluded_object(body.get_rid())
	view_angles.resize(members.size())
	$SkyCourse.explosion.connect(on_explosion)
	recoil.resize(members.size())
	running.resize(members.size())
	directions.resize(members.size())
	directions.fill(Vector2.ZERO)
	horiz_vel.resize(members.size())
	horiz_vel.fill(Vector2.ZERO)
	coyote_time.resize(members.size())
	jump_buffer.resize(members.size())
	client_auth_seq.resize(members.size())
	remote_velocities.resize(members.size())
	remote_grounded.resize(members.size())
	for id in members:
		if not members[id].get("bot", false):
			peer_for_slot[members[id].slot] = id
	votes.resize(members.size())
	votes.fill(false)
	local_slot = members[multiplayer.get_unique_id()].slot
	body.freeze = true
	body.hide()
	body.collision_layer = 0
	body.collision_mask = 0
	body.set_physics_process(false)
	for i in members.size():
		var walker := CharacterBody3D.new()
		walker.floor_snap_length = 0.35
		add_child(walker)
		walker.position = body.spawn.origin + body.slots[i]
		var shape := CollisionShape3D.new()
		shape.shape = CapsuleShape3D.new()
		walker.add_child(shape)
		var avatar = body.PLAYER.instantiate()
		walker.add_child(avatar)
		avatar.position.y = -0.43
		var mat := StandardMaterial3D.new()
		mat.albedo_color = body.COLORS[body.color_slots[i]]
		avatar.paint(mat)
		avatar.get_node("Number").text = str(i + 1)
		body.CUES.lifter(avatar, body.COLORS[body.color_slots[posmod(i-1,members.size())]])
		if i == local_slot:
			body.CUES.ring(avatar, Vector3.DOWN * 0.46, mat.albedo_color)
		var prompt := Label3D.new()
		prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		walker.add_child(prompt)
		prompt.position.y = 1.65
		prompts.append(prompt)
		if i in bot_slots:
			var tag := Label3D.new()
			tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			tag.text = "бот"
			tag.font_size = 24
			tag.modulate = Color(1, 1, 1, 0.7)
			walker.add_child(tag)
			tag.position.y = 1.35
		warn_until.append(0)
		var indicator := Label3D.new()
		indicator.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		indicator.modulate = mat.albedo_color
		body.add_child(indicator)
		indicator.position = body.slots[i] + Vector3.UP * 2
		conflicts.append(indicator)
		walkers.append(walker)
		view.add_excluded_object(walker.get_rid())
	view.follow(walkers[local_slot].position, 0.0, 0.0)

func _physics_process(delta: float) -> void:
	tick += 1
	var direction := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))).limit_length()
	if multiplayer.is_server():
		running[local_slot] = int(Input.is_physical_key_pressed(KEY_SHIFT))
		directions[local_slot] = direction
		view_angles[local_slot] = view.rotation.y
		drive_bots()
		for i in members.size():
			body.cooldown[i] = maxf(0, body.cooldown[i] - delta)
			if not joined:
				if is_remote_human(i):
					var avatar := walkers[i].get_node("Player")
					avatar.speed = remote_velocities[i]
					avatar.grounded = remote_grounded[i] == 1
				else:
					simulate_walker(i, delta, i == local_slot and Input.is_physical_key_pressed(KEY_SPACE))
		if joined:
			if wind_course:
				var wind: Vector3 = wind_course.wind_at(body.position)
				if wind != Vector3.ZERO:
					body.apply_central_force(wind * body.mass)
			var turn_balance := 0
			for input_direction: Vector2 in directions:
				turn_balance -= int(signf(input_direction.x))
			body.turn_votes = turn_balance
			if turn_balance != 0:
				body.sleeping = false
		if not joined and votes.has(true) and not group_is_close():
			for a in walkers.size():
				for b in range(a+1, walkers.size()):
					if walkers[a].position.distance_to(walkers[b].position) > link_distance:
						warn_until[a] = tick + 60
						warn_until[b] = tick + 60
			votes.fill(false)
		if joined and body.position.y < kill_y:
			body.global_transform = body.spawn
			body.linear_velocity = Vector3.ZERO
			body.angular_velocity = Vector3.ZERO
		if tick % 3 == 0:
			send_state()
	else:
		var sprint := Input.is_physical_key_pressed(KEY_SHIFT)
		if not joined:
			running[local_slot] = int(sprint)
			directions[local_slot] = direction
			view_angles[local_slot] = view.rotation.y
			simulate_walker(local_slot, delta, Input.is_physical_key_pressed(KEY_SPACE))
			if tick % 2 == 0 or direction != sent_direction or sprint != sent_sprint:
				send_client_pose()
				sent_angle = view.rotation.y
				sent_direction = direction
				sent_sprint = sprint
		else:
			if direction != sent_direction or sprint != sent_sprint or (direction != Vector2.ZERO and sent_angle != view.rotation.y) or tick % 6 == 0:
				movement.rpc_id(1, direction, sprint, view.rotation.y)
				sent_angle = view.rotation.y
				sent_direction = direction
				sent_sprint = sprint
		var now := Time.get_ticks_msec()
		if now - last_sync_ms >= 1000:
			last_sync_ms = now
			request_state.rpc_id(1)
	var focus: Vector3 = body.position if joined else walkers[local_slot].position
	view.follow(focus, body.radius if joined else 0.0, delta)
	var left := false
	var right := false
	for d: Vector2 in directions:
		left = left or d.x < 0
		right = right or d.x > 0
	for i in walkers.size():
		conflicts[i].text = ("←" if directions[i].x < 0 else "→") if joined and left and right and directions[i].x != 0 else ""
		prompts[i].modulate = Color.ORANGE_RED if tick < warn_until[i] else Color.WHITE
		prompts[i].text = "Слишком далеко" if tick < warn_until[i] else ("✓" if votes[i] else ("E — взяться за руки" if i == local_slot and group_is_close() else ""))
	$Overlay/Hud.text = "Игрок %d   ·   Удерживайте H для подсказок" % (local_slot + 1)
	if Input.is_physical_key_pressed(KEY_H):
		$Overlay/Hud.text = "Игрок %d   •   Мышь — обзор   •   Esc — выйти\n" % (local_slot+1)
		$Overlay/Hud.text += "A/D — поворот   Space — поднять соседа   X — разорвать" if joined else "WASD — ходьба   Shift — бег   Space — прыжок   E — соединиться (%d/%d)" % [votes.count(true), members.size()]

	if not joined and not group_is_close():
		$Overlay/Hud.text += "\nСоберитесь ближе: между любыми двумя игроками — до %.1f м" % link_distance
	if not banner_text.is_empty() and Time.get_ticks_msec() < banner_until:
		$Overlay/Hud.text += "\n" + banner_text
	var dt := get_tree().root.get_node_or_null("DevTools")
	if dt and dt.in_editor_playtest:
		$Overlay/Hud.text += "\nF9 — вернуться в редактор уровней"

func _process(delta: float) -> void:
	draw_links()
	if not multiplayer.is_server() and received:
		var lead := last_snapshot_tick - playback_tick
		var pace := clampf(1.0 + (lead - PLAYBACK_DELAY) * 0.025, 0.90, 1.10)
		playback_tick = minf(last_snapshot_tick, playback_tick + delta * Engine.physics_ticks_per_second * pace)
		while frames.size() > 1 and frames[1].tick <= playback_tick:
			frames.pop_front()
		var first := frames[0]
		var next := frames[mini(1, frames.size() - 1)]
		var weight := clampf((playback_tick - first.tick) / maxf(1, next.tick - first.tick), 0, 1)
		body.transform = first.pose.interpolate_with(next.pose, weight)
		for i in walkers.size():
			if not joined and i == local_slot:
				continue
			walkers[i].position = first.positions[i].lerp(next.positions[i], weight)
			var avatar := walkers[i].get_node("Player")
			avatar.speed = first.velocities[i].lerp(next.velocities[i], weight)
			avatar.grounded = first.grounded[i] if weight < 0.5 else next.grounded[i]

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_ESCAPE:
		var dt := get_tree().root.get_node_or_null("DevTools")
		if dt and dt.in_editor_playtest:
			dt.return_to_editor()
		else:
			get_parent().close_room("Вы вышли из комнаты")
	elif event.physical_keycode == KEY_X and joined:
		if multiplayer.is_server():
			break_chain(body.position)
		else:
			request_break.rpc_id(1)
	elif event.physical_keycode in [KEY_SPACE, KEY_E]:
		var link: bool = event.physical_keycode == KEY_E
		if not joined and not link:
			jump_buffer[local_slot] = JUMP_BUFFER_TIME
		elif multiplayer.is_server():
			act(local_slot, link)
		else:
			if link and not joined:
				send_client_pose()
			action.rpc_id(1, link)

func is_remote_human(slot: int) -> bool:
	return peer_for_slot.has(slot) and int(peer_for_slot[slot]) != 1

func simulate_walker(slot: int, delta: float, holding_jump: bool) -> void:
	var walker := walkers[slot]
	var on_floor := walker.is_on_floor()
	if on_floor:
		coyote_time[slot] = COYOTE_TIME
	else:
		coyote_time[slot] = maxf(0.0, coyote_time[slot] - delta)
	jump_buffer[slot] = maxf(0.0, jump_buffer[slot] - delta)

	var pace := RUN_SPEED if running[slot] else WALK_SPEED
	var target_move: Vector2 = directions[slot].rotated(-view_angles[slot]) * pace
	var accel := (GROUND_ACCEL if target_move.length_squared() > 0.01 else GROUND_DECEL) if on_floor else AIR_ACCEL
	horiz_vel[slot] = horiz_vel[slot].move_toward(target_move, accel * delta)
	walker.velocity.x = horiz_vel[slot].x + recoil[slot].x
	walker.velocity.z = horiz_vel[slot].y + recoil[slot].z

	if jump_buffer[slot] > 0.0 and coyote_time[slot] > 0.0:
		jump(slot)

	var g: float = walker.get_gravity().length() * float(body.UNLINKED_GRAVITY_SCALE)
	if walker.velocity.y > 0.0:
		if not holding_jump:
			g *= 2.4
		elif walker.velocity.y < 1.2:
			g *= 0.85
		else:
			g *= 1.35
	else:
		g *= 0.85 if walker.velocity.y > -1.2 else 1.85
	walker.velocity.y -= g * delta

	if wind_course:
		var wind: Vector3 = wind_course.wind_at(walker.position)
		walker.velocity += Vector3(wind.x, wind.y * delta, wind.z)
	walker.move_and_slide()
	for collision_index in walker.get_slide_collision_count():
		var normal := walker.get_slide_collision(collision_index).get_normal()
		if recoil[slot].dot(normal) < 0:
			recoil[slot] = recoil[slot].slide(normal)
	recoil[slot] = recoil[slot].move_toward(Vector3.ZERO, delta * 11.0)
	walker.get_node("Player").speed = walker.get_real_velocity()
	walker.get_node("Player").grounded = walker.is_on_floor()
	if walker.position.y < kill_y:
		walker.position = body.spawn.origin + body.slots[slot]
		walker.velocity = Vector3.ZERO
		horiz_vel[slot] = Vector2.ZERO
		recoil[slot] = Vector3.ZERO
		coyote_time[slot] = 0.0
		jump_buffer[slot] = 0.0

func send_client_pose() -> void:
	var w := walkers[local_slot]
	client_pose.rpc_id(1, local_auth_seq, w.position, w.get_real_velocity(), w.is_on_floor(), directions[local_slot], running[local_slot] == 1, view.rotation.y)

@rpc("any_peer", "unreliable_ordered")
func client_pose(seq: int, pos: Vector3, vel: Vector3, grounded: bool, direction: Vector2, sprint: bool, angle: float) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or not members.has(id) or joined:
		return
	var slot: int = members[id].slot
	if seq != client_auth_seq[slot]:
		return
	if not pos.is_finite() or not vel.is_finite() or not direction.is_finite() or not is_finite(angle):
		return
	walkers[slot].position = pos
	remote_velocities[slot] = vel
	remote_grounded[slot] = int(grounded)
	view_angles[slot] = angle
	running[slot] = int(sprint)
	directions[slot] = direction.limit_length()

@rpc("any_peer", "reliable")
func client_jump_flick() -> void:
	var id := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or not members.has(id) or joined:
		return
	var slot: int = members[id].slot
	remote_jump_flick(slot)
	for peer_id in multiplayer.get_peers():
		if peer_id != id:
			remote_jump_flick.rpc_id(peer_id, slot)
	if slot == leader_slot and bot_mode == "mirror":
		for bot in bot_slots:
			jump_buffer[bot] = JUMP_BUFFER_TIME

@rpc("authority", "reliable")
func override_local_walker(seq: int, pos: Vector3, vel: Vector3, rec: Vector3) -> void:
	if joined:
		show_walkers()
	local_auth_seq = seq
	var w := walkers[local_slot]
	w.position = pos
	w.velocity = vel
	horiz_vel[local_slot] = Vector2.ZERO
	recoil[local_slot] = rec
	coyote_time[local_slot] = 0.0
	jump_buffer[local_slot] = 0.0

@rpc("authority", "reliable")
func apply_local_impulse(vel_y: float, set_min_y: bool, add_recoil: Vector3) -> void:
	if joined:
		return
	var w := walkers[local_slot]
	if set_min_y:
		w.velocity.y = maxf(w.velocity.y, vel_y)
	else:
		w.velocity.y += vel_y
	recoil[local_slot] += add_recoil
	coyote_time[local_slot] = 0.0

@rpc("authority", "call_remote", "reliable")
func sync_spawn(origin: Vector3) -> void:
	body.spawn = Transform3D(Basis.IDENTITY, origin)

func push_walker_override(slot: int, pos: Vector3, vel: Vector3, rec: Vector3) -> void:
	walkers[slot].position = pos
	walkers[slot].velocity = vel
	horiz_vel[slot] = Vector2.ZERO
	recoil[slot] = rec
	coyote_time[slot] = 0.0
	jump_buffer[slot] = 0.0
	if is_remote_human(slot):
		client_auth_seq[slot] += 1
		remote_velocities[slot] = vel
		remote_grounded[slot] = 0
		override_local_walker.rpc_id(int(peer_for_slot[slot]), client_auth_seq[slot], pos, vel, rec)

@rpc("any_peer","unreliable_ordered")
func movement(direction: Vector2, sprint: bool, angle: float) -> void:
	var id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and members.has(id) and direction.is_finite() and is_finite(angle):
		view_angles[members[id].slot] = angle
		running[members[id].slot] = int(sprint)
		directions[members[id].slot] = direction.limit_length()

@rpc("any_peer","reliable")
func action(link: bool) -> void:
	var id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and members.has(id):
		act(members[id].slot, link)

@rpc("any_peer","reliable")
func request_break() -> void:
	if multiplayer.is_server() and members.has(multiplayer.get_remote_sender_id()):
		break_chain(body.position)

@rpc("authority","reliable")
func remote_flash(target: int, boosted: bool) -> void:
	if joined:
		body.flash_target(target, boosted)

@rpc("authority","reliable")
func remote_jump_flick(slot: int) -> void:
	walkers[slot].get_node("Player").flick_arm()

func group_is_close() -> bool:
	for i in walkers.size():
		for j in range(i + 1, walkers.size()):
			if walkers[i].position.distance_squared_to(walkers[j].position) > link_distance * link_distance:
				return false
	return true

func act(slot: int, link: bool) -> void:
	if joined:
		if not link:
			if body.request_pull(slot) and not multiplayer.get_peers().is_empty():
				remote_flash.rpc((slot + 1) % walkers.size(), body.last_pull_boosted)
	elif link:
		if not group_is_close():
			votes.fill(false)
			return
		votes[slot] = not votes[slot]
		sync_bot_votes()
		if votes.count(true) == members.size():
			link_now()
	elif not link:
		jump_buffer[slot] = JUMP_BUFFER_TIME

func link_now() -> void:
	var center := Vector3.ZERO
	for walker in walkers:
		center += walker.position / members.size()
	body.transform = Transform3D(Basis.IDENTITY, center + Vector3.UP)
	set_joined()

func jump(slot: int) -> void:
	walkers[slot].velocity.y = JUMP_SPEED
	coyote_time[slot] = 0.0
	jump_buffer[slot] = 0.0
	remote_jump_flick(slot)
	if multiplayer.is_server():
		if not multiplayer.get_peers().is_empty():
			remote_jump_flick.rpc(slot)
		if slot == leader_slot and bot_mode == "mirror":
			for bot in bot_slots:
				jump_buffer[bot] = JUMP_BUFFER_TIME
	else:
		send_client_pose()
		client_jump_flick.rpc_id(1)

func on_explosion(origin: Vector3) -> void:
	if joined:
		break_chain(origin, true)
		return
	for i in walkers.size():
		var impulse: Vector3 = $SkyCourse.blast_velocity(walkers[i].position, origin)
		var rec := Vector3(impulse.x, 0, impulse.z)
		if is_remote_human(i):
			apply_local_impulse.rpc_id(int(peer_for_slot[i]), impulse.y, false, rec)
		else:
			walkers[i].velocity.y += impulse.y
			recoil[i] += rec

func on_checkpoint(pos: Vector3, title: String) -> void:
	if not multiplayer.is_server():
		return
	body.spawn = Transform3D(Basis.IDENTITY, pos + Vector3.UP * 1.5)
	if multiplayer.get_peers().is_empty():
		announce("Чекпоинт: %s" % title, 3200)
	else:
		sync_spawn.rpc(body.spawn.origin)
		announce.rpc("Чекпоинт: %s" % title, 3200)

func on_finish(title: String) -> void:
	if not multiplayer.is_server():
		return
	var elapsed := (Time.get_ticks_msec() - start_ms) / 1000.0
	var msg := "★ %s · Время: %.1f с ★" % [title, elapsed]
	if multiplayer.get_peers().is_empty():
		announce(msg, 8000)
	else:
		announce.rpc(msg, 8000)

func on_boost(target: Node3D, impulse: Vector3, kind: String) -> void:
	if not multiplayer.is_server():
		return
	if target == body and joined:
		if kind == "bounce":
			body.linear_velocity = Vector3(body.linear_velocity.x * 0.45, 0.0, body.linear_velocity.z * 0.45) + impulse
		else:
			body.linear_velocity += impulse
		body.sleeping = false
	elif target is CharacterBody3D and not joined:
		var idx := walkers.find(target)
		if idx >= 0:
			var rec := Vector3(impulse.x, 0.0, impulse.z) * (1.0 if kind == "bounce" else 0.7)
			var vy := impulse.y if kind == "bounce" else impulse.y * 0.7
			if is_remote_human(idx):
				apply_local_impulse.rpc_id(int(peer_for_slot[idx]), vy, kind == "bounce", rec)
			elif kind == "bounce":
				walkers[idx].velocity.y = maxf(walkers[idx].velocity.y, vy)
				recoil[idx] += rec
			else:
				walkers[idx].velocity.y += vy
				recoil[idx] += rec

@rpc("authority", "call_local", "reliable")
func announce(text: String, duration_ms := 3500) -> void:
	banner_text = text
	banner_until = Time.get_ticks_msec() + duration_ms

func break_chain(origin: Vector3, blasted := false) -> void:
	if not joined:
		return
	for i in walkers.size():
		var point: Vector3 = body.to_global(body.slots[i])
		var kick := (point - origin).normalized() * 4 + Vector3.UP * 2
		if blasted:
			kick = $SkyCourse.blast_velocity(point, origin)
		var vel: Vector3 = body.linear_velocity + kick
		var rec := Vector3(vel.x, 0, vel.z)
		push_walker_override(i, point, vel, rec)
	votes.fill(false)
	show_walkers()

func show_walkers() -> void:
	joined = false
	body.freeze = true
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.turn_votes = 0
	body.turn_rate = 0.0
	body.collision_layer = 0
	body.collision_mask = 0
	body.hide()
	for walker in walkers:
		walker.show()
		walker.collision_layer = 1
		walker.collision_mask = 1

func set_joined() -> void:
	joined = true
	for walker in walkers:
		walker.hide()
		walker.collision_layer = 0
		walker.collision_mask = 0
	body.show()
	if multiplayer.is_server():
		body.collision_layer = 1
		body.collision_mask = 1
		body.control_yaw = true
		body.freeze = false

func send_state(recipient := 0) -> void:
	var positions := PackedVector3Array()
	var velocities := PackedVector3Array()
	var grounded := PackedByteArray()
	for i in walkers.size():
		var walker := walkers[i]
		if is_remote_human(i):
			velocities.append(remote_velocities[i])
			grounded.append(remote_grounded[i])
		else:
			velocities.append(walker.get_real_velocity())
			grounded.append(int(walker.is_on_floor()))
		positions.append(walker.position)
	var state := [positions, velocities, grounded, body.transform, votes, joined, directions, warn_until, tick, body.turn_rate]
	if recipient:
		recover_state.rpc_id(recipient, state)
	else:
		snapshot.rpc(state)

@rpc("any_peer","reliable")
func request_state() -> void:
	var id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and members.has(id):
		send_state(id)

@rpc("authority","reliable")
func recover_state(state: Array) -> void:
	apply_snapshot.callv(state)

@rpc("authority","call_remote","unreliable_ordered", 1)
func snapshot(state: Array) -> void:
	apply_snapshot.callv(state)

func apply_snapshot(positions: PackedVector3Array, velocities: PackedVector3Array, grounded: PackedByteArray, pose: Transform3D, ready_votes: Array, linked: bool, inputs: Array, warnings: PackedInt64Array, host_tick: int, turn_rate: float) -> void:
	if host_tick <= last_snapshot_tick or positions.size() != walkers.size():
		return
	last_snapshot_tick = host_tick
	last_sync_ms = Time.get_ticks_msec()
	body.turn_rate = turn_rate
	var my_dir: Vector2 = directions[local_slot]
	directions = inputs
	if not joined:
		directions[local_slot] = my_dir
	for i in walkers.size():
		warn_until[i] = tick + maxi(0, warnings[i] - host_tick)
	var snap := frames.is_empty() or joined != linked or host_tick - playback_tick > 30
	if not snap:
		var prior := frames.back() as Dictionary
		snap = prior.pose.origin.distance_to(pose.origin) > 8
		for i in walkers.size():
			if not joined and i == local_slot:
				continue
			if prior.positions[i].distance_to(positions[i]) > 8:
				snap = true
				break
	if snap:
		frames.clear()
		playback_tick = host_tick - PLAYBACK_DELAY
		body.transform = pose
		for i in walkers.size():
			if not linked and not joined and i == local_slot and received:
				continue
			walkers[i].position = positions[i]
	frames.append({"tick": host_tick, "positions": positions, "pose": pose,
		"velocities": velocities, "grounded": grounded})
	received = true
	votes = ready_votes
	if linked and not joined:
		set_joined()
	elif not linked and joined:
		show_walkers()

# --- DevTools: bots ---------------------------------------------------------

func is_bot(slot: int) -> bool:
	return slot in bot_slots

func bot_offset(slot: int) -> Vector3:
	var angle := TAU * (slot + 0.5) / maxi(walkers.size(), 1)
	return Vector3(cos(angle), 0, sin(angle)) * 1.8

## Host only: fills in bot inputs before the shared simulation step.
func drive_bots() -> void:
	if bot_slots.is_empty():
		return
	for slot in bot_slots:
		var direction := Vector2.ZERO
		var sprint := false
		var angle: float = view_angles[leader_slot]
		if bot_mode == "mirror":
			direction = directions[leader_slot]
			sprint = running[leader_slot] == 1
		elif bot_mode == "follow" and not joined:
			var target: Vector3 = walkers[leader_slot].position + bot_offset(slot)
			var to := target - walkers[slot].position
			var flat := Vector2(to.x, to.z)
			var distance := flat.length()
			angle = 0.0
			if distance > 0.3:
				direction = flat.normalized() * clampf(distance / 1.5, 0.25, 1.0)
				sprint = distance > 6.0
		directions[slot] = direction
		running[slot] = int(sprint)
		view_angles[slot] = angle
	if not joined:
		pending_pulls.clear()
		return
	var due := []
	for entry in pending_pulls:
		if tick >= entry[0]:
			due.append(entry)
	for entry in due:
		pending_pulls.erase(entry)
		act(entry[1], false)
	if bot_pull == "auto":
		var period := maxi(6, roundi(auto_interval * Engine.physics_ticks_per_second))
		for slot in bot_slots:
			if (tick + slot * period / walkers.size()) % period == 0:
				act(slot, false)

func on_pull_accepted(source: int, _target: int) -> void:
	if bot_pull != "relay" or not joined:
		return
	var next := (source + 1) % walkers.size()
	if is_bot(next):
		pending_pulls.append([tick + maxi(1, roundi(relay_delay * Engine.physics_ticks_per_second)), next])

func sync_bot_votes() -> void:
	var human_voted := false
	for i in votes.size():
		if not is_bot(i) and votes[i]:
			human_voted = true
	for slot in bot_slots:
		votes[slot] = bot_link and human_voted

func place_around(slots: Array, anchor: Vector3) -> void:
	for slot in slots:
		var dst := anchor + (bot_offset(slot) if slot != leader_slot else Vector3.ZERO) + Vector3.UP * 0.3
		push_walker_override(slot, dst, Vector3.ZERO, Vector3.ZERO)

# --- DevTools: commands -----------------------------------------------------

## Entry point for the DevTools panel. Guests forward the command to the host.
func dev(command: String, value: Variant = null) -> void:
	if multiplayer.is_server():
		run_dev(command, value, local_slot)
	else:
		dev_request.rpc_id(1, command, value)

@rpc("any_peer", "reliable")
func dev_request(command: String, value: Variant) -> void:
	var id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and members.has(id):
		run_dev(command, value, members[id].slot)

func run_dev(command: String, value: Variant, from_slot: int) -> void:
	match command:
		"bot_mode":
			if value in ["idle", "follow", "mirror"]:
				bot_mode = value
				leader_slot = from_slot
		"bot_pull":
			if value in ["off", "relay", "auto"]:
				bot_pull = value
				pending_pulls.clear()
		"bot_link":
			bot_link = bool(value)
			sync_bot_votes()
		"relay_delay":
			relay_delay = clampf(float(value), 0.05, 2.0)
		"auto_interval":
			auto_interval = clampf(float(value), 0.2, 5.0)
		"link_distance":
			link_distance = clampf(float(value), 1.0, 10.0)
		"lead":
			leader_slot = from_slot
		"bots_to_me":
			leader_slot = from_slot
			if not joined:
				place_around(Array(bot_slots), walkers[from_slot].position)
		"all_to_me":
			leader_slot = from_slot
			if not joined:
				place_around(range(walkers.size()).filter(func(s): return s != from_slot), walkers[from_slot].position)
		"respawn":
			if joined:
				show_walkers()
			body.global_transform = body.spawn
			for i in walkers.size():
				push_walker_override(i, body.spawn.origin + body.slots[i], Vector3.ZERO, Vector3.ZERO)
			votes.fill(false)
		"force_link":
			if not joined:
				link_now()
		"break":
			break_chain(body.position)
	publish_dev()

func dev_state() -> Dictionary:
	return {"bot_mode": bot_mode, "bot_pull": bot_pull, "bot_link": bot_link, "relay_delay": relay_delay,
		"auto_interval": auto_interval, "link_distance": link_distance, "leader_slot": leader_slot}

func publish_dev() -> void:
	if not multiplayer.get_peers().is_empty():
		dev_settings.rpc(dev_state())

@rpc("authority", "call_remote", "reliable")
func dev_settings(state: Dictionary) -> void:
	for key in state:
		set(key, state[key])

# --- DevTools: debug drawing -----------------------------------------------

func draw_links() -> void:
	if not debug_links or joined or walkers.size() < 2:
		if link_mesh:
			link_mesh.hide()
		return
	if not link_mesh:
		link_mesh = MeshInstance3D.new()
		link_mesh.mesh = ImmediateMesh.new()
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.vertex_color_use_as_albedo = true
		material.no_depth_test = true
		link_mesh.material_override = material
		add_child(link_mesh)
	link_mesh.show()
	var mesh := link_mesh.mesh as ImmediateMesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for a in walkers.size():
		for b in range(a + 1, walkers.size()):
			var close := walkers[a].position.distance_to(walkers[b].position) <= link_distance
			mesh.surface_set_color(Color(0.3, 1, 0.45) if close else Color(1, 0.25, 0.2))
			mesh.surface_add_vertex(walkers[a].position + Vector3.UP * 0.1)
			mesh.surface_add_vertex(walkers[b].position + Vector3.UP * 0.1)
	mesh.surface_end()
