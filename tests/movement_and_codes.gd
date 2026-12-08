extends SceneTree
## Two-process check for 4-letter room codes, UDP discovery, client-authoritative solo walking & jump buffer.
## Usage:
##   godot --headless -s tests/movement_and_codes.gd -- host
##   godot --headless -s tests/movement_and_codes.gd -- guest <CODE>

const MainMenuScript := preload("res://ui/main_menu.gd")

func _initialize() -> void:
	run.call_deferred()

func fail(msg: String) -> void:
	printerr("FAIL ", msg)
	quit(1)

func check_codes() -> bool:
	for i in 64:
		var code: String = MainMenuScript.generate_room_code()
		if code.length() != 4:
			fail("expected 4-letter code, got: " + code)
			return false
		if not MainMenuScript.is_valid_room_code(code):
			fail("generated code failed validation: " + code)
			return false
		for ch in code:
			if ch < "A" or ch > "Z":
				fail("non-letter character in generated code: " + code)
				return false
	for good in ["ABCD", "  wxyz  ", "ab-cd", "KRMV"]:
		if not MainMenuScript.is_valid_room_code(good):
			fail("valid 4-letter code rejected: " + good)
			return false
	for bad in ["", "ABC", "ABCDE", "1234", "AB12", "A1B2", "123456", "ABCD-EFGH", "АБВГ"]:
		if MainMenuScript.is_valid_room_code(bad):
			fail("invalid code accepted: " + bad)
			return false
	print("PASS 4-letter room code generation & validation")
	return true

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var host := args.has("host")
	if host and not check_codes():
		return

	var lobby: Control = load("res://ui/main_menu.tscn").instantiate()
	root.add_child(lobby)
	lobby.get_node("Center/Menu/Port").value = 39491
	var guest_code := ""
	if host:
		lobby.host_room()
		if not MainMenuScript.is_valid_room_code(lobby.room_code):
			fail("host did not generate a valid 4-letter room code: " + lobby.room_code)
			return
		print("ROOM ", lobby.room_code)
	else:
		for a in args:
			if a != "guest":
				guest_code = a
		if guest_code.is_empty():
			fail("guest requires 4-letter room code argument")
			return
		lobby.get_node("Center/Menu/Address").text = guest_code.to_lower()
		lobby.join_room()

	var deadline := Time.get_ticks_msec() + 12000
	var stage := 0
	var start_pos := Vector3.ZERO
	var saw_jump := false
	while Time.get_ticks_msec() < deadline:
		await physics_frame
		if stage == 0 and lobby.members.size() == 2:
			lobby.toggle_ready()
			stage = 1
			if not host:
				print("PASS guest connected via 4-letter room code ", guest_code)
		elif stage == 1 and host and not lobby.arena and lobby.members.values().all(func(m): return m.ready):
			lobby.start_match()
		elif stage == 1 and lobby.arena:
			stage = 2
			start_pos = lobby.arena.walkers[lobby.arena.local_slot].position
			for i in 35:
				await physics_frame
			if not host:
				lobby.arena.jump_buffer[lobby.arena.local_slot] = lobby.arena.JUMP_BUFFER_TIME
				var key := InputEventKey.new()
				key.physical_keycode = KEY_D
				key.pressed = true
				Input.parse_input_event(key)
		elif stage == 2 and lobby.arena:
			var a = lobby.arena
			if not host:
				var w: CharacterBody3D = a.walkers[a.local_slot]
				if w.velocity.y > 4.0:
					saw_jump = true
				if saw_jump and w.position.distance_to(start_pos) > 1.8:
					var key := InputEventKey.new()
					key.physical_keycode = KEY_D
					key.pressed = false
					Input.parse_input_event(key)
					print("PASS guest client-authoritative walk & jump (pos=", w.position, ")")
					stage = 3
			else:
				var guest_walker: CharacterBody3D = a.walkers[1]
				if guest_walker.position.distance_to(a.body.spawn.origin + a.body.slots[1]) > 1.5:
					print("PASS host received client-authoritative walker pose (pos=", guest_walker.position, ")")
					a.dev("respawn")
					stage = 3
		elif stage == 3 and lobby.arena:
			if not host:
				if lobby.arena.local_auth_seq >= 1:
					print("PASS client accepted host respawn override (seq=", lobby.arena.local_auth_seq, ")")
					await create_timer(0.3).timeout
					quit(0)
					return
			else:
				await create_timer(0.8).timeout
				quit(0)
				return
	fail("timed out at stage %d (host=%s, status=%s)" % [stage, host, lobby.status])
