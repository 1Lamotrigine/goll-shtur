extends SceneTree
## Headless check of DevTools bots: godot --headless -s tests/devtools.gd

func _initialize() -> void:
	run.call_deferred()

func fail(message: String) -> void:
	printerr("FAIL ", message)
	quit(1)

func run() -> void:
	var lobby = load("res://ui/main_menu.tscn").instantiate()
	root.add_child(lobby)
	lobby.get_node("Center/Menu/Port").value = 39481
	lobby.dev_quick_host(3)
	await process_frame
	if not lobby.arena:
		return fail("quick host did not open the arena: " + lobby.status)
	var a = lobby.arena
	if a.walkers.size() != 4 or a.bot_slots.size() != 3:
		return fail("expected 4 walkers / 3 bots, got %d / %d" % [a.walkers.size(), a.bot_slots.size()])
	print("PASS quick host with 3 bots")

	a.walkers[a.leader_slot].position += Vector3(6, 0, 0)
	for i in 180:
		await physics_frame
	for slot in a.bot_slots:
		var gap: float = a.walkers[slot].position.distance_to(a.walkers[a.leader_slot].position)
		if gap > 3.0:
			return fail("bot %d did not follow, gap %.2f" % [slot, gap])
	print("PASS bots follow the leader")

	a.act(a.local_slot, true)
	if not a.joined:
		return fail("bots did not vote together with the host, votes %s close %s" % [a.votes, a.group_is_close()])
	print("PASS bots agree to link")

	for i in 10:
		await physics_frame
	a.act(a.local_slot, false)
	for i in 90:
		await physics_frame
	for slot in a.bot_slots:
		if a.body.counts[slot] == 0:
			return fail("relay did not reach bot %d, counts %s" % [slot, a.body.counts])
	print("PASS relay pulls ", a.body.counts)

	a.dev("bot_mode", "mirror")
	a.dev("break")
	if a.joined:
		return fail("break did not split the chain")
	lobby.dev("bots", 1)
	await process_frame
	if not lobby.arena or lobby.arena == a or lobby.arena.walkers.size() != 5:
		return fail("adding a bot mid-match did not rebuild the arena")
	if lobby.arena.bot_mode != "mirror":
		return fail("bot settings were not kept across restart")
	print("PASS bot added mid-match, settings kept")

	var tools = root.get_node_or_null("DevTools")
	if not tools:
		tools = load("res://ui/dev_tools.gd").new()
		root.add_child(tools)
		await process_frame
	tools.show_panel()
	tools.refresh()
	print(tools.info.text)
	tools.lines_check.button_pressed = true
	for i in 5:
		await process_frame
	if not lobby.arena.link_mesh:
		return fail("debug lines not created")
	print("PASS devtools panel refresh")
	lobby.close_room("done")
	await process_frame
	quit(0)
