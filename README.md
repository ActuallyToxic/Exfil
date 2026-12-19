# Exfil

An original co-op extraction shooter prototype, built with Godot 4 (GDScript). Everything
is made from code and simple shapes, so there are no outside assets yet.

**[Download Exfil.exe for Windows (latest release)](https://github.com/ActuallyToxic/Exfil/releases/latest)**:
one file, no install. Windows may show a SmartScreen warning because the exe isn't
code-signed: choose *More info → Run anyway*.

## The loop

1. **Hideout:** sell loot, buy guns, ammo and medical supplies, and pick your **loadout**.
2. **Deploy:** solo, or with up to 5 friends. The squad lands together in a corner of a random map.
3. **Loot:** search buildings and crates. The backpack holds 12 items; spare guns go in it too.
4. **Survive:** raiders patrol, spot you by line of sight, chase and shoot.
5. **Extract:** stand in a green extract zone for 5 seconds. Two of the other three corners have one.
6. **Lose it all** if you die or the 10-minute timer runs out. Everything you carried drops where you fell.

Each player keeps their own stash. Progress is saved to `%APPDATA%\Godot\app_userdata\Exfil\exfil_save.json`
(saves from v0.1.0 are converted automatically).

## Guns

| Gun | Slot | Ammo | Notes |
| --- | --- | --- | --- |
| P9 Pistol | secondary | 9mm | 15 rounds, quick |
| R6 Revolver | secondary | .357 | 6 rounds, hits hard |
| V9 SMG | primary | 9mm | automatic, 30 rounds |
| M12 Shotgun | primary | 12 gauge | 8 pellets, short range |
| K4 Rifle | primary | 5.56 | automatic, accurate |
| Longshot DMR | primary | 7.62 | 70 damage, very accurate |

Moving, jumping, pain and broken arms all widen your spread.

## Medical

Every hit lands on a body part: head, torso, either arm or either leg.

- **Wounds bleed** until bandaged (large wounds need two bandages), or until a **tourniquet** is on that limb.
- **Blood loss** fades your vision, then knocks you out at 3.6 L, then kills you at 3.0 L.
- **Limb hits can break bones:** a broken leg slows you and stops sprinting and jumping, a broken arm ruins your aim. A **splint** lets you walk normally again.
- **Pain** shakes your aim. **Morphine** blocks it for 3 minutes, but more than two doses knocks you out.
- **Unconscious** players lie on the ground. A squadmate can bandage them and wake them with **epinephrine**, if they still have enough blood (use a **blood bag** first).
- A **surgical kit** repairs a damaged body part and heals a splinted fracture.
- Head hits are dangerous: one big hit can kill.

Open the treatment menu with **Tab**. Look at a squadmate first to treat them instead of yourself.

## Multiplayer

1. Everyone types their name on the **Squad** tab.
2. The host presses **Host a game**. Friends type the host's IP address and press **Join**.
3. The host presses **Deploy**.

The host needs UDP port **7777** reachable. On the same Wi-Fi, use the host's local IP
(for example `192.168.1.20`). Over the internet, either forward port 7777 on the host's
router or use a free VPN like Tailscale or Radmin VPN and join with its address.

## Controls

| Key | Action |
| --- | --- |
| WASD / Shift / Space | Move / sprint / jump |
| Mouse / Left click | Aim / shoot (hold for automatic guns) |
| 1 / 2 / mouse wheel | Primary / secondary / switch |
| R | Reload |
| E | Pick up the item you're looking at |
| Tab | Treatment menu (yourself, or the squadmate you're looking at) |
| G | Give up while unconscious |
| Esc | Close the menu or free the mouse |

## Project layout

```
project.godot        engine settings, autoloads, main scene
scenes/main.tscn     entry scene (switches hideout <-> raid)
scripts/
  game_state.gd      autoload "Game": money, stash, loadout, save/load
  net.gd             autoload "Net": host, join, squad roster
  items.gd           guns, ammo, medical supplies, loot, spawn rarity
  medical.gd         body-part medical simulation
  menu.gd            hideout: squad, loadout, trader, stash
  raid.gd            shared-seed map, host-run spawns, pickups, hits, raid flow
  player.gd          first-person controller, guns, looting, treatment, network sync
  bot.gd             raider AI (runs on the host)
  hud.gd             in-raid HUD with body diagram
  med_menu.gd        treatment menu
  loot.gd            pickups in the world
  extract_zone.gd    extraction area with beacon
  smoke.gd           headless tests (solo, host, client)
export_presets.cfg   Windows .exe export preset
build.ps1            one-command Windows build
```

## Build the .exe

1. Install **Godot 4.8** (standard version, not .NET) from godotengine.org.
2. In Godot: **Editor > Manage Export Templates > Download and Install**.
3. Run:

```powershell
.\build.ps1 -Godot "C:\path\to\Godot_v4.8-stable_win64_console.exe"
```

The script imports the project, runs a headless solo raid as a smoke test, then exports
`build\windows\Exfil.exe`: one file with the game data embedded. If you unpack Godot into
`tools\godot\` (ignored by git), `.\build.ps1` finds it on its own.

Tests (they never touch your save file):

```powershell
Godot --headless --path . -- --smoke          # solo raid, medical, guns, loot, extract
Godot --headless --path . -- --smoke-host     # then, in a second window:
Godot --headless --path . -- --smoke-join     # a real host + client over the network
```

To work on it, open the folder in Godot (Import > select `project.godot`) and press F5.

## Roadmap

- [x] Body-part health, bleeding, fractures
- [x] More guns and a loadout menu
- [x] Co-op multiplayer
- [ ] Grid inventory (item sizes, rotate, drag)
- [ ] Attachments
- [ ] Better raider AI (navmesh, cover, squads)
- [ ] Hand-built maps, sound, models
- [ ] Traders with levels, quests
