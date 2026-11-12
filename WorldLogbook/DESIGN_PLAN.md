# WorldLogbook — Archived Product, Interface and Tracking Plan

The document below records the v1 design and implementation history. See README.txt and CORE_ARCHITECTURE.md for v2.00.000 behavior.

**Target:** World of Warcraft 3.3.5a (Interface 30300)  
**Current release:** 1.04.000 — Zone & Instance Tracking  
**Maintainer:** Sinus_Iridum  
**Project type:** Original addon, not an upstream fork

---

## 1. Product definition

WorldLogbook is a personal, local-first activity and statistics journal for a WoW character and, where the account's SavedVariables are available, the characters on that account.

It is intended to answer questions that `/played` cannot answer on its own:

- How much time did I spend actively playing, rather than merely being logged in?
- How much time was spent in combat, and how long did individual encounters last?
- Which creatures did I fight, and how much time did I spend fighting each one?
- Which abilities did I use most, and how much actual cast/channel time did they consume?
- How much time did I spend in each zone, instance, level, profession activity or travel mode?
- How do my characters compare, both in total time and percentage share?
- What exactly is being recorded, and how can I disable or erase it?

The addon is a statistics journal, not a chat logger, player-surveillance tool, combat bot or remote telemetry client.

## 2. Non-negotiable privacy principles

1. **No chat logging.** Do not save chat messages, whispers, guild chat, party chat, mail content or private conversation text.
2. **No remote transmission.** Records remain in the game's local SavedVariables system. No account data is sent to a server.
3. **Independent tracking controls.** Each tracking family must be independently enabled or disabled.
4. **Granularity controls.** Where practical, users can choose aggregate totals instead of detailed event histories.
5. **Transparent definitions.** Distinguish direct observations from estimates and inferred states.
6. **Selective deletion.** Users must be able to reset the entire database, one character, a page/category, a subsection or an individual entry.
7. **No misleading activity detection.** Buff expiration, aura ticks, passive regeneration and other background effects must not be treated as deliberate player activity.
8. **No false certainty.** The interface must label estimates as estimates and unavailable measurements as unavailable.

## 3. Visual identity

### Art direction

**Premium dark sci-fi dashboard.** The interface should feel like a polished game hub or personal command center, while remaining believable inside the WoW 3.3.5a UI engine.

### Palette

| Role | Direction | Usage |
|---|---|---|
| Main background | Near-black navy | Main window and deep surfaces |
| Panel background | Midnight blue-black | Cards and content panels |
| Raised panel | Slightly lighter indigo | Buttons, selectors and nested areas |
| Primary accent | Electric violet | Selected navigation, primary emphasis, major metrics |
| Secondary accent | Cyan | Comparisons, secondary metrics and chart series |
| Tertiary accent | Magenta | Special highlights and alternate categories |
| Positive accent | Restrained green | Positive or completed states only |
| Warning accent | Amber | Caution and uncertain/inferred data |
| Danger accent | Muted crimson | Destructive actions and resets |
| Main text | Soft white | Titles and important values |
| Supporting text | Cool gray-blue | Descriptions and labels |

### Visual rules

- Purple is the dominant accent; cyan supports it rather than competing with it.
- Magenta is occasional, not a second primary theme.
- Bright colors are reserved for active states, important values and chart distinctions.
- Panels use subtle borders and restrained highlights, not thick neon outlines.
- Keep consistent internal padding and clear separation between sections.
- Prefer compact, well-spaced cards over large empty areas or dense walls of text.
- Text must remain readable at the user's actual in-game UI scale.
- WoW 3.3.5a cannot reproduce modern CSS blur, complex gradients or web-level effects exactly. Use layered textures and color contrast to approximate the reference without pretending those effects are native.

## 4. Main interface shell

The main window uses a persistent header, left navigation and central content area.

### Header

- WorldLogbook identity/mark.
- Current character and level when available.
- Build/preview status while the prototype is in development.
- Close control.
- Drag handle for moving the window.

### Sidebar navigation

Grouped navigation:

- **Dashboard:** Overview
- **Time:** Time & Activity, Sessions
- **Combat:** Combat, Enemies, Abilities
- **Character:** Character Stats, Progression, Professions
- **World:** World & Travel, Movement
- **Account:** Account, Economy, Group & PvP
- **System:** Data & Privacy, Data Management, Settings

The sidebar remains visible while switching pages. It must scroll cleanly, show a clear selected state and never allow labels to escape their buttons.

### Content area

Each page should use a consistent hierarchy:

1. Page title and short explanation.
2. Key metrics or controls.
3. Main chart, table or timeline.
4. Secondary breakdowns and detail panels.
5. Clear status labels for estimated, unavailable, disabled or not-yet-recorded data.

## 5. Page-by-page product structure

### 5.1 Overview

The landing page should provide a useful snapshot without becoming a wall of statistics.

Planned components:

- Lifetime playtime.
- Active time.
- Inactivity estimate.
- Blizzard AFK-flag time.
- Combat time.
- Encounter count.
- Recent activity timeline.
- Activity distribution chart.
- Most visited zones.
- Most used abilities.
- Recent milestones.
- Character selector/context.

The first live version should use only metrics whose definitions and data sources have been validated. Dashboard cards should be configurable later.

### 5.2 Time & Activity

Track and distinguish:

- Logged-in/session time.
- Active time based on qualifying player actions.
- No-qualifying-action time (inactivity estimate).
- Blizzard AFK-flag time.
- Inferred idle periods, with a configurable threshold.
- Time spent in loading/transition periods where detectable.
- Optional time spent in WorldLogbook's own configuration UI.
- Daily, weekly, monthly and lifetime summaries.
- Activity by hour and day of week.

**Important definition:** “True AFK” cannot be known with certainty from addon events. The addon can record the Blizzard AFK flag and separately calculate an inferred inactivity/idle estimate. The UI must not silently equate the two.

**Activity signal policy:** A buff expiring, an aura ticking, passive regeneration or a periodic background event does not count as user activity. Qualifying signals should be deliberate or strongly indicative actions such as movement, casting, interacting, looting or other validated player actions. The exact event list and threshold will be configurable.

### 5.3 Combat

Planned metrics:

- Total combat time.
- Number of distinct encounters.
- Average, shortest and longest encounter duration.
- Fight-by-fight history.
- Combat time by target.
- PvE versus PvP breakdown where identifiable.
- Damage/healing summaries only to the extent that the 3.3.5a client exposes reliable events to the addon.
- Interrupted casts and other encounter events where available.

A combat record needs a stable start/end rule. Target switches during one combat period should not automatically split the encounter unless the selected tracking model explicitly says so.

### 5.4 Character Stats

Historical snapshots of character-sheet information, including available values such as:

- Level and experience.
- Strength, Agility, Stamina, Intellect and Spirit.
- Health and mana/energy/rage/runic power maxima where relevant.
- Armor and resistances.
- Attack power and ranged attack power.
- Spell power and healing-related values where exposed.
- Critical strike, hit, haste, expertise, defense and other combat ratings where exposed.
- Dodge, parry, block and resilience where relevant.

Snapshots should be event-driven or interval-controlled, not saved every frame. Avoid storing identical snapshots repeatedly.

### 5.5 Abilities

Planned per-spell data:

- Use/cast count.
- Last used time.
- Successful casts versus failed/interrupted attempts where detectable.
- Cast duration and channel duration.
- Total accumulated cast/channel time.
- Optional target/encounter association.
- Interrupt counts where detectable.

**Important distinction:** An instant ability has no meaningful cast duration. For instant abilities, record uses/counts and relevant events rather than inventing a “time spent casting” value.

### 5.6 Enemies

Planned data:

- Distinct creature/target records.
- Encounter count per target.
- Total and average fight time per target.
- Kill/defeat counts only when attribution is reliable.
- Repeated target/farming patterns.
- First and most recent encounter timestamps.

The addon must distinguish a confirmed defeat from a target disappearing, being lost or being killed by someone else.

### 5.7 World & Travel

Planned data:

- Time per continent, zone and subzone where available.
- Time in dungeons and raids.
- Battleground and arena time.
- City/resting-area time where classifiable.
- Most visited locations.
- Location history by session.
- Optional farming-zone classification.

Location duration can generally be accumulated from zone/instance transition events, with care around loading screens, disconnects and transitions.

### 5.8 Movement

Planned data:

- Time spent moving.
- Time stationary.
- Estimated distance travelled.
- Walk/run/swim/flight/mounted categories where distinguishable.
- Movement totals by zone or session.

Distance is an estimate derived from sampled movement speed, not a reconstructed exact route. A low-frequency sampling interval should be configurable to control overhead and storage.

### 5.9 Professions

Planned data:

- Fishing attempts, catches and fishing-session duration.
- Gathering actions (herbalism, mining, skinning) where identifiable.
- Crafting actions and profession cast duration where identifiable.
- Profession skill changes.
- Activity totals by profession.

Fishing is a particularly useful first profession tracker. Gathering and crafting attribution must be validated before being presented as exact.

### 5.10 Progression

Planned data:

- Time spent at each character level.
- Level-up history.
- Experience gained over time.
- XP/hour estimates.
- Quest completion counts where exposed.
- Achievement events where exposed.
- Milestone timeline.

### 5.11 Economy

Planned data:

- Money balance changes.
- Gold gained and spent.
- Vendor purchases/sales where identifiable.
- Repair spending where identifiable.
- Loot/item acquisition counts where supported.

No chat or mail content should be saved. If a source can only be inferred from an event text, store a normalized category/item result rather than the raw message text, and only after validating localization behavior.

### 5.12 Group & PvP

Planned data:

- Time in party and raid groups.
- Battleground session duration and result where exposed.
- Arena session/round duration and result where exposed.
- Group activity by session.

This is a record of the user's own activity, not a tool for secretly monitoring other players.

### 5.13 Sessions

Planned data:

- Session start/end.
- Session duration.
- Average and longest session.
- Zone and instance transitions.
- Combat periods.
- Activity/inactivity/AFK state changes.
- Session summary and timeline.

Handle logout, disconnect, crash and reload cases carefully. A recovered/incomplete session should be labelled rather than silently treated as a normal logout.

### 5.14 Account

Planned data:

- Character totals.
- Combined playtime across characters whose SavedVariables are available.
- Percentage share of account time by character.
- Most-played character.
- Optional comparisons by class, level and activity type.

“Account-wide” means the data available in this installation's account-level SavedVariables. It does not imply access to other WoW accounts or other computers.

### 5.15 Data & Privacy

Controls should be independently available for:

- Session/time tracking.
- Activity/inactivity classification.
- AFK-flag tracking.
- Combat tracking.
- Encounter/target tracking.
- Ability/spell tracking.
- Character-stat snapshots.
- Zone/instance tracking.
- Movement tracking.
- Profession tracking.
- Progression tracking.
- Economy tracking.
- Group/PvP tracking.

Where useful, each category should offer a detail level: aggregate-only or detailed history.

### 5.16 Data Management

Required reset scopes:

1. Entire database.
2. Entire account summary.
3. One character.
4. One page/category.
5. One subsection or metric family.
6. One individual record/entry.

Destructive actions need a clear target description and explicit confirmation. Resetting one category must not accidentally erase unrelated records.

Export/import should use a versioned, validated text format with size safeguards and a preview/confirmation step. WoW addons are sandboxed and cannot freely create arbitrary files in user-selected folders. The reliable baseline is SavedVariables plus an in-game copy/paste export interface; any file-based workflow must be treated as a separate, client-specific capability and not promised without proof.

### 5.17 Settings

Planned settings:

- Inactivity threshold.
- Activity signal selection.
- Movement sampling interval.
- Character-stat snapshot interval.
- Data retention limits.
- Detail/aggregate mode.
- Theme and UI scale.
- Dashboard card visibility/order where practical.
- Default landing page.
- Database maintenance and schema status.

## 6. Tracking reliability labels

Every metric should be assigned an internal reliability class before implementation:

- **Direct:** derived from an explicit game event or API state.
- **Sampled:** derived from periodic sampling, such as movement speed.
- **Inferred:** calculated from absence/presence of signals, such as inactivity.
- **Conditional:** available only in certain contexts or when the client exposes the needed event.
- **Unavailable:** cannot be measured reliably in this client; do not display a fabricated value.

The UI should expose these distinctions in tooltips or small explanatory labels.

## 7. Data architecture

Planned modular structure:

- `Core`: addon lifecycle, event dispatcher and shared utilities.
- `Database`: schema, migrations, aggregation and integrity checks.
- `SessionTracker`: session boundaries and recovery.
- `ActivityTracker`: activity signals, inactivity thresholds and AFK flag.
- `CombatTracker`: combat periods and encounter records.
- `SpellTracker`: ability use and cast/channel duration.
- `ZoneTracker`: zone, subzone and instance duration.
- `MovementTracker`: sampled speed and estimated movement totals.
- `ProfessionTracker`: fishing, gathering and crafting.
- `ProgressionTracker`: levels, XP, quests and achievements.
- `EconomyTracker`: money and item-related events.
- `GroupTracker`: party, raid, battleground and arena context.
- `Privacy`: per-tracker enablement and granularity.
- `DataManagement`: export, import, reset and backup validation.
- `UI`: window shell, reusable widgets, pages, charts and tables.

### Storage principles

- Store aggregate counters for lifetime totals.
- Store detailed records only where the user has enabled them.
- Prefer daily/session buckets over per-frame records.
- Avoid duplicate snapshots and repeated unchanged values.
- Use a database schema version and explicit migration steps.
- Separate account-level and character-level data.
- Validate imports before changing live data.

## 8. Implementation roadmap

### Phase 1 — Visual foundation (current)

- Build the actual in-game window.
- Validate the violet/black theme in the 3.3.5a client.
- Validate navigation, scrolling, text containment and window positioning.
- Refine visual density and UI scale based on screenshots and user testing.

### Phase 2 — UI system completion

- Reusable cards, metric rows, progress bars, chart panels and tables.
- Page-specific layouts for the main categories.
- Settings controls and reset confirmation patterns.
- Consistent disabled/estimated/unavailable states.

### Phase 3 — Technical feasibility matrix

- Audit the 3.3.5a API/events for each proposed metric.
- Mark each metric Direct, Sampled, Inferred, Conditional or Unavailable.
- Define precise event and duration boundaries before writing trackers.

### Phase 4 — Core data foundation

- Versioned SavedVariables schema.
- Account/character identity keys.
- Session recovery.
- Independent privacy switches.
- Database reset scopes and integrity checks.

### Phase 5 — First useful tracking release

Recommended first trackers:

1. Session/login time.
2. Zone and instance time.
3. AFK-flag time.
4. Inactivity estimate with configurable threshold and correct passive-event exclusions.
5. Basic combat duration and encounter boundaries.

### Phase 6 — Expanded tracking

- Ability use and cast/channel time.
- Target/creature breakdowns.
- Character-stat snapshots.
- Movement estimates.
- Fishing and profession activity.
- Progression and economy.
- Group/PvP summaries.

### Phase 7 — Account comparison and data portability

- Cross-character dashboards.
- Percentage comparisons.
- Export/import generator.
- Selective deletion and database maintenance UI.

## 9. Prototype acceptance checklist

Before the visual foundation is accepted:

- [ ] Opens through `/wl` and `/worldlogbook`.
- [ ] Main window is movable and remains clamped to screen.
- [ ] Header controls do not interfere with dragging.
- [ ] Sidebar selection is immediately obvious.
- [ ] Sidebar scroll reaches both ends and the thumb reflects position.
- [ ] No navigation label escapes its button.
- [ ] No card, chart or panel leaks outside the content area.
- [ ] Text remains readable at the user's normal UI scale.
- [ ] Dashboard hierarchy feels balanced rather than crowded or empty.
- [ ] Purple is dominant; cyan and magenta remain supporting accents.
- [ ] Sample values are clearly marked as illustrative.
- [ ] No sample statistics are written to SavedVariables.
- [ ] All placeholder pages are explicitly labelled as not yet tracking.

---

## 10. Initial visual prototype status (historical)

**Version 1.01.000** was a visual redesign of the initial prototype. It includes the revised violet/near-black palette, grouped sidebar navigation, the Overview dashboard, sample chart/breakdown panels and planned-content layouts for the other pages.

It does **not** include the tracking engine. The displayed dashboard numbers are fictional design data. The only SavedVariables namespace reserved at this stage is `WorldLogbookDB`; no sample statistics are stored.


## Implementation status — v1.02.000

The v1.02.000 Core Foundation release introduces modular Lua files, account-wide and per-character SavedVariables, schema versioning scaffolding, a realm/character registry, a shared runtime clock, centralized violet theme tokens, saved tracker preferences, a global pause safeguard, and read-only API/event diagnostics. The Privacy & Tracking switches are preference controls only. No gameplay collection modules are implemented in this release. The Overview sample values remain illustrative.


---

## Historical implementation status — v1.03.000

The first real collector is now implemented: **Time & Sessions**. It is opt-in and
respects the global tracking pause. Server-reported character lifetime/current-level
playtime is stored separately from locally observed session duration. The account-wide
playtime card sums the latest known server snapshots for characters that have logged
in with WorldLogbook; it is not a complete server-side account query. Session records
are character-specific. Short logout/reload gaps of up to 30 seconds are merged into
one session as a pragmatic heuristic, with the gap excluded from observed duration.

All other tracker categories remain unimplemented. Their privacy switches are saved
preferences only and do not collect data in v1.03.000.


## Current implementation status — v1.04.000

The first two collectors are now implemented:

- **Time & Sessions** (`TimeTracker.lua`): server playtime snapshots and locally observed session records.
- **World & Instances** (`WorldTracker.lua`): zone, subzone and instance duration/visit tracking.

All 14 tracker preferences now default to ON for new installations. Existing installations are
migrated once to ON because earlier versions did not record whether OFF was a default or a deliberate
choice. After the migration, individual OFF choices persist. A preference marked ON is not presented
as active collection until its tracker module exists; the UI marks those categories NOT BUILT.

The World & Travel page now supports character/account scope, outdoor zone and subzone rankings,
instance rankings, total location duration, visit counts, average visit duration, and a live
current-location panel. Outdoor zone and instance intervals are separate; total location time is
the sum of both, while instance time is a subset of total location time. Account aggregates include
only characters that have logged in with WorldLogbook. Detailed visit history is bounded to the
latest 360 visits per character while aggregate totals are retained.

Location data uses localized zone/instance names and the WoW 3.3.5a instance type/difficulty
values. It does not store player coordinates or route history. Zone, subzone and instance durations
are separate overlapping dimensions; do not add all three together as a single world-time total.
