local addon = WorldLogbook
local J = addon.Journal
local A = {timers = {}, panels = {}, integrations = {}}
addon.ActivityTracker = A

local function Allowed(category, section)
    return addon.TrackerManager:CanCollect(category, section)
end

local function Replace(timers, id, category, section, key, label, detail, endedAt)
    local old = timers[id]
    if old and old.key == key then
        J:Split(old)
        return
    end
    if old then J:Finish(old, detail, nil, {count = 1}, endedAt) end
    timers[id] = nil
    if key then
        local timer = {}
        J:Start(timer, category, section, key, label)
        if timer.started then
            if endedAt then
                local back = math.min(GetTime() - endedAt, 1)
                timer.started = timer.started - math.max(0, back)
            end
            timers[id] = timer
        end
    end
end

function A:Observe(signal)
    if not addon.Runtime.inWorld or not Allowed("activity", "states") then return end
    if addon.Database.account.settings.signals[signal] == false then return end
    self.lastAction = GetTime()
    self:UpdateFlags()
end

function A:UpdateFlags()
    if not addon.Runtime.inWorld then return end
    local now = GetTime()
    local settings = addon.Database.account.settings
    local deadline = (self.lastAction or self.entered or now) + settings.idleSeconds
    local state
    if Allowed("activity", "states") then
        if now >= deadline then
            state = "idle"
        elseif self.lastAction then
            state = "active"
        else
            state = "unclassified"
        end
    end
    local labels = {active = "Inferred active", idle = "Inferred idle", unclassified = "Before first qualifying action"}
    local endedAt = state == "idle" and self.timers.activity and self.timers.activity.key ~= "idle"
        and math.max(self.timers.activity.started, deadline) or nil
    Replace(self.timers, "activity", "activity", "states", state, labels[state], true, endedAt)

    local flag = Allowed("afk", "flags") and addon:API("UnitIsAFK", "player")
    local dnd = Allowed("afk", "flags") and addon:API("UnitIsDND", "player")
    Replace(self.timers, "afk", "afk", "flags", flag and "afk" or nil, "Blizzard AFK flag", true)
    Replace(self.timers, "dnd", "afk", "flags", dnd and "dnd" or nil, "Blizzard DND flag", true)
    local overlap
    if Allowed("afk", "overlap") and state then
        local afk = addon:API("UnitIsAFK", "player")
        if afk and state == "active" then
            overlap = "afk_active"
        elseif afk then
            overlap = "afk_without_action"
        elseif state == "idle" then
            overlap = "idle_unflagged"
        end
    end
    local overlapLabels = {afk_active = "AFK with observed activity",
        afk_without_action = "AFK without recent activity", idle_unflagged = "Idle without AFK flag"}
    Replace(self.timers, "overlap", "afk", "overlap", overlap, overlapLabels[overlap], false)

    local life
    if Allowed("activity", "other") then
        if addon:API("UnitIsGhost", "player") then life = "ghost"
        elseif addon:API("UnitIsDead", "player") then life = "dead" end
    end
    Replace(self.timers, "life", "activity", "other", life, life == "ghost" and "Ghost" or "Dead", true)
    local resting = Allowed("activity", "other") and addon:API("IsResting")
    Replace(self.timers, "resting", "activity", "other", resting and "resting" or nil, "Resting area", false)
end

function A:StartManual(label)
    if not addon.Runtime.inWorld or not Allowed("activity", "manual") then
        return nil, "Enable Activity & Inactivity and enter the world first."
    end
    label = addon:Text(label, 72)
    if not label then return nil, "Enter an activity name." end
    if self.manual then self:StopManual() end
    self.manual = {}
    J:Start(self.manual, "activity", "manual", label, label)
    return true
end

function A:StopManual()
    if not self.manual then return end
    local duration = J:Finish(self.manual, true, "Manually timed", {count = 1})
    self.manual = nil
    return duration
end

function A:LocationChanged()
    if not addon.Runtime.inWorld then return end
    for _, timer in pairs(self.timers) do J:Split(timer) end
    for _, timer in pairs(self.panels) do J:Split(timer) end
end

local panelNames = {
    CharacterFrame = "Character sheet", SpellBookFrame = "Spellbook",
    PlayerTalentFrame = "Talents", TradeSkillFrame = "Professions",
    CraftFrame = "Crafting", QuestLogFrame = "Quest log", WorldMapFrame = "World map",
    WorldLogbookMainFrame = "WorldLogbook", InterfaceOptionsFrame = "Blizzard interface options",
}
local function Visible(frame)
    return frame and frame.IsVisible and frame:IsVisible()
end

function addon:RegisterConfigurationPanel(label, frame)
    label = self:Text(label, 100)
    if label and frame and type(frame.IsVisible) == "function" then
        A.integrations[frame] = label
        return true
    end
    return false
end

function A:UpdatePanels()
    local open = {}
    if Allowed("addonOptions", "blizzard") then
        for global, label in pairs(panelNames) do
            if Visible(_G[global]) then open[global] = {"blizzard", label} end
        end
    end
    if Allowed("addonOptions", "addons") then
        local container = InterfaceOptionsFramePanelContainer
        local shown = container and container.displayedPanel
        if Visible(InterfaceOptionsFrame) and Visible(shown) then
            for _, panel in pairs(INTERFACEOPTIONS_ADDONCATEGORIES or {}) do
                if panel == shown then
                    open[panel] = {"addons", addon:Text(panel.name, 100) or "Registered addon options"}
                    break
                end
            end
        end
        for frame, label in pairs(self.integrations) do
            if Visible(frame) then open[frame] = {"addons", label} end
        end
    end
    for id, timer in pairs(self.panels) do
        if not open[id] then
            J:Finish(timer, false, nil, {count = 1})
            self.panels[id] = nil
        end
    end
    for id, info in pairs(open) do
        Replace(self.panels, id, "addonOptions", info[1], info[2], info[2], false)
    end
end

function A:Close(category, keepManual)
    for key, timer in pairs(self.timers) do
        if not category or category == timer.category then
            J:Finish(timer, true, nil, {count = 1})
            self.timers[key] = nil
        end
    end
    if not category or category == "addonOptions" then
        for _, timer in pairs(self.panels) do J:Finish(timer, false, nil, {count = 1}) end
        self.panels = {}
    end
    if not keepManual and (not category or category == "activity") then
        self:StopManual()
        if self.loading then J:Finish(self.loading, true) end
        self.loading = nil
    end
end

function A:BeforeSettingsChanged(category)
    self:Close(category)
    if not category or category == "activity" then self.lastAction, self.entered = nil, GetTime() end
end

function A:OnSettingsChanged()
    if addon.Runtime.inWorld then
        self:UpdateFlags()
        self:UpdatePanels()
    end
end

function addon:InitializeActivityTracker()
    J:Define("activity", {{"states", "Activity and idle"}, {"other", "Resting, death and loading"},
        {"manual", "Manual timers"}})
    J:Define("afk", {{"flags", "Blizzard flags"}, {"overlap", "AFK and activity overlap"}})
    J:Define("addonOptions", {{"addons", "Registered addon panels"}, {"blizzard", "Built-in panels"}})
    for _, id in ipairs({"activity", "afk", "addonOptions"}) do
        self.TrackerManager:RegisterTracker(id, A)
    end
    self:On("PLAYER_ENTERING_WORLD", function()
        if A.loading then J:Finish(A.loading, true, "World transition", {count = 1}) end
        A.loading = nil
        A.lastAction, A.entered = nil, GetTime()
        A:OnSettingsChanged()
    end)
    self:On("PLAYER_LEAVING_WORLD", function()
        A:Close(nil, true)
        A.loading = {}
        J:Start(A.loading, "activity", "other", "loading", "World transition")
    end)
    self:On("PLAYER_LOGOUT", function() A:Close() end)
    self:On("PLAYER_FLAGS_CHANGED", function(unit)
        if unit == "player" then A:UpdateFlags() end
    end)
    for _, event in ipairs({"PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_UPDATE_RESTING"}) do
        self:On(event, function() A:UpdateFlags() end)
    end
    self:On("UNIT_SPELLCAST_SENT", function(unit) if unit == "player" then A:Observe("cast") end end)
    self:On("PLAYER_TARGET_CHANGED", function()
        if addon:API("UnitExists", "target") then A:Observe("target") end
    end)
    for _, event in ipairs({"LOOT_OPENED", "QUEST_DETAIL", "QUEST_PROGRESS", "MERCHANT_SHOW",
        "GOSSIP_SHOW", "BANKFRAME_OPENED", "AUCTION_HOUSE_SHOW", "MAIL_SHOW", "TRADE_SHOW", "TRADE_SKILL_SHOW"}) do
        self:On(event, function() A:Observe("interaction") end)
    end
    self:On("PLAYER_EQUIPMENT_CHANGED", function() A:Observe("equipment") end)
    self.Runtime:Every("activity and panels", 0.5, function()
        A:UpdateFlags()
        A:UpdatePanels()
    end)
end
