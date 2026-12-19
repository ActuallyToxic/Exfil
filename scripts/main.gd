extends Node
## Switches between the hideout and a raid, for the whole squad.

var current: Node


func _ready() -> void:
	Net.session_ended.connect(_on_session_ended)
	var args := OS.get_cmdline_user_args()
	if "--smoke" in args:
		Smoke.solo(self)
		return
	if "--smoke-host" in args:
		Smoke.host(self)
		return
	if "--smoke-join" in args:
		Smoke.join(self)
		return
	show_menu()


func show_menu(note: String = "") -> void:
	Net.set_raid_running(false)
	var menu := Menu.new()
	menu.name = "Menu"
	menu.deploy_requested.connect(_on_deploy_requested)
	_swap(menu)
	if note != "":
		menu.set_status(note)


func _on_deploy_requested() -> void:
	if not multiplayer.is_server():
		return
	Net.set_raid_running(true)
	deploy.rpc(randi())


@rpc("authority", "call_local", "reliable")
func deploy(map_seed: int) -> void:
	var raid := Raid.new()
	raid.name = "Raid"
	raid.map_seed = map_seed
	_swap(raid)


@rpc("authority", "call_local", "reliable")
func back_to_hideout() -> void:
	show_menu()


func _on_session_ended(reason: String) -> void:
	if current is Raid:
		(current as Raid).abandon()
	show_menu(reason)


func _swap(node: Node) -> void:
	if current:
		# Remove first so the new node gets the same name (RPCs find nodes by path).
		remove_child(current)
		current.queue_free()
	current = node
	add_child(node)
