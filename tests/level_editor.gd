extends SceneTree
## Headless test for the 3D Level Editor and Playtest round-trip.

const CustomCourse := preload("res://levels/custom_course.gd")
const LevelEditor := preload("res://ui/level_editor.gd")

func _initialize() -> void:
	run.call_deferred()

func fail(msg: String) -> void:
	printerr("FAIL ", msg)
	quit(1)

func run() -> void:
	var dt: Node = root.get_node_or_null("DevTools")
	if not dt:
		dt = load("res://ui/dev_tools.gd").new()
		dt.name = "DevTools"
		root.add_child(dt)

	var editor: Node3D = LevelEditor.new()
	root.add_child(editor)
	current_scene = editor
	await process_frame
	await process_frame

	if str(editor.map_data.get("name", "")) != "Архипелаг Связки":
		return fail("expected default loaded map to be Архипелаг Связки, got " + str(editor.map_data.get("name", "")))
	var base_count: int = editor.objects().size()
	if base_count < 40:
		return fail("expected rich archipelago map, got %d objects" % base_count)
	print("PASS editor opened Архипелаг Связки (", base_count, " objects)")

	# Add every palette object type
	for entry in editor.PALETTE:
		editor.on_palette_clicked(str(entry.id))
	if editor.objects().size() != base_count + editor.PALETTE.size():
		return fail("palette spawn mismatch")
	print("PASS spawned all ", editor.PALETTE.size(), " palette types")

	# Duplicate + delete + undo + redo
	var before_dup: int = editor.objects().size()
	editor.duplicate_selected()
	if editor.objects().size() != before_dup + 1:
		return fail("duplicate failed")
	editor.undo()
	if editor.objects().size() != before_dup:
		return fail("undo after duplicate failed")
	editor.redo()
	if editor.objects().size() != before_dup + 1:
		return fail("redo after duplicate failed")
	editor.delete_selected()
	if editor.objects().size() != before_dup:
		return fail("delete failed")
	print("PASS duplicate, delete, undo, redo")

	# Presets & toggles
	editor.spawn_preset("arch")
	if editor.objects().size() != before_dup + 3:
		return fail("arch preset should add 3 blocks")
	editor.toggle_ghost()
	editor.toggle_helpers()
	editor.toggle_helpers()
	await process_frame
	print("PASS presets and overlays")

	# Save & reload JSON round-trip to user://maps
	var tmp_path := "user://maps/_editor_selftest.json"
	editor.current_path = tmp_path
	var saved: String = editor.save_level()
	if saved != tmp_path:
		return fail("save returned unexpected path: " + saved)
	var loaded := CustomCourse.load_map_data(tmp_path)
	if loaded.is_empty() or loaded.get("objects", []).size() != editor.objects().size():
		return fail("round-trip load mismatch")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
	print("PASS JSON save/load round-trip")

	# Test Playtest with bots -> return_to_editor
	editor.play_mode_pick.select(0) # Пешком + 3 бота
	editor.launch_playtest()
	await process_frame
	await process_frame
	await process_frame
	if not dt.in_editor_playtest:
		return fail("DevTools did not enter editor playtest mode")
	var m := root.get_node_or_null("MainMenu")
	if not m or not m.arena or m.arena.walkers.size() != 4:
		return fail("editor playtest with 3 bots did not start 4-walker arena")
	print("PASS editor playtest with 3 bots launched")

	dt.return_to_editor()
	await process_frame
	await process_frame
	var restored := root.get_node_or_null("LevelEditor")
	if not restored or restored.objects().size() != before_dup + 3:
		return fail("return_to_editor did not restore editor state")
	print("PASS F9 return_to_editor restored unsaved state")

	quit(0)
