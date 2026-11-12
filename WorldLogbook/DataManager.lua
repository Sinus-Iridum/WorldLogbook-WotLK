-- Scoped backups and data maintenance. The transfer format is data-only.
local addon = WorldLogbook
local J = addon.Journal
local D = {MAX_BYTES = 2400000}
addon.DataManager = D

local function Copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, field in pairs(value) do result[key] = Copy(field) end
    return result
end

local function Table(parent, key)
    if type(parent[key]) ~= "table" then parent[key] = {} end
    return parent[key]
end

local function Day(value)
    if type(value) ~= "string" or not value:match("^%d%d%d%d%-%d%d%-%d%d$") then return end
    local year, month, day = value:match("^(%d+)%-(%d+)%-(%d+)$")
    year, month, day = tonumber(year), tonumber(month), tonumber(day)
    local leap = year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0)
    local days = {31, leap and 29 or 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31}
    if year >= 1970 and year <= 2100 and days[month] and day >= 1 and day <= days[month] then return value end
end

function D:Filter(input)
    input = input or {}
    local result = {}
    for _, key in ipairs({"character", "category", "section", "key", "from", "to", "kind"}) do
        local value = input[key]
        if value ~= nil and value ~= "" then
            if type(value) ~= "string" or #value > 300 then return nil, "Invalid " .. key .. "." end
            result[key] = value
        end
    end
    if result.category and not addon.TrackerManager.definitionsByID[result.category] then return nil, "Unknown tracker." end
    if result.section and (not result.category or not J.sectionNames[result.category .. "/" .. result.section]) then
        return nil, "Unknown tracker section."
    end
    if (result.from and not Day(result.from)) or (result.to and not Day(result.to)) then
        return nil, "Dates must use YYYY-MM-DD."
    end
    if result.from and result.to and result.from > result.to then return nil, "End date precedes the start date." end
    if input.id ~= nil then
        result.id = tonumber(input.id)
        if not result.id or result.id < 1 or result.id % 1 ~= 0 then return nil, "Invalid record ID." end
    end
    if result.kind and result.kind ~= "journal" and result.kind ~= "session" and result.kind ~= "visit" then
        return nil, "Unknown record type."
    end
    if result.id and (not result.kind or not result.category) then return nil, "A record requires its tracker and type." end
    result.detailOnly = input.detailOnly == true
    return result
end

local function InDate(value, filter)
    if not filter.from and not filter.to then return true end
    if type(value) ~= "number" then return false end
    local day = addon:Day(value)
    return (not filter.from or day >= filter.from) and (not filter.to or day <= filter.to)
end

local function Category(filter, category)
    return not filter.category or filter.category == category
end

local function Section(filter, section)
    return not filter.section or filter.section == section
end

local function MatchNative(row, filter, kind)
    if filter.kind and filter.kind ~= kind then return false end
    if filter.id and row.id ~= filter.id then return false end
    if filter.key and tostring(row.key or row.id) ~= filter.key then return false end
    return InDate(row.startedAt, filter)
end

local function Whole(filter)
    return not (filter.category or filter.section or filter.key or filter.from or filter.to or filter.id or filter.detailOnly)
end

local function AllRows(filter)
    return not (filter.key or filter.from or filter.to or filter.id or filter.detailOnly)
end

local function LegacyOnly(filter)
    return filter.kind == "session" or filter.kind == "visit"
end

local function SumWorld(data)
    local total = 0
    for _, kind in ipairs({"zones", "instances"}) do
        for _, record in pairs(data[kind] or {}) do total = total + (tonumber(record.totalSeconds) or 0) end
    end
    data.totalTrackedSeconds = total
end

local function SyncWorld(character, data)
    if not data then character.worldSummary = nil; return end
    character.worldSummary = {zones = Copy(data.zones or {}), subzones = Copy(data.subzones or {}),
        instances = Copy(data.instances or {}), totalTrackedSeconds = data.totalTrackedSeconds or 0}
end

local function SyncTime(character, data)
    if not data or not data.serverTotalSeconds then character.playtime = {}; return end
    character.playtime = {totalSeconds = data.serverTotalSeconds, currentLevelSeconds = data.serverLevelSeconds,
        level = data.serverLevel, syncedAt = data.serverSyncedAt}
end

local function SelectArchive(data, filter)
    if not data.archive or filter.id then return end
    local result = {daily = {}, details = {}}
    J:Visit(data.archive, filter, function(row) J:Fold(result, row) end)
    return result
end

local function EraseArchive(data, filter, consume)
    if not data.archive or filter.detailOnly or filter.id then return end
    for category, days in pairs(data.archive.daily or {}) do
        if Category(filter, category) then
            for day, rows in pairs(days) do
                for key, row in pairs(rows) do
                    if J:Matches(row, filter) then
                        consume(row)
                        rows[key] = nil
                    end
                end
                if not next(rows) then days[day] = nil end
            end
        end
    end
end

local function UpdateWorldLongest(data, kind, key, previous)
    local aggregate = data[kind] and data[kind][key]
    if not aggregate then return end
    local longest = aggregate.archivedLongest or 0
    for _, visit in ipairs(data.visits or {}) do
        if visit.kind == kind and visit.key == key then longest = math.max(longest, visit.durationSeconds or 0) end
    end
    J:Visit(data.archive, {section = kind, key = key}, function(row)
        longest = math.max(longest, row.values.longest or 0)
    end)
    aggregate.longestVisitSeconds = math.max(longest, previous or 0)
end

local function RemoveTime(character, data, filter)
    if not data then
        if Section(filter, "playtime") and not filter.detailOnly and not filter.id and not filter.key
            and InDate(character.playtime and character.playtime.syncedAt, filter) then character.playtime = {} end
        return
    end
    if Section(filter, "playtime") and not filter.id and not filter.key and not filter.detailOnly then
        if InDate(data.serverSyncedAt, filter) then
            for _, field in ipairs({"serverTotalSeconds", "serverLevelSeconds", "serverSyncedAt", "serverLevel"}) do
                data[field] = nil
            end
            SyncTime(character, data)
        end
        for key, record in pairs(data.levelHistory or {}) do
            if InDate(record.lastServerSyncAt, filter) then data.levelHistory[key] = nil end
        end
    end
    if not Section(filter, "sessions") then return end
    local sessions = {}
    local total, count = data.totalObservedSeconds or 0, data.sessionCount or 0
    local longest, removedLongest = data.archivedLongest or 0, 0
    EraseArchive(data, filter, function(row)
        total, count = total - (row.values.seconds or 0), count - (row.values.count or 0)
        removedLongest = math.max(removedLongest, row.values.longest or 0)
    end)
    for _, row in ipairs(data.sessions or {}) do
        local duration = row.durationSeconds or 0
        if MatchNative(row, filter, "session") then
            if filter.detailOnly then
                J:ArchiveNative(data, "time", "sessions", row)
            else
                total, count = total - duration, count - 1
                removedLongest = math.max(removedLongest, duration)
            end
        else
            sessions[#sessions + 1] = row
            longest = math.max(longest, duration)
        end
    end
    J:Visit(data.archive, {category = "time", section = "sessions"}, function(row)
        longest = math.max(longest, row.values.longest or 0)
    end)
    if AllRows(filter) then
        total, count, longest, data.archivedLongest, data.archive = 0, 0, 0, nil, nil
    elseif filter.detailOnly or (data.longestSessionSeconds or 0) > removedLongest then
        longest = math.max(longest, data.longestSessionSeconds or 0)
    end
    data.sessions = sessions
    data.totalObservedSeconds, data.sessionCount, data.longestSessionSeconds = math.max(0, total), math.max(0, count), longest
end

local function RemoveWorld(character, data, filter)
    local summaryOnly = not data
    data = data or character.worldSummary
    if not data then return end
    local visits = {}
    local affected = {}
    local function Subtract(kind, key, seconds, count, longest)
        local aggregate = data[kind] and data[kind][key]
        if not aggregate then return end
        aggregate.totalSeconds = math.max(0, (aggregate.totalSeconds or 0) - seconds)
        aggregate.visitCount = math.max(0, (aggregate.visitCount or 0) - count)
        affected[kind] = affected[kind] or {}
        affected[kind][key] = math.max(affected[kind][key] or 0, longest)
    end
    EraseArchive(data, filter, function(row)
        Subtract(row.section, row.key, row.values.seconds or 0, row.values.count or 0, row.values.longest or 0)
    end)
    for _, row in ipairs(data.visits or {}) do
        if Section(filter, row.kind) and MatchNative(row, filter, "visit") then
            local aggregate = data[row.kind] and data[row.kind][row.key]
            if aggregate then
                local duration = row.durationSeconds or 0
                if filter.detailOnly then
                    J:ArchiveNative(data, "world", row.kind, row)
                else
                    Subtract(row.kind, row.key, duration, 1, duration)
                end
            end
        else
            visits[#visits + 1] = row
        end
    end
    if not summaryOnly then
        data.visits, data.lastVisitByKind = visits, {}
        for _, row in ipairs(visits) do data.lastVisitByKind[row.kind] = row.id end
    end
    for kind, rows in pairs(affected) do
        for key, removedLongest in pairs(rows) do
            local aggregate = data[kind][key]
            if aggregate.visitCount == 0 then
                data[kind][key] = nil
            else
                local old = aggregate.longestVisitSeconds or 0
                UpdateWorldLongest(data, kind, key, old > removedLongest and old or 0)
            end
        end
    end
    if not filter.id and not filter.from and not filter.to and not filter.detailOnly then
        for _, kind in ipairs({"zones", "subzones", "instances"}) do
            if Section(filter, kind) then
                if filter.key then
                    if data[kind] then data[kind][filter.key] = nil end
                else
                    data[kind] = {}
                end
            end
        end
    end
    SumWorld(data)
    if not summaryOnly then SyncWorld(character, data) end
end

function D:EraseCharacter(character, filter, legacy)
    local records = character.data and character.data.records
    if Category(filter, "time") and (not filter.kind or filter.kind == "session") then
        RemoveTime(character, records and records.time, filter)
    end
    if Category(filter, "world") and (not filter.kind or filter.kind == "visit") then
        RemoveWorld(character, records and records.world, filter)
    end
    local journal = records and records.journal
    if journal and not LegacyOnly(filter) then
        for category, list in pairs(journal.details or {}) do
            if Category(filter, category) then
                local kept = {}
                for _, row in ipairs(list) do
                    if J:Matches(row, filter) then
                        if filter.detailOnly then J:Fold(journal, row) end
                    else
                        kept[#kept + 1] = row
                    end
                end
                journal.details[category] = kept
            end
        end
        if not filter.detailOnly then
            for category, days in pairs(journal.daily or {}) do
                if Category(filter, category) then
                    for day, rows in pairs(days) do
                        for key, row in pairs(rows) do
                            if J:Matches(row, filter) then rows[key] = nil end
                        end
                        if not next(rows) then days[day] = nil end
                    end
                end
            end
        end
    end
    if not records and not legacy and (Category(filter, "time") or Category(filter, "world")) then
        if Whole(filter) then
            character.discardLegacy = true
            character.pendingLegacy = nil
        else
            local pending = Table(character, "pendingLegacy")
            pending[#pending + 1] = Copy(filter)
        end
    end
end

function D:ApplyLegacyOperations(character)
    for _, filter in ipairs(character.pendingLegacy or {}) do self:EraseCharacter(character, filter, true) end
end

function D:Count(character, filter)
    local count = 0
    if not LegacyOnly(filter) then J:Visit(J:Data(character), filter, function() count = count + 1 end) end
    local records = character.data and character.data.records or {}
    if Category(filter, "time") and Section(filter, "sessions") then
        if records.time then J:Visit(records.time.archive, filter, function() count = count + 1 end) end
        for _, row in ipairs(records.time and records.time.sessions or {}) do
            if MatchNative(row, filter, "session") then count = count + 1 end
        end
    end
    if Category(filter, "world") then
        if records.world then J:Visit(records.world.archive, filter, function() count = count + 1 end) end
        for _, row in ipairs(records.world and records.world.visits or {}) do
            if Section(filter, row.kind) and MatchNative(row, filter, "visit") then count = count + 1 end
        end
    end
    return count
end

function D:Preview(input)
    local filter, err = self:Filter(input)
    if not filter then return nil, err end
    local plan = {filter = filter, characters = 0, rows = 0, legacy = 0}
    for key, character in pairs(addon.Database.account.characters) do
        if type(character) == "table" and (not filter.character or key == filter.character) then
            plan.characters = plan.characters + 1
            plan.rows = plan.rows + self:Count(character, filter)
            if not character.data and not character.discardLegacy then plan.legacy = plan.legacy + 1 end
        end
    end
    if filter.character and plan.characters == 0 then return nil, "Character is unavailable." end
    return plan
end

function D:Erase(input)
    local plan, err = self:Preview(input)
    if not plan then return nil, err end
    local filter = plan.filter
    return addon.TrackerManager:WithCollectorsStopped(function()
        for key, character in pairs(addon.Database.account.characters) do
            if type(character) == "table" and (not filter.character or key == filter.character) then
                self:EraseCharacter(character, filter)
            end
        end
        if Whole(filter) and not filter.character then addon.Database.account.discardLegacy = true end
        J.revision = J.revision + 1
        return true
    end)
end

local function Number(value)
    return type(value) == "number" and value == value and math.abs(value) < 1e24
end

local function Checksum(value)
    local a, b = 1, 0
    for index = 1, #value do
        a = (a + value:byte(index)) % 65521
        b = (b + a) % 65521
    end
    return tostring(b * 65536 + a)
end

local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local alphabetIndex = {}
for index = 1, #alphabet do alphabetIndex[alphabet:sub(index, index)] = index - 1 end

local function ToClipboard(value)
    local chunks, block = {}, {}
    local function Char(index) return alphabet:sub(index + 1, index + 1) end
    for position = 1, #value, 3 do
        local a, b, c = value:byte(position, position + 2)
        local merged = a * 65536 + (b or 0) * 256 + (c or 0)
        block[#block + 1] = Char(math.floor(merged / 262144))
            .. Char(math.floor(merged / 4096) % 64)
            .. (b and Char(math.floor(merged / 64) % 64) or "=")
            .. (c and Char(merged % 64) or "=")
        if #block >= 1024 then chunks[#chunks + 1] = table.concat(block); block = {} end
    end
    chunks[#chunks + 1] = table.concat(block)
    return table.concat(chunks)
end

local function FromClipboard(value)
    if #value % 4 ~= 0 then return nil end
    local chunks, block = {}, {}
    for position = 1, #value, 4 do
        local a, b = alphabetIndex[value:sub(position, position)], alphabetIndex[value:sub(position + 1, position + 1)]
        local tail, last = value:sub(position + 2, position + 2), value:sub(position + 3, position + 3)
        local c, d = alphabetIndex[tail], alphabetIndex[last]
        if not a or not b or ((not c or not d) and position + 3 ~= #value)
            or (not c and (tail ~= "=" or last ~= "=")) or (not d and last ~= "=") then return nil end
        local merged = a * 262144 + b * 4096 + (c or 0) * 64 + (d or 0)
        block[#block + 1] = string.char(math.floor(merged / 65536))
        if c then block[#block + 1] = string.char(math.floor(merged / 256) % 256) end
        if d then block[#block + 1] = string.char(merged % 256) end
        if #block >= 3072 then chunks[#chunks + 1] = table.concat(block); block = {} end
    end
    chunks[#chunks + 1] = table.concat(block)
    return table.concat(chunks)
end

local function Encode(value, out, depth, budget)
    if depth > 22 then error("Backup nesting is too deep.", 0) end
    local kind = type(value)
    local function Put(text)
        budget.bytes = budget.bytes + #text
        if budget.bytes > math.floor(D.MAX_BYTES * 3 / 4) then error("Backup is too large. Select a character, page, or date range.", 0) end
        out[#out + 1] = text
    end
    if kind == "boolean" then
        Put(value and "T" or "F")
    elseif kind == "string" then
        if #value > 4096 then error("A backup field is too long.", 0) end
        Put("S" .. #value .. ":" .. value)
    elseif Number(value) then
        Put("N" .. string.format("%.17g", value) .. ";")
    elseif kind == "table" then
        local keys = {}
        for key in pairs(value) do keys[#keys + 1] = key end
        table.sort(keys, function(a, b)
            if type(a) == type(b) then return a < b end
            return type(a) < type(b)
        end)
        budget.fields = budget.fields + #keys
        if budget.fields > 180000 then error("Backup contains too many fields. Narrow the export scope.", 0) end
        Put("M" .. #keys .. ":")
        for _, key in ipairs(keys) do
            Encode(key, out, depth + 1, budget)
            Encode(value[key], out, depth + 1, budget)
        end
    else
        error("Unsupported backup field.", 0)
    end
end

local function Decode(text)
    local pos, fields = 1, 0
    local function ReadNumber(terminator, digits)
        local ending = text:find(terminator, pos, true)
        if not ending or ending - pos > 32 then error("Invalid backup number.", 0) end
        local token = text:sub(pos, ending - 1)
        pos = ending + 1
        if digits and not token:match("^%d+$") then error("Invalid backup length.", 0) end
        local value = tonumber(token)
        if not Number(value) then error("Invalid backup number.", 0) end
        return value
    end
    local function Read(depth)
        if depth > 22 or pos > #text then error("Incomplete or deeply nested backup.", 0) end
        local tag = text:sub(pos, pos)
        pos = pos + 1
        if tag == "T" then return true end
        if tag == "F" then return false end
        if tag == "N" then return ReadNumber(";") end
        if tag == "S" then
            local length = ReadNumber(":", true)
            if length > 4096 or pos + length - 1 > #text then error("Invalid backup text length.", 0) end
            local value = text:sub(pos, pos + length - 1)
            pos = pos + length
            return value
        end
        if tag ~= "M" then error("Unrecognized backup field.", 0) end
        local size = ReadNumber(":", true)
        fields = fields + size
        if fields > 180000 then error("Backup contains too many fields.", 0) end
        local result = {}
        for _ = 1, size do
            local key = Read(depth + 1)
            if (type(key) ~= "string" and not Number(key)) or result[key] ~= nil then
                error("Invalid or duplicate backup key.", 0)
            end
            result[key] = Read(depth + 1)
        end
        return result
    end
    local result = Read(1)
    if pos ~= #text + 1 then error("Unexpected text after the backup.", 0) end
    return result
end

local function ProjectTime(character, records, filter)
    local data = records.time
    if not data then return end
    local output = Copy(data)
    output.archive = Section(filter, "sessions") and SelectArchive(data, filter) or nil
    if not Section(filter, "playtime") or filter.id or filter.key or not InDate(data.serverSyncedAt, filter) then
        output.serverTotalSeconds, output.serverLevelSeconds, output.serverSyncedAt, output.serverLevel = nil, nil, nil, nil
        output.levelHistory = {}
    end
    if not Section(filter, "sessions") or not AllRows(filter) then
        output.sessions, output.totalObservedSeconds, output.sessionCount, output.longestSessionSeconds = {}, 0, 0, 0
        output.archivedLongest = nil
        if Section(filter, "sessions") then
            J:Visit(output.archive, filter, function(row)
                output.sessionCount = output.sessionCount + (row.values.count or 0)
                output.totalObservedSeconds = output.totalObservedSeconds + (row.values.seconds or 0)
                output.longestSessionSeconds = math.max(output.longestSessionSeconds, row.values.longest or 0)
            end)
            for _, row in ipairs(data.sessions or {}) do
                if MatchNative(row, filter, "session") then
                    output.sessions[#output.sessions + 1] = Copy(row)
                    output.sessionCount = output.sessionCount + 1
                    output.totalObservedSeconds = output.totalObservedSeconds + (row.durationSeconds or 0)
                    output.longestSessionSeconds = math.max(output.longestSessionSeconds, row.durationSeconds or 0)
                end
            end
        end
    end
    return output
end

local function ProjectWorld(records, filter)
    local data = records.world
    if not data then return end
    local output = {zones = {}, subzones = {}, instances = {}, visits = {},
        lastVisitByKind = {}, nextVisitID = data.nextVisitID or 1, archive = SelectArchive(data, filter)}
    for _, row in ipairs(data.visits or {}) do
        if Section(filter, row.kind) and MatchNative(row, filter, "visit") then
            output.visits[#output.visits + 1] = Copy(row)
            output.lastVisitByKind[row.kind] = row.id
        end
    end
    if not filter.id and not filter.from and not filter.to and not filter.detailOnly then
        for _, kind in ipairs({"zones", "subzones", "instances"}) do
            if Section(filter, kind) then
                for key, record in pairs(data[kind] or {}) do
                    if not filter.key or key == filter.key then output[kind][key] = Copy(record) end
                end
            end
        end
    else
        for _, row in ipairs(output.visits) do
            local map = output[row.kind]
            local record = map[row.key] or {key = row.key, name = row.name, zone = row.zone, subzone = row.subzone,
                instanceType = row.instanceType, difficultyName = row.difficultyName, difficultyIndex = row.difficultyIndex,
                totalSeconds = 0, visitCount = 0, longestVisitSeconds = 0}
            record.totalSeconds = record.totalSeconds + (row.durationSeconds or 0)
            record.visitCount = record.visitCount + 1
            record.longestVisitSeconds = math.max(record.longestVisitSeconds, row.durationSeconds or 0)
            record.firstVisitedAt = math.min(record.firstVisitedAt or row.startedAt, row.startedAt)
            record.lastVisitedAt = math.max(record.lastVisitedAt or row.startedAt, row.endedAt or row.startedAt)
            map[row.key] = record
        end
    end
    if filter.id or filter.from or filter.to or filter.detailOnly then
        J:Visit(output.archive, filter, function(row)
            local map = output[row.section]
            local record = map[row.key] or {key = row.key, name = row.label, zone = row.context and row.context.zone,
                totalSeconds = 0, visitCount = 0, longestVisitSeconds = 0}
            record.totalSeconds = record.totalSeconds + (row.values.seconds or 0)
            record.visitCount = record.visitCount + (row.values.count or 0)
            record.longestVisitSeconds = math.max(record.longestVisitSeconds, row.values.longest or 0)
            record.firstVisitedAt = math.min(record.firstVisitedAt or row.at, row.at)
            record.lastVisitedAt = math.max(record.lastVisitedAt or row.at, row.last or row.at)
            map[row.key] = record
        end)
    end
    SumWorld(output)
    return output
end

function D:Export(input)
    local filter, err = self:Filter(input)
    if not filter then return nil, err end
    filter.detailOnly = false
    local payload = {version = 2, scope = filter, characters = {}}
    if Whole(filter) and not filter.character then payload.settings = Copy(addon.Database.account.settings) end
    for key, character in pairs(addon.Database.account.characters) do
        if type(character) == "table" and (not filter.character or key == filter.character) then
            local result = {}
            for _, field in ipairs({"name", "realm", "class", "classFile", "race", "raceFile", "role", "level", "firstSeen", "lastSeen"}) do
                result[field] = character[field]
            end
            if character.data then
                local records = character.data.records or {}
                result.data = {schemaVersion = 4, createdAt = character.data.createdAt,
                    updatedAt = character.data.updatedAt, identity = Copy(character.data.identity or {}), records = {}}
                local output = result.data.records
                if Category(filter, "time") and (not filter.kind or filter.kind == "session") then
                    output.time = ProjectTime(character, records, filter)
                end
                if Category(filter, "world") and (not filter.kind or filter.kind == "visit") then
                    output.world = ProjectWorld(records, filter)
                end
                if not LegacyOnly(filter) then
                    local journal = {nextID = 1, daily = {}, details = {}}
                    J:Visit(records.journal, filter, function(row)
                        if row.id then
                            local list = Table(journal.details, row.category)
                            list[#list + 1] = Copy(row)
                            journal.nextID = math.max(journal.nextID, row.id + 1)
                        else
                            J:Fold(journal, row)
                        end
                    end)
                    output.journal = journal
                end
            elseif AllRows(filter) then
                if Category(filter, "time") and Section(filter, "playtime") then result.playtime = Copy(character.playtime) end
                if Category(filter, "world") then
                    local old = character.worldSummary
                    if old then
                        result.worldSummary = {}
                        for _, kind in ipairs({"zones", "subzones", "instances"}) do
                            if Section(filter, kind) then result.worldSummary[kind] = Copy(old[kind]) end
                        end
                        SumWorld(result.worldSummary)
                    end
                end
            end
            payload.characters[key] = result
        end
    end
    if not next(payload.characters) then return nil, "No known character matches the export scope." end
    local chunks = {}
    local ok, failure = pcall(Encode, payload, chunks, 0, {bytes = 0, fields = 0})
    if not ok then return nil, failure end
    local body = table.concat(chunks)
    return "WLOG2:" .. Checksum(body) .. ":" .. ToClipboard(body)
end

local function Expect(condition)
    if not condition then error("Backup contains an invalid record.", 0) end
end

local function NumericFields(data, names)
    for _, key in ipairs(names) do Expect(data[key] == nil or Number(data[key])) end
end

local function ValidateNative(data, world)
    if data == nil then return end
    Expect(type(data) == "table")
    NumericFields(data, {"serverTotalSeconds", "serverLevelSeconds", "serverSyncedAt", "serverLevel",
        "totalObservedSeconds", "sessionCount", "longestSessionSeconds", "nextSessionID", "totalTrackedSeconds", "nextVisitID", "archivedLongest"})
    local list = data[world and "visits" or "sessions"] or {}
    Expect(type(list) == "table" and #list <= 3000)
    local ids = {}
    for key, row in pairs(list) do
        Expect(type(key) == "number" and key >= 1 and key <= #list and key % 1 == 0)
        Expect(type(row) == "table" and Number(row.id) and row.id >= 1 and row.id % 1 == 0 and not ids[row.id])
        Expect(Number(row.startedAt) and row.startedAt >= 0 and row.startedAt < 4133980800)
        ids[row.id] = true
        NumericFields(row, {"durationSeconds", "endedAt", "mergedReloads"})
        NumericFields(row, {"session", "level"})
        if world then
            Expect(row.kind == "zones" or row.kind == "subzones" or row.kind == "instances")
            Expect(type(row.key) == "string" and type(row.name) == "string")
        end
        Expect(row.segments == nil or type(row.segments) == "table")
        for _, segment in pairs(row.segments or {}) do
            Expect(type(segment) == "table" and Number(segment.startedAt))
            NumericFields(segment, {"endedAt", "durationSeconds"})
        end
    end
    if world then
        for _, kind in ipairs({"zones", "subzones", "instances"}) do
            Expect(data[kind] == nil or type(data[kind]) == "table")
            for key, row in pairs(data[kind] or {}) do
                Expect(type(key) == "string" and type(row) == "table" and type(row.name) == "string")
                NumericFields(row, {"totalSeconds", "visitCount", "longestVisitSeconds", "firstVisitedAt", "lastVisitedAt"})
            end
        end
        Expect(data.lastVisitByKind == nil or type(data.lastVisitByKind) == "table")
    else
        Expect(data.levelHistory == nil or type(data.levelHistory) == "table")
        for _, row in pairs(data.levelHistory or {}) do
            Expect(type(row) == "table")
            NumericFields(row, {"latestServerSeconds", "lastServerSyncAt"})
        end
    end
end

local function ValidateJournal(data)
    if not data then return 0 end
    Expect(type(data) == "table" and type(data.daily) == "table" and type(data.details) == "table")
    local rows, ids = 0, {}
    local function Row(category, row, day, detail)
        Expect(type(row) == "table" and row.category == category and type(row.section) == "string"
            and J.sectionNames[category .. "/" .. row.section])
        Expect(type(row.key) == "string" and type(row.label) == "string"
            and Number(row.at) and row.at >= 0 and row.at < 4133980800 and Day(row.day)
            and (not day or row.day == day) and type(row.values) == "table")
        if detail then
            Expect(Number(row.id) and row.id >= 1 and row.id % 1 == 0 and not ids[row.id])
            ids[row.id] = true
        else
            Expect(row.id == nil)
        end
        NumericFields(row, {"last", "firstValueAt", "latestAt"})
        Expect(row.note == nil or type(row.note) == "string")
        if row.points ~= nil then
            Expect(detail and type(row.points) == "table")
            local count = 0
            for name, value in pairs(row.points) do
                count = count + 1
                Expect(count <= 250 and type(name) == "string" and #name <= 160 and Number(value))
            end
        end
        Expect(row.context == nil or type(row.context) == "table")
        local context = row.context or {}
        Expect((context.zone == nil or type(context.zone) == "string") and (context.subzone == nil or type(context.subzone) == "string"))
        NumericFields(context, {"session", "level"})
        for key, value in pairs(row.values) do Expect(type(key) == "string" and #key <= 48 and Number(value)) end
        rows = rows + 1
    end
    for category, days in pairs(data.daily) do
        Expect(type(category) == "string" and type(days) == "table")
        for day, values in pairs(days) do
            Expect(Day(day) and type(values) == "table")
            for _, row in pairs(values) do Row(category, row, day, false) end
        end
    end
    for category, list in pairs(data.details) do
        Expect(type(category) == "string" and type(list) == "table")
        for key, row in pairs(list) do
            Expect(type(key) == "number" and key >= 1 and key <= #list and key % 1 == 0)
            Row(category, row, nil, true)
        end
    end
    return rows
end

function D:InspectImport(text)
    if type(text) ~= "string" or #text > self.MAX_BYTES + 32 then return nil, "Backup is too large." end
    local checksum, printable = text:match("^%s*WLOG2:(%d+):([A-Za-z0-9+/=%s]+)$")
    local body = printable and FromClipboard((printable:gsub("%s", "")))
    if not body or Checksum(body) ~= checksum then return nil, "Invalid WorldLogbook backup or checksum." end
    local ok, payload, count, rows = pcall(function()
        local decoded = Decode(body)
        Expect(type(decoded) == "table" and decoded.version == 2 and type(decoded.scope) == "table"
            and type(decoded.characters) == "table" and next(decoded.characters))
        local filter = D:Filter(decoded.scope)
        Expect(filter)
        decoded.scope = filter
        local n, detailCount = 0, 0
        for key, entry in pairs(decoded.characters) do
            Expect(type(key) == "string" and #key <= 240 and (not filter.character or filter.character == key))
            Expect(type(entry) == "table")
            for _, field in ipairs({"name", "realm", "class", "classFile", "race", "raceFile", "role"}) do
                Expect(entry[field] == nil or type(entry[field]) == "string")
            end
            NumericFields(entry, {"level", "firstSeen", "lastSeen"})
            if entry.playtime then
                Expect(type(entry.playtime) == "table")
                NumericFields(entry.playtime, {"totalSeconds", "currentLevelSeconds", "level", "syncedAt"})
            end
            ValidateNative(entry.worldSummary, true)
            if entry.data then
                Expect(type(entry.data) == "table" and type(entry.data.records) == "table")
                Expect(entry.data.identity == nil or type(entry.data.identity) == "table")
                for category in pairs(entry.data.records) do
                    Expect(category == "time" or category == "world" or category == "journal")
                end
                NumericFields(entry.data, {"createdAt", "updatedAt"})
                ValidateNative(entry.data.records.time, false)
                ValidateNative(entry.data.records.world, true)
                for _, category in ipairs({"time", "world"}) do
                    local native = entry.data.records[category]
                    if native then ValidateJournal(native.archive) end
                end
                detailCount = detailCount + ValidateJournal(entry.data.records.journal)
            end
            n = n + 1
            Expect(n <= 250)
        end
        return decoded, n, detailCount
    end)
    if not ok then return nil, tostring(payload) end
    return {payload = payload, characters = count, rows = rows, text = text}
end

local function MergeNative(character, target, source, filter, world)
    if not source then return end
    if AllRows(filter) and not filter.section then
        target[world and "world" or "time"] = source
        if world then SyncWorld(character, source) else SyncTime(character, source) end
        return
    end
    local data = Table(target, world and "world" or "time")
    if source.archive then
        local archive = Table(data, "archive")
        Table(archive, "daily")
        Table(archive, "details")
        J:Visit(source.archive, filter, function(row) J:Fold(archive, row) end)
    end
    if world then
        local list = Table(data, "visits")
        local nextID = math.max(1, tonumber(data.nextVisitID) or 1)
        for _, visit in ipairs(source.visits or {}) do
            visit.id, visit.endReason = filter.id or nextID, "imported"
            nextID = math.max(nextID, visit.id + 1)
            list[#list + 1] = visit
        end
        data.nextVisitID = nextID
        table.sort(list, function(a, b) return a.startedAt < b.startedAt end)
        data.lastVisitByKind = {}
        for _, row in ipairs(list) do data.lastVisitByKind[row.kind] = row.id end
        for _, kind in ipairs({"zones", "subzones", "instances"}) do
            local map = Table(data, kind)
            for key, row in pairs(source[kind] or {}) do
                local previous = map[key]
                if previous then
                    row.totalSeconds = (row.totalSeconds or 0) + (previous.totalSeconds or 0)
                    row.visitCount = (row.visitCount or 0) + (previous.visitCount or 0)
                    row.longestVisitSeconds = math.max(row.longestVisitSeconds or 0, previous.longestVisitSeconds or 0)
                    row.firstVisitedAt = math.min(row.firstVisitedAt or math.huge, previous.firstVisitedAt or math.huge)
                    if row.firstVisitedAt == math.huge then row.firstVisitedAt = nil end
                    row.lastVisitedAt = math.max(row.lastVisitedAt or 0, previous.lastVisitedAt or 0)
                end
                map[key] = row
            end
        end
        SumWorld(data)
        SyncWorld(character, data)
    else
        if source.serverTotalSeconds then
            for _, key in ipairs({"serverTotalSeconds", "serverLevelSeconds", "serverSyncedAt", "serverLevel"}) do
                data[key] = source[key]
            end
            SyncTime(character, data)
        end
        for level, row in pairs(source.levelHistory or {}) do Table(data, "levelHistory")[level] = row end
        local list = Table(data, "sessions")
        local nextID = math.max(1, tonumber(data.nextSessionID) or 1)
        for _, session in ipairs(source.sessions or {}) do
            session.id, session.endReason = filter.id or nextID, "imported"
            nextID = math.max(nextID, session.id + 1)
            list[#list + 1] = session
        end
        data.nextSessionID = nextID
        table.sort(list, function(a, b) return a.startedAt < b.startedAt end)
        data.totalObservedSeconds = (data.totalObservedSeconds or 0) + (source.totalObservedSeconds or 0)
        data.sessionCount = (data.sessionCount or 0) + (source.sessionCount or 0)
        data.longestSessionSeconds = math.max(data.longestSessionSeconds or 0, source.longestSessionSeconds or 0)
    end
end

function D:Import(text)
    local plan, err = self:InspectImport(text)
    if not plan then return nil, err end
    local payload = plan.payload
    local filter = payload.scope
    return addon.TrackerManager:WithCollectorsStopped(function()
        local registry = addon.Database.account.characters
        local updates = {}
        for key, incoming in pairs(payload.characters) do
            local target = Copy(registry[key] or {})
            if incoming.data then self:EraseCharacter(target, filter) end
            for _, field in ipairs({"name", "realm", "class", "classFile", "race", "raceFile", "role", "level", "firstSeen", "lastSeen"}) do
                if incoming[field] ~= nil then target[field] = incoming[field] end
            end
            if incoming.data then
                target.data = target.data or {schemaVersion = 4, records = {}, identity = incoming.data.identity or {}}
                local records = Table(target.data, "records")
                local source = incoming.data.records
                target.data.createdAt = target.data.createdAt or incoming.data.createdAt
                if Category(filter, "time") and (not filter.kind or filter.kind == "session") then
                    MergeNative(target, records, source.time, filter, false)
                end
                if Category(filter, "world") and (not filter.kind or filter.kind == "visit") then
                    MergeNative(target, records, source.world, filter, true)
                end
                if source.journal then
                    local journal = Table(records, "journal")
                    Table(journal, "daily")
                    Table(journal, "details")
                    journal.nextID = math.max(1, tonumber(journal.nextID) or 1)
                    J:Visit(source.journal, filter, function(row)
                        if row.id then
                            row.id = filter.id or journal.nextID
                            journal.nextID = math.max(journal.nextID, row.id + 1)
                            local list = Table(journal.details, row.category)
                            list[#list + 1] = row
                        else
                            J:Fold(journal, row)
                        end
                    end)
                end
            elseif not target.data then
                if incoming.playtime then target.playtime = incoming.playtime end
                if incoming.worldSummary then target.worldSummary = incoming.worldSummary end
            end
            updates[key] = target
        end
        for key, character in pairs(updates) do registry[key] = character end
        local active = registry[addon.characterKey]
        if active then
            addon.currentCharacter = active
            if active.data then addon.Database.character = active.data end
        end
        if Whole(filter) and not filter.character and type(payload.settings) == "table" then
            local current = addon.Database.account.settings
            for _, key in ipairs({"idleSeconds", "movementInterval", "statInterval", "detailDays", "detailLimit",
                "uiScale", "landingPage", "theme", "trackers", "signals", "detailMode", "sections", "hiddenCards", "cardOffset"}) do
                if payload.settings[key] ~= nil then current[key] = payload.settings[key] end
            end
            addon:NormalizeSettings(current)
        end
        J:Maintain()
        return true
    end)
end

function D:ResetSettings()
    return addon.TrackerManager:WithCollectorsStopped(function()
        local settings = addon.Database.account.settings
        local paused = settings.trackingPaused
        for key in pairs(settings) do settings[key] = nil end
        settings.trackingPaused = paused
        addon:NormalizeSettings(settings)
        return true
    end)
end

function addon:InitializeDataManager()
    self:On("PLAYER_LOGOUT", function() J:Maintain() end)
    self.Runtime:Every("journal retention", 300, function() J:Maintain() end)
end
