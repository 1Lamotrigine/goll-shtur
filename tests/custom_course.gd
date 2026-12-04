extends SceneTree
## Headless verification of map removal and new Co-op Archipelago gameplay features.

const CustomCourse := preload("res://levels/custom_course.gd")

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
	for removed in ["Янтарная шахта", "Шкатулка приливов"]:
		for n in names:
			if n.contains(removed):
				return fail("removed map still present: " + n)
	var arch_idx := -1
	for i in names.size():
		if names[i].contains("Архипелаг Связки"):
			arch_idx = i
			break
	if arch_idx < 0:
		return fail("Архипелаг Связки missing from menu")
	print("PASS old maps removed and Архипелаг Связки listed")

	# Launch Archipelago in Training mode
	menu.map_type = arch_idx
	menu.start_training()
	await process_frame
	await process_frame
	var arena := current_scene
	if not arena or not arena.has_node("SkyCourse"):
		return fail("training arena did not load")
	var course := arena.get_node("SkyCourse")
	if course.vents.is_empty() or course.checkpoints.is_empty() or course.rings.is_empty() or course.bounces.is_empty() or course.mines.is_empty() or course.finish_nodes.is_empty():
		return fail("missing course features: vents=%d cp=%d rings=%d bounces=%d mines=%d finish=%d" % [
			course.vents.size(), course.checkpoints.size(), course.rings.size(), course.bounces.size(), course.mines.size(), course.finish_nodes.size()])

	# Verify wind pushes upward above the first vent
	var vent_node: Node3D = course.vents[0].node
	var wind: Vector3 = course.wind_at(vent_node.global_position + vent_node.global_basis.y * 2.0)
	if wind.length() < 5.0:
		return fail("vent wind too weak: " + str(wind))
	print("PASS Archipelago features & wind verified (wind=", wind.length(), ")")

	# Verify checkpoint, bounce, ring, finish triggers work cleanly
	var poly := arena.get_node("Polygon")
	course.on_checkpoint_entered(poly, 0)
	if poly.spawn.origin.distance_to(course.checkpoints[0].pos + Vector3.UP * 1.5) > 0.1:
		return fail("checkpoint did not update spawn")
	var prev_vel: Vector3 = poly.linear_velocity
	course.on_bounce_entered(poly, 0)
	if poly.linear_velocity.length() <= prev_vel.length() + 5.0:
		return fail("bounce pad did not boost Polygon")
	course.on_ring_entered(poly, 0)
	if not course.rings[0].lit:
		return fail("ring did not light up")
	course.on_finish_entered(poly, "Вершина Связки!")
	if not course.finish_done:
		return fail("finish did not trigger")
	print("PASS checkpoint, bounce, ring, and finish triggers work")

	quit(0)
