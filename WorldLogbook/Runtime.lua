-- Shared sampling, delayed work and guarded Wrath API access.
local addon = WorldLogbook
local runtime = {samples = {}, timers = {}, inWorld = false}
addon.Runtime = runtime

function addon:API(name, ...)
    local fn = _G[name]
    if type(fn) ~= "function" then return nil end
    -- The declared Wrath APIs can also be absent on some client builds.
    local ok, a, b, c, d, e, f, g, h, i, j, k = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g, h, i, j, k end
    return nil
end

function addon:Text(value, limit)
    if type(value) ~= "string" then return nil end
    value = value:gsub("[%z\1-\31\127]", " "):gsub("^%s+", ""):gsub("%s+$", "")
    limit = limit or 160
    if #value > limit then
        -- Preserve the boundary of a UTF-8 character when shortening a label.
        local cut = limit
        while cut > 0 and (value:byte(cut + 1) or 0) >= 128
            and (value:byte(cut + 1) or 0) < 192 do
            cut = cut - 1
        end
        value = value:sub(1, cut)
    end
    if value ~= "" then return value end
end

function addon:Day(timestamp)
    return date("%Y-%m-%d", timestamp or time())
end

function runtime:Run(label, callback, ...)
    local ok, err = pcall(callback, ...)
    if not ok and self.errors[label] ~= tostring(err) then
        self.errors[label] = tostring(err)
        addon:Print("Error in " .. label .. ": " .. tostring(err))
    end
end

function runtime:Every(key, interval, callback)
    self.samples[key] = {interval = interval, callback = callback, last = GetTime()}
end

function runtime:After(key, delay, callback)
    self.timers[key] = {at = GetTime() + delay, callback = callback}
end

function runtime:Cancel(key)
    self.timers[key] = nil
end

function runtime:Step()
    local now = GetTime()
    local due
    for key, timer in pairs(self.timers) do
        if timer.at <= now then
            due = due or {}
            due[#due + 1] = {key, timer}
        end
    end
    for _, item in ipairs(due or {}) do
        local key, timer = item[1], item[2]
        if self.timers[key] == timer then
            self.timers[key] = nil
            self:Run(key, timer.callback)
        end
    end

    if self.inWorld then
        for key, sample in pairs(self.samples) do
            local interval = sample.interval
            if type(interval) == "function" then interval = interval() end
            local elapsed = now - sample.last
            if elapsed >= interval or elapsed < 0 then
                sample.last = now
                if elapsed > 0 then self:Run(key, sample.callback, elapsed, now) end
            end
        end
    end
end

function addon:InitializeRuntime()
    runtime.errors = {}
    local driver = CreateFrame("Frame")
    driver:SetScript("OnUpdate", function() runtime:Step() end)

    self:On("PLAYER_ENTERING_WORLD", function()
        runtime.inWorld = true
        for _, sample in pairs(runtime.samples) do sample.last = GetTime() end
    end)
    self:On("PLAYER_LEAVING_WORLD", function() runtime.inWorld = false end)
    self:On("PLAYER_LOGOUT", function() runtime.inWorld = false end)
end
