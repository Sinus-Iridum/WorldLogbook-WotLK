-- WorldLogbook World & Instance Tracker
-- WoW 3.3.5a / Lua 5.1 compatible.
-- Records zone, subzone and instance durations without storing coordinates.

local addon = WorldLogbook
local RELOAD_MERGE_WINDOW = 30
local MAX_LOCATION_VISITS = 360

local tracker = {
    geography = {},
    continents = {},
    loggedIn = false,
    insideWorld = false,
    active = {
        zones = nil,
        subzones = nil,
        instances = nil,
    },
    currentSnapshot = nil,
    pendingCaptureReason = nil,
    pendingCaptureElapsed = 0,
}

addon.WorldTracker = tracker

-- ZONE_CHANGED_NEW_AREA can fire before the location APIs have updated. Defer the
-- snapshot briefly so we record the destination rather than the zone just left.
local captureFrame = CreateFrame("Frame")
captureFrame:Hide()
captureFrame:SetScript("OnUpdate", function(_, elapsed)
    if not tracker.pendingCaptureReason then
        return
    end
    tracker.pendingCaptureElapsed = tracker.pendingCaptureElapsed + elapsed
    if tracker.pendingCaptureElapsed >= 0.20 then
        local reason = tracker.pendingCaptureReason
        tracker.pendingCaptureReason = nil
        tracker.pendingCaptureElapsed = 0
        captureFrame:Hide()
        tracker:CaptureLocation(reason)
    end
end)

local DIMENSIONS = {"zones", "subzones", "instances"}

local function EnsureTable(parent, key)
    if type(parent[key]) ~= "table" then
        parent[key] = {}
    end
    return parent[key]
end

local function CleanText(value)
    if type(value) ~= "string" then
        return nil
    end
    value = string.match(value, "^%s*(.-)%s*$") or ""
    if value == "" then
        return nil
    end
    return value
end

local function SafeTextFunction(fn)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, value = pcall(fn)
    if ok then
        return CleanText(value)
    end
    return nil
end

local function CountEntries(values)
    local count = 0
    if type(values) == "table" then
        for _ in pairs(values) do
            count = count + 1
        end
    end
    return count
end

local function SumVisits(values)
    local total = 0
    if type(values) == "table" then
        local _, record
        for _, record in pairs(values) do
            if type(record) == "table" then
                total = total + (tonumber(record.visitCount) or 0)
            end
        end
    end
    return total
end

local function EnsureAggregate(map, key, meta)
    local record = map[key]
    if type(record) ~= "table" then
        record = {
            key = key,
            name = meta.name,
            zone = meta.zone,
            subzone = meta.subzone,
            instanceType = meta.instanceType,
            difficultyIndex = meta.difficultyIndex,
            difficultyName = meta.difficultyName,
            maxPlayers = meta.maxPlayers,
            totalSeconds = 0,
            visitCount = 0,
            longestVisitSeconds = 0,
            firstVisitedAt = nil,
            lastVisitedAt = nil,
        }
        map[key] = record
    else
        record.name = record.name or meta.name
        record.zone = record.zone or meta.zone
        record.subzone = record.subzone or meta.subzone
        record.instanceType = record.instanceType or meta.instanceType
        record.difficultyIndex = record.difficultyIndex or meta.difficultyIndex
        record.difficultyName = record.difficultyName or meta.difficultyName
        record.maxPlayers = record.maxPlayers or meta.maxPlayers
        record.totalSeconds = tonumber(record.totalSeconds) or 0
        record.visitCount = tonumber(record.visitCount) or 0
        record.longestVisitSeconds = tonumber(record.longestVisitSeconds) or 0
    end
    return record
end

local function FindVisit(visits, id, kind)
    if not id or type(visits) ~= "table" then
        return nil
    end
    local index, visit
    for index = #visits, 1, -1 do
        visit = visits[index]
        if visit and visit.id == id and visit.kind == kind then
            return visit
        end
    end
    return nil
end

local function GetMetadata(snapshot, kind)
    if kind == "zones" then
        return {
            name = snapshot.zoneName,
            zone = snapshot.zoneName,
        }
    elseif kind == "subzones" then
        return {
            name = snapshot.subzoneName,
            zone = snapshot.zoneName,
            subzone = snapshot.subzoneName,
        }
    elseif kind == "instances" then
        return {
            name = snapshot.instanceName,
            zone = snapshot.zoneName,
            subzone = snapshot.subzoneName,
            instanceType = snapshot.instanceType,
            difficultyIndex = snapshot.difficultyIndex,
            difficultyName = snapshot.difficultyName,
            maxPlayers = snapshot.maxPlayers,
        }
    end
    return {name = "Unknown"}
end

local function GetSnapshot()
    local zoneName = SafeTextFunction(GetRealZoneText) or SafeTextFunction(GetZoneText)
    if not zoneName then
        return nil
    end

    local subzoneName = SafeTextFunction(GetSubZoneText)
    if subzoneName == zoneName then
        subzoneName = nil
    end

    local instanceName
    local instanceType = "none"
    local difficultyIndex = 0
    local difficultyName
    local maxPlayers

    if type(GetInstanceInfo) == "function" then
        local ok, name, kind, difficulty, difficultyLabel, playerLimit = pcall(GetInstanceInfo)
        if ok then
            instanceName = CleanText(name)
            instanceType = CleanText(kind) or "none"
            difficultyIndex = tonumber(difficulty) or 0
            difficultyName = CleanText(difficultyLabel)
            maxPlayers = tonumber(playerLimit)
        end
    end

    local snapshot = {
        zoneName = zoneName,
        -- In an instance, GetRealZoneText() resolves to the instance name. Keep that
        -- duration in the instance dimension rather than polluting outdoor zone rankings.
        zoneKey = instanceType == "none" and zoneName or nil,
        subzoneName = subzoneName,
        instanceName = nil,
        instanceType = instanceType,
        difficultyIndex = difficultyIndex,
        difficultyName = difficultyName,
        maxPlayers = maxPlayers,
    }

    if subzoneName then
        snapshot.subzoneKey = zoneName .. "\001" .. subzoneName
    end

    if instanceType ~= "none" and not instanceName then return nil end
    if instanceType ~= "none" and instanceName then
        snapshot.instanceName = instanceName
        snapshot.instanceKey = instanceName .. "\001" .. instanceType .. "\001" .. tostring(difficultyIndex)
    end

    return snapshot
end

function tracker:GetData()
    if not addon.Database or not addon.Database.character then
        return nil
    end

    local records = EnsureTable(addon.Database.character, "records")
    local data = EnsureTable(records, "world")
    EnsureTable(data, "zones")
    EnsureTable(data, "subzones")
    EnsureTable(data, "instances")
    EnsureTable(data, "visits")
    EnsureTable(data, "lastVisitByKind")
    data.totalTrackedSeconds = tonumber(data.totalTrackedSeconds) or 0
    data.nextVisitID = tonumber(data.nextVisitID) or 1
    return data
end

function tracker:GetAccountSummary()
    local character = addon.currentCharacter
    if type(character) ~= "table" then
        return nil
    end
    local summary = EnsureTable(character, "worldSummary")
    EnsureTable(summary, "zones")
    EnsureTable(summary, "subzones")
    EnsureTable(summary, "instances")
    summary.totalTrackedSeconds = tonumber(summary.totalTrackedSeconds) or 0
    return summary
end

function tracker:GetActiveElapsed(kind)
    local active = self.active[kind]
    if not active or not active.segmentStartUptime then
        return 0
    end
    local elapsed = GetTime() - active.segmentStartUptime
    if elapsed < 0 then elapsed = 0 end
    return elapsed
end

function tracker:GetVisitDuration(kind)
    local active = self.active[kind]
    if not active or not active.visit then
        return 0
    end
    return (tonumber(active.visit.durationSeconds) or 0) + self:GetActiveElapsed(kind)
end

function tracker:StartDimension(kind, key, meta, reason)
    if not key then
        return false
    end

    local data = self:GetData()
    if not data then
        return false
    end

    local now = time()
    local map = EnsureTable(data, kind)
    local aggregate = EnsureAggregate(map, key, meta)
    local accountSummary = self:GetAccountSummary()
    local accountAggregate
    if accountSummary then
        accountAggregate = EnsureAggregate(EnsureTable(accountSummary, kind), key, meta)
    end

    local previousID = data.lastVisitByKind[kind]
    local previous = FindVisit(data.visits, previousID, kind)
    local visit
    local resumed = false

    if previous and previous.key == key and previous.endedAt
        and (previous.endReason == "logout_or_reload" or previous.endReason == "world_transition"
            or previous.endReason == "maintenance")
        and (now - previous.endedAt) >= 0 and (now - previous.endedAt) <= RELOAD_MERGE_WINDOW then
        visit = previous
        if type(visit.segments) ~= "table" then
            visit.segments = {{
                startedAt = visit.startedAt,
                endedAt = visit.endedAt,
                durationSeconds = tonumber(visit.durationSeconds) or 0,
            }}
        end
        table.insert(visit.segments, {startedAt = now, durationSeconds = 0})
        visit.endedAt = nil
        visit.endReason = nil
        visit.lastResumedAt = now
        visit.mergedReloads = (tonumber(visit.mergedReloads) or 0) + 1
        resumed = true
    else
        visit = {
            id = data.nextVisitID,
            kind = kind,
            key = key,
            name = meta.name,
            zone = meta.zone,
            subzone = meta.subzone,
            instanceType = meta.instanceType,
            difficultyIndex = meta.difficultyIndex,
            difficultyName = meta.difficultyName,
            maxPlayers = meta.maxPlayers,
            startedAt = now,
            session = addon.TimeTracker.currentSession and addon.TimeTracker.currentSession.id,
            level = addon.currentCharacter and addon.currentCharacter.level,
            durationSeconds = 0,
            segments = {{startedAt = now, durationSeconds = 0}},
            startReason = reason or "location_detected",
        }
        data.nextVisitID = data.nextVisitID + 1
        table.insert(data.visits, visit)
        if #data.visits > MAX_LOCATION_VISITS then
            for index, stored in ipairs(data.visits) do
                if stored.endedAt then
                    addon.Journal:ArchiveNative(data, "world", stored.kind, stored)
                    table.remove(data.visits, index)
                    break
                end
            end
        end
        aggregate.visitCount = (tonumber(aggregate.visitCount) or 0) + 1
        if accountAggregate then
            accountAggregate.visitCount = (tonumber(accountAggregate.visitCount) or 0) + 1
        end
        aggregate.firstVisitedAt = aggregate.firstVisitedAt or now
        if accountAggregate then
            accountAggregate.firstVisitedAt = accountAggregate.firstVisitedAt or now
        end
    end

    -- Repair a missing aggregate count if a saved visit is resumed after partial data loss.
    if aggregate.visitCount < 1 then aggregate.visitCount = 1 end
    if accountAggregate and accountAggregate.visitCount < 1 then accountAggregate.visitCount = 1 end

    aggregate.lastVisitedAt = now
    if accountAggregate then
        accountAggregate.lastVisitedAt = now
    end

    data.lastVisitByKind[kind] = visit.id
    data.updatedAt = now

    self.active[kind] = {
        key = key,
        visit = visit,
        aggregate = aggregate,
        accountAggregate = accountAggregate,
        segmentStartUptime = GetTime(),
        segment = visit.segments[#visit.segments],
    }

    return true, resumed
end

function tracker:EndDimension(kind, reason)
    local active = self.active[kind]
    if not active then
        return false
    end

    local data = self:GetData()
    local now = time()
    local elapsed = self:GetActiveElapsed(kind)
    local visit = active.visit
    local segment = active.segment

    if segment then
        segment.endedAt = now
        segment.durationSeconds = elapsed
    end

    visit.durationSeconds = (tonumber(visit.durationSeconds) or 0) + elapsed
    visit.endedAt = now
    visit.endReason = reason or "unknown"
    visit.lastUpdatedAt = now

    local aggregate = active.aggregate
    if aggregate then
        aggregate.totalSeconds = (tonumber(aggregate.totalSeconds) or 0) + elapsed
        aggregate.longestVisitSeconds = math.max(
            tonumber(aggregate.longestVisitSeconds) or 0,
            tonumber(visit.durationSeconds) or 0
        )
        aggregate.lastVisitedAt = now
    end

    local accountAggregate = active.accountAggregate
    if accountAggregate then
        accountAggregate.totalSeconds = (tonumber(accountAggregate.totalSeconds) or 0) + elapsed
        accountAggregate.longestVisitSeconds = math.max(
            tonumber(accountAggregate.longestVisitSeconds) or 0,
            tonumber(visit.durationSeconds) or 0
        )
        accountAggregate.lastVisitedAt = now
    end

    if data then
        if kind == "zones" or kind == "instances" then
            data.totalTrackedSeconds = (tonumber(data.totalTrackedSeconds) or 0) + elapsed
        end
        data.updatedAt = now
    end

    local accountSummary = self:GetAccountSummary()
    if accountSummary then
        if kind == "zones" or kind == "instances" then
            accountSummary.totalTrackedSeconds = (tonumber(accountSummary.totalTrackedSeconds) or 0) + elapsed
        end
        accountSummary.updatedAt = now
    end

    self.active[kind] = nil
    return true
end

function tracker:LoadContinents()
    if type(GetMapContinents) ~= "function" or type(GetMapZones) ~= "function" then return end
    local result = {pcall(GetMapContinents)}
    if not result[1] then return end
    for index = 2, #result do
        local continent = addon:Text(result[index], 100)
        local zones = {pcall(GetMapZones, index - 1)}
        if continent and zones[1] then
            for i = 2, #zones do
                local name = addon:Text(zones[i], 150)
                if name then
                    if self.continents[name] == nil then self.continents[name] = continent
                    elseif self.continents[name] ~= continent then self.continents[name] = false end
                end
            end
        end
    end
end

function tracker:UpdateGeography()
    local snapshot = self.currentSnapshot
    local J = addon.Journal
    local continent = snapshot and snapshot.zoneKey and self.continents[snapshot.zoneName]
    local sanctuary = snapshot and snapshot.zoneKey and addon:API("GetZonePVPInfo") == "sanctuary"
    local resting = snapshot and snapshot.zoneKey and addon:API("IsResting")
    local area = (sanctuary or resting) and (snapshot.subzoneName or snapshot.zoneName) or nil
    local key = area and (snapshot.zoneName .. "/" .. area)
    for _, entry in ipairs({{"continents", continent, continent}, {"restAreas", key, area}}) do
        local section, value, label = entry[1], entry[2], entry[3]
        if not addon.TrackerManager:CanCollect("world", section) then value = nil end
        local old = self.geography[section]
        if old and old.key ~= value then
            J:Finish(old, false, nil, {count = 1})
            self.geography[section] = nil
        end
        if value then
            local timer = self.geography[section]
            if timer then J:Split(timer)
            else
                timer = {}
                J:Start(timer, "world", section, value, label)
                self.geography[section] = timer
            end
        end
    end
end

function tracker:BeforeSettingsChanged()
    for section, timer in pairs(self.geography) do
        addon.Journal:Finish(timer, false, nil, {count = 1})
        self.geography[section] = nil
    end
end

function tracker:EndAll(reason)
    self:BeforeSettingsChanged()
    self:EndDimension("instances", reason)
    self:EndDimension("subzones", reason)
    self:EndDimension("zones", reason)
    self.currentSnapshot = nil
end

function tracker:CaptureLocation(reason)
    if not self.insideWorld or not addon.TrackerManager:CanCollect("world") then
        return false
    end

    if not addon.currentCharacter and addon.RegisterCurrentCharacter then
        addon:RegisterCurrentCharacter()
    end

    local snapshot = GetSnapshot()
    if not snapshot then
        self:EndAll("location_unavailable")
        addon.Runtime:After("location-retry", 0.6, function()
            self:CaptureLocation("location_retry")
        end)
        return false
    end
    addon.Runtime:Cancel("location-retry")

    local desired = {
        zones = {
            key = snapshot.zoneKey,
            meta = GetMetadata(snapshot, "zones"),
        },
        subzones = {
            key = snapshot.subzoneKey,
            meta = GetMetadata(snapshot, "subzones"),
        },
        instances = {
            key = snapshot.instanceKey,
            meta = GetMetadata(snapshot, "instances"),
        },
    }

    local index
    for index = 1, #DIMENSIONS do
        local kind = DIMENSIONS[index]
        local current = self.active[kind]
        local target = desired[kind]
        local targetKey = addon.TrackerManager:CanCollect("world", kind) and target.key or nil

        if current and current.key ~= targetKey then
            self:EndDimension(kind, "location_change")
            current = nil
        end

        if targetKey and not current then
            self:StartDimension(kind, targetKey, target.meta, reason)
        end
    end

    local previous = self.currentSnapshot
    self.currentSnapshot = snapshot
    self:UpdateGeography()
    if addon.ActivityTracker then addon.ActivityTracker:LocationChanged(previous) end
    if addon.RefreshWorldUI then
        addon:RefreshWorldUI()
    end
    return true
end

function tracker:ScheduleCapture(reason)
    if not self.insideWorld or not addon.TrackerManager:CanCollect("world") then
        return false
    end
    self.pendingCaptureReason = reason or "location_event"
    self.pendingCaptureElapsed = 0
    captureFrame:Show()
    return true
end

function tracker:OnLogin()
    self.loggedIn = true
    self:LoadContinents()
end

function tracker:OnEnteringWorld()
    -- PLAYER_ENTERING_WORLD also covers zoning and UI reloads. Defer the snapshot briefly
    -- because the zone/instance APIs may still describe the location just left.
    self.loggedIn = true
    self.insideWorld = true
    self:ScheduleCapture("entering_world")
end

function tracker:StopCapturing(reason)
    self.insideWorld = false
    addon.Runtime:Cancel("location-retry")
    self.pendingCaptureReason = nil
    self.pendingCaptureElapsed = 0
    captureFrame:Hide()
    self:EndAll(reason)
    if addon.RefreshWorldUI then
        addon:RefreshWorldUI()
    end
end

function tracker:OnLogout()
    self:StopCapturing("logout_or_reload")
    self.loggedIn = false
end

function tracker:OnSettingsChanged()
    if not self.loggedIn then
        return
    end
    if addon.TrackerManager:CanCollect("world") then
        self:CaptureLocation("tracking_enabled")
    else
        local reason = addon.TrackerManager.suspendDepth > 0 and "maintenance"
            or (addon.TrackerManager:IsPaused() and "global_pause" or "tracking_disabled")
        addon.Runtime:Cancel("location-retry")
        self.pendingCaptureReason = nil
        self.pendingCaptureElapsed = 0
        captureFrame:Hide()
        self:EndAll(reason)
        if addon.RefreshWorldUI then
            addon:RefreshWorldUI()
        end
    end
end

local function CopyAggregate(record, extraSeconds)
    local copy = {
        key = record.key,
        name = record.name,
        zone = record.zone,
        subzone = record.subzone,
        instanceType = record.instanceType,
        difficultyIndex = record.difficultyIndex,
        difficultyName = record.difficultyName,
        maxPlayers = record.maxPlayers,
        totalSeconds = (tonumber(record.totalSeconds) or 0) + (extraSeconds or 0),
        visitCount = tonumber(record.visitCount) or 0,
        longestVisitSeconds = tonumber(record.longestVisitSeconds) or 0,
        firstVisitedAt = record.firstVisitedAt,
        lastVisitedAt = record.lastVisitedAt,
    }
    return copy
end

function tracker:GetTop(kind, limit, scope)
    local data = self:GetData()
    local resultByKey = {}
    local current = self.active[kind]

    if scope == "account" then
        local characters = addon.Database and addon.Database.account and addon.Database.account.characters
        if type(characters) == "table" then
            local _, character
            for _, character in pairs(characters) do
                local summary = type(character) == "table" and character.worldSummary or nil
                local values = type(summary) == "table" and summary[kind] or nil
                if type(values) == "table" then
                    local key, record
                    for key, record in pairs(values) do
                        if type(record) == "table" then
                            local target = resultByKey[key]
                            if not target then
                                target = CopyAggregate(record, 0)
                                resultByKey[key] = target
                            else
                                target.totalSeconds = target.totalSeconds + (tonumber(record.totalSeconds) or 0)
                                target.visitCount = target.visitCount + (tonumber(record.visitCount) or 0)
                                target.longestVisitSeconds = math.max(target.longestVisitSeconds, tonumber(record.longestVisitSeconds) or 0)
                                if record.firstVisitedAt and (not target.firstVisitedAt or record.firstVisitedAt < target.firstVisitedAt) then
                                    target.firstVisitedAt = record.firstVisitedAt
                                end
                                if record.lastVisitedAt and (not target.lastVisitedAt or record.lastVisitedAt > target.lastVisitedAt) then
                                    target.lastVisitedAt = record.lastVisitedAt
                                end
                            end
                        end
                    end
                end
            end
        end
    elseif data then
        local values = data[kind]
        if type(values) == "table" then
            local key, record
            for key, record in pairs(values) do
                if type(record) == "table" then
                    resultByKey[key] = CopyAggregate(record, 0)
                end
            end
        end
    end

    if current and current.key and resultByKey[current.key] then
        local active = resultByKey[current.key]
        active.totalSeconds = active.totalSeconds + self:GetActiveElapsed(kind)
        active.longestVisitSeconds = math.max(active.longestVisitSeconds, self:GetVisitDuration(kind))
    end

    local result = {}
    local _, record
    for _, record in pairs(resultByKey) do
        table.insert(result, record)
    end
    table.sort(result, function(a, b)
        if a.totalSeconds == b.totalSeconds then
            return tostring(a.name or "") < tostring(b.name or "")
        end
        return a.totalSeconds > b.totalSeconds
    end)

    local maximum = tonumber(limit) or 10
    while #result > maximum do
        table.remove(result)
    end
    return result
end

function tracker:GetStats(scope)
    local zones, subzones, instances
    local totalLocationSeconds = 0
    local totalInstanceSeconds = 0

    if scope == "account" then
        zones = self:GetTop("zones", 100000, "account")
        subzones = self:GetTop("subzones", 100000, "account")
        instances = self:GetTop("instances", 100000, "account")
        local characters = addon.Database and addon.Database.account and addon.Database.account.characters
        if type(characters) == "table" then
            local _, character
            for _, character in pairs(characters) do
                local summary = type(character) == "table" and character.worldSummary or nil
                if type(summary) == "table" then
                    totalLocationSeconds = totalLocationSeconds + (tonumber(summary.totalTrackedSeconds) or 0)
                end
            end
        end
    else
        local data = self:GetData()
        zones = self:GetTop("zones", 100000, "character")
        subzones = self:GetTop("subzones", 100000, "character")
        instances = self:GetTop("instances", 100000, "character")
        totalLocationSeconds = data and (tonumber(data.totalTrackedSeconds) or 0) or 0
    end

    local index
    for index = 1, #instances do
        totalInstanceSeconds = totalInstanceSeconds + (tonumber(instances[index].totalSeconds) or 0)
    end

    if self.active.zones then
        totalLocationSeconds = totalLocationSeconds + self:GetActiveElapsed("zones")
    end
    if self.active.instances then
        totalLocationSeconds = totalLocationSeconds + self:GetActiveElapsed("instances")
    end

    return {
        zoneCount = #zones,
        subzoneCount = #subzones,
        instanceCount = #instances,
        zoneVisits = SumVisits(zones),
        subzoneVisits = SumVisits(subzones),
        instanceVisits = SumVisits(instances),
        totalTrackedSeconds = totalLocationSeconds,
        totalInstanceSeconds = totalInstanceSeconds,
    }
end

function tracker:GetCurrentLocation()
    local snapshot = self.currentSnapshot
    if not snapshot then
        return nil
    end
    local name = snapshot.instanceName or snapshot.subzoneName or snapshot.zoneName
    return {
        name = name,
        zone = snapshot.zoneName,
        subzone = snapshot.subzoneName,
        instanceName = snapshot.instanceName,
        instanceType = snapshot.instanceType,
        difficultyIndex = snapshot.difficultyIndex,
        difficultyName = snapshot.difficultyName,
        zoneSeconds = self:GetVisitDuration("zones"),
        subzoneSeconds = self:GetVisitDuration("subzones"),
        instanceSeconds = self:GetVisitDuration("instances"),
    }
end

function tracker:GetRecentVisits(limit)
    local data = self:GetData()
    local result = {}
    if not data or type(data.visits) ~= "table" then
        return result
    end

    local index, visit
    for index = 1, #data.visits do
        visit = data.visits[index]
        if visit then
            local copy = {
                id = visit.id,
                kind = visit.kind,
                name = visit.name,
                zone = visit.zone,
                subzone = visit.subzone,
                instanceType = visit.instanceType,
                difficultyName = visit.difficultyName,
                startedAt = visit.startedAt,
                endedAt = visit.endedAt,
                durationSeconds = tonumber(visit.durationSeconds) or 0,
                endReason = visit.endReason,
            }
            local kind = visit.kind
            local active = kind and self.active[kind]
            if active and active.visit == visit then
                copy.durationSeconds = copy.durationSeconds + self:GetActiveElapsed(kind)
                copy.endedAt = nil
            end
            table.insert(result, copy)
        end
    end

    table.sort(result, function(a, b)
        return (tonumber(a.startedAt) or 0) < (tonumber(b.startedAt) or 0)
    end)

    local maximum = tonumber(limit) or 10
    while #result > maximum do
        table.remove(result, 1)
    end
    return result
end

function addon:InitializeWorldTracker()
    self.Journal:Define("world", {{"zones", "Outdoor zones"}, {"subzones", "Subzones"}, {"instances", "Instances"},
        {"continents", "Continents"}, {"restAreas", "Resting areas and sanctuaries"}})
    self.TrackerManager:RegisterTracker("world", tracker)

    self:On("PLAYER_LOGIN", function()
        tracker:OnLogin()
    end)
    self:On("PLAYER_ENTERING_WORLD", function()
        tracker:OnEnteringWorld()
    end)
    self:On("ZONE_CHANGED", function()
        tracker:ScheduleCapture("zone_changed")
    end)
    self:On("ZONE_CHANGED_INDOORS", function()
        tracker:ScheduleCapture("subzone_changed")
    end)
    self:On("ZONE_CHANGED_NEW_AREA", function()
        tracker:ScheduleCapture("new_area")
    end)
    self:On("PLAYER_UPDATE_RESTING", function() if tracker.insideWorld then tracker:UpdateGeography() end end)
    self.Runtime:Every("geography intervals", 3, function() if tracker.insideWorld then tracker:UpdateGeography() end end)
    self:On("PLAYER_LEAVING_WORLD", function()
        tracker:StopCapturing("world_transition")
    end)
    self:On("PLAYER_LOGOUT", function()
        tracker:OnLogout()
    end)
end
