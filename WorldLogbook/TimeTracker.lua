-- WorldLogbook Time & Session Tracker
-- WoW 3.3.5a / Lua 5.1 compatible.
-- Collects only when the user enables the Time & Sessions tracker and global tracking is not paused.

local addon = WorldLogbook
local RELOAD_MERGE_WINDOW = 30
local MAX_SESSION_RECORDS = 500

local tracker = {
    loggedIn = false,
    currentSession = nil,
    currentSegment = nil,
    segmentStartUptime = nil,
    segmentStartTimestamp = nil,
    lastRequestUptime = nil,
    requestedThisLogin = false,
    currentLevel = nil,
}

addon.TimeTracker = tracker

local function EnsureTable(parent, key)
    if type(parent[key]) ~= "table" then
        parent[key] = {}
    end
    return parent[key]
end

local function NonNegativeNumber(value)
    local number = tonumber(value)
    if not number or number < 0 then
        return nil
    end
    return number
end

function tracker:GetData()
    if not addon.Database or not addon.Database.character then
        return nil
    end
    local records = EnsureTable(addon.Database.character, "records")
    local data = EnsureTable(records, "time")
    EnsureTable(data, "sessions")
    EnsureTable(data, "levelHistory")
    data.totalObservedSeconds = tonumber(data.totalObservedSeconds) or 0
    data.sessionCount = tonumber(data.sessionCount) or 0
    data.longestSessionSeconds = tonumber(data.longestSessionSeconds) or 0
    data.nextSessionID = tonumber(data.nextSessionID) or 1
    return data
end

function tracker:GetCurrentSegmentElapsed()
    if not self.currentSession or not self.segmentStartUptime then
        return 0
    end
    local elapsed = GetTime() - self.segmentStartUptime
    if elapsed < 0 then elapsed = 0 end
    return elapsed
end

function tracker:GetSessionDuration(session)
    if not session then
        return 0
    end
    local duration = tonumber(session.durationSeconds) or 0
    if session == self.currentSession then
        duration = duration + self:GetCurrentSegmentElapsed()
    end
    return math.max(0, duration)
end

function tracker:GetCurrentSessionDuration()
    if not self.currentSession then
        return nil
    end
    return self:GetSessionDuration(self.currentSession)
end

function tracker:GetTotalObservedSeconds()
    local data = self:GetData()
    if not data then return 0 end
    local total = tonumber(data.totalObservedSeconds) or 0
    if self.currentSession then
        total = total + self:GetCurrentSegmentElapsed()
    end
    return total
end

function tracker:GetSessionCount()
    local data = self:GetData()
    return data and (tonumber(data.sessionCount) or 0) or 0
end

function tracker:GetAverageSessionSeconds()
    local count = self:GetSessionCount()
    if count <= 0 then return 0 end
    return self:GetTotalObservedSeconds() / count
end

function tracker:GetLongestSessionSeconds()
    local data = self:GetData()
    local longest = data and (tonumber(data.longestSessionSeconds) or 0) or 0
    if self.currentSession then
        longest = math.max(longest, self:GetCurrentSessionDuration() or 0)
    end
    return longest
end

function tracker:GetServerPlaytime()
    local data = self:GetData()
    return data and NonNegativeNumber(data.serverTotalSeconds) or nil
end

function tracker:GetCurrentLevelPlaytime()
    local data = self:GetData()
    if not data then return nil end
    local currentLevel = UnitLevel and UnitLevel("player") or self.currentLevel
    if data.serverLevel and currentLevel and tonumber(data.serverLevel) ~= tonumber(currentLevel) then
        return nil
    end
    return NonNegativeNumber(data.serverLevelSeconds)
end

function tracker:GetLastServerSync()
    local data = self:GetData()
    return data and tonumber(data.serverSyncedAt) or nil
end

function tracker:GetRecentSessions(limit)
    local data = self:GetData()
    local result = {}
    if not data then return result end
    local sessions = data.sessions
    local count = #sessions
    local first = math.max(1, count - (tonumber(limit) or 10) + 1)
    local index
    for index = first, count do
        table.insert(result, sessions[index])
    end
    return result
end

function tracker:GetAccountPlaytime()
    local account = addon.Database and addon.Database.account
    local characters = account and account.characters
    local total, known = 0, 0
    if type(characters) == "table" then
        local key, record
        for key, record in pairs(characters) do
            local playtime = type(record) == "table" and record.playtime or nil
            local seconds = type(playtime) == "table" and NonNegativeNumber(playtime.totalSeconds) or nil
            if seconds then
                total = total + seconds
                known = known + 1
            end
        end
    end
    return total, known
end

function tracker:RequestServerPlaytime()
    if not addon.TrackerManager:CanCollect("time", "playtime") then
        return false, "tracking_disabled"
    end
    if type(RequestTimePlayed) ~= "function" then
        return false, "api_unavailable"
    end
    local now = GetTime()
    if self.lastRequestUptime and now - self.lastRequestUptime < 15 then
        return false, "throttled"
    end
    self.lastRequestUptime = now
    self.requestedThisLogin = true
    self.pendingLevel = self.currentLevel or UnitLevel("player")
    RequestTimePlayed()
    return true
end

function tracker:OnTimePlayed(totalSeconds, levelSeconds)
    if not addon.TrackerManager:CanCollect("time", "playtime") then
        self.pendingLevel = nil
        return
    end
    totalSeconds = NonNegativeNumber(totalSeconds)
    levelSeconds = NonNegativeNumber(levelSeconds)
    if not totalSeconds or not levelSeconds then
        return
    end

    local data = self:GetData()
    if not data then return end

    local now = time()
    local level = self.currentLevel or UnitLevel("player")
    local validLevel = not self.pendingLevel or level == self.pendingLevel
    self.pendingLevel = nil
    data.serverTotalSeconds = totalSeconds
    data.serverSyncedAt = now
    if level and validLevel then
        data.serverLevelSeconds = levelSeconds
        data.serverLevel = level
        local levelRecord = EnsureTable(data.levelHistory, tostring(level))
        levelRecord.latestServerSeconds = levelSeconds
        levelRecord.lastServerSyncAt = now
        levelRecord.isCurrentLevel = true
    end

    local currentCharacter = addon.currentCharacter
    if type(currentCharacter) == "table" then
        local playtime = EnsureTable(currentCharacter, "playtime")
        playtime.totalSeconds = totalSeconds
        if validLevel then
            playtime.currentLevelSeconds = levelSeconds
            playtime.level = level
        end
        playtime.syncedAt = now
    end

    data.updatedAt = now
    if addon.RefreshLiveUI then
        addon:RefreshLiveUI()
    end
end

function tracker:StartSession(reason)
    if self.currentSession or not addon.TrackerManager:CanCollect("time", "sessions") then
        return false
    end

    local data = self:GetData()
    if not data then return false end

    local now = time()
    local uptime = GetTime()
    local sessions = data.sessions
    local previous = sessions[#sessions]
    local session

    -- A short gap after PLAYER_LOGOUT is treated as a UI reload/reconnect continuation.
    -- The gap itself is deliberately excluded from observed playtime.
    if previous and previous.endedAt and (previous.endReason == "logout_or_reload" or previous.endReason == "maintenance")
        and (now - previous.endedAt) >= 0 and (now - previous.endedAt) <= RELOAD_MERGE_WINDOW then
        session = previous
        if type(session.segments) ~= "table" then
            session.segments = {{
                startedAt = session.startedAt,
                endedAt = session.endedAt,
                durationSeconds = tonumber(session.durationSeconds) or 0,
            }}
        end
        table.insert(session.segments, {startedAt = now, durationSeconds = 0})
        session.endedAt = nil
        session.endReason = nil
        session.mergedReloads = (tonumber(session.mergedReloads) or 0) + 1
        session.lastResumedAt = now
    else
        session = {
            id = data.nextSessionID,
            startedAt = now,
            durationSeconds = 0,
            segments = {{startedAt = now, durationSeconds = 0}},
            startReason = reason or "login",
        }
        data.nextSessionID = data.nextSessionID + 1
        data.sessionCount = data.sessionCount + 1
        table.insert(sessions, session)
        while #sessions > MAX_SESSION_RECORDS do
            local old = table.remove(sessions, 1)
            addon.Journal:ArchiveNative(data, "time", "sessions", old)
        end
    end

    self.currentSession = session
    self.currentSegment = session.segments[#session.segments]
    self.segmentStartUptime = uptime
    self.segmentStartTimestamp = now
    self.currentLevel = UnitLevel and UnitLevel("player") or self.currentLevel
    data.updatedAt = now

    if addon.RefreshLiveUI then
        addon:RefreshLiveUI()
    end
    return true
end

function tracker:EndSession(reason)
    if not self.currentSession or not self.currentSegment then
        return false
    end

    local data = self:GetData()
    local now = time()
    local duration = self:GetCurrentSegmentElapsed()
    local segment = self.currentSegment
    local session = self.currentSession

    segment.endedAt = now
    segment.durationSeconds = duration
    session.durationSeconds = (tonumber(session.durationSeconds) or 0) + duration
    session.endedAt = now
    session.endReason = reason or "unknown"
    session.lastUpdatedAt = now

    if data then
        data.totalObservedSeconds = (tonumber(data.totalObservedSeconds) or 0) + duration
        data.longestSessionSeconds = math.max(tonumber(data.longestSessionSeconds) or 0, session.durationSeconds)
        data.updatedAt = now
    end

    self.currentSession = nil
    self.currentSegment = nil
    self.segmentStartUptime = nil
    self.segmentStartTimestamp = nil

    if addon.RefreshLiveUI then
        addon:RefreshLiveUI()
    end
    return true
end

function tracker:OnSettingsChanged()
    if not self.loggedIn then return end
    if addon.TrackerManager:CanCollect("time", "sessions") then
        if not self.currentSession then self:StartSession("tracking_enabled") end
    else
        local reason = addon.TrackerManager.suspendDepth > 0 and "maintenance"
            or (addon.TrackerManager:IsPaused() and "global_pause" or "tracking_disabled")
        self:EndSession(reason)
    end
    if addon.TrackerManager:CanCollect("time", "playtime") and not self.requestedThisLogin then
        self:RequestServerPlaytime()
    end
    if addon.RefreshLiveUI then
        addon:RefreshLiveUI()
    end
end

function tracker:OnLogin()
    self.loggedIn = true
    self.requestedThisLogin = false
    self.currentLevel = UnitLevel and UnitLevel("player") or 0
    if addon.TrackerManager:CanCollect("time") then
        self:StartSession("login")
    end
end

function tracker:OnEnteringWorld()
    -- PLAYER_ENTERING_WORLD also fires after zoning. Request once per addon login/reload,
    -- rather than producing repeated time-played responses on every loading screen.
    if self.loggedIn and not self.requestedThisLogin and addon.TrackerManager:CanCollect("time") then
        self:RequestServerPlaytime()
    end
end

function tracker:OnLogout()
    self:EndSession("logout_or_reload")
    self.loggedIn = false
    self.requestedThisLogin = false
    self.pendingLevel = nil
    addon.Runtime:Cancel("level-playtime")
end

function tracker:OnLevelUp(newLevel)
    local oldLevel = tonumber(self.currentLevel)
    self.currentLevel = tonumber(newLevel) or (UnitLevel and UnitLevel("player")) or self.currentLevel
    if not addon.TrackerManager:CanCollect("time", "playtime") then return end
    local data = self:GetData()
    local levelSeconds = data and NonNegativeNumber(data.serverLevelSeconds) or nil
    if data and oldLevel and tonumber(data.serverLevel) == oldLevel and levelSeconds then
        local previousRecord = EnsureTable(data.levelHistory, tostring(oldLevel))
        previousRecord.latestServerSeconds = levelSeconds
        previousRecord.lastServerSyncAt = data.serverSyncedAt
        previousRecord.wasPreviousLevelAtSnapshot = true
        previousRecord.isCurrentLevel = false
    end

    local sent, reason = self:RequestServerPlaytime()
    if not sent and reason == "throttled" then
        local wait = math.max(0.1, self.lastRequestUptime + 15.1 - GetTime())
        addon.Runtime:After("level-playtime", wait, function()
            if self.loggedIn then self:RequestServerPlaytime() end
        end)
    end
    if addon.RefreshLiveUI then
        addon:RefreshLiveUI()
    end
end

function addon:InitializeTimeTracker()
    self.Journal:Define("time", {{"playtime", "Server playtime"}, {"sessions", "Observed sessions"}})
    self.TrackerManager:RegisterTracker("time", tracker)

    self:On("PLAYER_LOGIN", function()
        tracker:OnLogin()
    end)
    self:On("PLAYER_ENTERING_WORLD", function()
        tracker:OnEnteringWorld()
    end)
    self:On("PLAYER_LOGOUT", function()
        tracker:OnLogout()
    end)
    self:On("TIME_PLAYED_MSG", function(totalSeconds, levelSeconds)
        tracker:OnTimePlayed(totalSeconds, levelSeconds)
    end)
    self:On("PLAYER_LEVEL_UP", function(newLevel)
        tracker:OnLevelUp(newLevel)
    end)
end
