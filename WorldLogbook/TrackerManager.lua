-- WorldLogbook Tracker Manager
-- Owns tracker definitions, enabled-by-default preferences, global pause and module registration.

local addon = WorldLogbook

local definitions = {
    {id = "time", name = "Time & Sessions", description = "Server playtime and session records."},
    {id = "activity", name = "Activity & Inactivity", description = "Qualifying actions and inferred idle time."},
    {id = "afk", name = "AFK / DND Flags", description = "Blizzard AFK and DND flag intervals."},
    {id = "combat", name = "Combat & Encounters", description = "Combat state and individual fights."},
    {id = "enemies", name = "Enemy Details", description = "Creature identities and encounter history."},
    {id = "spells", name = "Abilities & Spells", description = "Cast counts, channels and spell details."},
    {id = "characterStats", name = "Character Statistics", description = "Historical character-sheet snapshots."},
    {id = "world", name = "World & Instances", description = "Zone, subzone and instance durations."},
    {id = "movement", name = "Movement & Travel", description = "Sampled movement and travel modes."},
    {id = "professions", name = "Professions & Fishing", description = "Gathering, crafting and fishing activity."},
    {id = "progression", name = "Progression", description = "Levels, quests, XP and achievements."},
    {id = "economy", name = "Economy & Loot", description = "Gold changes and item acquisition."},
    {id = "pvp", name = "Group & PvP", description = "Group, battleground and arena activity."},
    {id = "addonOptions", name = "Addon Configuration Time", description = "Time in registered addon options panels."},
}

addon.TrackerManager = {
    definitions = definitions,
    definitionsByID = {},
    registered = {},
    privateSession = false,
    suspendDepth = 0,
}

local index
for index = 1, #definitions do
    addon.TrackerManager.definitionsByID[definitions[index].id] = definitions[index]
end

function addon:InitializeTrackerManager()
    local settings = self.Database.account.settings
    local key = WorldLogbookCharDB.identity and WorldLogbookCharDB.identity.key
    self.TrackerManager.privateSession = key ~= nil and settings.privateCharacter == key
end

function addon.TrackerManager:GetDefinitions()
    return self.definitions
end

function addon.TrackerManager:GetDefinitionsByID()
    return self.definitionsByID
end

function addon.TrackerManager:IsEnabled(id)
    local settings = addon.Database and addon.Database.account and addon.Database.account.settings
    if not settings or type(settings.trackers) ~= "table" then
        return false
    end
    return settings.trackers[id] and true or false
end

function addon.TrackerManager:SetEnabled(id, enabled)
    if not self.definitionsByID[id] then
        return false
    end
    local settings = addon.Database.account.settings
    enabled = enabled and true or false
    if settings.trackers[id] == enabled then return true end
    self:Notify("BeforeSettingsChanged", id)
    settings.trackers[id] = enabled
    self:Notify("OnSettingsChanged", id)
    return true
end

function addon.TrackerManager:IsPaused()
    local settings = addon.Database and addon.Database.account and addon.Database.account.settings
    return self.privateSession or self.suspendDepth > 0 or (settings and settings.trackingPaused) or false
end

function addon.TrackerManager:SetPaused(paused)
    local settings = addon.Database.account.settings
    paused = paused and true or false
    if settings.trackingPaused == paused then return end
    self:Notify("BeforeSettingsChanged")
    settings.trackingPaused = paused
    self:Notify("OnSettingsChanged")
end

function addon.TrackerManager:Notify(method, id)
    if id then
        local tracker = self.registered[id]
        if tracker and type(tracker[method]) == "function" then tracker[method](tracker, id) end
        return
    end
    local called = {}
    -- Definition order is stable and starts the time collector before its dependents.
    for _, definition in ipairs(self.definitions) do
        local tracker = self.registered[definition.id]
        if tracker and not called[tracker] then
            called[tracker] = true
            if type(tracker[method]) == "function" then tracker[method](tracker) end
        end
    end
end

function addon.TrackerManager:SetPrivate(enabled)
    enabled = enabled and true or false
    if self.privateSession == enabled then return end
    self:Notify("BeforeSettingsChanged")
    self.privateSession = enabled
    addon.Database.account.settings.privateCharacter = enabled and addon.characterKey or nil
    self:Notify("OnSettingsChanged")
end

function addon.TrackerManager:IsSectionEnabled(id, section)
    local sections = addon.Database.account.settings.sections[id]
    return not sections or sections[section] ~= false
end

function addon.TrackerManager:SetSectionEnabled(id, section, enabled)
    if not self.definitionsByID[id] or not addon.Journal.sectionNames[id .. "/" .. section] then return false end
    self:Notify("BeforeSettingsChanged", id)
    local settings = addon.Database.account.settings
    settings.sections[id] = settings.sections[id] or {}
    settings.sections[id][section] = enabled and true or false
    self:Notify("OnSettingsChanged", id)
    return true
end

function addon.TrackerManager:WithCollectorsStopped(callback)
    local depth = self.suspendDepth
    local ok, result, reason = pcall(function()
        if depth == 0 then self:Notify("BeforeSettingsChanged") end
        self.suspendDepth = depth + 1
        if depth == 0 then self:Notify("OnSettingsChanged") end
        return callback()
    end)
    self.suspendDepth = depth
    if depth == 0 then
        local resumed, errorMessage = pcall(self.Notify, self, "OnSettingsChanged")
        if not resumed then addon:Print("Collector restart: " .. tostring(errorMessage)) end
    end
    if not ok then return nil, tostring(result) end
    return result, reason
end

function addon.TrackerManager:RegisterTracker(id, tracker)
    if not self.definitionsByID[id] or type(tracker) ~= "table" then
        return false
    end
    self.registered[id] = tracker
    return true
end

function addon.TrackerManager:IsImplemented(id)
    return self.registered[id] ~= nil
end

function addon.TrackerManager:CanCollect(id, section)
    return self:IsImplemented(id) and self:IsEnabled(id) and not self:IsPaused()
        and (not section or self:IsSectionEnabled(id, section))
end
