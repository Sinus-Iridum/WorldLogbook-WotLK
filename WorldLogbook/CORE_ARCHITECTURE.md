# WorldLogbook v2.02.000 architecture

Core.lua handles initialization, event dispatch and slash entry points. Optional
events register defensively. Diagnostics check API availability and event names.
Clock.lua uses elapsed time for duration and wall-clock timestamps for reports.
Runtime.lua schedules shared low-frequency samples and deferred work. TrackerManager.lua
owns independent category and subsection permissions, private session and global pause.

## Storage

Account schema 5 keeps settings and a character registry in WorldLogbookDB.
Each observed character has a separate data record. V2 migrates detailed data from
WorldLogbookCharDB at that character's first login. The per-character file carries the
identity and migration marker. This layout supports offline character comparisons,
backup, restore, and scoped deletion. Legacy character summaries are visible until
migration. Pending legacy deletions apply when the old detailed data becomes available.

TimeTracker.lua and WorldTracker.lua preserve v1 observation shapes and records.
Zone capture retries when APIs return incomplete location data. Location intervals
close at a world boundary. A playtime reply spanning a level change updates the
lifetime total and waits for a fresh level snapshot.

Journal.lua keeps bounded optional detail and dated rollups. A row contains a tracker,
section, subject, timestamp, compact values and available context. Latest values,
minima and maxima have separate merge rules. Native session and visit detail ages
into dated rollups. Pre-v2 lifetime totals can include spans without dated records.

## Collectors and views

Activity, combat, character stats, movement, progression, professions, economy and
group modules register with the same manager. Wrath combat-log processing filters to
the player and owned units and folds output into compact summaries. The activity
classifier uses observed actions and measures Blizzard flags separately. Duration and
event windows remain separate where their dimensions overlap. The Buffs on me
report follows the player's helpful auras from UNIT_AURA and the first world
snapshot. It stores one active timer per spell in its own journal section.

Reports.lua queries native history, dated rollups and recent detail. ReportUI.lua
provides the report browser, comparisons, privacy controls, settings and data tools.
UI.lua keeps the violet dashboard, navigation, slash-command entry and original
playtime and location screens. Theme.lua supplies reusable color tokens.
The scale controller lives in UI.lua and keeps the layout dimensions fixed.
It anchors a drag at the upper-left, fits the viewport and saves the chosen scale.
WindowScale.lua remains as a compatibility file for the v2.01.000 load list.

## Data operations

Scoped deletion removes available contributions and recalculates affected native
summaries. Detail cleanup folds records into dated aggregates. Import checks an ASCII
WLOG2 envelope, checksum, structure, bounds, and record types. Restore replaces the
exported scope after review. The format encodes data values only. Collectors stop at
a maintenance boundary and resume against updated records.

## Wrath interface references

- [Blizzard player buff frame](https://github.com/wowgaming/3.3.5-interface-files/blob/main/BuffFrame.lua)
- [Blizzard CombatLog implementation](https://github.com/wowgaming/3.3.5-interface-files/blob/main/Blizzard_CombatLog/Blizzard_CombatLog.lua)
- [Blizzard character sheet](https://github.com/wowgaming/3.3.5-interface-files/blob/main/PaperDollFrame.lua)
- [Blizzard quest log](https://github.com/wowgaming/3.3.5-interface-files/blob/main/QuestLogFrame.lua)
- [Blizzard Interface Options](https://github.com/wowgaming/3.3.5-interface-files/blob/main/InterfaceOptionsFrame.lua)
