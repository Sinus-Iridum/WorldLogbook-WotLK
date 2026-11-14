-- WorldLogbook Diagnostics
-- Checks symbol presence and event-name registration; it does not start trackers.

local addon = WorldLogbook
addon.Diagnostics = addon.Diagnostics or {}

local apiNames = {
    "UnitName",
    "UnitLevel",
    "UnitClass",
    "UnitRace",
    "GetRealmName",
    "GetTime",
    "RequestTimePlayed",
    "UnitIsAFK",
    "UnitAura",
    "GetInstanceInfo",
    "GetRealZoneText",
    "GetZoneText",
    "GetSubZoneText",
    "GetUnitSpeed",
    "IsMounted",
    "IsFlying",
    "IsSwimming",
    "UnitOnTaxi",
    "GetMoney",
    "GetAchievementInfo",
    "GetCombatRating",
    "GetSpellCritChance",
}

local eventNames = {
    "PLAYER_LOGIN",
    "PLAYER_ENTERING_WORLD",
    "PLAYER_LOGOUT",
    "TIME_PLAYED_MSG",
    "PLAYER_LEVEL_UP",
    "PLAYER_FLAGS_CHANGED",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "COMBAT_LOG_EVENT_UNFILTERED",
    "UNIT_AURA",
    "ZONE_CHANGED",
    "ZONE_CHANGED_INDOORS",
    "ZONE_CHANGED_NEW_AREA",
    "PLAYER_MONEY",
    "PLAYER_EQUIPMENT_CHANGED",
    "TRADE_SKILL_SHOW",
    "TRADE_SKILL_CLOSE",
}

local eventTestFrame = CreateFrame("Frame")

function addon:InitializeDiagnostics()
    self.Diagnostics = self.Diagnostics or {}
end

function addon.Diagnostics:Run()
    local result = {
        apis = {},
        events = {},
        character = "Unknown character",
        session = "Not started",
        characterCount = addon:GetCharacterCount(),
        schemaVersion = addon:GetDatabaseSchemaVersion(),
        timeTrackerImplemented = addon.TrackerManager:IsImplemented("time"),
        timeTrackerEnabled = addon.TrackerManager:IsEnabled("time"),
        worldTrackerImplemented = addon.TrackerManager:IsImplemented("world"),
        worldTrackerEnabled = addon.TrackerManager:IsEnabled("world"),
        trackingPaused = addon.TrackerManager:IsPaused(),
        unsupportedEvents = addon.unsupportedEvents,
        eventErrors = addon.eventErrors,
        samplerErrors = addon.Runtime.errors,
    }

    local index
    for index = 1, #apiNames do
        local name = apiNames[index]
        table.insert(result.apis, {
            name = name,
            available = type(_G[name]) == "function",
        })
    end

    for index = 1, #eventNames do
        local name = eventNames[index]
        local ok = pcall(eventTestFrame.RegisterEvent, eventTestFrame, name)
        if ok then
            pcall(eventTestFrame.UnregisterEvent, eventTestFrame, name)
        end
        table.insert(result.events, {
            name = name,
            available = ok and true or false,
        })
    end

    if UnitName and UnitName("player") then
        local name = UnitName("player")
        local realm = GetRealmName and GetRealmName() or "Unknown Realm"
        local level = UnitLevel and UnitLevel("player") or 0
        result.character = name .. " - " .. realm .. " (Level " .. tostring(level) .. ")"
    end

    if addon.Clock then
        result.session = addon.Clock:FormatDuration(addon.Clock:GetElapsed())
    end
    if addon.WorldTracker then
        local location = addon.WorldTracker:GetCurrentLocation()
        result.worldLocation = location and location.name or "Waiting for location"
        result.worldStats = addon.WorldTracker:GetStats("character")
    end

    return result
end
