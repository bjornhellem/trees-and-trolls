extends Node
## Connections, finding LAN games, and every RPC. The host decides everything that happens;
## the others send button presses and get the state of the world back.
signal joined(info: Dictionary)
signal failed(why: String)
signal lost(why: String)
signal lobby_changed

const PORT := 27970
const DISCOVERY := 27971
const MAGIC := "TREESANDTROLLS?"

var world = null
## Everybody who has joined, and what will be played: {mode, size, map, playing, players = [[peer, name, fighter, camp]]}.
## The host decides and tells the others. Empty when we are in no lobby.
var lobby := {}
var online := false
var port := PORT
var beacon: PacketPeerUDP = null
var nonce := str(randi())

func _ready() -> void:
	port = int(Cfg.args.get("port", PORT))
	multiplayer.peer_disconnected.connect(drop)
	multiplayer.connected_to_server.connect(func(): hello.rpc_id(1, Cfg.PROTOCOL, Cfg.player_name, Cfg.fighter))
	multiplayer.connection_failed.connect(func(): close(); failed.emit("No answer from that game. Check the address, that the host has opened a lobby, and that the host's firewall allows it."))
	multiplayer.server_disconnected.connect(func(): close(); lost.emit("The host closed the game."))

func is_server() -> bool:
	return not online or multiplayer.is_server()

func my_id() -> int:
	return multiplayer.get_unique_id() if online else 1

func host() -> Error:
	var p := ENetMultiplayerPeer.new()
	var err := p.create_server(port, Cfg.MAX_PLAYERS + 2)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = p
	online = true
	lobby = {mode=Cfg.mode, size=Cfg.size, map=Cfg.map, playing=false, players=[[1, Cfg.player_name, Cfg.fighter, Cfg.camp]]}
	beacon = PacketPeerUDP.new()
	if beacon.bind(DISCOVERY) != OK:
		push_warning("LAN discovery port %d is busy; others must join by address." % DISCOVERY)
		beacon = null
	return OK

func join(address: String) -> Error:
	var ip := address.strip_edges()
	var pt := port
	if ip.count(":") == 1:
		pt = int(ip.get_slice(":", 1))
		ip = ip.get_slice(":", 0)
	if ip == "" or pt < 1 or pt > 65535:
		return ERR_INVALID_PARAMETER
	var p := ENetMultiplayerPeer.new()
	var err := p.create_client(ip, pt)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = p
	online = true
	return OK

func close() -> void:
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	online = false
	lobby = {}
	if beacon:
		beacon.close()
	beacon = null

## The addresses that reach everyone on our networks. The size of a network is not known here, so the common ones
## are all tried: 256 addresses, as most homes have, up to 4096.
static func everyone(mine: PackedStringArray) -> Array:
	var out := {}
	for ip in mine:
		if ip.count(".") != 3 or ip.begins_with("127.") or ip.begins_with("169.254."): continue
		var p := ip.split(".")
		for more in [0, 1, 3, 7, 15]:
			out["%s.%s.%d.255" % [p[0], p[1], int(p[2]) | more]] = 1
	return out.keys()

## Whether macOS keeps the game off the local network: then every send there fails at once. Trying also makes macOS
## ask the player, the first time. The two addresses reach the whole network, so they never fail just because a
## computer is switched off, as a single computer's address does.
func blocked(address := "") -> bool:
	if OS.get_name() != "macOS" or everyone(IP.get_local_addresses()).is_empty(): return false
	var probe := PacketPeerUDP.new()
	probe.set_broadcast_enabled(true)
	probe.bind(0)
	var tries := ["255.255.255.255", "224.0.0.251"]
	var there := address.strip_edges().get_slice(":", 0)
	if there.is_valid_ip_address(): tries.append(there)
	var sent := false
	for t in tries:
		probe.set_dest_address(t, DISCOVERY)
		if probe.put_packet(MAGIC.to_ascii_buffer()) == OK: sent = true
	probe.close()
	return not sent

func find_games(seconds := 1.2) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var probe := PacketPeerUDP.new()
	probe.set_broadcast_enabled(true)
	probe.bind(0)
	var targets := ["255.255.255.255", "127.0.0.1"] + everyone(IP.get_local_addresses())
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	var next := 0
	while Time.get_ticks_msec() < end:
		if Time.get_ticks_msec() >= next:
			next = Time.get_ticks_msec() + 300
			for t in targets:
				probe.set_dest_address(t, DISCOVERY)
				probe.put_packet(MAGIC.to_ascii_buffer())
		await get_tree().process_frame
		while probe.get_available_packet_count() > 0:
			var data = JSON.parse_string(probe.get_packet().get_string_from_utf8())
			var ip := probe.get_packet_ip()
			if data is Dictionary and data.get("game") == "TreesAndTrolls" and int(data.get("proto", 0)) == Cfg.PROTOCOL:
				# One host answers on several network cards: list it once.
				if not found.any(func(g): return g.nonce == str(data.get("nonce"))):
					found.append({address="%s:%d" % [ip, int(data.get("port", PORT))], name=Cfg.clean(str(data.get("name", "?")), 24),
						players=int(data.get("players", 0)), mode=clampi(int(data.get("mode", 0)), 0, Cfg.MODES.size() - 1), playing=data.get("playing") == true, nonce=str(data.get("nonce"))})
	probe.close()
	return found

func _process(_d: float) -> void:
	while beacon and beacon.get_available_packet_count() > 0:
		var pkt := beacon.get_packet()
		if pkt.get_string_from_ascii() != MAGIC or lobby.is_empty():
			continue
		beacon.set_dest_address(beacon.get_packet_ip(), beacon.get_packet_port())
		beacon.put_packet(JSON.stringify({game="TreesAndTrolls", proto=Cfg.PROTOCOL, port=port, nonce=nonce,
			name=Cfg.player_name + "'s game", players=lobby.players.size(), mode=lobby.mode, playing=lobby.playing}).to_utf8_buffer())

# --- the lobby ---
func room() -> int:
	return 2 if lobby.mode == 2 else Cfg.MAX_PLAYERS

func seat_of(id: int) -> Array:
	for p in lobby.get("players", []):
		if p[0] == id: return p
	return []

## The host tells everybody how the lobby looks now.
func tell() -> void:
	for p in lobby.players:
		if p[0] > 1 and p[0] in multiplayer.get_peers(): lobby_is.rpc_id(p[0], lobby)
	lobby_changed.emit()

## Our own fighter and side.
func choose() -> void:
	if not online: return
	if multiplayer.is_server(): picked(1, Cfg.fighter, Cfg.camp)
	else: pick.rpc_id(1, Cfg.fighter, Cfg.camp)

func picked(id: int, fighter: int, camp: int) -> void:
	var p := seat_of(id)
	if p.is_empty(): return
	p[2] = clampi(fighter, 0, Cfg.fighters.size() - 1)
	p[3] = clampi(camp, 0, 1)
	if world: world.choose(id, p[2], p[3])
	tell()

func drop(id: int) -> void:
	if lobby.is_empty() or not multiplayer.is_server(): return
	lobby.players = lobby.players.filter(func(p): return p[0] != id)
	if world: world.drop_player(id)
	tell()

func match_over() -> void:
	lobby.playing = false
	tell()

# --- to the host ---
@rpc("any_peer", "call_remote", "reliable")
func hello(proto: int, pname: String, fighter: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if lobby.is_empty() or not multiplayer.is_server():
		return
	if proto != Cfg.PROTOCOL:
		refuse(id, "Different game version. Update both computers.")
	elif lobby.players.size() >= room():
		refuse(id, "That game is full.")
	elif seat_of(id).is_empty():        # takes the side with the fewest; whoever comes during a match fights from the next round
		var trolls: int = lobby.players.filter(func(p): return p[3] == 0).size()
		lobby.players.append([id, Cfg.clean(pname, 16), clampi(fighter, 0, Cfg.fighters.size() - 1), 0 if trolls * 2 < lobby.players.size() else 1])
		tell()

func refuse(id: int, why: String) -> void:
	refused.rpc_id(id, why)
	await get_tree().create_timer(0.5).timeout
	if online and multiplayer.is_server() and id in multiplayer.get_peers():
		multiplayer.multiplayer_peer.disconnect_peer(id)

@rpc("any_peer", "call_remote", "unreliable")
func cmds(list: PackedFloat32Array) -> void:
	if world and multiplayer.is_server():
		world.receive_cmds(multiplayer.get_remote_sender_id(), list)

@rpc("any_peer", "call_remote", "reliable")
func pick(fighter: int, camp: int) -> void:
	if multiplayer.is_server():
		picked(multiplayer.get_remote_sender_id(), fighter, camp)

# --- from the host ---
@rpc("authority", "call_remote", "reliable")
func refused(why: String) -> void:
	close()
	failed.emit(why)

@rpc("authority", "call_remote", "reliable")
func lobby_is(l: Dictionary) -> void:
	lobby = l
	lobby_changed.emit()

@rpc("authority", "call_remote", "reliable")
func welcome(info: Dictionary) -> void:
	joined.emit(info)

@rpc("authority", "call_remote", "unreliable_ordered")
func snap(data: PackedFloat32Array) -> void:
	if world:
		world.on_snapshot(data)

@rpc("authority", "call_remote", "reliable")
func ev(type: String, a: Array) -> void:
	if world:
		world.on_event(type, a)
