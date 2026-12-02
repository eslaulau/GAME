# Smart Auto Loot - Automatic Item Collection

A REFramework script for **Onimusha: Way of the Sword** that picks up items around you automatically.

## What it does
- Collects **gathering spots and loose items**, **Hozuki plants** and **plain treasure chests** within the
  radius you choose: **1 m to 50 m** (default 8 m), with 4 / 8 / 15 / 30 m buttons.
- Pickups go through the game's own interact calls, so you get the normal item notices and progress.
- **Safety filters**: only ordinary pickups are taken (equipment, growth materials, tributes, medicine-bag
  materials, appearance items). Key items, scrolls, unknown or empty item lists, hidden, floating and
  dialogue chests are always left for you. It pauses during combat and while loading.
- Optional: only collect things that are on screen.

## Requirements
- Onimusha: Way of the Sword (Steam)
- [REFramework](https://github.com/praydog/REFramework-nightly/releases) (nightly build)

Made for the Steam release, game version 1.000.001 (build 24769601).

## Installation
- **Fluffy Mod Manager**: put the zip in `Games\Onimusha5\Mods` and tick it.
- **Vortex**: install the zip, then tick it in Fluffy Mod Manager.
- **Manual**: extract the `reframework` folder into the game folder (next to `OnimushaWotS.exe`).

Do not use it together with another auto-pickup mod.

## Settings
**Insert** > **Script Generated UI > Smart Auto Loot**: Enabled, Pickup radius (drag, or Ctrl+click to
type), presets, and switches for each kind of pickup, on-screen only and pausing in combat.
Settings are kept in `reframework\data\smart_auto_loot.json`.

## How it works
A few times a second the script reads the game's own list of nearby interactive objects and takes one
eligible item per check. It uses no hooks and does nothing when nothing is in reach. Collected items are
saved by the game as usual; back up your save if you want to be able to undo pickups.

- Works together with Oni's Blessing, Bishamon's Might, Oni's Harvest and Unlimited Bow Range.
- Game updates: only type, method and value names are used, never memory addresses.

## Uninstall
Untick it in Fluffy Mod Manager, or delete `reframework\autorun\smart_auto_loot.lua`.

## License
See `LICENSE`: re-upload and monetisation are not allowed; modification and asset use are allowed with credit.
