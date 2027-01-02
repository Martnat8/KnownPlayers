KnownPlayers 0.6.4b0 (WoW Forever, Interface 16001)

INSTALL
Extract the KnownPlayers folder into World of Warcraft/Interface/AddOns.
Restart WoW or run /reload. Type /kp options to open settings.
Keep a backup of your SavedVariables before installing a new development build.

SETTINGS
- Settings: enable player and NPC nameplate filtering separately under
  Nameplates. Map & Minimap controls the minimap button and world-map bubbles.
  Drag the minimap button with the left mouse button to move it around the rim.
  Map memory controls how long recent sightings remain on the world map.
  Expand Lists on the world map to choose which categories can appear in the
  bubbles. Whisper, Trade, and Target start off. Saved Data contains
  Backup & Restore and Reset Settings. Resetting keeps your saved lists.
  Hover over a zone bubble to preview its roster. Left- or right-click the
  bubble to pin the roster in place, then click it again to close the roster.
  Current party and raid members are excluded. Right-click a player in a
  pinned roster to whisper or invite them, or open their saved Player History
  when available.
  Under Nameplates > Click behavior, choose how friendly players, friendly
  NPCs, and enemy nameplates handle clicks in and out of combat.
  Choose WoW default to use the game's click area for a group.
  Filtered nameplates are hidden. A plate can stay visible if WoW does not
  let KnownPlayers hide it safely.
  The setup notice lists WoW settings that are off, including
  friendly player and NPC nameplates and Always Show Nameplates for
  visibility outside combat. Enable WoW settings turns on the listed
  options together. WoW's Enemy Nameplates option controls hostile units
  separately.
  Under Chat Badges, enable or hide badges. Open a remembered message by
  clicking or hovering over a badge, or by targeting the player. While badge
  is visible shows each player's newest remembered message during its
  channel's Remember for timer. On target resumes the remaining Bubble duration
  when the same nameplate comes back into view. Click an item link to inspect
  it. Use Badge size to resize the nameplate icons. Expand Tracked
  chat channels to opt into Yells, Trade Chat, or General Chat, set how long
  each channel is remembered, and drag to
  change their priority. Tracking can stay on while badges are hidden.
- Player Lists > Memory scope: Account-wide (default) shares all automatic
  interaction memory. Character-specific shows only interactions attributed to
  your current character, regardless of which mode was selected at the time.
  Old unassigned automatic encounters remain in Account-wide memory. Notes,
  tags, favorites, Manually Remembered, Avoid and Rivals remain shared.
  Guild tracking follows the currently active guild; NPC memory is unchanged.
  Notes and favorites without a current-character reason remain visible in All
  Players, but do not themselves activate automatic nameplate recognition.
  Explicit trash/clear actions remove the selected reason across characters
  (or the entire identity in All Players); inactive reasons expire separately
  per character.
- Player Lists: choose what to track, how long to remember each reason, and
  which reason takes priority. Drag to reorder the categories. Use List
  beside a category to open its list, then click
  History on a player row. Right-click a player row to whisper or invite that
  character. Green means online and red means offline. Blue indicates a sighting
  within 30 minutes when online status is unknown. Gray also means status is
  unknown. Hover over a blue or gray dot for the last-seen time when available.
  In Known Battle.net Alts, Linked History opens the history of the
  saved character shown under Recognized through.
  Right-click a player's portrait or name in chat for KnownPlayers actions,
  including Remember Player and, for saved players, View Player History.
  You can also use /kp remember while targeting another player.
  Same-realm space/hyphen duplicates are merged on load
  when GUIDs do not conflict; category histories and timestamps are retained.
  Enable Enemy Players to remember hostile players you target. Use Add to
  Rivals in a hostile player's portrait menu to keep their record until you
  remove it. Rivals and Enemy Players have their own name colors.
  Use /kp players to search All Players by name, realm, reason, personal
  note, or tag. A player matches when they have any selected reason.
  Click the star in a list or in Player History to keep a player through
  inactivity and keep them on their lists when using Clear List. Click the
  star again to let inactivity limits apply.
  The trash can removes the selected reason in a category list or forgets
  the entire character in All Players. Click History or choose View Player
  History in the portrait menu to see the last activity for each saved
  reason and the newest 100 encounters per player. The log records times and
  available local zones and the character who recorded them. Group sessions
  log once per member while together, including raids, and update their own
  local travel zones and most recent instance when available. A new grouping
  after leaving logs a new session. Locations describe your character, not
  necessarily the other player's physical position. Each other encounter type
  logs once per player per character every 24 hours, with trade exempt.
  Targeting is omitted from the log. Reloads use the active session when the
  client identifies the reload. The newest 100 entries are shared across your
  characters.
  Use Show note to edit the personal note, then click Save
  to save notes and comma-separated tags. Player lists open sorted by Known
  for, newest first. Most recent first sorts by the latest recorded activity.
- NPC Lists: under Nameplate Categories, check the QuestieDB connection,
  choose categories, and drag to set priority. Below that, use View List
  under Remembered NPCs to search by name, title, location, or ID. Remember
  an NPC from the portrait's right-click menu or with /kp npctoggle while
  targeting it. KnownPlayers saves the NPC's title, zone, and subzone when
  available. Set inactivity retention with Remember for. Favorite an NPC
  in the list or portrait menu to keep it from expiring.
- Appearance: compare player and NPC name and health-bar settings in
  Names & Health. Adjust nameplate distances and minimum opacity under
  Distance & Opacity. Expand Minions & Totems for summon controls or Hostile
  Creatures to set their name visibility, name color, and health-bar mode.
  Player and NPC color swatches are below Distance & Opacity.

Use Undo in the lists or /kp undo within 30 seconds of the last individual
removal. Use Backup & Restore on the Settings tab for bulk clears.

BACKUP & RESTORE
Create a dated manual restore point or use the latest automatic point saved
before a reset, bulk clear, import or restore. Select settings, player history,
or saved NPCs independently when restoring.
After restoring only some sections of the latest automatic point, use Original
restore point on the Restore Points tab to recover its other sections.
Use Convert Player Names on the Restore Points tab to update older player
records to WoW: Forever's first-name and surname format. It saves player
history to the automatic restore point before converting and reports records
whose complete names could not be determined.
Export selects settings, player history, and saved NPCs by default. Uncheck
any section you want to leave out, click Prepare to Copy, then press Ctrl+C
and save the text outside WoW. Keep exports with private player history to
yourself. Battle.net links stay in local restore points. Blizzard's
client-wide settings stay in WoW.
Under Import, click Paste Backup and press Ctrl+V to see the preview. Merge
adds missing player and NPC records and keeps existing personal notes. Replace
prompts before overwriting the selected sections. Use Show Backup Text on
either tab if you need to see the full text.

RETENTION
On a fresh install or Reset Settings, Avoid, Manually Remembered, Raid, Party,
and Trade are set to Forever. Whisper defaults to 30 seconds and Target to
six hours. Enemy Players is off by default and has a one-day timer when enabled.
Rivals have no timer. General Chat, Trade Chat, and Yells are off by default. When enabled,
they default to one minute and take color priority in the order Yells, Trade Chat,
General Chat, then Avoid. Guild membership and linked alts follow their underlying
guild or Battle.net relationship.
Each character sees their current guild's roster. Switching characters preserves
the other guilds' saved records. A guild departure preserves personal notes and
tags for the next time you recognize that player through another interaction.
Manually remembered NPCs separately default to 30-day expiration enabled.
Existing saved retention settings are preserved when upgrading. Expiration
checks run on load and every five seconds. A player reason expires based on
its last interaction. Known for goes back to its first recorded interaction.

PLAYER DATA
One player record can contain multiple reasons: Trade, Party, Raid, Guild,
Whisper, Target, General Chat, Trade Chat, Yells, Manually Remembered, and Avoid.
Notes, tags, and favorites from Inspect-only records carry over to Manually
Remembered. Removing a reason preserves the remaining reasons. NPC records are
kept separately by creature
ID. Battle.net associations are based on friends' observed characters and
require a directly known character with a reason other than Avoid to anchor
recognition. Toggle Avoid with the skull button next to Favorite or use
Add to Avoid on a player portrait. Open the Avoid list from Player Lists.

NPC CATEGORIES & COLORS
Automatic NPC service recognition uses the separately installed QuestieDB
addon (API contract 4). KnownPlayers contains no built-in NPC identity or
classification database. Manually remembered NPCs remain available without
QuestieDB, since they are user-saved records rather than a bundled fallback.
Enable NPC nameplate filtering and the desired service categories, then use
Appearance to choose their name colors. NPCs with multiple enabled roles use your saved priority order: the
highest enabled category wins. The default order is Manually Remembered,
Flight Masters, Trainers, Bankers, Vendors, Repair NPCs, Innkeepers,
Auctioneers, and Quest NPCs.
Use the drag handles in NPC Lists to change the order.
Use /kp npcsource to view the live connection status. If QuestieDB is missing
or incompatible, automatic service classifications will not be available.
The addon does not copy QuestieDB data into SavedVariables. The settings
page displays green for a connected QuestieDB bridge and red otherwise.

NPC MANAGEMENT & OVERRIDES
Right-click an NPC target to choose Always Show, Always Hide, or Automatic.
Overrides take precedence over category settings for NPCs that have a
nameplate. The Remembered NPCs list shows manually remembered NPCs. Clear
List keeps favorites, saves a restore point, and preserves visibility
overrides. Use the portrait menu to change those overrides.
Blizzard still determines which NPCs have nameplates in range; Always Show
cannot generate a nameplate for a unit Blizzard has not provided.

NAMEPLATE APPEARANCE
Turning off player nameplate filtering restores Blizzard's appearance for
players and player-owned minions.
WoW can show its own overhead name for a newly selected player until the
nameplate becomes available. Turning the camera may bring the plate back.
KnownPlayers does not set Blizzard's nameplate width, height or global scale.
Normal full-name displays use Blizzard's own name font; custom first-name,
guild/title, and names-only labels mirror the live native font and frame scale.
To filter names individually, active filtering temporarily manages the native
overhead-name CVars and restores the previous values when disabled. Automatic
NPC role filtering requires QuestieDB and enabled categories. Remembered NPCs
and overrides can use the nameplates WoW supplies without QuestieDB.
Distance and opacity can affect which nameplates are visible. In combat
refers to your own combat. Health bars fade as you leave combat where the
addon can update the nameplate. WoW may limit changes to protected frames.
With Known Only enabled, a player's pets, guardians, and totems follow that
player's visibility when WoW supplies the owner's identity and a nameplate.
Expand Minions & Totems inside Names & Health for separate visibility toggles for
friendly totems and other minions, plus independent name and health-bar controls.
Each health bar can use Always, In combat, Never, or Default.
Default follows the player health-bar setting for enabled friendly minions
and totems while Known Only is active. Other nameplates use WoW's bar by default.

PRIVACY
Saved character data and linked BattleTags remain local in WoW SavedVariables.
Do not commit or publish your personal SavedVariables files.

KNOWN LIMITATIONS
Native overhead names are game-engine labels: individual names outside
nameplate range cannot be selectively modified. NPC GUIDs may be restricted
in dungeons; unidentifiable units are left alone rather than causing errors.

COMMANDS
/kp options; /kp status; /kp list; /kp players; /kp scan; /kp guildscan;
/kp remember; /kp npctoggle; /kp undo; /kp dbtest; /kp help

0.3.3: Reset Settings to Defaults refreshes controls without /reload.
0.3.4: Removed unreliable Add Player text field. Use right-click Remember Player
or /kp remember while targeting a player. No other behavior changed.

0.3.6: Player Health Bar modes: Always, In Combat (your character's combat),
and Never. Previous Show Health Bar preference is preserved on upgrade.
Only players are affected; NPC display settings remain independent.
The combat-only mode is experimental. WoW Forever may block updates to
protected nameplates during combat; those frames are left unchanged until
combat ends rather than triggering an unsafe protected-frame operation.

0.4.0: Initial limited Classic service NPC list and category toggles.
0.4.1: Optional QuestieDB API integration with a local fallback.
0.4.2: Removed the 83-NPC local database and its documentation. QuestieDB is
now the only source of automatic NPC classifications. The NPC settings page
shows bridge status and explains the dependency. Each service category and
manually remembered NPCs have independently customizable nameplate colors.
Color choices persist across reloads. Existing manual NPC records are kept.

0.4.3: Added editable NPC category priority, matching the player Color / up /
down row layout, while retaining NPC enable checkboxes. The top enabled
category determines color for multi-role NPCs. Priority survives reloads and
reset-to-defaults restores the pre-0.4.3 order. The QuestieDB bridge and
saved/manual NPCs are unchanged.

0.4.4: Added saved-NPC visibility overrides and a searchable management list,
color-coded QuestieDB bridge status, and nameplate font/scale reconciliation.
Normal names remain Blizzard-rendered unless custom text is specifically
required by a KnownPlayers appearance option.
