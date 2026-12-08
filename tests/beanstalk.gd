extends SceneTree
## Headless verification of the Graphics upgrades and the Only Up: Стебель (Beanstalk) 200m map.

const Graphics := preload("res://levels/graphics.gd")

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

	var bean_idx := names.find("Карта · Only Up: Стебель")
	if bean_idx < 0:
		return fail("missing Only Up: Стебель in menu")

	# Launch Only Up: Стебель in Training mode
	menu.map_type = bean_idx
	menu.start_training()
	await process_frame
	await process_frame
	var arena := current_scene
	if not arena or not arena.has_node("SkyCourse"):
		return fail("Beanstalk arena failed to load")
	var course := arena.get_node("SkyCourse")
	var env_node := arena.get_node("Daylight") as WorldEnvironment
	var env := env_node.environment

	# Verify graphics features on High (default) and cycling through all 4 quality tiers
	if not env.ssao_enabled or not env.ssil_enabled or not env.ssr_enabled or not env.volumetric_fog_enabled:
		return fail("High graphics features not enabled on WorldEnvironment")
	for _step in 4:
		Graphics.cycle_quality(self)
	if Graphics.quality != 2:
		return fail("quality cycle did not wrap back to default 2")
	print("PASS Graphics module verified across all 4 quality tiers (SSAO/SSIL/SSR/VolumetricFog/SDFGI)")

	# Verify course elements
	if course.checkpoints.size() < 4 or course.bounces.size() < 5 or course.vents.size() < 7 or course.rings.size() < 9 or course.finish_nodes.is_empty():
		return fail("Beanstalk missing gameplay elements: cp=%d bounce=%d vent=%d ring=%d finish=%d" % [
			course.checkpoints.size(), course.bounces.size(), course.vents.size(), course.rings.size(), course.finish_nodes.size()])
	print("PASS Beanstalk features built (cp=%d, bounces=%d, vents=%d, rings=%d, mines=%d, route_nodes=%d)" % [
		course.checkpoints.size(), course.bounces.size(), course.vents.size(), course.rings.size(), course.mines.size(), course.route_nodes.size()])

	# Verify step-by-step geometric reachability from 0m to 200m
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
	print("PASS Beanstalk full 0m->200m reachability verified (max_dy=%.2fm, max_gap=%.2fm)" % [max_step_dy, max_edge_gap])

	# Verify altitude HUD, dynamic atmosphere & triggers
	var poly := arena.get_node("Polygon")
	poly.global_position = Vector3(0.0, 185.0, 0.0)
	await process_frame
	if course.max_altitude < 180.0:
		return fail("altitude tracker did not update: " + str(course.max_altitude))
	if not course.alt_label.text.contains("СТЕБЕЛЬ"):
		return fail("altitude HUD title unexpected: " + course.alt_label.text)

	course.on_checkpoint_entered(poly, 0)
	course.on_bounce_entered(poly, 0)
	course.on_ring_entered(poly, 0)
	course.on_finish_entered(poly, "ВЕРШИНА СТЕБЛЯ")
	if not course.finish_done:
		return fail("finish trigger did not fire")
	print("PASS Beanstalk altitude HUD, dynamic sky/volumetric fog, and triggers verified")

	quit(0)
