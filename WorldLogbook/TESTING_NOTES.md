# WorldLogbook v2.02.000 validation

## Personal buffs and report menus

- Checked active buffs on entry, effects from other casters on the player,
  refreshes, overlapping copies, and the exclusion of effects on other units.
- Checked observed totals, longest intervals through zone changes, pause, private
  mode, the section toggle, logout, and scoped export and restore in Lua 5.1.
- Opened report, character, and grouping lists with the mock controls, selected
  entries with either selector click, and checked arrow navigation, long lists,
  page switches, scaling, and Escape. Inspected rendered mock views of the
  Abilities list and Buffs on me.

## Startup regression checks

- Reproduced the v2.01.000 CreateWindowScale error by loading that release with the
  v2.00.000 file list.
- Confirmed that v2.01.001 starts and opens a populated interface with the v2.00.000,
  v2.01.000 and v2.01.001 file lists in the Lua 5.1 mock. Checked World & Travel
  navigation, the scale grip and Escape closing in each case.
- Injected a startup error during window construction and confirmed that the
  unfinished window stayed hidden.

## Interface checks

- Verified uniform scale, anchored drag, release outside the grip, screen-fit
  limits, numeric settings, and reload persistence in a Lua 5.1 UI mock.
- Verified Escape through the native special-window list and focused edit fields.
- Inspected mock layouts for World & Travel, reports, settings, privacy, data
  management and backups, and checked sampled labels across the report tabs.
- Re-ran the v2 integration suite described below against this build.


## Lua 5.1 integration checks

- Parsed and loaded every Lua module in manifest order.
- Exercised a fresh installation, a v1.04 upgrade, and a new Lua instance with
  reloaded SavedVariables. Checked all 14 trackers, preserved opt-outs, two character
  records, offline legacy migration and a deferred offline reset.
- Checked blank-zone retries, world transition boundaries and rapid level changes.
- Simulated AFK/DND, activity, manual timing, overlapping enemy engagements, spell
  timing, character stats, movement, quest turn-in, localized self-loot, fishing,
  economy, group time and a battleground result.
- Sent 8,000 simulated combat-log events and checked ownership filtering and
  aggregate output.
- Checked privacy across reload, section gating, scoped deletion, date rollups, full
  and scoped backup restores, repeated restore and malformed backup rejection.
- Exercised slash commands, 20 views and the backup dialog against mocked frame
  and event APIs.

## Warmane acceptance pass

Use /worldlogbook after installing. Confirm that navigation, text and inputs fit your
UI scale. Open Abilities and select Buffs on me from the dropdown. Apply or
receive a buff and check its duration and longest interval. Compare server time with /played, cross a zone boundary and enter an
instance. Check AFK flags and a cast or encounter. Review a known quest turn-in,
self-loot, and profession event on your locale. Try privacy switches and one scoped
export. Reload and confirm persistence before relying on collected data.

The integration run uses mocked WoW events and widgets. Client rendering and
realm-specific event delivery are pending validation in the actual game.
