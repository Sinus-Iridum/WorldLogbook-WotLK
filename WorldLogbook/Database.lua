-- WorldLogbook Database
-- Account-wide registry/settings plus per-character storage.

local addon = WorldLogbook

local DEFAULT_TRACKERS = {
    time = true,
    activity = true,
    afk = true,
    combat = true,
    enemies = true,
    spells = true,
    characterStats = true,
    world = true,
    movement = true,
    professions = true,
    progression = true,
    economy = true,
    pvp = true,
    addonOptions = true,
}

local DEFAULT_SETTINGS = {
    idleSeconds = 60,
    movementInterval = 1,
    statInterval = 2,
    detailDays = 90,
    detailLimit = 400,
    uiScale = 1,
    landingPage = "Overview",
    playerDetails = false,
    tradeDetails = false,
    trackingPaused = false,
    theme = "violet",
}

local ranges = {
    idleSeconds = {5, 1800},
    movementInterval = {0.5, 5},
    statInterval = {0.5, 30},
    detailDays = {1, 3650},
    detailLimit = {25, 2000},
    uiScale = {0.65, 1.65},
}

local function EnsureTable(parent, key)
    if type(parent[key]) ~= "table" then
        parent[key] = {}
    end
    return parent[key]
end

function addon:NormalizeSettings(settings)
    local trackers = EnsureTable(settings, "trackers")
    local sections = EnsureTable(settings, "sections")
    for id, values in pairs(sections) do
        if type(values) ~= "table" then sections[id] = nil end
    end
    local spellSections = EnsureTable(sections, "spells")
    if spellSections.playerBuffs == nil then spellSections.playerBuffs = spellSections.auras ~= false end
    EnsureTable(settings, "detailMode")
    EnsureTable(settings, "signals")
    EnsureTable(settings, "hiddenCards")
    for id, value in pairs(DEFAULT_TRACKERS) do
        if type(trackers[id]) ~= "boolean" then trackers[id] = value end
    end
    for key, value in pairs(DEFAULT_SETTINGS) do
        if ranges[key] then
            local bounds = ranges[key]
            local number = tonumber(settings[key])
            if not number or number ~= number then number = value end
            settings[key] = math.max(bounds[1], math.min(bounds[2], number))
        elseif type(settings[key]) ~= type(value) then
            settings[key] = value
        end
    end
    return settings
end

function addon:InitializeDatabase()
    if type(WorldLogbookDB) ~= "table" then
        WorldLogbookDB = {}
    end
    if type(WorldLogbookCharDB) ~= "table" then
        WorldLogbookCharDB = {}
    end

    local db = WorldLogbookDB
    local oldVersion = tonumber(db.schemaVersion) or 0

    -- Migration 1: establish the account container without discarding unknown legacy keys.
    if oldVersion < 1 then
        EnsureTable(db, "account")
        db.schemaVersion = 1
    end

    -- Migration 2: establish settings, character registry and future tracker preferences.
    if (tonumber(db.schemaVersion) or 0) < 2 then
        local account = EnsureTable(db, "account")
        EnsureTable(account, "characters")
        local settings = EnsureTable(account, "settings")
        if type(settings.trackers) ~= "table" then
            settings.trackers = {}
        end
        if settings.trackingPaused == nil then
            settings.trackingPaused = false
        end
        if type(settings.theme) ~= "string" then
            settings.theme = "violet"
        end
        db.schemaVersion = 2
    end

    -- Migration 3: reserve account-wide playtime snapshots for known characters.
    if (tonumber(db.schemaVersion) or 0) < 3 then
        local account = EnsureTable(db, "account")
        local characters = EnsureTable(account, "characters")
        local characterKey, characterRecord
        for characterKey, characterRecord in pairs(characters) do
            if type(characterRecord) == "table" and type(characterRecord.playtime) ~= "table" then
                characterRecord.playtime = {}
            end
        end
        db.schemaVersion = 3
    end

    -- Migration 4: enabled-by-default tracking preferences.
    -- Older releases stored OFF as both the default and the user's choice, so those
    -- states cannot be distinguished. Enable every category once during this migration;
    -- subsequent user changes are preserved by trackerDefaultsApplied.
    if (tonumber(db.schemaVersion) or 0) < 4 then
        local migrationAccount = EnsureTable(db, "account")
        local migrationSettings = EnsureTable(migrationAccount, "settings")
        local migrationTrackers = EnsureTable(migrationSettings, "trackers")
        local migrationID
        for migrationID in pairs(DEFAULT_TRACKERS) do
            migrationTrackers[migrationID] = true
        end
        migrationSettings.trackerDefaultsApplied = 1
        db.schemaVersion = 4
    end

    local account = EnsureTable(db, "account")
    EnsureTable(account, "characters")
    local settings = EnsureTable(account, "settings")
    EnsureTable(settings, "trackers")
    self:NormalizeSettings(settings)
    if (tonumber(db.schemaVersion) or 0) < 5 then db.schemaVersion = 5 end

    local trackerID, defaultValue
    for trackerID, defaultValue in pairs(DEFAULT_TRACKERS) do
        if settings.trackers[trackerID] == nil then
            settings.trackers[trackerID] = defaultValue
        end
    end
    if settings.trackerDefaultsApplied == nil then
        settings.trackerDefaultsApplied = 1
    end
    if settings.trackingPaused == nil then
        settings.trackingPaused = false
    end
    if type(settings.theme) ~= "string" then
        settings.theme = "violet"
    end

    local charDB = WorldLogbookCharDB
    local charVersion = tonumber(charDB.schemaVersion) or 0
    if charVersion < 1 then
        EnsureTable(charDB, "identity")
        EnsureTable(charDB, "records")
        charDB.createdAt = charDB.createdAt or time()
        charDB.schemaVersion = 1
    end
    if (tonumber(charDB.schemaVersion) or 0) < 2 then
        local records = EnsureTable(charDB, "records")
        local timeRecords = EnsureTable(records, "time")
        if type(timeRecords.sessions) ~= "table" then
            timeRecords.sessions = {}
        end
        if type(timeRecords.levelHistory) ~= "table" then
            timeRecords.levelHistory = {}
        end
        timeRecords.totalObservedSeconds = tonumber(timeRecords.totalObservedSeconds) or 0
        timeRecords.sessionCount = tonumber(timeRecords.sessionCount) or 0
        timeRecords.longestSessionSeconds = tonumber(timeRecords.longestSessionSeconds) or 0
        timeRecords.nextSessionID = tonumber(timeRecords.nextSessionID) or 1
        charDB.schemaVersion = 2
    end
    if (tonumber(charDB.schemaVersion) or 0) < 3 then
        local migrationRecords = EnsureTable(charDB, "records")
        local worldRecords = EnsureTable(migrationRecords, "world")
        EnsureTable(worldRecords, "zones")
        EnsureTable(worldRecords, "subzones")
        EnsureTable(worldRecords, "instances")
        EnsureTable(worldRecords, "visits")
        EnsureTable(worldRecords, "lastVisitByKind")
        worldRecords.totalTrackedSeconds = tonumber(worldRecords.totalTrackedSeconds) or 0
        worldRecords.nextVisitID = tonumber(worldRecords.nextVisitID) or 1
        charDB.schemaVersion = 3
    end

    EnsureTable(charDB, "identity")
    local records = EnsureTable(charDB, "records")
    local timeRecords = EnsureTable(records, "time")
    EnsureTable(timeRecords, "sessions")
    EnsureTable(timeRecords, "levelHistory")
    local worldRecords = EnsureTable(records, "world")
    EnsureTable(worldRecords, "zones")
    EnsureTable(worldRecords, "subzones")
    EnsureTable(worldRecords, "instances")
    EnsureTable(worldRecords, "visits")
    EnsureTable(worldRecords, "lastVisitByKind")
    worldRecords.totalTrackedSeconds = tonumber(worldRecords.totalTrackedSeconds) or 0
    worldRecords.nextVisitID = tonumber(worldRecords.nextVisitID) or 1
    timeRecords.totalObservedSeconds = tonumber(timeRecords.totalObservedSeconds) or 0
    timeRecords.sessionCount = tonumber(timeRecords.sessionCount) or 0
    timeRecords.longestSessionSeconds = tonumber(timeRecords.longestSessionSeconds) or 0
    timeRecords.nextSessionID = tonumber(timeRecords.nextSessionID) or 1
    charDB.updatedAt = time()

    self.Database = self.Database or {}
    self.Database.accountDB = db
    self.Database.account = db.account
    self.Database.character = charDB
end

function addon:RegisterCurrentCharacter()
    if not self.Database then
        return
    end

    local name = UnitName("player") or "Unknown"
    local realm = GetRealmName and GetRealmName() or "Unknown Realm"
    local className, classFile = UnitClass("player")
    local raceName, raceFile = UnitRace("player")
    local level = UnitLevel("player") or 0
    local now = time()
    local key = tostring(realm) .. "-" .. tostring(name)

    local registry = self.Database.account.characters
    local record = registry[key]
    if type(record) ~= "table" then
        record = {}
        registry[key] = record
    end

    record.name = name
    record.realm = realm
    record.class = className
    record.classFile = classFile
    record.race = raceName
    record.raceFile = raceFile
    record.level = level
    record.firstSeen = record.firstSeen or now
    record.lastSeen = now
    record.lastClientBuild = "WotLK 3.3.5a / Interface 30300"
    EnsureTable(record, "playtime")

    -- Move the legacy character's records once. v2 keeps each character in a
    -- separate portable shard so offline histories can be exported and managed.
    local legacy = WorldLogbookCharDB
    if type(record.data) ~= "table" then
        record.data = {records = {}, identity = {}, createdAt = time()}
    end
    local state = record.data
    local records = EnsureTable(state, "records")
    if not legacy.portable then
        local sameCharacter = not legacy.identity or not legacy.identity.key or legacy.identity.key == key
        if sameCharacter and not record.discardLegacy and not self.Database.account.discardLegacy then
            for category, history in pairs(legacy.records or {}) do
                if records[category] == nil then records[category] = history end
            end
            state.createdAt = legacy.createdAt or state.createdAt
            if record.pendingLegacy and self.DataManager then
                self.DataManager:ApplyLegacyOperations(record)
            end
        end
        if sameCharacter then legacy.records = nil end
        legacy.portable = sameCharacter or nil
    end
    if legacy.portable then legacy.records = nil end
    record.pendingLegacy = nil
    state.schemaVersion = 4
    self.Database.character = state

    local identity = EnsureTable(state, "identity")
    identity.name = name
    identity.realm = realm
    identity.key = key
    identity.class = className
    identity.classFile = classFile
    identity.race = raceName
    identity.raceFile = raceFile
    identity.level = level

    legacy.identity = {}
    for field, value in pairs(identity) do legacy.identity[field] = value end
    legacy.schemaVersion = 4
    self.characterKey = key
    self.currentCharacter = record
    self.Database.character.updatedAt = now
end

function addon:GetCharacterCount()
    local count = 0
    if self.Database and self.Database.account and self.Database.account.characters then
        for _ in pairs(self.Database.account.characters) do
            count = count + 1
        end
    end
    return count
end

function addon:GetDatabaseSchemaVersion()
    if self.Database and self.Database.accountDB then
        return self.Database.accountDB.schemaVersion or 0
    end
    return 0
end

addon:On("PLAYER_LOGIN", function()
    addon:RegisterCurrentCharacter()
end)
