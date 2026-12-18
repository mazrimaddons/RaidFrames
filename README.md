# Raid Frames

Keep your raid organised and important information easy to see.

- Original ArcheAge and Ellesmere-inspired designs with custom colours and dimensions.
- Click and optional hover targeting.
- Automatic class sorting, manual Ctrl-drag placement and a movable Priority group with its own size controls.
- Selected buff/debuff icons, timers, frame effects and optional screen alerts.
- Low-health and low-mana indicators and optional distance readings.
- Native raid-management access, saved profiles and profile sharing.
- A one-time welcome card for new installations.

## Version 0.3.1

Shift-drag the main raid frames to move them. Your position now saves when you release the mouse and carries over when you switch characters. Other edits still wait for **Save settings**.

### Raid frames

- A glowing red border shows when the game reports combat. If you use the low-health outline, it becomes an exclamation badge during combat so you can see both warnings.
- Turn off **Indicators > Show raid marks** to hide numbers and symbols on the main and Priority grids. Overhead marks have their own setting.
- A gold bag identifies the loot distributor. Fallen teammates keep their selection outline. Watched effects show stack counts when space permits.

### Overhead bars

- Under **Layout**, choose Compact (86 x 32), Balanced (108 x 40) or Healer (128 x 50). Each shows the name above distance and HP, with a thin mana strip.
- New setups use Balanced and Ally blue. Your saved layout and colours carry over. **Visibility > Highlight Bloodlust** follows the Bloodlust toggle, so a bar can turn purple before the player lands a hit.
- Raid marks stay above overlapping bars without shifting other names. Bars and marks follow the camera more closely as you zoom.
- Left-click anywhere on an exposed bar to select a teammate, even with hover off or your bag open. Dragging an item pauses targeting.
- To turn the camera from a bar, hold **Ctrl + Alt** before right-dragging. Choose a single modifier under **Targeting > Hold for camera** if you prefer.

## Version 0.3.0

Raid Frames now includes optional **Overhead bars** for party and raid members. Your saved raid layout and hover preference carry over. Nameplates start off.

### Try the new nameplates

Look for the gold **NEW** notice the first time hover setup opens. In Raid Frames settings, choose **Overhead bars** below **Advanced**, then click **Bars off** to turn them on.

- Closer players appear in front when bars overlap. Left-click to select a player even with hover targeting off.
- Adjust colours, size, health, mana and distance. The default range is 120 m.
- Use **Preview on screen** to see the bars at full size.

### Optional hover shortcut

1. In the game's **Shortcuts** settings, bind an unused key to an empty hotbar slot. Leave that slot empty.
2. Open **Hover key** in Raid Frames, click **Choose key** and select the slot.
3. Choose **Use key** for raid frames, overhead bars or both. **Always on** and **Always off** keep that row fixed.
4. Close settings and your bag before pressing the shortcut.

You can skip setup and come back later. Hover targeting selects a player. You still cast your own spells.

If you tested the separate Overhead Bars addon, disable it to avoid duplicate bars. Set up your colours and layout again inside Raid Frames.

## Version 0.2.95

Click the eye beside a party in the game's Raid Info window to hide or show
the same numbered group in Raid Frames. The number follows your custom layout,
so Party 2's eye controls your Party 2 even when it contains different members.

## Version 0.2.94

Priority frames can now use a different size from the main raid frames. Open
**General Settings**, use the next-page button to find **Priority frames**, then
choose **Match main frames**, **Compact** (62 x 34), **Medium** (104 x 44), or
**Large** (160 x 60). You can also type a custom width from 40-480 px and height
from 20-100 px.

Existing layouts start with **Match main frames**. Click **Save settings** to
keep your choice. Saved and shared profiles include the Priority size. Priority
bars' hover and click areas follow their size, and raid management opens from
the correct position when the Priority group has been moved.

## Version 0.2.92

New installations show the welcome card once.

## Version 0.2.91

Raid member names can fall back to the raid slot when the ID-based lookup comes up empty. Distances of 1,000 m or more display in kilometres.

Open an effect to choose a specific spell ID. Recent observations highlight the active version on your selected target, or on you when you have no target. The experimental HoT helper is paused while caster ownership is investigated. Selected buffs and debuffs use ordinary tracking.

Optional Return previous raid target retains the member selected before a
hover sweep and requests them again when the pointer leaves the raid frames.
If their identity and readable health cannot be confirmed, it keeps the last
hovered target. The option is off by default and only supports raid members.

Settings, profiles and the welcome record are saved in the manager-preserved
`.data` folder. Keep that folder when updating manually.

## Install

Install **Raid Frames** through Classic Addon Manager, or download the FULL ZIP
from [Releases](https://github.com/mazrimaddons/RaidFrames/releases/latest).
Use installation folder `Mazrim_Raid_Frames` and repository branch `main`.

For manual installation, copy the `Mazrim_Raid_Frames` folder into
`Documents/AAClassic/Addon/` and add `Mazrim_Raid_Frames` to `Addon/addons.txt`.
Use the UPDATE ZIP to replace matching files in an existing installation.
Open the in-game Addon Settings and refresh your addons.

## Known limitations

Hover targeting changes the actual selected target and does not cast spells.
Rapid selections can briefly bounce before settling. Distant members' HP/mana
may be unknown when the game does not expose them. Effect tracking is partial;
last-seen timers are estimates, and buff caster ownership is unknown.
Manual profile-code paste is verified; live whisper delivery needs confirmation.
See **Known issues** in the addon for details.

## Credits

Created by Mazrim with ChatGPT. See the bundled license files for shared code.
