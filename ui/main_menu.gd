extends Control

var peer: ENetMultiplayerPeer
var members := {}
const WIRE_VERSION := 14
const CustomCourse := preload("res://levels/custom_course.gd")
const COURSES := [null, preload("res://levels/big_stair.gd")]
var custom_maps: Array[Dictionary] = []
var override_map_json := ""
var map_type := 0
var status := ""
var network_menu := false
var room_code := ""
var discovery := PacketPeerUDP.new()
var searching := ""
var search_until := 0
var next_query := 0
var arena: Node3D
var layout_seed := 0
var next_bot_id := -1
var dev_memory := {}
const DISCOVERY_GROUP := "239.255.42.68"
const DISCOVERY_PORT := 24568
const COLORS := ["Красный", "Синий", "Оранжевый", "Зелёный", "Фиолетовый", "Жёлтый"]

func _ready() -> void:
	$Center/Menu.resized.connect(resize_card)
	resize_card()
	$Center/Menu/Network.pressed.connect(set_network_menu.bind(true))
	$Center/Menu/Back.pressed.connect(set_network_menu.bind(false))
	reload_map_list()
	$Center/Menu/Map.item_selected.connect(func(index: int):
		map_type = index
		override_map_json = ""
		if peer and multiplayer.is_server():
			publish()
	)
	$Center/Menu/Training.pressed.connect(start_training)
	if has_node("Center/Menu/Editor"):
		$Center/Menu/Editor.pressed.connect(open_editor)
	$Center/Menu/Quit.pressed.connect(func(): get_tree().quit())
	$Center/Menu/Host.pressed.connect(host_room)
	$Center/Menu/Join.pressed.connect(join_room)
	$Center/Menu/Leave.pressed.connect(close_room.bind("Вы вышли из комнаты"))
	$Center/Menu/Ready.pressed.connect(toggle_ready)
	multiplayer.connected_to_server.connect(func(): register_player.rpc_id(1, $Center/Menu/Nick.text, WIRE_VERSION))
	multiplayer.connection_failed.connect(close_room.bind("Не удалось подключиться к хосту"))
	multiplayer.server_disconnected.connect(close_room.bind("Хост закрыл комнату"))
	multiplayer.peer_disconnected.connect(remove_player)
	$Center/Menu/Start.pressed.connect(start_match)
	$Center/Menu/Copy.pressed.connect(func(): DisplayServer.clipboard_set(room_code))
	$Center/Menu/Address.placeholder_text = "Код комнаты или IP:порт"
	$Center/Menu/Port.prefix = "UDP "
	$Center/Menu.custom_minimum_size.x = 340
	refresh()

func resize_card() -> void:
	$Center/Card.custom_minimum_size = $Center/Menu.size + Vector2(44, 32)

func set_network_menu(enabled: bool) -> void:
	network_menu = enabled
	status = ""
	refresh()

func reload_map_list() -> void:
	custom_maps = CustomCourse.list_maps()
	var pick := $Center/Menu/Map as OptionButton
	pick.clear()
	pick.add_item("Карта · Луг")
	pick.add_item("Карта · Big Stair")
	for entry in custom_maps:
		pick.add_item("Карта · " + str(entry.name))
	map_type = clampi(map_type, 0, pick.item_count - 1)
	pick.select(map_type)

func open_editor() -> void:
	var dt := get_tree().root.get_node_or_null("DevTools")
	if dt and dt.has_method("open_editor"):
		dt.open_editor()
	else:
		var editor: Node3D = load("res://ui/level_editor.gd").new()
		get_tree().change_scene_to_node(editor)

func host_room() -> void:
	var candidate := ENetMultiplayerPeer.new()
	if candidate.create_server(int($Center/Menu/Port.value), COLORS.size() - 1) != OK:
		status = "Не удалось открыть UDP-порт"
		refresh()
		return
	var discovery_available := discovery.bind(DISCOVERY_PORT, "0.0.0.0") == OK
	if discovery_available:
		for interface in IP.get_local_interfaces():
			for address: String in interface.addresses:
				if "." in address and not address.begins_with("127."):
					discovery.join_multicast_group(DISCOVERY_GROUP, interface.name)
					break
	room_code = "%06d" % randi_range(0, 999999) if discovery_available else ""
	peer = candidate
	multiplayer.multiplayer_peer = peer
	status = "Код комнаты " + room_code if discovery_available else "Поиск по коду недоступен"
	for address in IP.get_local_addresses():
		if "." in address and not address.begins_with("127.") and not ":" in address:
			status += "\nАдрес для входа: %s:%d" % [address, int($Center/Menu/Port.value)]
	add_player(1, $Center/Menu/Nick.text)

func join_room() -> void:
	var address: String = $Center/Menu/Address.text.strip_edges()
	if address.length() == 6 and address.is_valid_int() and address == "%06d" % address.to_int():
		if discovery.bind(0, "0.0.0.0") != OK:
			status = "Не удалось открыть поиск"
		else:
			discovery.set_broadcast_enabled(true)
			searching = address
			search_until = Time.get_ticks_msec() + 5000
			next_query = 0
			status = "Поиск комнаты в локальной сети…"
		refresh()
		return
	var port := int($Center/Menu/Port.value)
	if address.count(":") == 1:
		var port_text := address.get_slice(":", 1)
		port = port_text.to_int() if port_text.is_valid_int() else 0
		address = address.get_slice(":", 0)
	connect_address(address, port)

func connect_address(address: String, port: int) -> void:
	var candidate := ENetMultiplayerPeer.new()
	if port < 1 or port > 65535 or not address.is_valid_ip_address() or candidate.create_client(address, port) != OK:
		status = "Проверьте IP и порт хоста"
		refresh()
		return
	peer = candidate
	multiplayer.multiplayer_peer = peer
	status = "Подключение…"
	refresh()

func close_room(message: String) -> void:
	end_match()
	discovery.close()
	searching = ""
	room_code = ""
	if peer:
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		peer.close()
		peer = null
	members.clear()
	next_bot_id = -1
	dev_memory.clear()
	map_type = 0
	status = message
	refresh()

@rpc("any_peer", "reliable")
func register_player(nickname: String, version := 0) -> void:
	if multiplayer.is_server():
		var id := multiplayer.get_remote_sender_id()
		if version != WIRE_VERSION:
			peer.disconnect_peer(id)
			status = "Версии сети различаются. Обновите игру у обоих игроков."
			refresh()
			return
		add_player(id, nickname)

func add_player(id: int, nickname: String) -> void:
	if members.has(id) or arena:
		return
	# A real player takes the seat of a bot when the room is full.
	if members.size() >= COLORS.size() and not remove_bot():
		return
	var used := []
	for member in members.values():
		used.append(member.slot)
	for slot in COLORS.size():
		if slot not in used:
			var display_name := nickname.strip_edges().left(24).replace("\n", " ")
			members[id] = {"slot":slot, "name":display_name if display_name else "Игрок %d" % (slot + 1), "ready":false}
			break
	reset_readiness()

func remove_player(id: int) -> void:
	if peer and multiplayer.is_server() and members.erase(id):
		end_match()
		reset_readiness.call_deferred()

func reset_readiness() -> void:
	if not peer:
		return
	for member in members.values():
		member.ready = member.get("bot", false)
	publish()

func toggle_ready() -> void:
	if multiplayer.is_server():
		change_ready(1)
	else:
		request_ready_toggle.rpc_id(1)

@rpc("any_peer", "reliable")
func request_ready_toggle() -> void:
	if multiplayer.is_server():
		change_ready(multiplayer.get_remote_sender_id())

func change_ready(id: int) -> void:
	if members.has(id):
		members[id].ready = not members[id].ready
		publish()

func publish() -> void:
	room_state.rpc(members, room_code, map_type)
	refresh()

@rpc("authority", "reliable")
func room_state(roster: Dictionary, code: String, selected_map: int) -> void:
	map_type = selected_map
	members = roster
	room_code = code
	if arena and arena.members.size() != members.size():
		end_match()
	status = "Код комнаты " + code
	refresh()

func refresh() -> void:
	$Center/Menu/Title.text = "Комната" if peer else ("Сетевая игра" if network_menu else "Gooner's Polygon Alpha")
	$Center/Menu/Map.show()
	$Center/Menu/Map.disabled = peer != null and not multiplayer.is_server()
	$Center/Menu/Map.select(clampi(map_type, 0, maxi(0, $Center/Menu/Map.item_count - 1)))
	var idle := peer == null and searching.is_empty()
	for control in [$Center/Menu/Training, $Center/Menu/Editor, $Center/Menu/Network, $Center/Menu/Quit]:
		control.visible = idle and not network_menu
	for control in [$Center/Menu/Host, $Center/Menu/Join, $Center/Menu/Nick, $Center/Menu/Address, $Center/Menu/Port, $Center/Menu/Back]:
		control.visible = idle and network_menu
	$Center/Menu/Map.visible = not network_menu or peer != null
	$Center/Menu/Ready.visible = peer != null and members.has(multiplayer.get_unique_id())
	$Center/Menu/Leave.visible = peer != null or not searching.is_empty()
	$Center/Menu/Copy.visible = not room_code.is_empty()
	$Center/Menu/Start.visible = peer != null and multiplayer.is_server()
	$Center/Menu/Start.disabled = members.size() < 2 or not members.values().all(func(m): return m.ready)
	var lines := PackedStringArray([status])
	if peer and not members.is_empty():
		var slots := ["—", "—", "—", "—", "—", "—"]
		for member in members.values():
			slots[member.slot] = "%s · %s" % [member.name, "бот" if member.get("bot", false) else ("готов" if member.ready else "ожидание")]
		for i in COLORS.size():
			if slots[i] == "—":
				continue
			lines.append("%s · %s" % [COLORS[i], slots[i]])
	$Center/Menu/Roster.visible = not status.is_empty() or not members.is_empty()
	$Center/Menu/Roster.text = "\n".join(lines)

func _process(_delta: float) -> void:
	if not discovery.is_bound():
		return
	var now := Time.get_ticks_msec()
	if not searching.is_empty() and now >= search_until:
		close_room("Комната не найдена. Введите адрес IP:порт с экрана хоста.")
		return
	if not searching.is_empty() and now >= next_query:
		next_query = now + 500
		for destination in [DISCOVERY_GROUP, "255.255.255.255", "127.0.0.1"]:
			if discovery.set_dest_address(destination, DISCOVERY_PORT) == OK:
				discovery.put_packet(("GP1?" + searching).to_ascii_buffer())
	for i in mini(32, discovery.get_available_packet_count()):
		var msg := discovery.get_packet().get_string_from_ascii()
		var ip := discovery.get_packet_ip()
		if peer and multiplayer.is_server() and msg == "GP1?" + room_code:
			discovery.set_dest_address(ip, discovery.get_packet_port())
			discovery.put_packet(("GP1!%s/%d" % [room_code, int($Center/Menu/Port.value)]).to_ascii_buffer())
		elif not searching.is_empty() and msg.begins_with("GP1!" + searching + "/"):
			var port := msg.get_slice("/", 1).to_int()
			if port > 0 and port <= 65535:
				searching = ""
				discovery.close()
				connect_address(ip, port)
				return

func map_json_for(selected_map: int) -> String:
	if not override_map_json.is_empty():
		return override_map_json
	var idx := selected_map - COURSES.size()
	if idx >= 0 and idx < custom_maps.size():
		var data := CustomCourse.load_map_data(str(custom_maps[idx].path))
		if not data.is_empty():
			return CustomCourse.serialize_map_data(data)
	return ""

func configure_course(scene: Node3D, selected_map: int, seed_value: int, custom_json := "") -> void:
	if selected_map == 0 and custom_json.is_empty():
		return
	for child_name in ["Meadow", "OuterMeadow", "Floor"]:
		scene.get_node(child_name).free()
	var course := scene.get_node("SkyCourse")
	if not custom_json.is_empty():
		course.set_script(CustomCourse)
		course.set("map_json", custom_json)
		course.set("layout_seed", seed_value)
	elif selected_map < COURSES.size():
		course.set_script(COURSES[selected_map])
		course.set("layout_seed", seed_value)
	else:
		var idx := selected_map - COURSES.size()
		course.set_script(CustomCourse)
		if idx >= 0 and idx < custom_maps.size():
			course.set("map_path", str(custom_maps[idx].path))
		course.set("layout_seed", seed_value)

func start_training() -> void:
	var scene := preload("res://levels/test_arena.tscn").instantiate()
	configure_course(scene, map_type, randi(), override_map_json)
	get_tree().change_scene_to_node(scene)

func start_match() -> void:
	if multiplayer.is_server() and members.size() >= 2 and members.values().all(func(m): return m.ready):
		peer.refuse_new_connections = true
		open_arena.rpc(map_type, randi(), map_json_for(map_type))

@rpc("authority", "call_local", "reliable")
func open_arena(selected_map: int, seed_value: int, custom_json := "") -> void:
	if arena:
		return
	map_type = selected_map
	layout_seed = seed_value
	arena = preload("res://levels/test_arena.tscn").instantiate()
	arena.set_script(preload("res://levels/network_arena.gd"))
	configure_course(arena, selected_map, seed_value, custom_json)
	arena.name = "OnlineArena"
	arena.members = members.duplicate(true)
	var ids := members.keys()
	ids.sort_custom(func(a, b): return members[a].slot < members[b].slot)
	var colors := PackedInt32Array()
	for i in ids.size():
		colors.append(members[ids[i]].slot)
		arena.members[ids[i]].slot = i
	arena.get_node("Polygon").color_slots = colors
	arena.get_node("Polygon").local_slot = arena.members[multiplayer.get_unique_id()].slot
	for key in dev_memory:
		arena.set(key, dev_memory[key])
	add_child(arena)
	$Background.hide()
	$Center.hide()

func end_match() -> void:
	if arena:
		dev_memory = arena.dev_state()
		dev_memory.erase("leader_slot")
		if peer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and multiplayer.is_server():
			peer.refuse_new_connections = false
		remove_child(arena)
		arena.queue_free()
		arena = null
		$Background.show()
		$Center.show()

# --- DevTools: bots and match control -------------------------------------

func bot_count() -> int:
	return members.values().filter(func(m): return m.get("bot", false)).size()

func add_bot() -> bool:
	if not peer or not multiplayer.is_server() or members.size() >= COLORS.size():
		return false
	var used := members.values().map(func(m): return m.slot)
	for slot in COLORS.size():
		if slot not in used:
			members[next_bot_id] = {"slot": slot, "name": "Бот %d" % (slot + 1), "ready": true, "bot": true}
			next_bot_id -= 1
			return true
	return false

func remove_bot() -> bool:
	var ids := members.keys().filter(func(id): return members[id].get("bot", false))
	if ids.is_empty():
		return false
	ids.sort()
	members.erase(ids[0])
	return true

## Entry point for the DevTools panel. Guests forward the command to the host.
func dev(command: String, value: Variant = null) -> void:
	if not peer:
		return
	if multiplayer.is_server():
		run_dev(command, value)
	else:
		request_dev.rpc_id(1, command, value)

@rpc("any_peer", "reliable")
func request_dev(command: String, value: Variant) -> void:
	if multiplayer.is_server() and members.has(multiplayer.get_remote_sender_id()):
		run_dev(command, value)

func run_dev(command: String, value: Variant) -> void:
	match command:
		"bots":
			var delta := clampi(int(value), -COLORS.size(), COLORS.size())
			var changed := false
			for i in absi(delta):
				changed = (add_bot() if delta > 0 else remove_bot()) or changed
			if changed:
				relaunch(layout_seed)
		"restart":
			relaunch(layout_seed if not value else randi())
		"map":
			map_type = clampi(int(value), 0, COURSES.size() + custom_maps.size() - 1)
			override_map_json = ""
			relaunch(randi())

## Publishes the roster and, when a match was running, rebuilds the arena for everyone.
func relaunch(seed_value: int) -> void:
	var in_match := arena != null
	if in_match:
		close_arena.rpc()
	publish()
	if in_match and members.size() >= 2:
		peer.refuse_new_connections = true
		open_arena.rpc(map_type, seed_value, map_json_for(map_type))

@rpc("authority", "call_local", "reliable")
func close_arena() -> void:
	end_match()

## Hosts a room, fills it with bots and enters the arena in one click.
func dev_quick_host(bots: int, custom_json := "") -> void:
	if peer:
		return
	override_map_json = custom_json
	host_room()
	if not peer:
		return
	for i in bots:
		add_bot()
	members[1].ready = true
	publish()
	start_match()

func dev_join_local() -> void:
	if not peer:
		connect_address("127.0.0.1", int($Center/Menu/Port.value))
