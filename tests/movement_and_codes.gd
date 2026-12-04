extends SceneTree
## Two-process check for Base32 room codes, client-authoritative solo walking & jump buffer.
## Usage:
##   godot --headless -s tests/movement_and_codes.gd -- host
##   godot --headless -s tests/movement_and_codes.gd -- guest

const MainMenuScript := preload("res://ui/main_menu.gd")

func _initialize() -> void:
	run.call_deferred()

func fail(msg: String) -> void:
	printerr("FAIL ", msg)
	quit(1)

func check_codes() -> bool:
	for pair in [["192.168.1.42", 24567], ["10.0.0.5", 24567], ["26.15.200.7", 24567], ["127.0.0.1", 39491], ["100.88.12.34", 65535]]:
		var ip: String = pair[0]
		var port: int = pair[1]
		var code: String = MainMenuScript.encode_room_code(ip, port)
		var dec: Dictionary = MainMenuScript.decode_room_code(code)
		if not dec.ok or dec.ip != ip or dec.port != port:
			fail("code round-trip failed for %s:%d -> %s -> %s" % [ip, port, code, dec])
			return false
		# Lowercase, no dashes, spaces
		var fuzzy: Dictionary = MainMenuScript.decode_room_code("  " + code.to_lower().replace("-", "") + "  ")
		if not fuzzy.ok or fuzzy.ip != ip or fuzzy.port != port:
			fail("fuzzy decode failed for " + code)
			return false
	# Corrupted checksum must fail
	var good: String = MainMenuScript.encode_room_code("192.168.1.42", 24567)
	var bad_char := "A" if not good.ends_with("A") else "B"
	var bad: Dictionary = MainMenuScript.decode_room_code(good.left(good.length() - 1) + bad_char)
	if bad.ok or not bad.bad_code:
		fail("checksum did not reject corrupted code: " + str(bad))
		return false
	print("PASS Base32 room code encode/decode & checksum (e.g. 192.168.1.42 -> ", good, ")")
	return true

func run() -> void:
	var host := OS.get_cmdline_user_args().has("host")
	if host and not check_codes():
		return

	var lobby: Control = load("res://ui/main_menu.tscn").instantiate()
	root.add_child(lobby)
	lobby.get_node("Center/Menu/Port").value = 39491
	var loopback_code: String = MainMenuScript.encode_room_code("127.0.0.1", 39491)
	if host:
		lobby.host_room()
	else:
		lobby.get_node("Center/Menu/Address").text = loopback_code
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
				print("PASS guest connected via Base32 room code ", loopback_code)
		elif stage == 1 and host and not lobby.arena and lobby.members.values().all(func(m): return m.ready):
			lobby.start_match()
		elif stage == 1 and lobby.arena:
			stage = 2
			start_pos = lobby.arena.walkers[lobby.arena.local_slot].position
			# Let walkers land on floor first
			for i in 35:
				await physics_frame
			if not host:
				# Trigger jump buffer right now + hold D to move locally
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
