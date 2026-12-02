# ForeverUI

Custom flat UI for World of Warcraft: Forever, built around Retribution Paladin.
## Install
1. Download this repo (Code -> Download ZIP) and unzip it.
2. Rename the folder to `ForeverUI` and move it to
   `World of Warcraft/_forever_/Interface/AddOns/ForeverUI`.
3. Restart the game (or `/reload`) and enable ForeverUI in the AddOns list.

Built for a Ret Paladin; the bars, frames, chat and minimap work for any class.
Personal project, shared as-is.

## Keys
- **Shift+B**: blessing wheel (casts on friendly target, else you; blessings they already have are grayed out)
- **Shift+L**: show/hide quest list (hidden after each reload)
- **Shift+V**: show/hide damage meter (hidden after each reload)
- **Shift+C**: show/hide chat (Enter still opens it to type)
- **Shift+N**: show/hide the minimap corner
- **Shift+P**: Collections (pets / mounts); left free on the action bars
- **B**: open/close all bags via Blizzard's own Open All Bags (bag bar appears while open)
- **Enter**: chat (input box hidden otherwise)

## Action bars (center, 12 wide x 4 high, top to bottom)
- Top – misc/consumables: `Shift+A`–`Shift+'` (slots 49–60; Shift+L skipped – it toggles quests)
- Divine Protection row: `Shift+1`–`Shift+=` (slots 66–71, 19–24)
- Holy Light row: `Shift+Q`–`Shift+]` (slots 61–65, 72, 13–18)
- Bottom – combat: `1`–`=` (slots 1–12)
- Right side: two columns (slots 25–48), keys from WoW's Right bar bindings; hidden until hovered
  (or while holding a spell). A **FUI Reload** (`/reload`) macro is placed there once.
- Center bars + XP bar: out of combat, shown only while hovered; always shown in combat.
- Open bags draw in front of the action bars.
- Unsealed Wrath: icon right of your seal shows stored Echo stacks (estimated in combat,
  marked ~), gold glow at 3 = swap seals.
- Target frame shows your debuffs on the target (Judgements etc.) with timers.
- Player bars/icons fade to 20% out of combat (full with an attackable target).
- Under the bars: aura, active seal + timer, your blessing on you + timer, Forbearance.
- Party frames show the icon + time left of *your* blessing on each member.
- Keybind labels hidden; empty slots at 15% (full while placing a spell).

## Mouse
- **Shift+click** a bar slot to pick up its spell; **click** another slot to place/swap.
- Click the aura slot (under health/mana) to choose an aura.
- Hover health/mana bars for numbers; hover bottom-right for bags/gold/ms/fps;
  hover the XP bar for XP %; hover top of damage meter for its title bar.

## Commands
- `/fui` – info
- `/fui debug` – log action-bar drag/drop steps to chat
- `/fui focus` – list frames under the mouse (find invisible click-blockers)
- `/fui rows` – list what's on each center bar (bottom to top)
- `/fui mapicons` – list frames sitting on the minimap
- `/fui meter` – list the damage meter's header textures (debug)
- `/fui place <spellbookIndex> <slot>` – put a spellbook spell into a bar slot
- `/fui cd` – log of action cooldown updates (debug)
- `/fui seal` / `/fui sealtest` – seal tracking log / spellbook check (debug)
- `/fui track` – minimap tracking button geometry (debug)
- `/fui taint` – list Blizzard globals/fields this addon has tainted (should only show `GetMinimapShape`)
- **FUI Rebuff** macro – casts missing aura / Find Minerals / Find Treasure

## Files
- `Core.lua` – colors, layout (`ns.layout`), helpers, API shims, slash commands
- `Units.lua` – player/target frames, aura picker, Judgement range
- `Combat.lua` – cast bar, swing timer, cooldowns, buff wheel, rebuff
- `Party.lua` – party frames with blessing timers
- `Bars.lua` – action bars, hidden Blizzard bars, bags, info line, XP bar
- `Minimap.lua` – minimap, chat, buffs-on-hover, quest tracker, damage meter

## Notes
- WoW Forever hides some combat numbers from addons ("secret values"); code uses
  `ns.clean()` before logic and passes raw values only to display widgets.
- In combat Forever returns no aura data for the player (or party): seal and
  blessing icons keep the last state seen and count down from their timers.
- Never call Hide/Show/SetPoint on Blizzard's managed frames (quest tracker, minimap
  cluster) or FCF_* chat functions: it taints their layout and blocks Blizzard's own
  action-bar layout in combat. Hiding is alpha + click-through; move the quest list
  with Edit Mode.
- Whispers are kept inline in General (no pop-out tabs, since tabs are hidden).
- Blizzard's protected bars can't be moved; we build our own secure buttons on the
  same action slots and make Blizzard's invisible + click-through.
