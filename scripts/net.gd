extends Node
## Autoload "Net": hosting, joining and the squad roster.
## The host runs the raid (loot, raiders); each player controls their own character
## and keeps their own stash. Solo play is the same code with no network peer.

signal roster_changed
signal status(text: String)
signal session_ended(reason: String)

const DEFAULT_PORT := 7777
const MAX_PLAYERS := 6

var players := {}   # peer id -> display name
var in_raid := false


func _ready() -> void:
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	players = {1: Game.player_name}


func is_online() -> bool:
	return not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer)


func is_host() -> bool:
	return multiplayer.is_server()


func sorted_ids() -> Array:
	var ids := players.keys()
	ids.sort()
	return ids


func host(port: int = DEFAULT_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS)
	if err != OK:
		status.emit("Couldn't host on port %d (error %d). Is something else using it?" % [port, err])
		return err
	multiplayer.multiplayer_peer = peer
	players = {1: Game.player_name}
	roster_changed.emit()
	status.emit("Hosting on port %d. Friends join with your IP address." % port)
	return OK


func join(address: String, port: int = DEFAULT_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address.strip_edges(), port)
	if err != OK:
		status.emit("Couldn't start connecting (error %d)." % err)
		return err
	multiplayer.multiplayer_peer = peer
	players = {}
	roster_changed.emit()
	status.emit("Connecting to %s:%d..." % [address, port])
	return OK


func leave() -> void:
	if is_online():
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players = {1: Game.player_name}
	in_raid = false
	roster_changed.emit()


## While a raid runs, nobody new can join (they'd have no character).
func set_raid_running(running: bool) -> void:
	in_raid = running
	if multiplayer.is_server() and multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		(multiplayer.multiplayer_peer as ENetMultiplayerPeer).refuse_new_connections = running


func rename(new_name: String) -> void:
	new_name = new_name.strip_edges().left(20)
	if new_name == "":
		return
	Game.player_name = new_name
	Game.save_game()
	if multiplayer.is_server():
		players[1] = new_name
		if is_online():
			_set_roster.rpc(players)
		roster_changed.emit()
	else:
		_register.rpc_id(1, new_name)


func _on_connected() -> void:
	status.emit("Connected. Waiting for the host to deploy.")
	_register.rpc_id(1, Game.player_name)


func _on_connection_failed() -> void:
	leave()
	status.emit("Couldn't connect. Check the IP address, and that the host's port %d is reachable." % DEFAULT_PORT)


func _on_server_disconnected() -> void:
	leave()
	session_ended.emit("The host closed the session.")


func _on_peer_disconnected(id: int) -> void:
	players.erase(id)
	if multiplayer.is_server() and is_online():
		_set_roster.rpc(players)
	roster_changed.emit()


@rpc("any_peer", "reliable")
func _register(player_name: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if in_raid and not players.has(id):
		(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(id)
		return
	var clean := player_name.strip_edges().left(20)
	players[id] = clean if clean != "" else "Raider"
	_set_roster.rpc(players)
	roster_changed.emit()


@rpc("authority", "reliable")
func _set_roster(roster: Dictionary) -> void:
	players = roster
	roster_changed.emit()
