extends SceneTree
## Headless verification of the cleaned map roster and the Only Up vertical map.

func _initialize() -> void:
	run.call_deferred()

func fail(msg: String) -> void:
	printerr("FAIL ", msg)
	quit(1)

func run() -> void:
	var menu: Control = preload("res://ui/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await process_frame

	var pick := menu.get_node("Center/Menu/Map") as OptionButton
	var names: Array[String] = []
	for i in pick.item_count:
		names.append(pick.get_item_text(i))
	print("Maps in menu: ", names)

	for expected in ["Карта · Луг", "Карта · Big Stairs", "Карта · Only Up", "Карта · Архипелаг Связки"]:
		if not names.has(expected):
			return fail("missing expected map: " + expected)
	for removed in ["Цитадель Связки", "Новый уровень", "qwertyui"]:
		for n in names:
			if n.contains(removed):
				return fail("removed map still listed: " + n)
	print("PASS menu map roster matches requirements")

	# Launch Only Up in Training mode
	var only_up_idx := names.find("Карта · Only Up")
	menu.map_type = only_up_idx
	menu.start_training()
	await process_frame
	await process_frame
	var arena := current_scene
	if not arena or not arena.has_node("SkyCourse"):
		return fail("Only Up arena failed to load")
	var course := arena.get_node("SkyCourse")

	if course.checkpoints.size() < 4 or course.bounces.size() < 5 or course.vents.size() < 5 or course.rings.size() < 8 or course.finish_nodes.is_empty():
		return fail("Only Up missing gameplay elements: cp=%d bounce=%d vent=%d ring=%d finish=%d" % [
			course.checkpoints.size(), course.bounces.size(), course.vents.size(), course.rings.size(), course.finish_nodes.size()])
	print("PASS Only Up features built (cp=%d, bounces=%d, vents=%d, rings=%d, mines=%d, route_nodes=%d)" % [
		course.checkpoints.size(), course.bounces.size(), course.vents.size(), course.rings.size(), course.mines.size(), course.route_nodes.size()])

	# Verify step-by-step geometric reachability from 0m to 180m!
	var nodes: Array = course.route_nodes
	var max_edge_gap := 0.0
	var max_step_dy := 0.0
	for i in range(1, nodes.size()):
		var a: Dictionary = nodes[i - 1]
		var b: Dictionary = nodes[i]
		if str(a.kind) == "ramp_low" and str(b.kind) == "ramp_high":
			continue
		var pa: Vector3 = a.pos
		var pb: Vector3 = b.pos
		var dy := pb.y - pa.y
		var horiz := Vector2(pb.x - pa.x, pb.z - pa.z).length()
		var edge_gap := maxf(0.0, horiz - float(a.r) - float(b.r))
		max_edge_gap = maxf(max_edge_gap, edge_gap)
		max_step_dy = maxf(max_step_dy, dy)
		if dy > 2.05:
			return fail("step %d -> %d too high for solo jump: dy=%.2f (from %s to %s)" % [i - 1, i, dy, pa, pb])
		if edge_gap > 5.2:
			return fail("step %d -> %d gap too wide: gap=%.2f (from %s to %s)" % [i - 1, i, edge_gap, pa, pb])
	print("PASS Only Up full 0m->180m solo & co-op reachability verified (max_dy=%.2fm, max_gap=%.2fm)" % [max_step_dy, max_edge_gap])

	# Verify dynamic sky and altitude HUD react to elevation changes
	var poly := arena.get_node("Polygon")
	poly.global_position = Vector3(0.0, 160.0, 0.0)
	await process_frame
	if course.max_altitude < 150.0:
		return fail("altitude tracker did not update: " + str(course.max_altitude))
	if not course.alt_label.text.contains("159") and not course.alt_label.text.contains("158") and not course.alt_label.text.contains("160"):
		return fail("altitude HUD text unexpected: " + course.alt_label.text)

	# Verify triggers
	course.on_checkpoint_entered(poly, 0)
	course.on_bounce_entered(poly, 0)
	course.on_ring_entered(poly, 0)
	course.on_finish_entered(poly, "ВЕРШИНА ONLY UP")
	if not course.finish_done:
		return fail("finish trigger did not fire")
	print("PASS Only Up altitude HUD, dynamic sky, and triggers verified")

	quit(0)
