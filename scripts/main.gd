extends Node
## Switches between the hideout menu and a raid.

var current: Node


func _ready() -> void:
	if "--smoke" in OS.get_cmdline_user_args():
		_smoke_test()
		return
	show_menu()


## Headless check used by build.ps1: runs a raid for a few seconds, then quits.
##   Godot --headless --path . -- --smoke
func _smoke_test() -> void:
	print("SMOKE: menu")
	show_menu()
	await get_tree().create_timer(0.5).timeout
	print("SMOKE: raid")
	start_raid()
	await get_tree().create_timer(6.0).timeout
	var raid := current as Raid
	if raid == null or raid.player == null:
		push_error("SMOKE: raid did not start")
		get_tree().quit(1)
		return
	var loot := 0
	var bots := 0
	for child in raid.get_children():
		if child is Loot:
			loot += 1
		elif child is Bot:
			bots += 1
	print("SMOKE: player at %s, hp %d, loot %d, bots %d, extracts %d, time left %d" % [
		raid.player.global_position.round(), raid.player.health, loot, bots,
		raid.extracts.size(), raid.time_left])
	raid._end("MIA")
	await get_tree().create_timer(0.5).timeout
	print("SMOKE: OK")
	get_tree().quit(0)


func show_menu() -> void:
	var menu := Menu.new()
	menu.start_raid.connect(start_raid)
	_swap(menu)


func start_raid() -> void:
	var raid := Raid.new()
	raid.finished.connect(_on_raid_finished)
	_swap(raid)


func _on_raid_finished(_result: String) -> void:
	show_menu.call_deferred()


func _swap(node: Node) -> void:
	if current:
		current.queue_free()
	current = node
	add_child(node)
