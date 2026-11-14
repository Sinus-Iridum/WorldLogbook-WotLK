local addon = WorldLogbook
local J = addon.Journal
local R = {}
addon.Reports = R

local function Tab(label, category, section, metric, reliability, alternate)
    return {label = label, category = category, section = section, metric = metric,
        reliability = reliability, alternate = alternate}
end

R.pages = {
    ["Activity Details"] = {
        Tab("Activity", "activity", "states", "seconds", "Inferred from selected signals"),
        Tab("AFK and DND", "afk", "flags", "seconds", "Direct Blizzard flags"),
        Tab("AFK overlap", "afk", "overlap", "seconds", "Derived from flags and observed actions"),
        Tab("Other states", "activity", "other", "seconds", "Observed state and world transitions"),
        Tab("Manual timers", "activity", "manual", "seconds", "Manually timed"),
        Tab("Addon panels", "addonOptions", "addons", "seconds", "Sampled panel-open time"),
        Tab("Game panels", "addonOptions", "blizzard", "seconds", "Sampled panel-open time"),
    },
    ["Combat"] = {
        Tab("Combat state", "combat", "state", "seconds", "Direct game state, elapsed time"),
        Tab("Encounters", "combat", "encounters", "seconds", "Derived event windows"),
        Tab("Boss attempts", "combat", "bosses", "seconds", "Conditional classification and inferred outcome"),
        Tab("Damage and healing", "combat", "performance", "damage", "Observed combat-log events", "healing"),
        Tab("Damage by school", "combat", "damageSchools", "damage", "Observed damage school", "taken"),
        Tab("Healing targets", "combat", "healingTargets", "effective", "Observed target categories", "overhealing"),
        Tab("Misses and avoidance", "combat", "avoidance", "count", "Observed miss and avoidance events"),
        Tab("Death analysis", "combat", "deaths", "count", "Direct deaths, inferred cause"),
        Tab("Pets and guardians", "combat", "pets", "damage", "Observed owned-unit events", "seconds"),
    },
    ["Enemies"] = {Tab("Engagements", "enemies", "engagements", "seconds", "Derived first-to-last windows", "kills")},
    ["Abilities"] = {
        Tab("Casts and channels", "spells", "casts", "successes", "Observed cast events", "castSeconds"),
        Tab("Spell output", "spells", "output", "damage", "Observed combat log", "healing"),
        Tab("Aura uptime", "spells", "auras", "seconds", "Derived observed aura intervals"),
        Tab("Buffs on me", "spells", "playerBuffs", "seconds", "Helpful effects observed on this character", "longest"),
        Tab("Pet abilities", "spells", "utility", "petUses", "Observed pet cast events"),
        Tab("Consumables", "spells", "consumables", "uses", "Correlated item use"),
    },
    ["Character Stats"] = {
        Tab("Base stats", "characterStats", "attributes", "latest", "Observed snapshots", "weightedAverage"),
        Tab("Melee", "characterStats", "melee", "latest", "Observed snapshots", "weightedAverage"),
        Tab("Ranged", "characterStats", "ranged", "latest", "Observed snapshots", "weightedAverage"),
        Tab("Spell combat", "characterStats", "spell", "latest", "Observed snapshots", "weightedAverage"),
        Tab("Defenses", "characterStats", "defense", "latest", "Observed snapshots", "weightedAverage"),
        Tab("Resistances", "characterStats", "resistance", "latest", "Observed snapshots", "weightedAverage"),
        Tab("Stat timeline", "characterStats", "snapshots", "changed", "Deduplicated observed changes"),
        Tab("Equipment", "characterStats", "equipment", "seconds", "Observed equipped time and changes", "uses"),
        Tab("Builds", "characterStats", "builds", "seconds", "Observed gear, talent and glyph combinations", "latest"),
    },
    ["Location History"] = {
        Tab("Zones", "world", "zones", "seconds", "Observed outdoor location"),
        Tab("Subzones", "world", "subzones", "seconds", "Observed subzone, overlaps zone or instance"),
        Tab("Instances", "world", "instances", "seconds", "Observed instance and difficulty"),
        Tab("Continents", "world", "continents", "seconds", "Conditional map catalogue match"),
        Tab("Resting areas", "world", "restAreas", "seconds", "Observed resting or sanctuary state"),
        Tab("Activity by location", "activity", "states", "seconds", "Inferred activity with recorded location"),
        Tab("Combat by location", "combat", "encounters", "seconds", "Observed encounter windows"),
        Tab("Travel by location", "movement", "travel", "distance", "Estimated travel distance"),
        Tab("Deaths by location", "combat", "deaths", "count", "Observed death location"),
        Tab("Loot by location", "economy", "loot", "quantity", "Conditional item attribution"),
        Tab("Quests by location", "progression", "quests", "completed", "Observed turn-in context"),
    },
    ["Movement"] = {
        Tab("Travel modes", "movement", "travel", "seconds", "Sampled states and estimated distance", "distance"),
        Tab("Mounts", "movement", "mounts", "seconds", "Sampled mounted state and conditional identity", "summons"),
    },
    ["Professions"] = {
        Tab("Ranks", "professions", "ranks", "latest", "Skill-line snapshots", "gained"),
        Tab("Fishing", "professions", "fishing", "seconds", "Observed casts and loot, estimated duration", "quantity"),
        Tab("Mining", "professions", "mining", "successes", "Conditional casts and related loot", "quantity"),
        Tab("Herbalism", "professions", "herbalism", "successes", "Conditional casts and related loot", "quantity"),
        Tab("Skinning", "professions", "skinning", "successes", "Conditional casts and related loot", "quantity"),
        Tab("Crafting", "professions", "crafting", "quantity", "Conditional casts and crafted output", "seconds"),
        Tab("Materials", "professions", "materials", "quantity", "Estimated from selected recipes"),
        Tab("Farming", "professions", "farming", "seconds", "Estimated from repeated activity", "quantity"),
        Tab("Profession panels", "professions", "window", "seconds", "Observed window-open time"),
    },
    ["Progression"] = {
        Tab("Levels", "progression", "levels", "seconds", "Observed level intervals", "count"),
        Tab("Server level snapshots", "time", "playtime", "seconds", "Server snapshots for the level observed"),
        Tab("Experience", "progression", "xp", "xp", "Observed XP deltas, inferred sources", "xpPerHour"),
        Tab("Quests", "progression", "quests", "completed", "Observed and conditional quest events", "accepted"),
        Tab("Achievements", "progression", "achievements", "count", "Observed earned events", "points"),
        Tab("Criteria", "progression", "criteria", "latest", "Conditional tracked achievement criteria"),
        Tab("Reputation", "progression", "reputation", "reputation", "Observed standing changes", "latest"),
        Tab("Spells and titles", "progression", "learned", "count", "Derived from observed spellbook and title changes"),
        Tab("Skills", "progression", "skills", "latest", "Observed skill ranks", "gained"),
    },
    ["Economy"] = {
        Tab("Money", "economy", "money", "net", "Direct balance changes, contextual sources", "spent"),
        Tab("Wallet balance", "economy", "balance", "balance", "Latest observed balance per character"),
        Tab("Loot and output", "economy", "loot", "quantity", "Conditional localized self-loot events", "vendorValue"),
        Tab("Inventory", "economy", "inventory", "netItems", "Observed bag changes, contextual sources"),
        Tab("Panels", "economy", "windows", "seconds", "Observed panel-open time"),
        Tab("Trade detail", "economy", "counterparties", "count", "Optional trade detail"),
    },
    ["Group & PvP"] = {
        Tab("Group time", "pvp", "groups", "seconds", "Observed group size and kind"),
        Tab("Matches", "pvp", "matches", "seconds", "Observed participation, conditional results", "wins"),
        Tab("Honor", "pvp", "honor", "honor", "Observed positive honor and kill changes", "honorable"),
        Tab("PvP combat", "pvp", "performance", "damage", "Observed combat events and event spans", "healing"),
    },
    ["Sessions"] = {
        Tab("Sessions", "time", "sessions", "seconds", "Locally observed session history"),
        Tab("Timeline", nil, nil, "seconds", "Retained detail across enabled trackers"),
    },
    ["Account"] = {
        Tab("Server playtime", nil, nil, "playtime", "Latest server snapshot for known characters", "share"),
        Tab("Observed time", nil, nil, "observed", "Recorded session totals", "share"),
        Tab("Activity", nil, nil, "active", "Inferred qualifying activity", "share"),
        Tab("AFK time", nil, nil, "afk", "Observed Blizzard flag time", "share"),
        Tab("Combat", nil, nil, "combat", "Observed combat state", "share"),
        Tab("Damage", nil, nil, "damage", "Observed outgoing damage", "damagePerHour"),
        Tab("Healing", nil, nil, "healing", "Observed healing", "share"),
        Tab("Enemy kills", nil, nil, "kills", "Attributed kills", "killsPerHour"),
        Tab("Distance", nil, nil, "distance", "Estimated distance", "share"),
        Tab("Quests", nil, nil, "completed", "Observed turn-ins", "share"),
        Tab("Professions", nil, nil, "profession", "Observed cast and estimated fishing time", "share"),
        Tab("Fishing", nil, nil, "fishing", "Estimated session duration", "share"),
        Tab("Farming", nil, nil, "farming", "Estimated session duration", "share"),
        Tab("Gold earned", nil, nil, "earned", "Observed positive balance changes", "share"),
        Tab("Items", nil, nil, "quantity", "Conditional self-loot events", "share"),
        Tab("Deaths", nil, nil, "deaths", "Observed deaths", "share"),
        Tab("Sessions", nil, nil, "count", "Observed sessions", "share"),
        Tab("XP per hour", nil, nil, "xpPerHour", "Observed XP per recorded hour", "xp"),
    },
}

local labels = {
    seconds = "Duration", count = "Records", latest = "Latest", low = "Minimum", high = "Maximum",
    firstValue = "First value", weightedAverage = "Time-weighted average",
    playtime = "Server playtime", observed = "Observed time", active = "Inferred active",
    afk = "AFK flag time", combat = "Combat time", distance = "Estimated distance",
    castSeconds = "Cast time", channelSeconds = "Channel time", instant = "Instant uses",
    damagePerHour = "Damage / combat hour", killsPerHour = "Kills / observed hour",
    share = "Share", quantity = "Quantity", net = "Net change", earned = "Gold gained",
    spent = "Gold spent", netItems = "Net quantity", xp = "XP", vendorValue = "Vendor value",
    median = "Median of retained encounters", mean = "Average duration", fishing = "Fishing time",
    farming = "Farming time", profession = "Profession time", peak = "Highest hit",
    peakCrit = "Highest critical hit", peakTaken = "Highest incoming hit", peakHeal = "Highest heal",
    retained = "Retained detail", currentLevel = "Current level playtime",
}

local durations = {seconds = true, castSeconds = true, channelSeconds = true, longest = true,
    shortest = true, mean = true, median = true, averageGap = true, averageBetweenUses = true,
    averageCatch = true, averageCast = true, playtime = true, observed = true, active = true, afk = true,
    combat = true, fishing = true, farming = true, profession = true, gapSeconds = true, currentLevel = true,
    location = true, totalLocation = true}
local money = {net = true, earned = true, spent = true, vendorValue = true, balance = true, earnedPerHour = true}

function R:Label(key)
    return labels[key] or (key:sub(1, 1):upper() .. key:sub(2):gsub("(%u)", " %1"):lower())
end

function R:Format(key, value)
    if type(value) ~= "number" then return "-" end
    if durations[key] then
        if value >= 0 and value < 10 and value % 1 ~= 0 then return string.format("%.1fs", value) end
        return addon.Clock:FormatDuration(value)
    end
    if money[key] then
        local n = math.floor(math.abs(value))
        return string.format("%s%dg %02ds %02dc", value < 0 and "-" or "", math.floor(n / 10000),
            math.floor(n / 100) % 100, n % 100)
    end
    if key == "share" then return string.format("%.1f%%", value) end
    if key == "distance" then return string.format("%.1f yd", value) end
    if value % 1 == 0 and math.abs(value) < 1e12 then return string.format("%.0f", value) end
    return string.format("%.2f", value)
end

function R:Characters(options)
    local result = {}
    local selected
    if options.selected and #options.selected > 0 then
        selected = {}
        for _, key in ipairs(options.selected) do selected[key] = true end
    end
    for key, character in pairs(addon.Database.account.characters) do
        if type(character) == "table" and (not options.character or options.character == key)
            and (not selected or selected[key]) then
            result[#result + 1] = {key = key, record = character,
                label = (character.name or key) .. (character.realm and (" - " .. character.realm) or "")}
        end
    end
    table.sort(result, function(a, b) return a.label < b.label end)
    return result
end

local function ContextForNative(record)
    return {zone = record.zone, subzone = record.subzone, session = record.id}
end

local function Inside(at, options)
    if not options.from and not options.to then return true end
    if not at then return false end
    local day = addon:Day(at)
    return (not options.from or day >= options.from) and (not options.to or day <= options.to)
end

local function IsPeriod(mode)
    return mode == "day" or mode == "week" or mode == "month" or mode == "year"
end

function R:Native(character, tab, options, visit)
    local entry = character.record
    local records = entry.data and entry.data.records or {}
    local current = character.key == addon.characterKey
    if tab.category == "time" then
        local data = records.time or {}
        if tab.section == "playtime" then
            for level, record in pairs(data.levelHistory or {}) do
                if Inside(record.lastServerSyncAt, options) then
                    visit({key = tostring(level), label = "Level " .. level, category = "time", section = "playtime",
                        at = record.lastServerSyncAt or 0, context = {level = tonumber(level)},
                        values = {seconds = record.latestServerSeconds}})
                end
            end
        elseif tab.section == "sessions" then
            if options.mode ~= "records" then
                J:Visit(data.archive, {category = "time", section = "sessions", from = options.from, to = options.to}, visit)
            end
            for _, session in ipairs(data.sessions or {}) do
                if Inside(session.startedAt, options) then
                    local duration = current and addon.TimeTracker:GetSessionDuration(session) or (session.durationSeconds or 0)
                    local asRecord = options.mode == "records"
                    visit({key = asRecord and tostring(session.id) or "sessions",
                        label = asRecord and ("Session #" .. session.id) or "Observed sessions",
                        kind = "session", id = session.id, at = session.startedAt, last = session.endedAt,
                        day = addon:Day(session.startedAt), category = "time", section = "sessions",
                        context = {session = session.id}, note = session.endedAt and session.endReason or "In progress",
                        values = {seconds = duration, count = 1, longest = duration, shortest = duration}})
                end
            end
        end
    elseif tab.category == "world" then
        local data = records.world or entry.worldSummary
        if not data then return end
        if options.mode == "records" or options.from or options.to or IsPeriod(options.mode) or options.mode == "session" then
            if options.mode ~= "records" and options.mode ~= "session" then
                J:Visit(data.archive, {category = "world", section = tab.section, from = options.from, to = options.to}, visit)
            end
            for _, row in ipairs(data.visits or {}) do
                if row.kind == tab.section and Inside(row.startedAt, options) then
                    local duration = row.durationSeconds or 0
                    local live = addon.WorldTracker.active[row.kind]
                    if current and live and live.visit == row then duration = addon.WorldTracker:GetVisitDuration(row.kind) end
                    local context = ContextForNative(row)
                    context.session, context.level = row.session, row.level
                    visit({key = row.key, label = row.name, id = row.id, kind = "visit", category = "world",
                        section = row.kind, at = row.startedAt, last = row.endedAt, context = context,
                        day = addon:Day(row.startedAt), values = {seconds = duration, count = 1, longest = duration},
                        note = row.difficultyName or row.endReason})
                end
            end
        else
            local active = current and addon.WorldTracker.active[tab.section]
            for key, row in pairs(data[tab.section] or {}) do
                local duration = row.totalSeconds or 0
                local longest = row.longestVisitSeconds or 0
                if active and active.key == key then
                    duration = duration + addon.WorldTracker:GetActiveElapsed(tab.section)
                    longest = math.max(longest, addon.WorldTracker:GetVisitDuration(tab.section))
                end
                visit({key = key, label = row.name, category = "world", section = tab.section,
                    at = row.firstVisitedAt or 0, last = row.lastVisitedAt, context = ContextForNative(row),
                    values = {seconds = duration, count = row.visitCount, longest = longest}, note = row.difficultyName})
            end
        end
    end
end

local function WithLive(tab, callback)
    local timers = {}
    local activity, combat, character = addon.ActivityTracker, addon.CombatTracker, addon.CharacterTracker
    local movement, progression = addon.MovementTracker, addon.ProgressionTracker
    local profession, economy, group = addon.ProfessionTracker, addon.EconomyTracker, addon.GroupTracker
    for _, set in ipairs({activity.timers, activity.panels, character.equipment, economy.windows,
        combat.auras, combat.playerBuffs, addon.WorldTracker.geography}) do
        for _, timer in pairs(set) do timers[#timers + 1] = timer end
    end
    for _, timer in pairs({activity.manual, activity.loading, combat.state, combat.petTimer,
        character.build, movement.mount, progression.level, profession.window, profession.fishing,
        profession.farming, group.group, group.match}) do
        timers[#timers + 1] = timer
    end
    for _, timer in ipairs(timers) do
        if timer.started and (not tab.category or timer.category == tab.category)
            and (not tab.section or timer.section == tab.section) then
            local elapsed = math.max(0, GetTime() - timer.started)
            callback({key = timer.key, label = timer.label, category = timer.category, section = timer.section,
                at = timer.at, day = addon:Day(timer.at), context = timer.context, note = "In progress",
                values = {seconds = elapsed, longest = timer.section == "playerBuffs"
                    and (elapsed + (timer.previousSeconds or 0)) or nil}})
        end
    end
end

local function Period(row, mode)
    local context = row.context or {}
    if mode == "day" then return row.day or addon:Day(row.at)
    elseif mode == "week" then return date("%Y-W%W", row.at)
    elseif mode == "month" then return (row.day or addon:Day(row.at)):sub(1, 7)
    elseif mode == "year" then return (row.day or addon:Day(row.at)):sub(1, 4)
    elseif mode == "hour" then return date("%H:00", row.at)
    elseif mode == "weekday" then return date("%A", row.at)
    elseif mode == "zone" then return context.zone or "Unknown location"
    elseif mode == "level" then return context.level and ("Level " .. context.level) or "Unknown level"
    elseif mode == "session" then return context.session and ("Session #" .. context.session) or "No retained session"
    end
end

local function Derive(row)
    local values = row.values
    if (values.count or 0) > 0 and values.seconds then values.mean = values.seconds / values.count end
    if (values.weight or 0) > 0 then values.weightedAverage = values.weighted / values.weight end
    if (values.hits or 0) > 0 then values.averageHit = (values.damage or 0) / values.hits end
    if (values.hitsTaken or 0) > 0 then values.averageTaken = (values.taken or 0) / values.hitsTaken end
    if (values.heals or 0) > 0 then values.averageHeal = (values.healing or 0) / values.heals end
    if (values.timedCasts or 0) > 0 then values.averageCast = (values.castSeconds or 0) / values.timedCasts end
    if (values.catches or 0) > 0 and values.seconds then values.averageCatch = values.seconds / values.catches end
    if (values.gapCount or 0) > 0 then values.averageGap = values.gapSeconds / values.gapCount end
    if (values.seconds or 0) > 0 then
        if values.damage then values.dps = values.damage / values.seconds end
        if row.section == "farming" then
            for _, metric in ipairs({"quantity", "kills", "gathers", "earned"}) do
                if values[metric] then values[metric .. "PerHour"] = values[metric] * 3600 / values.seconds end
            end
        end
    end
    if row.section == "casts" and (values.gapCount or 0) > 0 then
        values.averageBetweenUses = values.gapSeconds / values.gapCount
    end
    if row.samples and #row.samples > 0 then
        table.sort(row.samples)
        local midpoint = (#row.samples + 1) / 2
        values.median = (row.samples[math.floor(midpoint)] + row.samples[math.ceil(midpoint)]) / 2
    end
end

local function Search(row, text)
    if not text or text == "" then return true end
    local target = row.label .. " " .. tostring(row.characterLabel or "") .. " " .. tostring(row.note or "")
        .. " " .. tostring(row.context and row.context.zone or "")
    return target:lower():find(text:lower(), 1, true) ~= nil
end

local function CopyRow(row)
    local copy = {}
    for key, value in pairs(row) do copy[key] = value end
    copy.values = {}
    for key, value in pairs(row.values) do copy.values[key] = value end
    return copy
end

function R:AccountValues(character, options)
    local entry, values = character.record, {}
    local records = entry.data and entry.data.records or {}
    local playtime = entry.playtime or {}
    if Inside(playtime.syncedAt, options) then
        values.playtime, values.currentLevel = playtime.totalSeconds, playtime.currentLevelSeconds
    end
    local data = records.time
    if data then
        if options.from or options.to then
            J:Visit(data.archive, {category = "time", section = "sessions", from = options.from, to = options.to}, function(row)
                values.observed = (values.observed or 0) + (row.values.seconds or 0)
                values.count = (values.count or 0) + (row.values.count or 0)
            end)
            for _, row in ipairs(data.sessions or {}) do
                if Inside(row.startedAt, options) then
                    local duration = character.key == addon.characterKey and addon.TimeTracker:GetSessionDuration(row)
                        or (row.durationSeconds or 0)
                    values.observed = (values.observed or 0) + duration
                    values.count = (values.count or 0) + 1
                end
            end
        elseif character.key == addon.characterKey then
            values.observed, values.count = addon.TimeTracker:GetTotalObservedSeconds(), addon.TimeTracker:GetSessionCount()
        else
            values.observed, values.count = data.totalObservedSeconds, data.sessionCount
        end
    end
    local function Add(metric, value)
        if type(value) == "number" then values[metric] = (values[metric] or 0) + value end
    end
    local function Consume(row)
        local id, section, v = row.category, row.section, row.values
        if id == "activity" and section == "states" and row.key == "active" then Add("active", v.seconds)
        elseif id == "afk" and section == "flags" and row.key == "afk" then Add("afk", v.seconds)
        elseif id == "combat" and section == "state" then Add("combat", v.seconds)
        elseif id == "combat" and section == "performance" and row.key == "overall" then
            Add("damage", v.damage); Add("healing", v.healing); Add("kills", v.kills)
        elseif id == "combat" and section == "deaths" then Add("deaths", v.count)
        elseif id == "movement" and section == "travel" then Add("distance", v.distance)
        elseif id == "progression" and section == "quests" then Add("completed", v.completed)
        elseif id == "progression" and section == "xp" then Add("xp", v.xp)
        elseif id == "professions" and section == "farming" then Add("farming", v.seconds)
        elseif id == "professions" and section == "fishing" then Add("fishing", v.seconds); Add("profession", v.seconds)
        elseif id == "professions" and (section == "mining" or section == "herbalism" or section == "skinning"
            or section == "crafting") then Add("profession", v.seconds)
        elseif id == "economy" and section == "money" then Add("earned", v.earned); Add("spent", v.spent)
        elseif id == "economy" and section == "loot" then Add("quantity", v.quantity) end
    end
    J:Visit(records.journal, options, Consume)
    if character.key == addon.characterKey then
        WithLive({}, function(row) if Inside(row.at, options) then Consume(row) end end)
    end
    if (values.observed or 0) > 0 then
        values.killsPerHour = values.kills and values.kills * 3600 / values.observed
        values.xpPerHour = values.xp and values.xp * 3600 / values.observed
    end
    if (values.combat or 0) > 0 and values.damage then values.damagePerHour = values.damage * 3600 / values.combat end
    return values
end

function R:AccountRows(tab, options, characters)
    local result, total, measured = {}, 0, 0
    local groups = {}
    local groupedBy = options.mode == "class" or options.mode == "race" or options.mode == "bracket" or options.mode == "role"
    for _, character in ipairs(characters) do
        local values = self:AccountValues(character, options)
        local record = character.record
        local row = {key = character.key, label = character.label, character = character.key,
            characterLabel = character.label, at = record.firstSeen or 0, last = record.lastSeen,
            note = (record.class or "Unknown class") .. " | " .. (record.race or "Unknown race")
                .. " | Level " .. tostring(record.level or "?") .. (not record.data and " | Summary only" or ""),
            values = values, profile = true}
        if type(values[tab.metric]) == "number" then
            total, measured = total + values[tab.metric], measured + 1
        end
        if Search(row, options.search) then
            if groupedBy then
                local grouping = options.mode
                local base = math.floor(math.max(0, (tonumber(record.level) or 1) - 1) / 10) * 10 + 1
                local label = grouping == "bracket" and ("Level " .. base .. "-" .. (base + 9))
                    or record[grouping] or "Unrecorded"
                local group = groups[label]
                if not group then
                    group = {label = label, values = {}, characters = 0}
                    groups[label] = group
                    result[#result + 1] = group
                end
                group.characters = group.characters + 1
                for metric, value in pairs(values) do
                    if metric ~= "currentLevel" and not metric:find("PerHour", 1, true) then
                        group.values[metric] = (group.values[metric] or 0) + value
                    end
                end
            else result[#result + 1] = row end
        end
    end
    for _, row in ipairs(result) do
        local values = row.values
        if row.characters then
            row.note = row.characters .. " character(s)"
            if (values.observed or 0) > 0 then
                values.killsPerHour = values.kills and values.kills * 3600 / values.observed
                values.xpPerHour = values.xp and values.xp * 3600 / values.observed
            end
            if (values.combat or 0) > 0 and values.damage then values.damagePerHour = values.damage * 3600 / values.combat end
        end
        if total > 0 and values[tab.metric] and not tab.metric:find("PerHour", 1, true) then
            values.share = 100 * values[tab.metric] / total
        end
    end
    if tab.metric:find("PerHour", 1, true) then total, measured = 0, #characters end
    return result, {total = measured > 0 and total or nil, characters = #characters,
        average = measured > 0 and total / measured or nil}
end

function R:Rows(page, tab, options)
    local characters = self:Characters(options)
    if page == "Account" then return self:AccountRows(tab, options, characters) end
    local result, grouped = {}, {}
    local detail = options.mode == "records" or (page == "Sessions" and not tab.category)
    local filter = {category = tab.category, section = tab.section, from = options.from, to = options.to,
        session = options.session, detailOnly = detail}
    for _, character in ipairs(characters) do
        local function Collect(row)
            if not Inside(row.at, options) then return end
            if options.session and (not row.context or row.context.session ~= options.session) then return end
            if detail then
                local output = CopyRow(row)
                output.character, output.characterLabel = character.key, character.label
                output.kind = output.kind or (output.id and "journal")
                if Search(output, options.search) then result[#result + 1] = output end
                return
            end
            local period = Period(row, options.mode)
            local label = period and (period .. " / " .. row.label) or row.label
            local key = (period or "") .. "\031" .. row.key
            if tab.section == "balance" then
                key = key .. "\031" .. character.key
                if #characters > 1 then label = label .. " / " .. character.label end
            end
            local target = grouped[key]
            if not target then
                target = {key = row.key, label = label, category = row.category, section = row.section,
                    note = row.note, values = {}, context = row.context,
                    character = #characters == 1 and character.key or nil}
                grouped[key] = target
            end
            J:Merge(target, row)
            if row.id and row.section == "encounters" and row.values.seconds then
                target.samples = target.samples or {}
                target.samples[#target.samples + 1] = row.values.seconds
            end
        end
        local nativeWorld = tab.category == "world" and (tab.section == "zones" or tab.section == "subzones" or tab.section == "instances")
        if tab.category == "time" or nativeWorld then
            self:Native(character, tab, options, Collect)
        else
            J:Visit(J:Data(character.record), filter, Collect)
            if not detail and character.key == addon.characterKey then WithLive(tab, Collect) end
            if not tab.category then
                local timeTab = {category = "time", section = "sessions"}
                self:Native(character, timeTab, options, Collect)
                for _, kind in ipairs({"zones", "subzones", "instances"}) do
                    self:Native(character, {category = "world", section = kind}, options, Collect)
                end
            end
        end
    end
    for _, row in pairs(grouped) do if Search(row, options.search) then result[#result + 1] = row end end
    if tab.category == "progression" and tab.section == "xp" then
        local observed = 0
        for _, character in ipairs(characters) do
            observed = observed + (self:AccountValues(character, options).observed or 0)
        end
        if observed > 0 then
            for _, row in ipairs(result) do
                if row.values.xp then row.values.xpPerHour = 3600 * row.values.xp / observed end
            end
        end
    end
    for _, row in ipairs(result) do Derive(row) end
    return result, {characters = #characters}
end
