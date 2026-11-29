extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var course := preload("res://levels/music_box.gd").new()
	var layouts := {}
	for seed_value in 256:
		course.build_plan(seed_value)
		var route := course.route.duplicate()
		var cuts := course.shortcuts.duplicate()
		var unique := {}
		for i in route.size():
			unique[route[i]] = true
			if i > 0 and route[i].distance_squared_to(route[i - 1]) != 1:
				fail("Disconnected route")
				return
		if unique.size() != route.size() or route.size() < 8:
			fail("Invalid main route")
			return
		for pair in cuts:
			if pair.y - pair.x < 3 or route[pair.x].distance_squared_to(route[pair.y]) != 1:
				fail("Invalid shortcut")
				return
		course.build_plan(seed_value)
		if course.route != route or course.shortcuts != cuts:
			fail("Seed mismatch")
			return
		layouts[str(route)] = true
	course.free()
	if layouts.size() < 200:
		fail("Insufficient variation")
		return
	var menu := preload("res://ui/main_menu.tscn").instantiate()
	root.add_child(menu)
	menu.map_type = 3
	menu.start_training()
	await scene_changed
	await physics_frame
	if current_scene.get_node("SkyCourse").drums.is_empty():
		fail("Training did not build the course")
		return
	print("PASS 256 seeds, ", layouts.size(), " layouts, training launch")
	quit()

func fail(message: String) -> void:
	push_error(message)
	quit(1)
