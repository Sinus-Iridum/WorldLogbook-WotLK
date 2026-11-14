-- WorldLogbook Core
-- WoW 3.3.5a / Lua 5.1 compatible.

local addon = {}
_G.WorldLogbook = addon

addon.name = "WorldLogbook"
addon.version = "2.02.000"
addon.handlers = {}
addon.unsupportedEvents = {}
addon.eventErrors = {}
addon.initialized = false
addon.initializing = false
addon.initializationError = nil

function addon:Print(message)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cffb37affWorldLogbook|r: " .. tostring(message))
    end
end

function addon:On(event, callback)
    if type(event) ~= "string" or type(callback) ~= "function" then
        return
    end
    if self.unsupportedEvents[event] then return false end
    if not self.handlers[event] then
        local ok = pcall(self.eventFrame.RegisterEvent, self.eventFrame, event)
        if not ok then
            self.unsupportedEvents[event] = true
            return false
        end
        self.handlers[event] = {}
    end
    table.insert(self.handlers[event], callback)
    return true
end

function addon:Initialize()
    if self.initialized then
        return true
    end
    if self.initializing then
        return false
    end

    self.initializing = true
    local ok, err = pcall(function()
        self:InitializeDatabase()
        self:InitializeTheme()
        self:InitializeTrackerManager()
        self:InitializeClock()
        self:InitializeRuntime()
        self:InitializeJournal()
        self:InitializeTimeTracker()
        self:InitializeWorldTracker()
        self:InitializeActivityTracker()
        self:InitializeCombatTracker()
        self:InitializeCharacterTracker()
        self:InitializeMovementTracker()
        self:InitializeProgressionTracker()
        self:InitializeProfessionTracker()
        self:InitializeEconomyTracker()
        self:InitializeGroupTracker()
        self:InitializeDataManager()
        self:InitializeDiagnostics()
        self:CreateUI()
    end)
    self.initializing = false

    if not ok then
        self.initializationError = tostring(err)
        self:Print("Initialization failed: " .. self.initializationError)
        return false
    end

    self.initialized = true
    self.initializationError = nil
    self:Print("Ready. Use /worldlogbook to open the interface (aliases: /wlogbook, /wlog, /wl).")
    return true
end

local function RegisterSlashCommands()
    if type(SlashCmdList) ~= "table" then
        SlashCmdList = {}
    end

    SLASH_WORLDLOGBOOK1 = "/worldlogbook"
    SLASH_WORLDLOGBOOK2 = "/wlogbook"
    SLASH_WORLDLOGBOOK3 = "/wlog"
    SLASH_WORLDLOGBOOK4 = "/wl"

    SlashCmdList["WORLDLOGBOOK"] = function(message)
        local command = string.lower(tostring(message or ""))
        command = string.match(command, "^%s*(.-)%s*$") or ""

        if command == "help" then
            addon:Print("Commands: /worldlogbook [show|hide|toggle|status], /wlogbook, /wlog, /wl")
            return
        end

        if command == "status" then
            local state = addon.initialized and "initialized" or "not initialized"
            addon:Print("Runtime: " .. state .. "; UI: " .. (addon.mainFrame and "available" or "unavailable"))
            if addon.initializationError then
                addon:Print("Initialization error: " .. addon.initializationError)
            end
            return
        end

        if not addon.initialized and not addon.initializationError then
            addon:Initialize()
        end

        if addon.initializationError then
            addon:Print("Cannot open the interface because initialization failed. Use /worldlogbook status; error: " .. addon.initializationError)
            return
        end

        if type(addon.ToggleUI) ~= "function" then
            addon:Print("The interface is not ready. Use /worldlogbook status and report the result.")
            return
        end

        if command == "show" or command == "open" then
            addon:ToggleUI("show")
        elseif command == "hide" or command == "close" then
            addon:ToggleUI("hide")
        elseif command == "" or command == "toggle" then
            addon:ToggleUI("toggle")
        else
            addon:Print("Unknown option. Use /worldlogbook help.")
        end
    end
end

addon.eventFrame = CreateFrame("Frame")
addon.eventFrame:RegisterEvent("ADDON_LOADED")
addon.eventFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        local loadedName = ...
        if loadedName == addon.name then
            addon:Initialize()
        end
    end

    local callbacks = addon.handlers[event]
    if callbacks then
        local index
        for index = 1, #callbacks do
            local ok, err = pcall(callbacks[index], ...)
            if not ok and addon.eventErrors[event] ~= tostring(err) then
                addon.eventErrors[event] = tostring(err)
                addon:Print("Error in " .. event .. " handler: " .. tostring(err))
            end
        end
    end
end)

-- Register immediately, then reassert at PLAYER_LOGIN so a short alias registered
-- by another addon during ADDON_LOADED cannot silently take precedence.
RegisterSlashCommands()
addon:On("PLAYER_LOGIN", RegisterSlashCommands)
