extends Node
## Autoload "Game": everything that survives between raids, saved to disk.

const SAVE_PATH := "user://exfil_save.json"
const AMMO_PRICE := 40
const AMMO_PACK := 24
const BANDAGE_PRICE := 25

var money := 100
var kit_ammo := 36
var kit_bandages := 1
var stash: Array = []
var raids := 0
var extracts := 0
var last_result := ""


## True during the headless smoke test: play normally but never touch the save file.
var no_save := "--smoke" in OS.get_cmdline_user_args()


func _ready() -> void:
	if no_save:
		return
	load_game()


func record_raid(result: String, kept: Array) -> void:
	stash.append_array(kept)
	var value := 0
	for id in kept:
		value += int(Items.get_item(id)["value"])
	match result:
		"EXTRACTED":
			extracts += 1
			last_result = "Extracted with %d items worth $%d." % [kept.size(), value]
		"KIA":
			last_result = "Killed in action. Backpack and kit lost."
		"MIA":
			last_result = "Raid timer ran out. Missing in action, everything lost."
	save_game()


func stash_value() -> int:
	var total := 0
	for id in stash:
		total += int(Items.get_item(id)["value"])
	return total


func sell_all() -> int:
	var earned := stash_value()
	money += earned
	stash.clear()
	save_game()
	return earned


func buy_ammo() -> bool:
	if money < AMMO_PRICE:
		return false
	money -= AMMO_PRICE
	kit_ammo += AMMO_PACK
	save_game()
	return true


func buy_bandage() -> bool:
	if money < BANDAGE_PRICE:
		return false
	money -= BANDAGE_PRICE
	kit_bandages += 1
	save_game()
	return true


func save_game() -> void:
	if no_save:
		return
	var data := {
		"money": money,
		"kit_ammo": kit_ammo,
		"kit_bandages": kit_bandages,
		"stash": stash,
		"raids": raids,
		"extracts": extracts,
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
	money = int(data.get("money", money))
	kit_ammo = int(data.get("kit_ammo", kit_ammo))
	kit_bandages = int(data.get("kit_bandages", kit_bandages))
	stash = Array(data.get("stash", []))
	raids = int(data.get("raids", 0))
	extracts = int(data.get("extracts", 0))
	last_result = str(data.get("last_result", ""))
