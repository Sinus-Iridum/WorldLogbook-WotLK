-- Compact dated contributions and bounded, optional detailed records.
local addon = WorldLogbook
local journal = {sections = {}, sectionNames = {}, revision = 0}
addon.Journal = journal

local maximum = {longest = true, high = true, peak = true, peakCrit = true,
    peakTaken = true, peakHeal = true}
local minimum = {shortest = true, low = true}

local function Finite(value)
    return type(value) == "number" and value == value and math.abs(value) < 1e24
end

local function Table(parent, key)
    if type(parent[key]) ~= "table" then parent[key] = {} end
    return parent[key]
end

function journal:Define(category, sections)
    self.sections[category] = self.sections[category] or {}
    for _, item in ipairs(sections) do
        local id, title = item[1], item[2]
        if not self.sectionNames[category .. "/" .. id] then
            self.sections[category][#self.sections[category] + 1] = id
        end
        self.sectionNames[category .. "/" .. id] = title
    end
end

function journal:Title(category, section)
    return self.sectionNames[category .. "/" .. section] or section
end

function journal:Data(character, create)
    local state = character and character.data or addon.Database.character
    if not state or (character and not character.data) then return nil end
    if create then
        local data = Table(Table(state, "records"), "journal")
        Table(data, "daily")
        Table(data, "details")
        data.nextID = math.max(1, math.floor(tonumber(data.nextID) or 1))
        return data
    end
    return state.records and state.records.journal
end

function journal:Context()
    local world = addon.WorldTracker and addon.WorldTracker.currentSnapshot
    local session = addon.TimeTracker and addon.TimeTracker.currentSession
    local character = addon.currentCharacter
    local manager = addon.TrackerManager
    local zone
    if world then
        if world.instanceName and manager:CanCollect("world", "instances") then zone = world.instanceName
        elseif world.zoneKey and manager:CanCollect("world", "zones") then zone = world.zoneName end
    end
    return {
        zone = zone,
        subzone = world and manager:CanCollect("world", "subzones") and world.subzoneName or nil,
        session = session and session.id or nil,
        level = character and character.level or nil,
    }
end

-- Merge one contribution. "latest" and "firstValue" use their own timestamps
-- so a rollup is identical whichever order the stored rows are visited in.
function journal:Merge(target, row)
    local values = target.values
    for metric, value in pairs(row.values) do
        if Finite(value) then
            local existing = values[metric]
            if maximum[metric] then
                values[metric] = math.max(existing or value, value)
            elseif minimum[metric] then
                values[metric] = math.min(existing or value, value)
            elseif metric == "latest" or metric == "balance" then
                local last = row.latestAt or row.last or row.at
                if not target.latestAt or last >= target.latestAt then
                    values[metric], target.latestAt = value, last
                end
            elseif metric == "firstValue" then
                local first = row.firstValueAt or row.at
                if not target.firstValueAt or first < target.firstValueAt then
                    values.firstValue, target.firstValueAt = value, first
                end
            else
                values[metric] = (existing or 0) + value
            end
        end
    end
    target.at = math.min(target.at or row.at, row.at)
    target.last = math.max(target.last or row.at, row.last or row.at)
end

local function Series(row)
    local context = row.context or {}
    return table.concat({row.section, row.key, context.zone or "",
        context.subzone or "", tostring(context.level or "")}, "\031")
end

function journal:Fold(data, row)
    local days = Table(Table(data.daily, row.category), row.day)
    local series = Series(row)
    local target = days[series]
    if not target then
        local context = row.context or {}
        target = {
            category = row.category, section = row.section, key = row.key,
            label = row.label, day = row.day, at = row.at, values = {},
            context = {zone = context.zone, subzone = context.subzone, level = context.level},
        }
        days[series] = target
    end
    self:Merge(target, row)
end

function journal:ArchiveNative(data, category, section, record)
    if type(record.startedAt) ~= "number" then return end
    local archive = Table(data, "archive")
    Table(archive, "daily")
    Table(archive, "details")
    local seconds = math.max(0, tonumber(record.durationSeconds) or 0)
    local context = {zone = record.zone, subzone = record.subzone, level = record.level}
    self:Fold(archive, {category = category, section = section,
        key = record.key or "sessions", label = record.name or "Observed sessions",
        day = addon:Day(record.startedAt), at = record.startedAt, last = record.endedAt,
        values = {seconds = seconds, count = 1, longest = seconds, shortest = seconds}, context = context})
end

function journal:Compact(data, category, cutoff, maxRows)
    local records = data.details[category]
    if type(records) ~= "table" then return end
    local kept = {}
    for index, row in ipairs(records) do
        if index <= #records - maxRows or row.day < cutoff then
            self:Fold(data, row)
        else
            kept[#kept + 1] = row
        end
    end
    data.details[category] = kept
end

function journal:Maintain()
    local data = self:Data()
    if not data then return end
    local settings = addon.Database.account.settings
    local days = tonumber(settings.detailDays) or 90
    local maxRows = tonumber(settings.detailLimit) or 400
    local cutoff = addon:Day(time() - days * 86400)
    for category in pairs(data.details) do self:Compact(data, category, cutoff, maxRows) end
    self.revision = self.revision + 1
end

function journal:Record(category, section, key, label, values, options)
    local manager = addon.TrackerManager
    if not manager:CanCollect(category, section) then return end
    local data = self:Data(nil, true)
    if not data then return end
    options = options or {}
    local at = options.at or time()
    local row = {
        category = category, section = section,
        key = addon:Text(tostring(key or section), 230) or section,
        label = addon:Text(label, 160) or section, at = at, day = addon:Day(at),
        values = values, context = options.context or self:Context(),
    }
    local settings = addon.Database.account.settings
    if options.detail and settings.detailMode[category] ~= "aggregate" then
        row.id = data.nextID
        row.note = addon:Text(options.note, 1600)
        row.points = options.points
        data.nextID = data.nextID + 1
        local list = Table(data.details, category)
        list[#list + 1] = row
        local cap = tonumber(settings.detailLimit) or 400
        if #list > cap + 25 then
            self:Compact(data, category, addon:Day(time() - settings.detailDays * 86400), cap)
        end
    else
        self:Fold(data, row)
    end
    self.revision = self.revision + 1
    addon.Database.character.updatedAt = at
    return row.id
end

function journal:Matches(row, filter)
    if filter.section and row.section ~= filter.section then return false end
    if filter.key and row.key ~= filter.key then return false end
    if filter.id and row.id ~= filter.id then return false end
    if filter.from and row.day < filter.from then return false end
    if filter.to and row.day > filter.to then return false end
    local context = row.context or {}
    if filter.session and context.session ~= filter.session then return false end
    if filter.zone and context.zone ~= filter.zone then return false end
    if filter.level and context.level ~= filter.level then return false end
    return true
end

function journal:Visit(data, filter, visitor)
    if not data then return end
    for category, days in pairs(data.daily or {}) do
        if not filter.detailOnly and (not filter.category or category == filter.category) then
            for day, rows in pairs(days) do
                if (not filter.from or day >= filter.from) and (not filter.to or day <= filter.to) then
                    for _, row in pairs(rows) do
                        if self:Matches(row, filter) then visitor(row) end
                    end
                end
            end
        end
    end
    for category, list in pairs(data.details or {}) do
        if not filter.category or category == filter.category then
            for _, row in ipairs(list) do
                if self:Matches(row, filter) then visitor(row) end
            end
        end
    end
end

function journal:Aggregate(data, filter, grouping)
    local output = {}
    self:Visit(data, filter, function(row)
        local key = grouping and grouping(row) or row.key
        if key then
            local target = output[key]
            if not target then
                target = {key = row.key, label = row.label, category = row.category,
                    section = row.section, day = row.day, values = {}, context = row.context}
                output[key] = target
            end
            self:Merge(target, row)
        end
    end)
    return output
end

-- Point/interval tracking for AFK, panels, group state and other timers.
function journal:Start(timer, category, section, key, label)
    if not addon.TrackerManager:CanCollect(category, section) then return end
    timer.category, timer.section, timer.key, timer.label = category, section, key, label
    timer.started, timer.at, timer.context = GetTime(), time(), self:Context()
end

function journal:Finish(timer, detail, note, metrics, endedAt)
    if not timer or not timer.started then return end
    local duration = math.max(0, (endedAt or GetTime()) - timer.started)
    if duration > 0 then
        local values = metrics or {}
        values.seconds = duration
        if values.count == 1 or values.sessions == 1 then
            local span = duration + (timer.previousSeconds or 0)
            values.longest, values.shortest = span, span
        end
        self:Record(timer.category, timer.section, timer.key, timer.label, values,
            {at = timer.at, context = timer.context, detail = detail, note = note})
    end
    timer.started = nil
    return duration
end

function journal:Split(timer)
    if not timer.started or (timer.context and timer.context.zone == self:Context().zone
        and addon:Day(timer.at) == addon:Day()) then return end
    local elapsed = self:Finish(timer)
    self:Start(timer, timer.category, timer.section, timer.key, timer.label)
    timer.previousSeconds = (timer.previousSeconds or 0) + (elapsed or 0)
end

function addon:InitializeJournal()
    self:On("PLAYER_LOGIN", function() journal:Maintain() end)
end
