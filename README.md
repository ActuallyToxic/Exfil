# Exfil

An original extraction shooter prototype, built with Godot 4 (GDScript). Everything
is made from code and simple shapes, so there are no outside assets yet.

## The loop

1. **Hideout:** check your stash, sell loot, and buy ammo and bandages for your kit.
2. **Deploy:** you spawn in a corner of a random map with your kit.
3. **Loot:** search buildings and crates. The backpack holds 12 items.
4. **Survive:** raiders patrol, spot you by line of sight, chase and shoot.
5. **Extract:** stand in a green extract zone for 5 seconds. Two of the other three corners have one.
6. **Lose it all** if you die or the 10-minute timer runs out: backpack *and* kit.

Progress is saved to `%APPDATA%\Godot\app_userdata\Exfil\exfil_save.json`.

## Controls

| Key | Action |
| --- | --- |
| WASD / Shift / Space | Move / sprint / jump |
| Mouse / Left click | Aim / shoot |
| R | Reload |
| E | Pick up the item you're looking at |
| H | Use a bandage |
| Esc | Free the mouse (click to grab it again) |

## Project layout

```
project.godot        engine settings, autoload, main scene
scenes/main.tscn     entry scene (switches menu <-> raid)
scripts/
  game_state.gd      autoload "Game": money, kit, stash, save/load
  items.gd           item database and loot rarity
  menu.gd            hideout screen and trader
  raid.gd            map generation, spawns, timer, extraction, outcomes
  player.gd          first-person controller, gun, looting, healing
  bot.gd             raider AI
  loot.gd            pickups in the world
  extract_zone.gd    extraction area with beacon
  hud.gd             in-raid HUD
export_presets.cfg   Windows .exe export preset
build.ps1            one-command Windows build
```

## Build the .exe

1. Install **Godot 4.4 or newer** (standard version, not .NET) from godotengine.org.
2. In Godot: **Editor > Manage Export Templates > Download and Install**.
3. Run:

```powershell
.\build.ps1 -Godot "C:\path\to\Godot_v4.x-stable_win64.exe"
```

The result is `build\windows\Exfil.exe`, one file with the game data embedded.

To work on it, open the folder in Godot (Import > select `project.godot`) and press F5.

## Roadmap

- [ ] Grid inventory (item sizes, rotate, drag)
- [ ] Weapons beyond the starter pistol, attachments
- [ ] Body-part health, bleeding, fractures
- [ ] Better raider AI (navmesh, cover, squads)
- [ ] Hand-built maps, sound, models
- [ ] Traders with levels, quests
