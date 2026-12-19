class_name Items
extends RefCounted
## Item database. "value" is the sell price in the hideout.
## Items with "ammo" or "heal" are used up straight away instead of going in the backpack.

const DB := {
	"scrap": {"name": "Scrap Metal", "value": 20, "color": "#8a8f99"},
	"wires": {"name": "Copper Wire", "value": 35, "color": "#c8743a"},
	"circuit": {"name": "Circuit Board", "value": 60, "color": "#1f9a3a"},
	"battery": {"name": "Power Cell", "value": 90, "color": "#3ac8c8"},
	"gold_watch": {"name": "Gold Watch", "value": 150, "color": "#ffcc1a"},
	"intel": {"name": "Intel Drive", "value": 300, "color": "#3366ff"},
	"ammo_box": {"name": "Ammo (+24)", "value": 0, "color": "#c8b030", "ammo": 24},
	"bandage": {"name": "Bandage", "value": 0, "color": "#f0f0f0", "heal": 35},
}

## Spawn weights: higher means more common.
const WEIGHTS := {
	"scrap": 30,
	"wires": 20,
	"ammo_box": 18,
	"bandage": 12,
	"circuit": 10,
	"battery": 6,
	"gold_watch": 3,
	"intel": 1,
}


static func get_item(id: String) -> Dictionary:
	return DB.get(id, DB["scrap"])


static func roll(rng: RandomNumberGenerator) -> String:
	var total := 0
	for k in WEIGHTS:
		total += WEIGHTS[k]
	var r := rng.randi_range(1, total)
	for k in WEIGHTS:
		r -= WEIGHTS[k]
		if r <= 0:
			return k
	return "scrap"
