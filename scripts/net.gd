extends Node
## Local network multiplayer (autoload `Net`). One player hosts: their game
## runs the match (AI soldiers, rounds, damage, flags, bomb) and the others
## mirror it. Each player moves their own body and detects their own hits, so
## aiming feels the same as alone; the host applies the damage.
##
## This node lives across scene reloads: it holds the connection, the lobby
## (who plays, in which team, on which map) and every remote call. What they
## mean for the match is in main.gd (its net_* functions).
##
## Without a network, everything goes through here too: tell() then only
## reaches the local game.

signal lobby_changed
## A client is in the lobby.
signal joined
## The connection could not be made (before reaching the lobby).
signal failed(reason: String)
signal games_changed
## Host: someone left.
signal player_left(peer: int)

const Skills := preload("res://scripts/skills.gd")
## Raise it whenever the messages or the maps change: different versions can't play together.
const VERSION := 14
const GAME_PORT := 24570
const SEARCH_PORT := 24571
const TEAM_SIZE := 5
const MAX_PLAYERS := TEAM_SIZE * 2
const NAME_LENGTH := 14
const JOIN_TIMEOUT := 6.0
const ASK := "Fivefold?"
const ANSWER := "Fivefold!"
const SETTINGS_PATH := "user://net.cfg"
## Events kept for a game that is still loading.
const MAX_WAITING_EVENTS := 2000

var online := false
var hosting := false
## This machine is playing the current match (not waiting in the lobby).
var in_match := false
## A match is running (known in the lobby too).
var match_on := false
## peer id -> {name, team}: the same on every machine.
var players := {}
var lobby_map := "train"
var lobby_mode := "ctf"
var lobby_skill := Skills.DEFAULT
var my_name := "Joueur"
var last_address := ""
## Why the connection ended, for the menu shown after the reload.
var farewell := ""
## Games heard on the network: id -> {name, address, players, running, seen}.
var games := {}

var _game: Node
var _waiting_events: Array = []
## Host: peers that take part in the running match.
var _match_peers: Array[int] = []
var _join_left := 0.0
var _offsets := {}
var _beacon: PacketPeerUDP
var _seeker: PacketPeerUDP
var _ask_left := 0.0
var _id := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_id = "%08x%08x" % [randi(), randi()]
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		my_name = clean_name(str(config.get_value("net", "name", my_name)))
		last_address = str(config.get_value("net", "address", ""))
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(func() -> void: _hello.rpc_id(1, VERSION, my_name))
	multiplayer.connection_failed.connect(func() -> void: _lose.call_deferred("Connexion impossible"))
	multiplayer.server_disconnected.connect(func() -> void: _lose.call_deferred("L'hôte a quitté la partie"))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and online:
		multiplayer.multiplayer_peer.close()


func _process(delta: float) -> void:
	_answer_searches()
	_search(delta)
	if _join_left > 0.0:
		_join_left -= delta
		if _join_left <= 0.0:
			_lose("Pas de réponse de l'hôte")


# --- Who is who ---------------------------------------------------------------

## This machine decides what happens: the host, or a game without a network.
func is_authority() -> bool:
	return hosting or not online


func my_id() -> int:
	return multiplayer.get_unique_id() if online else 1


## Peers playing in `team`, the host first.
func humans(team: int) -> Array[int]:
	var peers: Array[int] = []
	if not online:
		if team == 0:
			peers.append(1)
		return peers
	for peer: int in players:
		if players[peer].team == team and (peer == 1 or _match_peers.has(peer)):
			peers.append(peer)
	peers.sort()
	return peers


static func clean_name(wanted: String) -> String:
	var kept := ""
	for c in wanted.strip_edges():
		if c.unicode_at(0) >= 32 and c.unicode_at(0) != 127:
			kept += c
	kept = kept.left(NAME_LENGTH).strip_edges()
	return kept if kept != "" else "Joueur"


func set_my_name(wanted: String) -> void:
	my_name = clean_name(wanted)
	_save_settings()


func _save_settings() -> void:
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value("net", "name", my_name)
	config.set_value("net", "address", last_address)
	config.save(SETTINGS_PATH)


# --- Connection ---------------------------------------------------------------

## Opens a lobby on this machine. Returns what went wrong, or "".
func host(map: String, mode: String) -> String:
	var peer := ENetMultiplayerPeer.new()
	# A few places more than players, to tell the extra ones that it is full.
	if peer.create_server(GAME_PORT, MAX_PLAYERS + 3) != OK:
		return "Impossible de créer la partie : une autre tourne peut-être déjà sur cet ordinateur"
	_start(peer)
	hosting = true
	lobby_map = map
	lobby_mode = mode
	lobby_skill = Skills.known(Settings.last_skill)
	players = {1: {"name": my_name, "team": 0}}
	_beacon = PacketPeerUDP.new()
	if _beacon.bind(SEARCH_PORT, "0.0.0.0") != OK:
		_beacon = null  # not listed, but it can still be joined by its address
	lobby_changed.emit()
	return ""


## Asks to enter the lobby at this IP address: `joined` or `failed` follows.
func join(address: String) -> void:
	address = address.strip_edges()
	if not address.is_valid_ip_address():
		failed.emit("Adresse invalide : il faut une adresse IP, comme 192.168.1.20")
		return
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(address, GAME_PORT) != OK:
		failed.emit("Connexion impossible")
		return
	last_address = address
	_save_settings()
	_start(peer)
	_join_left = JOIN_TIMEOUT


func _start(peer: MultiplayerPeer) -> void:
	stop_search()
	# Clients only ever talk to the host.
	(multiplayer as SceneMultiplayer).server_relay = false
	multiplayer.multiplayer_peer = peer
	online = true
	farewell = ""


## Leaves the network game, back to the start screen.
func leave(reason := "") -> void:
	_close()
	farewell = reason
	_reload()


func _close() -> void:
	if online:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if _beacon:
		_beacon.close()
		_beacon = null
	online = false
	hosting = false
	in_match = false
	match_on = false
	players = {}
	_match_peers.clear()
	_waiting_events.clear()
	_offsets.clear()
	_join_left = 0.0


## Gives up entering a lobby, without loading the scene again.
func cancel_join() -> void:
	if online and not hosting and players.is_empty():
		_close()
		failed.emit("")


## The connection is over without us asking.
func _lose(reason: String) -> void:
	if not online:
		return
	if players.is_empty():
		_close()
		failed.emit(reason)
	else:
		leave(reason)


func _on_peer_disconnected(peer: int) -> void:
	if not hosting or not players.has(peer):
		return
	_match_peers.erase(peer)
	player_left.emit(peer)
	players.erase(peer)
	_offsets.erase(peer)
	_share_lobby()


@rpc("any_peer", "call_remote", "reliable")
func _hello(version: int, wanted_name: String) -> void:
	if not hosting:
		return
	var peer := multiplayer.get_remote_sender_id()
	if players.has(peer):
		return
	if version != VERSION:
		_refuse(peer, "L'hôte n'a pas la même version du jeu")
		return
	if players.size() >= MAX_PLAYERS:
		_refuse(peer, "La partie est complète")
		return
	# Whoever stops answering is gone after a few seconds, not half a minute.
	(multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(peer).set_timeout(32, 6000, 12000)
	players[peer] = {"name": _free_name(clean_name(wanted_name)), "team": 0 if _team_count(0) <= _team_count(1) else 1}
	_share_lobby()


func _refuse(peer: int, reason: String) -> void:
	_refused.rpc_id(peer, reason)
	await get_tree().create_timer(1.0).timeout
	if hosting and multiplayer.get_peers().has(peer):
		multiplayer.multiplayer_peer.disconnect_peer(peer)


@rpc("authority", "call_remote", "reliable")
func _refused(reason: String) -> void:
	_lose.call_deferred(reason)


func _free_name(wanted: String) -> String:
	var taken := players.values().map(func(p: Dictionary) -> String: return p.name)
	var result := wanted
	var number := 2
	while taken.has(result):
		result = "%s (%d)" % [wanted, number]
		number += 1
	return result


func _team_count(team: int) -> int:
	return players.values().filter(func(p: Dictionary) -> bool: return p.team == team).size()


# --- Lobby --------------------------------------------------------------------

func _share_lobby() -> void:
	for peer: int in players:
		if peer != 1:
			_lobby.rpc_id(peer, players, lobby_map, lobby_mode, lobby_skill, match_on)
	lobby_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _lobby(new_players: Dictionary, map: String, mode: String, skill: String, running: bool) -> void:
	var first := players.is_empty()
	players = new_players
	lobby_map = map
	lobby_mode = mode
	lobby_skill = Skills.known(skill)
	match_on = running
	_join_left = 0.0
	if first:
		joined.emit()
	lobby_changed.emit()


func set_lobby(map: String, mode: String, skill := lobby_skill) -> void:
	if not hosting:
		return
	lobby_map = map
	lobby_mode = mode
	lobby_skill = skill
	_share_lobby()


## Moves this player to the other team, if there is room (from the next round on).
func switch_team() -> void:
	if hosting:
		_switch(1)
	elif online:
		_ask_switch.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _ask_switch() -> void:
	if hosting:
		_switch(multiplayer.get_remote_sender_id())


func _switch(peer: int) -> void:
	if players.has(peer) and _team_count(1 - players[peer].team) < TEAM_SIZE:
		players[peer].team = 1 - players[peer].team
		_share_lobby()


# --- Match --------------------------------------------------------------------

## Host: everyone in the lobby loads the match.
func start_match(mode: String, map: String) -> void:
	lobby_mode = mode
	lobby_map = map
	match_on = true
	_share_lobby()
	_match_peers.clear()
	admit_waiting()
	in_match = true
	_reload()


## Host, before each round: those who arrived meanwhile enter the match.
func admit_waiting() -> void:
	if not hosting:
		return
	for peer: int in players:
		if peer != 1 and not _match_peers.has(peer):
			_match_peers.append(peer)
			_load_match.rpc_id(peer, lobby_mode, lobby_map)


@rpc("authority", "call_remote", "reliable")
func _load_match(mode: String, map: String) -> void:
	lobby_mode = mode
	lobby_map = map
	match_on = true
	in_match = true
	_waiting_events.clear()
	_reload()


## Host: the match is over (or abandoned), everyone back to the lobby.
func to_lobby() -> void:
	match_on = false
	in_match = false
	_match_peers.clear()
	for peer: int in players:
		if peer != 1:
			_load_lobby.rpc_id(peer)
	_share_lobby()
	_reload()


@rpc("authority", "call_remote", "reliable")
func _load_lobby() -> void:
	match_on = false
	in_match = false
	_waiting_events.clear()
	_reload()


func _reload() -> void:
	_game = null
	get_tree().paused = false
	get_tree().reload_current_scene()


## The match scene is ready: it gets what happened while it was loading.
func attach(game: Node) -> void:
	_game = game
	var events := _waiting_events
	_waiting_events = []
	for event: Array in events:
		_deliver(event[0], event[1])


## Something happens in the match, on every machine: calls net_`event` of
## main.gd, here at once and on the clients in the same order.
func tell(event: String, args := []) -> void:
	tell_others(event, args)
	_deliver(event, args)


func tell_others(event: String, args := []) -> void:
	for peer in _match_peers:
		_event.rpc_id(peer, event, args)


@rpc("authority", "call_remote", "reliable")
func _event(event: String, args: Array) -> void:
	if not in_match:
		return
	if _game == null:
		if _waiting_events.size() < MAX_WAITING_EVENTS:
			_waiting_events.append([event, args])
		return
	_deliver(event, args)


func _deliver(event: String, args: Array) -> void:
	if is_instance_valid(_game):
		_game.callv("net_" + event, args)


# --- Bodies and shots ---------------------------------------------------------

## Client: where my body is and what it does, many times a second.
func send_state(life: int, at: Vector3, yaw: float, pitch: float, flags: int, weapon: int, seen: int, main_ammo: Vector2i) -> void:
	_state.rpc_id(1, now(), life, at, yaw, pitch, flags, weapon, seen, main_ammo)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _state(sent: float, life: int, at: Vector3, yaw: float, pitch: float, flags: int, weapon: int, seen: int, main_ammo: Vector2i) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if _from_player(peer) and is_finite(sent) and at.is_finite() and is_finite(yaw) and is_finite(pitch):
		_game.net_state(peer, _local_time(peer, sent), life, at, yaw, pitch, flags, weapon, seen, main_ammo)


## Host: where everyone is, many times a second.
func send_snapshot(header: PackedFloat32Array, bodies: PackedFloat32Array, grenades: PackedFloat32Array) -> void:
	for peer in _match_peers:
		_snapshot.rpc_id(peer, now(), header, bodies, grenades)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _snapshot(sent: float, header: PackedFloat32Array, bodies: PackedFloat32Array, grenades: PackedFloat32Array) -> void:
	if in_match and is_instance_valid(_game):
		_game.net_snapshot(_local_time(1, sent), header, bodies, grenades)


## A shot, a slash or a throw by the body in `slot`, for the others to see and
## hear. A client only reports its own; the host passes everything on.
func send_shot(slot: int, weapon: int, from: Vector3, velocity: Vector3, except := 0) -> void:
	if hosting:
		for peer in _match_peers:
			if peer != except:
				_shot.rpc_id(peer, slot, weapon, from, velocity)
	elif online:
		_my_shot.rpc_id(1, weapon, from, velocity)


@rpc("any_peer", "call_remote", "reliable")
func _my_shot(weapon: int, from: Vector3, velocity: Vector3) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if _from_player(peer) and from.is_finite() and velocity.is_finite():
		_game.net_client_shot(peer, weapon, from, velocity)


@rpc("authority", "call_remote", "unreliable", 2)
func _shot(slot: int, weapon: int, from: Vector3, velocity: Vector3) -> void:
	if in_match and is_instance_valid(_game):
		_game.net_shot(slot, weapon, from, velocity)


## You want to buy something: the host decides (see net_client_buy in main.gd).
func buy(item: String) -> void:
	if is_authority():
		if is_instance_valid(_game):
			_game.net_client_buy(my_id(), item)
	else:
		_ask_buy.rpc_id(1, item)


@rpc("any_peer", "call_remote", "reliable")
func _ask_buy(item: String) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if _from_player(peer):
		_game.net_client_buy(peer, item)


## You want to swap your main weapon with this one on the ground.
func pick_up(id: int) -> void:
	if is_authority():
		if is_instance_valid(_game):
			_game.net_client_pick_up(my_id(), id)
	else:
		_ask_pick_up.rpc_id(1, id)


@rpc("any_peer", "call_remote", "reliable")
func _ask_pick_up(id: int) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if _from_player(peer):
		_game.net_client_pick_up(peer, id)


## You throw what you have in hand: "main" (your main weapon) or "bomb".
func drop(what: String) -> void:
	if is_authority():
		if is_instance_valid(_game):
			_game.net_client_drop(my_id(), what)
	else:
		_ask_drop.rpc_id(1, what)


@rpc("any_peer", "call_remote", "reliable")
func _ask_drop(what: String) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if _from_player(peer):
		_game.net_client_drop(peer, what)


## You give an order to the AI soldiers of your team (see soldier.gd).
func give_order(what: String, spot: Vector3) -> void:
	if is_authority():
		if is_instance_valid(_game):
			_game.net_client_order(my_id(), what, spot)
	else:
		_ask_order.rpc_id(1, what, spot)


## You say something to your team over the radio.
func say(what: String, spot: Vector3) -> void:
	if is_authority():
		if is_instance_valid(_game):
			_game.net_client_radio(my_id(), what, spot)
	else:
		_ask_say.rpc_id(1, what, spot)


@rpc("any_peer", "call_remote", "reliable")
func _ask_say(what: String, spot: Vector3) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if _from_player(peer) and spot.is_finite():
		_game.net_client_radio(peer, what, spot)


@rpc("any_peer", "call_remote", "reliable")
func _ask_order(what: String, spot: Vector3) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if _from_player(peer) and spot.is_finite():
		_game.net_client_order(peer, what, spot)


## Client: one of my shots hit someone.
## Where it landed, and what was left of it after some cover.
func send_hit(slot: int, damage: int, headshot: bool, direction: Vector3, zone: int, share: float) -> void:
	_my_hit.rpc_id(1, slot, damage, headshot, direction, zone, share)


@rpc("any_peer", "call_remote", "reliable")
func _my_hit(slot: int, damage: int, headshot: bool, direction: Vector3, zone: int, share: float) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if _from_player(peer) and direction.is_finite() and is_finite(share):
		_game.net_client_hit(peer, slot, damage, headshot, direction.limit_length(1.0), clampi(zone, 0, 2), clampf(share, 0.0, 1.0))


## Host: a client's player lost health (their death is an event for everyone).
func send_health(peer: int, health: int, armor: int) -> void:
	if _match_peers.has(peer):
		_health.rpc_id(peer, health, armor)


@rpc("authority", "call_remote", "reliable")
func _health(health: int, armor: int) -> void:
	if in_match and is_instance_valid(_game):
		_game.net_health(health, armor)


## Host: one of my grenades (thrown by a client) hurt someone: their hit marker.
func send_hit_marker(peer: int, headshot: bool, killed: bool) -> void:
	if _match_peers.has(peer):
		_hit_marker.rpc_id(peer, headshot, killed)


@rpc("authority", "call_remote", "reliable")
func _hit_marker(headshot: bool, killed: bool) -> void:
	if in_match and is_instance_valid(_game):
		_game.net_hit_marker(headshot, killed)


func _from_player(peer: int) -> bool:
	return hosting and _match_peers.has(peer) and is_instance_valid(_game)


static func now() -> float:
	return Time.get_ticks_msec() / 1000.0


## When something sent at `sent` (the sender's clock) happened on this
## machine's clock, as if every message took the time of the fastest one: the
## movement stays smooth when some arrive late.
func _local_time(peer: int, sent: float) -> float:
	var offset := now() - sent
	if _offsets.has(peer):
		offset = minf(_offsets[peer] + 0.0002, offset)
	_offsets[peer] = offset
	return sent + offset


# --- Finding games ------------------------------------------------------------

func start_search() -> void:
	games.clear()
	_ask_left = 0.0
	_seeker = PacketPeerUDP.new()
	if _seeker.bind(0, "0.0.0.0") != OK:
		_seeker = null
		return
	_seeker.set_broadcast_enabled(true)


func stop_search() -> void:
	if _seeker:
		_seeker.close()
		_seeker = null


## IPv4 addresses of this machine on its networks.
func local_addresses() -> Array[String]:
	var found: Array[String] = []
	for address in IP.get_local_addresses():
		if address.contains(".") and not address.begins_with("127.") and not address.begins_with("169.254."):
			found.append(address)
	return found


## Once a second, asks the whole network who hosts a game; each host answers.
func _search(delta: float) -> void:
	if _seeker == null:
		return
	_ask_left -= delta
	if _ask_left <= 0.0:
		_ask_left = 1.0
		var targets: Array[String] = ["127.0.0.1", "255.255.255.255"]
		for address in local_addresses():
			targets.append(address.get_slice(".", 0) + "." + address.get_slice(".", 1) + "." + address.get_slice(".", 2) + ".255")
		for target in targets:
			_seeker.set_dest_address(target, SEARCH_PORT)
			_seeker.put_packet(ASK.to_utf8_buffer())
	var changed := false
	for i in mini(_seeker.get_available_packet_count(), 32):
		var text := _seeker.get_packet().get_string_from_utf8()
		var address := _seeker.get_packet_ip()
		if not text.begins_with(ANSWER):
			continue
		var about: Variant = JSON.parse_string(text.trim_prefix(ANSWER))
		if not about is Dictionary or int(about.get("version", 0)) != VERSION:
			continue
		var id := str(about.get("id", "")).left(32)
		if games.has(id):
			address = games[id].address  # heard through several networks: keep the first way
		games[id] = {"name": clean_name(str(about.get("name", ""))), "address": address,
			"players": clampi(int(about.get("players", 1)), 1, MAX_PLAYERS), "running": about.get("running", false) == true, "seen": now()}
		changed = true
	for id: String in games.keys():
		if now() - games[id].seen > 3.5:
			games.erase(id)
			changed = true
	if changed:
		games_changed.emit()


func _answer_searches() -> void:
	if _beacon == null:
		return
	for i in mini(_beacon.get_available_packet_count(), 32):
		if _beacon.get_packet().get_string_from_utf8() != ASK:
			continue
		_beacon.set_dest_address(_beacon.get_packet_ip(), _beacon.get_packet_port())
		_beacon.put_packet((ANSWER + JSON.stringify({"id": _id, "version": VERSION, "name": my_name,
			"players": players.size(), "running": match_on})).to_utf8_buffer())
