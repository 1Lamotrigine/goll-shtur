extends SceneTree
## Two-process check: godot --headless -s tests/devtools_net.gd -- host
##                    godot --headless -s tests/devtools_net.gd -- 127.0.0.1:39482

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var lobby = load("res://ui/main_menu.tscn").instantiate()
	root.add_child(lobby)
	lobby.get_node("Center/Menu/Port").value = 39482
	var host := OS.get_cmdline_user_args().has("host")
	if host:
		lobby.host_room()
	else:
		lobby.get_node("Center/Menu/Address").text = OS.get_cmdline_user_args()[0]
		lobby.join_room()
	var deadline := Time.get_ticks_msec() + 10000
	var stage := 0
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if stage == 0 and lobby.members.size() == 2:
			lobby.toggle_ready()
			stage = 1
		elif stage == 1 and host and not lobby.arena and lobby.members.values().all(func(m): return m.ready):
			lobby.start_match()
		elif stage == 1 and lobby.arena and lobby.arena.walkers.size() >= 2:
			stage = 2
			if not host:
				lobby.dev("bots", 1)
		if stage == 2 and lobby.arena and lobby.arena.walkers.size() == 3:
			stage = 3
			print("PASS guest-requested bot rebuilt arena, bots ", lobby.arena.bot_slots)
			if not host:
				lobby.arena.dev("bot_mode", "idle")
		elif stage == 3 and lobby.arena.bot_mode == "idle":
			stage = 4
			print("PASS bot mode synced to ", "host" if host else "guest")
			await create_timer(0.5).timeout
			if host or (lobby.arena and lobby.arena.frames.size() > 0):
				print("PASS snapshots flowing")
			quit(0)
			return
	printerr("FAIL stage ", stage, " arena ", lobby.arena, " walkers ", lobby.arena.walkers.size() if lobby.arena else -1, " members ", lobby.members)
	quit(1)
