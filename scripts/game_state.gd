extends Node
## Autoload "Game": everything that survives between raids, saved to disk.
## Each player keeps their own save; multiplayer never shares stashes.

const SAVE_PATH := "user://exfil_save.json"
const MAX_MEDS_PER_TYPE := 10

const STARTING_STASH := {
	"pistol": 1, "smg": 1, "ammo_9mm": 240,
	"bandage": 6, "tourniquet": 2, "splint": 1, "morphine": 2, "epinephrine": 1,
}
const STARTING_LOADOUT := {
	"primary": "smg", "secondary": "pistol",
	"ammo": {"ammo_9mm": 150},
	"meds": {"bandage": 4, "tourniquet": 1, "splint": 1, "morphine": 1, "epinephrine": 1},
}

var player_name := "Raider"
var money := 500
var stash := STARTING_STASH.duplicate()   # item id -> count (rounds, for ammo)
var loadout := STARTING_LOADOUT.duplicate(true)
var raids := 0
var extracts := 0
var kills := 0
var last_result := ""

## True during headless tests: play normally but never touch the save file.
var no_save := false


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--smoke"):
			no_save = true
	if no_save:
		return
	load_game()


# ---------- stash ----------

func count(id: String) -> int:
	return int(stash.get(id, 0))


func add(id: String, n: int) -> void:
	if not Items.DB.has(id):
		return
	var v := count(id) + n
	if v <= 0:
		stash.erase(id)
	else:
		stash[id] = v


func stash_loot_value() -> int:
	var total := 0
	for id in stash:
		if Items.type_of(id) == "loot":
			total += Items.sell_value(id) * count(id)
	return total


func sell(id: String, n: int) -> int:
	n = mini(n, count(id))
	if n <= 0:
		return 0
	var earned := Items.sell_value(id) * n
	add(id, -n)
	money += earned
	_clamp_loadout()
	save_game()
	return earned


func sell_all_loot() -> int:
	var earned := 0
	for id in stash.keys():
		if Items.type_of(id) == "loot":
			earned += Items.sell_value(id) * count(id)
			stash.erase(id)
	money += earned
	save_game()
	return earned


## Buys one item, or one box of ammo. Returns false if you can't afford it.
func buy(id: String) -> bool:
	var it := Items.get_item(id)
	if not it.has("price"):
		return false
	var qty := int(it.get("pickup", 1))
	var cost := int(it["price"]) * qty
	if money < cost:
		return false
	money -= cost
	add(id, qty)
	save_game()
	return true


func buy_price(id: String) -> int:
	var it := Items.get_item(id)
	return int(it.get("price", 0)) * int(it.get("pickup", 1))


# ---------- loadout ----------

## Keeps the loadout within what the stash actually holds.
func _clamp_loadout() -> void:
	for slot in ["primary", "secondary"]:
		var w := str(loadout.get(slot, ""))
		if w != "" and count(w) <= 0:
			loadout[slot] = ""
	for key in ["ammo", "meds"]:
		var d: Dictionary = loadout.get(key, {})
		for id in d.keys():
			d[id] = mini(int(d[id]), count(id))
			if int(d[id]) <= 0:
				d.erase(id)
		loadout[key] = d


func set_loadout_weapon(slot: String, id: String) -> void:
	loadout[slot] = id
	_clamp_loadout()
	save_game()


func set_loadout_amount(key: String, id: String, n: int) -> void:
	var d: Dictionary = loadout.get(key, {})
	d[id] = n
	loadout[key] = d
	_clamp_loadout()
	save_game()


## Takes the loadout out of the stash for a raid. Returns the kit.
func deploy() -> Dictionary:
	_clamp_loadout()
	var kit := {"weapons": {"primary": "", "secondary": ""}, "ammo": {}, "meds": {}}
	for slot in ["primary", "secondary"]:
		var w := str(loadout.get(slot, ""))
		if w != "" and count(w) > 0:
			add(w, -1)
			kit["weapons"][slot] = w
	for key in ["ammo", "meds"]:
		var d: Dictionary = loadout.get(key, {})
		for id in d:
			var n := mini(int(d[id]), count(id))
			if n > 0:
				add(id, -n)
				kit[key][id] = n
	raids += 1
	save_game()   # saved now, so quitting mid-raid can't duplicate gear
	return kit


## Puts everything carried out of a raid into the stash. Returns lines for the results screen.
func bring_home(carried: Dictionary) -> Array[String]:
	var counts := {}
	for w in carried.get("weapons", []):
		counts[w] = int(counts.get(w, 0)) + 1
	for key in ["ammo", "meds"]:
		var d: Dictionary = carried.get(key, {})
		for id in d:
			counts[id] = int(counts.get(id, 0)) + int(d[id])
	for id in carried.get("backpack", []):
		counts[id] = int(counts.get(id, 0)) + 1
	var lines: Array[String] = []
	var value := 0
	for id in counts:
		var n := int(counts[id])
		if n <= 0:
			continue
		add(id, n)
		value += Items.sell_value(id) * n
		lines.append(("%d %s" if Items.type_of(id) == "ammo" else "%dx %s") % [n, Items.item_name(id)])
	lines.sort()
	last_result = "Extracted with gear worth $%d." % value
	extracts += 1
	save_game()
	return lines


func record_loss(result: String) -> void:
	match result:
		"KIA":
			last_result = "Killed in action. Everything you carried was lost."
		"MIA":
			last_result = "Raid timer ran out. Missing in action, everything lost."
		"DISCONNECTED":
			last_result = "Lost connection to the host. Everything you carried was lost."
	save_game()


# ---------- save / load ----------

func save_game() -> void:
	if no_save:
		return
	var data := {
		"version": 2,
		"player_name": player_name,
		"money": money,
		"stash": stash,
		"loadout": loadout,
		"raids": raids,
		"extracts": extracts,
		"kills": kills,
		"last_result": last_result,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))


func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(data) != TYPE_DICTIONARY:
		return
	player_name = str(data.get("player_name", player_name))
	money = int(data.get("money", money))
	raids = int(data.get("raids", 0))
	extracts = int(data.get("extracts", 0))
	kills = int(data.get("kills", 0))
	last_result = str(data.get("last_result", ""))
	if int(data.get("version", 1)) >= 2:
		stash = {}
		var s = data.get("stash", {})
		if typeof(s) == TYPE_DICTIONARY:
			for id in s:
				add(str(id), int(s[id]))
		var lo = data.get("loadout", {})
		if typeof(lo) == TYPE_DICTIONARY:
			loadout = {
				"primary": str(lo.get("primary", "")), "secondary": str(lo.get("secondary", "")),
				"ammo": _int_dict(lo.get("ammo", {})), "meds": _int_dict(lo.get("meds", {})),
			}
	else:
		# v0.1.0 save: a list of loot, plus pistol ammo and bandages.
		stash = STARTING_STASH.duplicate()
		var old = data.get("stash", [])
		if typeof(old) == TYPE_ARRAY:
			for id in old:
				add(str(id), 1)
		add("ammo_9mm", int(data.get("kit_ammo", 0)))
		add("bandage", int(data.get("kit_bandages", 0)))
		loadout = STARTING_LOADOUT.duplicate(true)
	_clamp_loadout()


func _int_dict(v) -> Dictionary:
	var out := {}
	if typeof(v) == TYPE_DICTIONARY:
		for k in v:
			out[str(k)] = int(v[k])
	return out
