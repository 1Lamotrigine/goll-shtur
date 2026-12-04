extends Control

var peer: ENetMultiplayerPeer
var members := {}
const WIRE_VERSION := 15
const CustomCourse := preload("res://levels/custom_course.gd")
const COURSES := [null, preload("res://levels/big_stair.gd")]
const DEFAULT_PORT := 24567
const CODE_ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
var custom_maps: Array[Dictionary] = []
var override_map_json := ""
var map_type := 0
var status := ""
var network_menu := false
var room_code := ""
var host_ips: Array[Dictionary] = []
var host_ip_index := 0
var network_pick: OptionButton
var copy_feedback_until := 0
var discovery := PacketPeerUDP.new()
var searching := ""
var search_until := 0
var next_query := 0
var arena: Node3D
var layout_seed := 0
var next_bot_id := -1
var dev_memory := {}
var lobby_viewport: SubViewport
var lobby_stage: Node3D
var dragging_lobby := false
const DISCOVERY_GROUP := "239.255.42.68"
const DISCOVERY_PORT := 24568
const COLORS := ["Красный", "Синий", "Оранжевый", "Зелёный", "Фиолетовый", "Жёлтый"]

func _ready() -> void:
	lobby_viewport = get_node_or_null("Background/Viewport") as SubViewport
	lobby_stage = get_node_or_null("Background/Viewport/LobbyStage") as Node3D
	style_buttons()
	$Center/Menu.resized.connect(resize_card)
	resized.connect(resize_card)
	$Center/Menu/Network.pressed.connect(set_network_menu.bind(true))
	$Center/Menu/Back.pressed.connect(set_network_menu.bind(false))
	reload_map_list()
	$Center/Menu/Map.item_selected.connect(func(index: int):
		map_type = index
		override_map_json = ""
		if peer and multiplayer.is_server():
			publish()
		else:
			refresh()
	)
	$Center/Menu/Training.pressed.connect(start_training)
	if has_node("Center/Menu/Editor"):
		$Center/Menu/Editor.pressed.connect(open_editor)
	$Center/Menu/Quit.pressed.connect(func(): get_tree().quit())
	$Center/Menu/Host.pressed.connect(host_room)
	$Center/Menu/Join.pressed.connect(join_room)
	$Center/Menu/Leave.pressed.connect(close_room.bind("Вы вышли из комнаты"))
	$Center/Menu/Ready.pressed.connect(toggle_ready)
	$Center/Menu/Nick.text_changed.connect(func(txt: String):
		if peer == null and lobby_stage:
			lobby_stage.show_solo_preview(txt)
	)
	multiplayer.connected_to_server.connect(func(): register_player.rpc_id(1, $Center/Menu/Nick.text, WIRE_VERSION))
	multiplayer.connection_failed.connect(close_room.bind("Не удалось подключиться к хосту"))
	multiplayer.server_disconnected.connect(close_room.bind("Хост закрыл комнату"))
	multiplayer.peer_disconnected.connect(remove_player)
	$Center/Menu/Start.pressed.connect(start_match)
	$Center/Menu/Copy.pressed.connect(copy_room_code)
	$Center/Menu/Address.text_submitted.connect(func(_t): join_room())
	$Center/Menu/Address.placeholder_text = "Код комнаты (или IP:порт)"
	$Center/Menu/Port.prefix = "UDP "
	network_pick = OptionButton.new()
	network_pick.visible = false
	network_pick.item_selected.connect(on_host_ip_selected)
	$Center/Menu.add_child(network_pick)
	$Center/Menu.move_child(network_pick, $Center/Menu/Copy.get_index())
	$Center/Menu.custom_minimum_size.x = 332
	refresh()
	resize_card.call_deferred()

func make_btn_style(bg: Color, border: Color, border_w := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(11)
	s.content_margin_left = 12.0
	s.content_margin_right = 12.0
	s.content_margin_top = 9.0
	s.content_margin_bottom = 9.0
	s.shadow_color = Color(0, 0, 0, 0.24)
	s.shadow_size = 4
	s.shadow_offset = Vector2(0, 2)
	return s

func apply_button_palette(btn: Button, normal_bg: Color, hover_bg: Color, press_bg: Color, border: Color) -> void:
	btn.add_theme_stylebox_override("normal", make_btn_style(normal_bg, border))
	btn.add_theme_stylebox_override("hover", make_btn_style(hover_bg, border.lightened(0.25)))
	btn.add_theme_stylebox_override("pressed", make_btn_style(press_bg, border.lightened(0.35)))

func style_buttons() -> void:
	var emerald := Color(0.45, 0.94, 0.83, 0.72)
	apply_button_palette($Center/Menu/Training, Color(0.11, 0.45, 0.39, 0.94), Color(0.15, 0.56, 0.48, 0.98), Color(0.08, 0.34, 0.30, 0.96), emerald)
	apply_button_palette($Center/Menu/Host, Color(0.11, 0.45, 0.39, 0.94), Color(0.15, 0.56, 0.48, 0.98), Color(0.08, 0.34, 0.30, 0.96), emerald)
	apply_button_palette($Center/Menu/Start, Color(0.12, 0.52, 0.38, 0.96), Color(0.16, 0.64, 0.47, 1.0), Color(0.09, 0.40, 0.29, 0.98), Color(0.50, 0.98, 0.78, 0.85))
	apply_button_palette($Center/Menu/Network, Color(0.12, 0.36, 0.48, 0.94), Color(0.16, 0.46, 0.60, 0.98), Color(0.09, 0.28, 0.38, 0.96), Color(0.45, 0.82, 0.96, 0.65))
	apply_button_palette($Center/Menu/Join, Color(0.12, 0.36, 0.48, 0.94), Color(0.16, 0.46, 0.60, 0.98), Color(0.09, 0.28, 0.38, 0.96), Color(0.45, 0.82, 0.96, 0.65))
	apply_button_palette($Center/Menu/Leave, Color(0.32, 0.15, 0.19, 0.90), Color(0.44, 0.20, 0.25, 0.95), Color(0.24, 0.11, 0.14, 0.95), Color(0.90, 0.45, 0.50, 0.50))

func sky_for_map(selected_map: int) -> String:
	if selected_map == 0:
		return "day"
	if selected_map == 1:
		return "stairs"
	var idx := selected_map - COURSES.size()
	if idx >= 0 and idx < custom_maps.size():
		return str(custom_maps[idx].get("sky", "day"))
	return "day"

func set_lobby_3d_active(active: bool) -> void:
	$Background.visible = active
	$Center.visible = active
	if lobby_viewport:
		lobby_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	if lobby_stage:
		lobby_stage.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED

func resize_card() -> void:
	var menu_node := $Center/Menu as VBoxContainer
	var card := $Center/Card as PanelContainer
	if not menu_node or not card:
		return
	var pad_x := 22.0
	var pad_y := 22.0
	var menu_w := maxf(332.0, menu_node.get_combined_minimum_size().x)
	var menu_h := menu_node.get_combined_minimum_size().y
	var vh := size.y if size.y > 0.0 else 648.0
	var card_w := menu_w + pad_x * 2.0
	var card_h := menu_h + pad_y * 2.0
	var card_x := 28.0
	var card_y := clampf((vh - card_h) * 0.5, 22.0, maxf(22.0, vh - card_h - 22.0))
	card.position = Vector2(card_x, card_y)
	card.size = Vector2(card_w, card_h)
	card.custom_minimum_size = Vector2(card_w, card_h)
	menu_node.position = Vector2(card_x + pad_x, card_y + pad_y)
	menu_node.size = Vector2(menu_w, menu_h)

func _unhandled_input(event: InputEvent) -> void:
	if arena != null or not lobby_stage or not visible:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var card_rect := ($Center/Card as Control).get_global_rect()
			if not card_rect.has_point(event.position):
				if event.double_click:
					lobby_stage.reset_orbit()
				dragging_lobby = true
		else:
			dragging_lobby = false
	elif event is InputEventMouseMotion:
		if size.x > 0.0 and size.y > 0.0:
			var norm := Vector2((event.position.x / size.x) * 2.0 - 1.0, (event.position.y / size.y) * 2.0 - 1.0)
			lobby_stage.set_mouse_parallax(norm)
		if dragging_lobby:
			lobby_stage.add_orbit_drag(event.relative.x)

func set_network_menu(enabled: bool) -> void:
	network_menu = enabled
	status = ""
	if lobby_stage:
		lobby_stage.reset_orbit()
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

func copy_room_code() -> void:
	if room_code.is_empty():
		return
	DisplayServer.clipboard_set(room_code)
	copy_feedback_until = Time.get_ticks_msec() + 2000
	$Center/Menu/Copy.text = "Скопировано: " + room_code

func on_host_ip_selected(index: int) -> void:
	host_ip_index = clampi(index, 0, maxi(0, host_ips.size() - 1))
	update_host_room_code()
	if peer and multiplayer.is_server():
		publish()

func update_host_room_code() -> void:
	var port := int($Center/Menu/Port.value)
	var ip := str(host_ips[host_ip_index].ip) if host_ip_index < host_ips.size() else "127.0.0.1"
	room_code = encode_room_code(ip, port)
	status = "Код комнаты: %s\nАдрес: %s:%d" % [room_code, ip, port]

static func interface_score(iface_name: String, ip: String) -> int:
	var low := iface_name.to_lower()
	var score := 0
	for virt in ["docker", "br-", "veth", "virbr", "vmnet", "vbox", "wsl", "podman", "vethernet", "loopback"]:
		if virt in low:
			score -= 100
	if ip.begins_with("192.168."):
		score += 45
	elif ip.begins_with("26.") or ip.begins_with("25."):
		score += 40
	elif ip.begins_with("100."):
		var second := ip.get_slice(".", 1).to_int()
		score += 40 if second >= 64 and second <= 127 else 15
	elif ip.begins_with("10."):
		score += 32
	elif ip.begins_with("172."):
		score += 10
	else:
		score += 20
	return score

static func discover_host_ips() -> Array[Dictionary]:
	var seen := {}
	var list: Array[Dictionary] = []
	for iface in IP.get_local_interfaces():
		var iname := str(iface.get("friendly", iface.get("name", "")))
		var raw_name := str(iface.get("name", iname))
		for address: String in iface.get("addresses", []):
			if "." in address and not ":" in address and not address.begins_with("127.") and not address.begins_with("169.254."):
				if not seen.has(address):
					seen[address] = true
					list.append({
						"ip": address,
						"name": iname if not iname.is_empty() else raw_name,
						"score": interface_score(raw_name + " " + iname, address),
					})
	if list.is_empty():
		list.append({"ip": "127.0.0.1", "name": "localhost", "score": 0})
	list.sort_custom(func(a: Dictionary, b: Dictionary): return int(a.score) > int(b.score))
	return list

static func encode_room_code(ip: String, port: int) -> String:
	var parts := ip.split(".")
	if parts.size() != 4:
		return ""
	var a := parts[0].to_int() & 255
	var b := parts[1].to_int() & 255
	var c := parts[2].to_int() & 255
	var d := parts[3].to_int() & 255
	var ip_int: int = (a << 24) | (b << 16) | (c << 8) | d
	var bits: int
	var length: int
	if port == DEFAULT_PORT:
		var chk: int = ((ip_int * 2654435761) >> 24) & 255
		bits = (ip_int << 8) | chk
		length = 8
	else:
		var p := port & 65535
		var chk: int = (((ip_int ^ (p * 40503)) * 2654435761) >> 25) & 127
		bits = (ip_int << 23) | (p << 7) | chk
		length = 11
	var raw := ""
	for i in range(length - 1, -1, -1):
		raw += CODE_ALPHABET[(bits >> (i * 5)) & 31]
	return raw.substr(0, 4) + "-" + raw.substr(4) if length == 8 else raw.substr(0, 4) + "-" + raw.substr(4, 4) + "-" + raw.substr(8)

static func decode_room_code(code: String) -> Dictionary:
	var clean := code.strip_edges().to_upper().replace("-", "").replace(" ", "")
	if clean.length() != 8 and clean.length() != 11:
		return {"ok": false, "bad_code": false}
	var bits: int = 0
	for ch in clean:
		var mapped: String = "0" if ch == "O" else ("1" if ch == "I" or ch == "L" else ch)
		var idx := CODE_ALPHABET.find(mapped)
		if idx < 0:
			return {"ok": false, "bad_code": false}
		bits = (bits << 5) | idx
	var ip_int: int
	var port: int
	var valid := false
	if clean.length() == 8:
		ip_int = (bits >> 8) & 0xFFFFFFFF
		var chk: int = bits & 255
		valid = chk == (((ip_int * 2654435761) >> 24) & 255)
		port = DEFAULT_PORT
	else:
		ip_int = (bits >> 23) & 0xFFFFFFFF
		port = (bits >> 7) & 65535
		var chk: int = bits & 127
		valid = chk == ((((ip_int ^ (port * 40503)) * 2654435761) >> 25) & 127) and port > 0
	if not valid:
		return {"ok": false, "bad_code": true}
	var ip_str := "%d.%d.%d.%d" % [(ip_int >> 24) & 255, (ip_int >> 16) & 255, (ip_int >> 8) & 255, ip_int & 255]
	return {"ok": true, "ip": ip_str, "port": port}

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
	host_ips = discover_host_ips()
	host_ip_index = 0
	network_pick.clear()
	for entry in host_ips:
		network_pick.add_item("Сеть: %s (%s)" % [entry.ip, entry.name])
	network_pick.select(0)
	peer = candidate
	multiplayer.multiplayer_peer = peer
	update_host_room_code()
	add_player(1, $Center/Menu/Nick.text)

func join_room() -> void:
	var address: String = $Center/Menu/Address.text.strip_edges()
	if address.is_empty():
		status = "Введите код комнаты или IP:порт"
		refresh()
		return
	# 1. Direct Base32 room code (works on LAN, Wi-Fi, VPN, Radmin, Tailscale, Internet).
	if not "." in address and not ":" in address:
		var decoded := decode_room_code(address)
		if decoded.ok:
			connect_address(str(decoded.ip), int(decoded.port))
			return
		if decoded.bad_code:
			status = "Неверный код комнаты — проверьте символы"
			refresh()
			return
	# 2. Legacy 6-digit LAN broadcast discovery fallback.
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
	# 3. Raw IP or IP:port.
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
	host_ips.clear()
	copy_feedback_until = 0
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
	var in_room := peer != null
	$Center/Menu/Title.text = "Лобби отряда" if in_room else ("Сетевая игра" if network_menu else "Gooner's Polygon")
	var subtitle := $Center/Menu/Subtitle as Label
	if subtitle:
		if in_room:
			var ready_count := members.values().filter(func(m): return bool(m.get("ready", false))).size()
			subtitle.text = "Игроков: %d / %d  ·  Готовы: %d / %d" % [members.size(), COLORS.size(), ready_count, members.size()]
		elif network_menu:
			subtitle.text = "Создайте комнату или введите код друга"
		else:
			subtitle.text = "Кооперативный полигон · 2–6 игроков"

	var code_box := $Center/Menu/RoomCodeBox as PanelContainer
	if code_box:
		code_box.visible = in_room and not room_code.is_empty()
		if code_box.visible:
			$Center/Menu/RoomCodeBox/RoomCodeLabel.text = "Код комнаты:  " + room_code

	$Center/Menu/Map.show()
	$Center/Menu/Map.disabled = in_room and not multiplayer.is_server()
	$Center/Menu/Map.select(clampi(map_type, 0, maxi(0, $Center/Menu/Map.item_count - 1)))
	var idle := peer == null and searching.is_empty()
	for control in [$Center/Menu/Training, $Center/Menu/Editor, $Center/Menu/Network, $Center/Menu/Quit]:
		control.visible = idle and not network_menu
	for control in [$Center/Menu/Host, $Center/Menu/Join, $Center/Menu/Nick, $Center/Menu/Address, $Center/Menu/Port, $Center/Menu/Back]:
		control.visible = idle and network_menu
	$Center/Menu/Map.visible = not network_menu or in_room
	var my_id := multiplayer.get_unique_id()
	var can_ready := in_room and members.has(my_id)
	$Center/Menu/Ready.visible = can_ready
	if can_ready:
		var am_ready := bool(members[my_id].get("ready", false))
		$Center/Menu/Ready.text = "✓ Готов (отменить)" if am_ready else "Готов к старту"
		if am_ready:
			apply_button_palette($Center/Menu/Ready, Color(0.12, 0.56, 0.36, 0.96), Color(0.16, 0.68, 0.44, 1.0), Color(0.09, 0.44, 0.28, 0.98), Color(0.45, 1.0, 0.72, 0.92))
		else:
			apply_button_palette($Center/Menu/Ready, Color(0.14, 0.36, 0.46, 0.94), Color(0.19, 0.47, 0.58, 0.98), Color(0.10, 0.28, 0.36, 0.96), Color(0.45, 0.85, 0.96, 0.70))
	$Center/Menu/Leave.visible = in_room or not searching.is_empty()
	$Center/Menu/Copy.visible = not room_code.is_empty()
	if copy_feedback_until == 0 or Time.get_ticks_msec() >= copy_feedback_until:
		$Center/Menu/Copy.text = "Скопировать код комнаты"
	if network_pick:
		network_pick.visible = in_room and multiplayer.is_server() and host_ips.size() > 1
	$Center/Menu/Start.visible = in_room and multiplayer.is_server()
	$Center/Menu/Start.disabled = members.size() < 2 or not members.values().all(func(m): return m.ready)

	var lines := PackedStringArray()
	if not status.is_empty() and not (in_room and not room_code.is_empty() and status.begins_with("Код комнаты")):
		lines.append(status)
	elif in_room and multiplayer.is_server() and host_ip_index < host_ips.size():
		lines.append("IP: %s:%d" % [str(host_ips[host_ip_index].ip), int($Center/Menu/Port.value)])
	if in_room and not members.is_empty():
		var slots := ["—", "—", "—", "—", "—", "—"]
		for member in members.values():
			var tag := "бот" if member.get("bot", false) else ("✓ готов" if member.ready else "ожидание")
			slots[member.slot] = "%s · %s" % [member.name, tag]
		for i in COLORS.size():
			if slots[i] == "—":
				continue
			lines.append("%s · %s" % [COLORS[i], slots[i]])
	$Center/Menu/Roster.visible = not lines.is_empty()
	$Center/Menu/Roster.text = "\n".join(lines)

	var squad_bar := $Center/SquadBar as PanelContainer
	if squad_bar:
		squad_bar.visible = in_room and not members.is_empty()
		if squad_bar.visible:
			var ready_n := members.values().filter(func(m): return bool(m.get("ready", false))).size()
			var map_pick := $Center/Menu/Map as OptionButton
			var map_label := map_pick.get_item_text(clampi(map_type, 0, maxi(0, map_pick.item_count - 1)))
			$Center/SquadBar/SquadText.text = "Отряд %d / %d  ·  Готовы %d/%d\n%s" % [members.size(), COLORS.size(), ready_n, members.size(), map_label]

	if lobby_stage:
		lobby_stage.set_sky_preset(sky_for_map(map_type))
		if in_room and not members.is_empty():
			lobby_stage.sync_members(members, true)
		else:
			lobby_stage.show_solo_preview($Center/Menu/Nick.text)

	resize_card.call_deferred()

func _process(_delta: float) -> void:
	if copy_feedback_until > 0 and Time.get_ticks_msec() >= copy_feedback_until:
		copy_feedback_until = 0
		$Center/Menu/Copy.text = "Скопировать код комнаты"
	if not discovery.is_bound():
		return
	var now := Time.get_ticks_msec()
	if not searching.is_empty() and now >= search_until:
		close_room("Комната не найдена. Введите код комнаты или IP:порт хоста.")
		return
	if not searching.is_empty() and now >= next_query:
		next_query = now + 500
		var targets := [DISCOVERY_GROUP, "255.255.255.255", "127.0.0.1"]
		for entry in discover_host_ips():
			var ip_str := str(entry.ip)
			var p := ip_str.split(".")
			if p.size() == 4:
				targets.append("%s.%s.%s.255" % [p[0], p[1], p[2]])
		for destination in targets:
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
	set_lobby_3d_active(false)

func end_match() -> void:
	if arena:
		dev_memory = arena.dev_state()
		dev_memory.erase("leader_slot")
		if peer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and multiplayer.is_server():
			peer.refuse_new_connections = false
		remove_child(arena)
		arena.queue_free()
		arena = null
		set_lobby_3d_active(true)
		if lobby_stage:
			lobby_stage.reset_orbit()
		refresh()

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
