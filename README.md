# KnownPlayers

KnownPlayers is a World of Warcraft **Forever** addon built around the idea that you grow to know other players organically through interaction. With player nameplate filtering enabled, the sea of names fades away. You live in a mostly anonymous world, and the nameplates you see belong to players you’ve interacted with.

Maybe you trade with someone in town, exchange a few whispers, or group up for a dungeon. The next time you cross paths, you recognize their name. As you play, more and more of the people around you become familiar through your own actions. The names you see tell a little of the story of who you’ve met along the way.

**Version:** 0.6.3b0

**Tested target:** WoW Forever, interface `16001` (client-specific; standard retail compatibility is not established).

## Features

- Recognize players through trade, party, raid, guild, whispers, targeting, and optional public chat tracking.
- Open searchable category lists from the tracking settings, with player history, individual removal, and clear-list controls.
- See class and race icons and filter by class in player lists.
- Optionally open a tabbed settings window with adjustable height from a minimap button that MinimapButtonButton can collect.
- Open **Player History** from a list row or a saved player's portrait menu to see the last activity for each reason and save a personal note or comma-separated tags. Search notes and tags in **All Players**.
- Favorite players and pin NPCs to protect them from inactivity expiry. Use **Undo** within 30 seconds of an individual removal.
- Use the skull button in player lists or **Add to Avoid** in a player portrait menu. Find the Avoid list under **Player Lists**. Its default name color is red.
- Create an in-game restore point or export settings, player history, and saved NPCs through Backup & Restore.
- Set optional, category-specific inactivity expiration (guild membership is exempt).
- Hide unknown player nameplates and choose health bar visibility, name format, and guild name display. With **In combat** selected, health bars fade as you leave combat where the addon can update the nameplate.
- Customize category name colors and priority.
- Discover associated characters for Battle.net friends when the client exposes their active characters and a known character can be matched.

## Install

1. Download the release ZIP from the **Releases** page (once published).
2. Place the `KnownPlayers` folder into your WoW Forever `Interface/AddOns/` directory.
3. Enable the addon and use `/reload` if the game is running.
4. Open **Options → AddOns → KnownPlayers** and use the tabs to configure tracking, nameplates, and player lists.

The GitHub source archive contains repository files as well as the addon folder; install **only** the `KnownPlayers` folder.

## Commands

- `/kp options` — open settings
- `/kp status` — show version and stored record counts
- `/kp list` — display up to 10 saved records
- `/kp players` — open the searchable All Players window
- `/kp scan` — scan current party/raid
- `/kp guildscan` — request a guild roster scan
- `/kp help` — show all commands

## Privacy and saved data

The addon stores character names, realms, identifiers, interaction categories, and timestamps in WoW **SavedVariables** on your computer. It also saves available race, portrait, and class information for known characters and linked Battle.net alts. For linked Battle.net friends, it stores BattleTags and observed character associations locally to support alt recognition across sessions. Unlinked friend observations are session-only. The addon does **not** upload this information.

**Keep history exports and SavedVariables private.** In **Backup & Restore → Export**, choose what to include, click **Prepare to Copy**, then press Ctrl+C and save the text to a file. To preview a backup, click **Paste Backup** on the **Import** tab and press Ctrl+V. **Show Backup Text** reveals the full text when needed.

Exports include settings, player history, and saved NPCs by default. Uncheck a section to leave it out. Player exports include character identities, personal notes, and tags. Battle.net links stay in local restore points, and Blizzard's client-wide settings stay in WoW.

### Read a backup as JSON

To inspect a backup, save the export text to a UTF-8 text file, then run this from the KnownPlayers repository with Node.js:

```sh
node scripts/backup-to-json.mjs backup.txt
```

This creates `backup.json` next to the input. You can pass a different output path as a second argument. On Windows PowerShell, you can also convert the current clipboard without saving a text file first:

```powershell
Get-Clipboard -Raw | node scripts/backup-to-json.mjs - backup.json
```

The converter runs locally and refuses to overwrite an existing file. Keep the original export for restoring in WoW and keep both files private.

## Limitations

- Battle.net alt recognition only works for available friend information; it cannot reveal every character on an account or discover strangers' alts.
- Nameplate compatibility with other UI addons and behavior during combat have not been comprehensively tested.
- Clearing a list saves an automatic restore point. Automatic tracking may subsequently add players again.

## Reporting issues

Open a GitHub Issue with the addon version, client build, reproducible steps, and the error text. Remove character names, BattleTags, and other personal information from logs or screenshots before sharing.

## Contributing

Bug fixes, features, and documentation improvements are welcome. Make focused changes and open a pull request describing what changed and how you tested it.

Run `nix develop` to get Node.js 22, Lua 5.1, and the other development tools, or install them yourself. After cloning, enable the shared commit hook:

```sh
git config --local core.hooksPath .githooks
```

**Update `CHANGELOG.md` before every commit.** Add a short bullet under `[Unreleased]` explaining your change, and stage it with your other files. Leave published release notes unchanged.

Run these checks in Bash inside the development shell before opening a pull request.

```bash
node --test scripts/*.test.mjs
node scripts/check-version.mjs
find KnownPlayers -type f -name '*.lua' -exec luac -p {} +
for test in tests/*.lua; do lua "$test" || exit "$?"; done
mapfile -d '' modules < <(find KnownPlayers -type f -name '*.lua' -print0)
lua scripts/check-startup.lua "${modules[@]}"
actionlint .github/workflows/release.yml
shellcheck scripts/check-changelog.sh .githooks/pre-commit
```

The Lua suites and TOC startup check use mocked game APIs. Test changes to frames or game APIs in WoW Forever as well.

We use `MAJOR.MINOR.PATCH` versioning: fixes bump patch, backward-compatible features bump minor, and breaking changes bump major. Pre-releases append `b0`, `b1`, and so on (for example, `0.1.14b3`), starting at zero for each target version. Production releases are immutable. Keep version numbers unchanged in pull requests; [Martnat8](https://github.com/Martnat8) handles releases.

Detailed guidance for coding assistants is in [AGENTS.md](AGENTS.md).

### CurseForge publishing

Set the `CF_PROJECT_ID` GitHub Actions repository variable to the KnownPlayers CurseForge project ID. Create an author API token in [CurseForge API Tokens](https://authors.curseforge.com/#/settings/api-tokens) and add it as the `CF_API_TOKEN` GitHub Actions secret.

When `CF_PROJECT_ID` is set, the tag workflow submits production releases to CurseForge for WoW Forever (`1.60.1`) after publishing to GitHub. Both services receive the same ZIP. GitHub uses `CHANGELOG.md`. CurseForge receives only the bullets for the uploaded version from `CHANGELOG-CURSEFORGE.md`.

Before a production release, add short, player-facing bullets under `[Unreleased]` in the CurseForge changelog. The release helper moves them into the new version's section. Prereleases publish to GitHub only and leave the pending CurseForge notes in place.

The CurseForge job logs the submitted file ID. If it fails during the upload, check the CurseForge Files dashboard for the version before rerunning the failed job. CurseForge reviews submissions before making files available.

The repository owner can also run **Validate and release addon** manually on `main` for a published production release whose file is still missing from CurseForge. The workflow verifies the ZIP checksum against GitHub and uses the matching CurseForge changelog section on `main`.
