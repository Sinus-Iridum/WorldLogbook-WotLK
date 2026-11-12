-- WorldLogbook shared clock.
-- Runtime timing only; this module does not claim to replace server /played.

local addon = WorldLogbook

addon.Clock = {
    loginUptime = nil,
    loginTimestamp = nil,
}

function addon:InitializeClock()
    self:On("PLAYER_LOGIN", function()
        addon.Clock.loginUptime = GetTime()
        addon.Clock.loginTimestamp = time()
    end)
end

function addon.Clock:GetElapsed()
    if not self.loginUptime then
        return 0
    end
    local elapsed = GetTime() - self.loginUptime
    if elapsed < 0 then
        elapsed = 0
    end
    return elapsed
end

function addon.Clock:GetLoginTimestamp()
    return self.loginTimestamp
end

function addon.Clock:FormatDuration(seconds)
    seconds = math.floor(tonumber(seconds) or 0)
    if seconds < 0 then seconds = 0 end
    local days = math.floor(seconds / 86400)
    local hours = math.floor((seconds % 86400) / 3600)
    local minutes = math.floor((seconds % 3600) / 60)
    local secs = seconds % 60
    if days > 0 then
        return string.format("%dd %02dh %02dm", days, hours, minutes)
    end
    if hours > 0 then
        return string.format("%dh %02dm %02ds", hours, minutes, secs)
    end
    return string.format("%dm %02ds", minutes, secs)
end
