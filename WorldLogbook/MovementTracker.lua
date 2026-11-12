local addon = WorldLogbook
local J = addon.Journal
local M = {}
addon.MovementTracker = M

local labels = {
    stationary = "Stationary", walk = "On foot, slower pace", run = "On foot, faster pace",
    ground = "Mounted on ground", flight = "Flying", swim = "Swimming", taxi = "Taxi",
    vehicle = "Vehicle", falling = "Falling or uncontrolled",
}

function M:Mount()
    local count = tonumber(addon:API("GetNumCompanions", "MOUNT")) or 0
    for index = 1, math.min(count, 250) do
        local id, name, spell, _, active = addon:API("GetCompanionInfo", "MOUNT", index)
        if active then return "mount:" .. tostring(spell or id or name), addon:Text(name, 100) or "Mount" end
    end
    return "mount:unknown", "Unidentified mount"
end

function M:Sample(elapsed)
    local manager = addon.TrackerManager
    local collect = manager:CanCollect("movement", "travel")
    local mounts = manager:CanCollect("movement", "mounts")
    local signal = manager:CanCollect("activity", "states") and addon.Database.account.settings.signals.movement ~= false
    if not collect and not mounts and not signal then self.last = nil; return end
    local speed = addon:API("GetUnitSpeed", "player")
    if type(speed) ~= "number" then self.last = nil; return end
    local mounted = addon:API("IsMounted") and true or false
    local mode
    if addon:API("UnitOnTaxi", "player") then mode = "taxi"
    elseif addon:API("UnitUsingVehicle", "player") or addon:API("UnitInVehicle", "player") then mode = "vehicle"
    elseif self.uncontrolled or addon:API("IsFalling") then mode = "falling"
    elseif speed <= 0.05 then mode = "stationary"
    elseif addon:API("IsFlying") then mode = "flight"
    elseif addon:API("IsSwimming") then mode = "swim"
    elseif mounted then mode = "ground"
    elseif speed < 4.5 then mode = "walk"
    else mode = "run" end

    local last = self.last
    local context = J:Context()
    local interval = addon.Database.account.settings.movementInterval
    if last and elapsed <= interval * 3 and last.context.zone == context.zone then
        if collect then
            local distance = last.mode ~= "stationary" and last.speed * elapsed or 0
            J:Record("movement", "travel", last.mode, labels[last.mode],
                {seconds = elapsed, distance = distance}, {at = last.at, context = last.context})
        end
        if signal and last.mode == "stationary" and (mode == "walk" or mode == "run" or mode == "swim") then
            addon.ActivityTracker:Observe("movement")
        end
    end
    self.last = {speed = speed, mode = mode, at = time(), context = context}
    local key, name
    if mounts and mounted and mode ~= "taxi" then
        if not self.mount or self.mountDirty then key, name = self:Mount()
        else key, name = self.mount.key, self.mount.label end
    end
    self.mountDirty = false
    if self.mount and self.mount.key ~= key then J:Finish(self.mount); self.mount = nil end
    if key and not self.mount then
        self.mount = {}
        J:Start(self.mount, "movement", "mounts", key, name)
        J:Record("movement", "mounts", key, name, {summons = 1}, {detail = true, note = "Observed mount state"})
    elseif self.mount then
        J:Split(self.mount)
    end
end

function M:Stop()
    self.last = nil
    if self.mount then J:Finish(self.mount) end
    self.mount = nil
end

function M:BeforeSettingsChanged() self:Stop() end
function M:OnSettingsChanged() self.last = nil end

function addon:InitializeMovementTracker()
    J:Define("movement", {{"travel", "Travel modes and distance"}, {"mounts", "Mounts"}})
    self.TrackerManager:RegisterTracker("movement", M)
    self:On("PLAYER_ENTERING_WORLD", function() M.last, M.uncontrolled = nil, false end)
    self:On("PLAYER_LEAVING_WORLD", function() M:Stop() end)
    self:On("PLAYER_LOGOUT", function() M:Stop() end)
    self:On("PLAYER_CONTROL_LOST", function() M.uncontrolled = true end)
    self:On("PLAYER_CONTROL_GAINED", function() M.uncontrolled = false end)
    self:On("COMPANION_UPDATE", function() M.mountDirty = true end)
    self.Runtime:Every("movement", function() return addon.Database.account.settings.movementInterval end,
        function(elapsed) M:Sample(elapsed) end)
end
