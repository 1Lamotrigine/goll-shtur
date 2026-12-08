extends CanvasLayer
## Developer panel for playtesting. F1 toggles it in every scene.
## Bots and arena commands are executed by the host; guests send requests.

const ACCENT := Color(0.43, 0.91, 0.81)
const MODES := [["idle", "Стоят на месте"], ["follow", "Идут за мной"], ["mirror", "Повторяют за мной"]]
const PULLS := [["off", "Не тянут"], ["relay", "Эстафета (подхватывают рывок)"], ["auto", "Тянут сами по таймеру"]]
const HOTKEYS := "F1 панель   F2 мини-оверлей   F3 +бот   F4 −бот\nF5 боты ко мне   F6 соединить   F7 разорвать   F8 респаун\nF10 качество графики"
const Graphics := preload("res://levels/graphics.gd")

var panel: PanelContainer
var mini: Label
var quality_toast: Label
var quality_toast_until := 0
var info: Label
var hint: Label
var quick_box: VBoxContainer
var bots_box: VBoxContainer
var behaviour_box: VBoxContainer
var arena_box: VBoxContainer
var bots_label: Label
var quick_bots: SpinBox
var mode_pick: OptionButton
var pull_pick: OptionButton
var link_check: CheckBox
var map_pick: OptionButton
var relay_slider: HSlider
var auto_slider: HSlider
var distance_slider: HSlider
var lines_check: CheckBox
var mini_check: CheckBox
var quality_pick: OptionButton
var editor_btn: Button
var return_btn: Button
var dragging := {}
var next_refresh := 0
var in_editor_playtest := false
var editor_state := {}

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	build()
	panel.hide()
	mini.hide()

# --- context -----------------------------------------------------------------

func menu() -> Node:
	var node := get_tree().root.get_node_or_null("MainMenu")
	return node if node and node.has_method("run_dev") else null

func arena() -> Node:
	var m := menu()
	if m and is_instance_valid(m.arena):
		return m.arena
	return null

func online() -> bool:
	var m := menu()
	return m != null and m.peer != null

func send(command: String, value: Variant = null) -> void:
	var a := arena()
	if a:
		a.dev(command, value)

func send_menu(command: String, value: Variant = null) -> void:
	var m := menu()
	if m:
		m.dev(command, value)

# --- UI construction -----------------------------------------------------------

func build() -> void:
	panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.11, 0.93)
	style.border_color = ACCENT
	style.border_width_left = 3
	style.set_corner_radius_all(10)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -384
	panel.offset_right = -12
	panel.offset_top = 12
	panel.offset_bottom = -12
	add_child(panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 6)
	scroll.add_child(root)

	var title_row := HBoxContainer.new()
	root.add_child(title_row)
	var title := Label.new()
	title.text = "DevTools"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	make_button(title_row, "✕", hide_panel, "Закрыть (F1 / Esc)", false)

	info = Label.new()
	info.add_theme_font_size_override("font_size", 13)
	info.add_theme_color_override("font_color", Color(0.82, 0.88, 0.92))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(info)

	hint = Label.new()
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(1, 0.8, 0.45))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(hint)

	# Quick start: available before a room exists.
	quick_box = section(root, "Быстрый старт")
	var quick_row := make_row(quick_box)
	var quick_label := Label.new()
	quick_label.text = "Ботов"
	quick_row.add_child(quick_label)
	quick_bots = SpinBox.new()
	quick_bots.min_value = 1
	quick_bots.max_value = 5
	quick_bots.value = 3
	quick_bots.get_line_edit().focus_mode = Control.FOCUS_CLICK
	quick_row.add_child(quick_bots)
	make_button(quick_row, "Хост + боты → арена", func(): menu().dev_quick_host(int(quick_bots.value)),
		"Создать комнату, добавить ботов и сразу войти на арену. Друзья могут подключиться позже через «Перезапуск».")
	make_button(quick_box, "Подключиться к 127.0.0.1 (второе окно)", func(): menu().dev_join_local(),
		"Для двух копий игры на одном ПК. В редакторе: Отладка → Настроить запуск → Несколько экземпляров.")

	# Bots: available in a room and in a match.
	bots_box = section(root, "Боты")
	var bot_row := make_row(bots_box)
	make_button(bot_row, "− бот", func(): send_menu("bots", -1), "Убрать бота (F4)")
	bots_label = Label.new()
	bots_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bots_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_row.add_child(bots_label)
	make_button(bot_row, "+ бот", func(): send_menu("bots", 1), "Добавить бота (F3)")
	var fill_row := make_row(bots_box)
	make_button(fill_row, "Заполнить до 6", func(): send_menu("bots", 6), "Все свободные места — боты")
	make_button(fill_row, "Убрать всех", func(): send_menu("bots", -6))
	var bots_note := Label.new()
	bots_note.text = "Во время матча изменение состава перезапускает арену у всех."
	bots_note.add_theme_font_size_override("font_size", 12)
	bots_note.add_theme_color_override("font_color", Color(0.6, 0.66, 0.7))
	bots_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bots_box.add_child(bots_note)

	behaviour_box = section(root, "Поведение ботов")
	mode_pick = make_option(behaviour_box, "Ходьба", MODES, func(value): send("bot_mode", value))
	pull_pick = make_option(behaviour_box, "Рывки", PULLS, func(value): send("bot_pull", value))
	link_check = make_check(behaviour_box, "Соглашаются взяться за руки вместе с вами", func(on): send("bot_link", on))
	relay_slider = make_slider(behaviour_box, "Задержка эстафеты", 0.05, 1.0, 0.05, "%.2f с", "relay_delay")
	auto_slider = make_slider(behaviour_box, "Интервал авто-рывков", 0.2, 3.0, 0.1, "%.1f с", "auto_interval")
	make_button(behaviour_box, "Я лидер (боты следуют за мной)", func(): send("lead"))

	arena_box = section(root, "Арена")
	var move_row := make_row(arena_box)
	make_button(move_row, "Боты ко мне", func(): send("bots_to_me"), "F5")
	make_button(move_row, "Все ко мне", func(): send("all_to_me"), "Телепортировать всех игроков к себе")
	var chain_row := make_row(arena_box)
	make_button(chain_row, "Соединить", func(): send("force_link"), "Сразу собрать многоугольник, без голосования (F6)")
	make_button(chain_row, "Разорвать", func(): send("break"), "F7")
	make_button(chain_row, "Респаун", func(): send("respawn"), "Все на старт (F8)")
	distance_slider = make_slider(arena_box, "Дистанция связки", 1.0, 10.0, 0.5, "%.1f м", "link_distance")
	map_pick = OptionButton.new()
	map_pick.focus_mode = Control.FOCUS_NONE
	map_pick.item_selected.connect(func(index): send_menu("map", index))
	arena_box.add_child(map_pick)
	var restart_row := make_row(arena_box)
	make_button(restart_row, "Перезапуск", func(): send_menu("restart", false), "Пересоздать арену с той же раскладкой. Подхватывает новых игроков из лобби.")
	make_button(restart_row, "Новая раскладка", func(): send_menu("restart", true))

	var debug_box := section(root, "Отладка")
	lines_check = make_check(debug_box, "Линии дистанции между игроками", func(_on): pass)
	mini_check = make_check(debug_box, "Мини-оверлей FPS / пинг (F2)", func(on): mini.visible = on)
	var gfx_items := []
	for i in Graphics.QUALITY_NAMES.size():
		gfx_items.append([i, Graphics.QUALITY_NAMES[i]])
	quality_pick = make_option(debug_box, "Графика", gfx_items, func(val):
		Graphics.quality = int(val)
		Graphics.refresh_tree(get_tree())
		show_quality_toast(Graphics.QUALITY_NAMES[Graphics.quality])
	)
	quality_pick.select(Graphics.quality)
	var ed_row := make_row(debug_box)
	editor_btn = make_button(ed_row, "Редактор уровней", func(): open_editor(), "Открыть встроенный 3D-редактор уровней")
	return_btn = make_button(ed_row, "← В редактор (F9)", func(): return_to_editor(), "Вернуться в редактор с сохранённой сценой")
	return_btn.hide()

	var keys := Label.new()
	keys.text = HOTKEYS
	keys.add_theme_font_size_override("font_size", 12)
	keys.add_theme_color_override("font_color", Color(0.6, 0.66, 0.7))
	root.add_child(keys)

	mini = Label.new()
	mini.anchor_left = 1.0
	mini.anchor_right = 1.0
	mini.offset_left = -420
	mini.offset_right = -12
	mini.offset_top = 8
	mini.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mini.add_theme_font_size_override("font_size", 14)
	mini.add_theme_constant_override("outline_size", 5)
	mini.add_theme_color_override("font_outline_color", Color.BLACK)
	mini.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(mini)

	quality_toast = Label.new()
	quality_toast.anchor_left = 0.5
	quality_toast.anchor_right = 0.5
	quality_toast.offset_left = -220
	quality_toast.offset_right = 220
	quality_toast.offset_top = 18
	quality_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quality_toast.add_theme_font_size_override("font_size", 20)
	quality_toast.add_theme_constant_override("outline_size", 6)
	quality_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	quality_toast.add_theme_color_override("font_color", ACCENT)
	quality_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quality_toast.hide()
	add_child(quality_toast)

func section(parent: Control, text: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	parent.add_child(box)
	box.add_child(HSeparator.new())
	var label := Label.new()
	label.text = text.to_upper()
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", ACCENT)
	box.add_child(label)
	return box

func make_row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	return row

func make_button(parent: Control, text: String, callback: Callable, tip := "", expand := true) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tip
	# Keyboard focus would let Space/Enter re-press the button while playing.
	button.focus_mode = Control.FOCUS_NONE
	if expand:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func make_option(parent: Control, text: String, items: Array, callback: Callable) -> OptionButton:
	var row := make_row(parent)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 70
	row.add_child(label)
	var pick := OptionButton.new()
	pick.focus_mode = Control.FOCUS_NONE
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item in items:
		pick.add_item(item[1])
	pick.item_selected.connect(func(index): callback.call(items[index][0]))
	row.add_child(pick)
	return pick

func make_check(parent: Control, text: String, callback: Callable) -> CheckBox:
	var check := CheckBox.new()
	check.text = text
	check.focus_mode = Control.FOCUS_NONE
	check.toggled.connect(callback)
	parent.add_child(check)
	return check

func make_slider(parent: Control, text: String, low: float, high: float, step: float, format: String, command: String) -> HSlider:
	var row := make_row(parent)
	var label := Label.new()
	label.custom_minimum_size.x = 190
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.focus_mode = Control.FOCUS_NONE
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var show_value := func(value: float): label.text = "%s  %s" % [text, format % value]
	slider.value_changed.connect(show_value)
	slider.value_changed.connect(func(value: float): send(command, value))
	slider.drag_started.connect(func(): dragging[slider] = true)
	slider.drag_ended.connect(func(_changed): dragging.erase(slider))
	slider.set_meta("show_value", show_value)
	return slider

# --- behaviour -------------------------------------------------------------------

func show_panel() -> void:
	panel.show()
	next_refresh = 0
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func hide_panel() -> void:
	panel.hide()
	if get_tree().get_first_node_in_group(&"orbit_camera"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var handled := true
	match event.physical_keycode:
		KEY_F1:
			if panel.visible:
				hide_panel()
			else:
				show_panel()
		KEY_ESCAPE:
			handled = panel.visible
			if handled:
				hide_panel()
		KEY_F2:
			mini_check.button_pressed = not mini_check.button_pressed
		KEY_F3:
			handled = online()
			if handled:
				send_menu("bots", 1)
		KEY_F4:
			handled = online()
			if handled:
				send_menu("bots", -1)
		KEY_F5:
			handled = arena() != null
			if handled:
				send("bots_to_me")
		KEY_F6:
			handled = arena() != null
			if handled:
				send("force_link")
		KEY_F7:
			handled = arena() != null
			if handled:
				send("break")
		KEY_F8:
			handled = arena() != null
			if handled:
				send("respawn")
		KEY_F9:
			handled = in_editor_playtest
			if handled:
				return_to_editor()
		KEY_F10:
			var label := Graphics.cycle_quality(get_tree())
			show_quality_toast(label)
			if quality_pick:
				quality_pick.select(Graphics.quality)
		_:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	# A freshly started arena captures the mouse; keep it free while the panel is open.
	if panel.visible and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var a := arena()
	if a and "debug_links" in a:
		a.debug_links = lines_check.button_pressed
	var now := Time.get_ticks_msec()
	if quality_toast.visible and now >= quality_toast_until:
		quality_toast.hide()
	if now < next_refresh or not (panel.visible or mini.visible):
		return
	next_refresh = now + 250
	refresh()

func ping_lines(m: Node) -> PackedStringArray:
	var lines := PackedStringArray()
	if not m.peer or not m.peer is ENetMultiplayerPeer:
		return lines
	for id in multiplayer.get_peers():
		var link: ENetPacketPeer = m.peer.get_peer(id)
		if not link:
			continue
		var rtt := link.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)
		var loss := float(link.get_statistic(ENetPacketPeer.PEER_PACKET_LOSS)) / ENetPacketPeer.PACKET_LOSS_SCALE * 100.0
		var who: String = m.members[id].name if m.members.has(id) else ("хост" if id == 1 else "id %d" % id)
		lines.append("%s: %d мс, потери %.0f%%" % [who, rtt, loss])
	return lines

func refresh() -> void:
	var m := menu()
	var a := arena()
	var fps := Engine.get_frames_per_second()
	var lines := PackedStringArray()
	var mini_parts := PackedStringArray(["%d FPS" % fps])
	var humans := 0
	var bots := 0
	if m:
		bots = m.bot_count()
		humans = m.members.size() - bots
	if online():
		var host := multiplayer.is_server()
		var me: Dictionary = m.members.get(multiplayer.get_unique_id(), {})
		lines.append("%s · id %d · %s" % ["Хост" if host else "Гость", multiplayer.get_unique_id(), me.get("name", "—")])
		lines.append("Игроков %d + ботов %d = %d / %d" % [humans, bots, humans + bots, m.COLORS.size()])
		var pings := ping_lines(m)
		lines.append("Пинг: " + (", ".join(pings) if not pings.is_empty() else "нет подключений"))
		if not pings.is_empty():
			mini_parts.append(pings[0].get_slice(",", 0) if not host else "%d гост." % pings.size())
		mini_parts.append("%d+%d игр." % [humans, bots])
	else:
		lines.append("Не в комнате")
	lines.append("FPS %d · физика %d Гц" % [fps, Engine.physics_ticks_per_second])
	if a:
		lines.append("Арена: %s · тик %d · %s" % [m.get_node("Center/Menu/Map").get_item_text(m.map_type),
			a.tick, "соединены" if a.joined else "пешком"])
		lines.append("Мой слот %d · лидер ботов %d" % [a.local_slot + 1, a.leader_slot + 1])
		if not multiplayer.is_server():
			lines.append("Снапшоты: буфер %d · отставание %.1f тиков" % [a.frames.size(), a.last_snapshot_tick - a.playback_tick])
	elif get_tree().current_scene and get_tree().current_scene.name == "TestArena":
		lines.append("Тренировка (одиночная). Боты доступны в сетевой комнате.")
	info.text = "\n".join(lines)
	mini.text = "   ·   ".join(mini_parts)

	if not panel.visible:
		return
	var in_room := online()
	var in_editor := get_tree().current_scene != null and get_tree().current_scene.name == "LevelEditor"
	editor_btn.visible = not in_editor and not in_editor_playtest
	return_btn.visible = in_editor_playtest
	quick_box.visible = m != null and not in_room and m.searching.is_empty()
	bots_box.visible = in_room
	behaviour_box.visible = a != null
	arena_box.visible = a != null
	if not m:
		hint.text = "Откройте главное меню, чтобы создать комнату с ботами."
	elif not in_room:
		hint.text = "Нужен второй игрок? Добавьте ботов: «Хост + боты → арена»."
	elif not a and m.members.size() >= 2:
		hint.text = "Нажмите «Готов» и «Войти на арену». Боты всегда готовы."
	elif not a:
		hint.text = "Добавьте бота или дождитесь друга, чтобы начать."
	else:
		hint.text = ""
	hint.visible = not hint.text.is_empty()
	if in_room:
		bots_label.text = "Ботов: %d   (мест %d/%d)" % [bots, humans + bots, m.COLORS.size()]
	if a:
		mode_pick.select(index_of(MODES, a.bot_mode))
		pull_pick.select(index_of(PULLS, a.bot_pull))
		link_check.set_pressed_no_signal(a.bot_link)
		sync_slider(relay_slider, a.relay_delay)
		sync_slider(auto_slider, a.auto_interval)
		sync_slider(distance_slider, a.link_distance)
		var source: OptionButton = m.get_node("Center/Menu/Map")
		if map_pick.item_count != source.item_count:
			map_pick.clear()
			for i in source.item_count:
				map_pick.add_item(source.get_item_text(i))
		map_pick.select(m.map_type)

func show_quality_toast(label: String) -> void:
	quality_toast.text = "Графика: %s" % label
	quality_toast.show()
	quality_toast_until = Time.get_ticks_msec() + 2200

func sync_slider(slider: HSlider, value: float) -> void:
	if dragging.has(slider):
		return
	slider.set_value_no_signal(value)
	slider.get_meta("show_value").call(value)

func index_of(items: Array, key: String) -> int:
	for i in items.size():
		if items[i][0] == key:
			return i
	return 0

# --- Level Editor bridge ----------------------------------------------------

func open_editor(restore_state := {}) -> void:
	hide_panel()
	in_editor_playtest = false
	var m := menu()
	if m and m.peer:
		m.close_room("")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var editor: Node3D = load("res://ui/level_editor.gd").new()
	if not restore_state.is_empty():
		editor.initial_state = restore_state.duplicate(true)
	get_tree().change_scene_to_node(editor)

func playtest_from_editor(data: Dictionary, path: String, with_bots: bool, bots: int, state := {}) -> void:
	hide_panel()
	editor_state = state.duplicate(true)
	editor_state["data"] = data.duplicate(true)
	editor_state["path"] = path
	in_editor_playtest = true
	var custom_course := load("res://levels/custom_course.gd")
	var json_text: String = custom_course.serialize_map_data(data)
	if with_bots:
		var m: Control = (load("res://ui/main_menu.tscn") as PackedScene).instantiate()
		m.ready.connect(func():
			m.get_node("Center/Menu/Port").value = 24579
			m.dev_quick_host(maxi(1, bots), json_text)
		, CONNECT_ONE_SHOT)
		get_tree().change_scene_to_node(m)
	else:
		var scene: Node3D = (load("res://levels/test_arena.tscn") as PackedScene).instantiate()
		for child_name in ["Meadow", "OuterMeadow", "Floor"]:
			var n := scene.get_node_or_null(child_name)
			if n:
				n.free()
		var course := scene.get_node("SkyCourse")
		course.set_script(custom_course)
		course.set("map_json", json_text)
		get_tree().change_scene_to_node(scene)

func return_to_editor() -> void:
	if not in_editor_playtest:
		return
	open_editor(editor_state)
