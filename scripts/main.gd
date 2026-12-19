extends Node
## Switches between the hideout menu and a raid.

var current: Node


func _ready() -> void:
	show_menu()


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
