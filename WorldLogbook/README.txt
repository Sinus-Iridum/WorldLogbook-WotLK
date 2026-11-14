WORLDLOGBOOK 2.02.000 PERSONAL BUFFS
WoW WotLK 3.3.5a, Interface 30300
Author and maintainer: Sinus_Iridum

INSTALL
1. Exit WoW and copy the existing WorldLogbook account and character SavedVariables.
2. Replace the WorldLogbook folder under Interface/AddOns with the folder from this ZIP.
3. Start WoW and type /worldlogbook. The /wl, /wlog, and /wlogbook aliases also work.
4. Use /worldlogbook status to check initialization or /worldlogbook help for commands.

WINDOW CONTROLS
Drag the top bar to move WorldLogbook. Drag the bottom-right grip to scale the
entire window. The footer shows the active scale and your preference is saved
when you release the grip. Settings also accepts a numeric scale. On smaller
screens the window fits the available space. Press Escape to close the window.

Click or right-click the report, character, or grouping selector to open its list.
The report arrows also step through reports. Scroll to reach longer lists.

UPGRADE
The first v2 login for each character moves its detailed v1 records into a separate
character record in the account SavedVariables. This makes v2 character history
available for comparison, backup, and maintenance while that character is offline.
Log into each older character once to bring its full detail into account reports.
Until then, the account shows that character's existing playtime/location summaries.
Keep the pre-upgrade copies together if you want to restore the v1 data layout.

The v1.04 tracker choices and global pause carry forward. New tracker settings start
enabled. Upgrades from releases before v1.04 still use its one-time defaults migration.

DASHBOARD
- Time & Activity shows server playtime and local session cards. Activity Details
  adds Blizzard AFK/DND flags, inferred activity and overlap, timed states, manual
  timers, and supported options and game panels.
- Sessions provides sortable history, period summaries, and session drill-down.
- World & Travel shows live rankings in a wide table with separate tabs for
  zones, subzones and instances. Location History adds dated visits, available
  continent/resting-area data, and cross-tracker breakdowns.
- Combat, Enemies and Abilities display combat state, encounters, creature engagements,
  conditional boss results, damage, healing, deaths, pets, cast/channel time, auras,
  cooldown observations, and correlated consumable use.
- In Abilities, choose Buffs on me for helpful effects active on your character
  from any caster. Duration adds up observed time and Longest shows the longest
  continuous interval. This data is collected starting with v2.02.000. Manage
  collection in Privacy & Tracking under Abilities & Spells.
- Character Stats covers the applicable Wrath character sheet, a stat timeline,
  equipped time, durability, builds, and available item-level and trinket information.
- Movement shows sampled modes, estimated distance, and recognized mount usage.
- Professions covers ranks, crafting, materials, gathering, and fishing. Farming
  uses an estimate from repeated activity. A named manual timer is also available.
- Progression covers observed levels, XP, quest transitions, achievements, tracked
  criteria, reputation, and observed skills, spells, and titles.
- Economy shows wallet balance, gold changes, self-loot, inventory changes, and window
  times. Transaction and item sources use contextual evidence.
- Group & PvP covers solo, party and raid time, honor, observed battlefield
  participation and combat. Results depend on the scoreboard and events.
- Account compares known characters by totals, shares, rates, and available class,
  race, level bracket or LFG role. Select two profiles for a comparison.
- Settings includes collection intervals, dashboard cards, UI scale and landing page.
  The violet theme ships with the extensible theme manager.

USE THE REPORTS
Use the arrows near the top to cycle between reports. Scope selects a character or the
account. The view selector offers totals, records or grouped reports where applicable.
Enter a search, date range (YYYY-MM-DD), or session ID, then press Enter or Refresh.
Click a column to sort and a row to inspect it. Use the arrows or mouse wheel to page.

PRIVACY AND DATA
Use Privacy & Tracking for category switches, subsection switches, Pause All and
Private Session. Private mode follows the character through reload until ended.
Optional player names and trade counterparties start off. Local records contain
structured game statistics. Localized self-loot text is used transiently to obtain
item and quantity metadata. Raw chat, mail contents, raw input and coordinates are
excluded from recorded data.

Data Management can select the account, a character, a category, a section or dates.
Individual records can be deleted from the report detail dialog. Review the scope
before confirming deletion. Remove Detail folds retained history into dated rollups.
The maintenance screen also offers a separate settings reset.

WLOG2 is a validated, printable copy/paste backup. Export an entire account, a
character, page, or date range. Import previews the encoded scope and restores that
scope. Large histories can use narrower exports to stay within the 2.4 MB text limit.
A backup of an offline character with legacy history includes its known summary until
that character has logged into v2. Date filters use the recorded day or the record's
start day. Period views can report dated aggregates after individual detail expires.
The client writes SavedVariables at its normal save points.

MEASUREMENT
The report subtitles mark direct, derived, sampled, estimated and conditional sources.
AFK is a game flag. Inferred activity uses selected game actions. Movement distance,
fishing duration, farming, encounter boundaries and source attribution can be estimates.
Battlefield outcome, boss identity, profession output and quest metadata depend on
events exposed by the realm/client. Server playtime can seed lifetime and current-level
values. Other detailed history starts when the addon observes it.

See TESTING_NOTES.md for the Lua 5.1 checks and the Warmane acceptance pass.
