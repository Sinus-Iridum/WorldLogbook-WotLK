local addon = WorldLogbook
local J = addon.Journal
local F = {spellKinds = {}, skillNames = {}, signals = {}}
addon.ProfessionTracker = F

local professionIDs = {
    [7620] = "fishing", [7731] = "fishing", [7732] = "fishing", [18248] = "fishing",
    [33095] = "fishing", [51294] = "fishing", [2575] = "mining", [2576] = "mining",
    [3564] = "mining", [10248] = "mining", [29354] = "mining", [50310] = "mining",
    [2366] = "herbalism", [2368] = "herbalism", [3570] = "herbalism", [11993] = "herbalism",
    [28695] = "herbalism", [50300] = "herbalism", [8613] = "skinning",
}
local skillSpellIDs = {7620, 2575, 2366, 8613, 2259, 2018, 7411, 4036, 45357,
    25229, 2108, 3908, 2550, 3273}
local names = {fishing = "Fishing", mining = "Mining", herbalism = "Herbalism",
    skinning = "Skinning", crafting = "Crafting"}

local function Active(section)
    return addon.Runtime.inWorld and addon.TrackerManager:CanCollect("professions", section)
end

function F:InitializeNames()
    for id, kind in pairs(professionIDs) do
        local name = addon:API("GetSpellInfo", id)
        if name then self.spellKinds[name] = kind end
    end
    for _, id in ipairs(skillSpellIDs) do
        local name = addon:API("GetSpellInfo", id)
        if name then self.skillNames[name] = true end
    end
end

function F:SkillScan()
    if not addon.Runtime.inWorld then return end
    local previous, current = self.skills, {}
    local count = math.min(tonumber(addon:API("GetNumSkillLines")) or 0, 160)
    local header
    for index = 1, count do
        local label, isHeader, _, rank, _, _, maximum = addon:API("GetSkillLineInfo", index)
        if isHeader then header = label
        elseif label and type(rank) == "number" then
            local old = previous and previous[label]
            current[label] = rank
            if old ~= rank then
                local profession = self.skillNames[label] or (header and
                    (header == TRADE_SKILLS or header == PROFESSIONS or header == SECONDARY_SKILLS))
                local category, section = profession and "professions" or "progression", profession and "ranks" or "skills"
                local change = old and math.max(0, rank - old) or 0
                J:Record(category, section, label, label, {latest = rank, low = rank,
                    high = maximum, gained = change, count = old and 1 or 0},
                    {detail = true, note = old and ("Previous rank " .. old) or "Observed skill"})
            end
        end
    end
    self.skills = current
end

function F:Window(shown)
    if self.window then J:Finish(self.window, true, nil, {count = 1}); self.window = nil end
    if shown and Active("window") then
        local label = addon:API("GetTradeSkillLine") or "Profession panel"
        self.window = {}
        J:Start(self.window, "professions", "window", label, label)
    end
end

function F:StopFishing(reason)
    if self.fishing then
        J:Finish(self.fishing, true, reason, {sessions = 1})
        self.fishing = nil
    end
end

function F:CastStart(unit, name, rank, line, spellID, channel)
    if unit ~= "player" or not name or not addon.Runtime.inWorld then return end
    local kind = professionIDs[tonumber(spellID)] or self.spellKinds[name]
    local _, _, _, _, started, _, isTrade = addon:API(channel and "UnitChannelInfo" or "UnitCastingInfo", "player")
    if not kind and isTrade then kind = "crafting" end
    if not kind then return end
    local now = GetTime()
    if not Active(kind) and not Active("farming") then return end
    if kind == "fishing" then
        if not self.fishing and Active("fishing") then
            self.fishing = {startedFishing = now}
            J:Start(self.fishing, "professions", "fishing", "sessions", "Estimated fishing sessions")
            J:Record("professions", "fishing", "casts", "Fishing casts", {attempts = 1})
        end
    else
        self.cast = {kind = kind, name = name, started = type(started) == "number" and started / 1000 or now}
        J:Record("professions", kind, kind, names[kind], {attempts = 1})
    end
end

function F:CraftMaterials(name)
    if not Active("materials") then return end
    local selection = addon:API("GetTradeSkillSelectionIndex")
    if not selection or selection <= 0 or addon:API("GetTradeSkillInfo", selection) ~= name then return end
    local count = math.min(tonumber(addon:API("GetTradeSkillNumReagents", selection)) or 0, 16)
    for index = 1, count do
        local material, _, quantity = addon:API("GetTradeSkillReagentInfo", selection, index)
        local link = addon:API("GetTradeSkillReagentItemLink", selection, index)
        local id = type(link) == "string" and link:match("|Hitem:(%d+)")
        if material and type(quantity) == "number" then
            J:Record("professions", "materials", id or material, material, {quantity = quantity, count = 1})
        end
    end
end

function F:CastSuccess(unit, name, rank, line, spellID)
    if unit ~= "player" or not name or not addon.Runtime.inWorld then return end
    local cast = self.cast
    if cast and cast.name ~= name then cast = nil end
    local kind = professionIDs[tonumber(spellID)] or self.spellKinds[name] or (cast and cast.kind)
    if not kind or (not Active(kind) and not Active("farming")) then return end
    if kind == "fishing" then
        self:StopFishing("Recast")
        F:CastStart(unit, name, nil, nil, spellID, true)
        return
    end
    if cast then self.cast = nil end
    local elapsed = cast and math.max(0, math.min(30, GetTime() - cast.started)) or nil
    J:Record("professions", kind, kind, names[kind], {successes = 1, seconds = elapsed}, {detail = true})
    self.lastAction = {kind = kind, at = GetTime()}
    if kind == "crafting" then self:CraftMaterials(name)
    else self:Signal("gather", 1) end
end

function F:Signal(kind, amount)
    if not Active("farming") then return end
    local now, zone = GetTime(), J:Context().zone
    local list = self.signals
    if self.signalZone ~= zone or (#list > 0 and now - list[#list] > 30) then
        if self.farming then J:Finish(self.farming, true, "Estimated from repeated activity", {count = 1}) end
        self.farming, self.signals = nil, {}
        list = self.signals
    end
    self.signalZone = zone
    if not list[#list] or now - list[#list] >= 1 then list[#list + 1] = now end
    while #list > 6 do table.remove(list, 1) end
    if kind ~= "gold" and not self.farming and #list >= 3 and now - list[#list - 2] <= 45 then
        self.farming = {}
        J:Start(self.farming, "professions", "farming", zone or "unknown", zone or "Unknown location")
    end
    if self.farming then
        local metric = ({gather = "gathers", kill = "kills", loot = "quantity", gold = "earned"})[kind]
        if metric then
            J:Record("professions", "farming", self.farming.key, self.farming.label, {[metric] = amount or 1})
        end
    end
end

function F:Loot(item, created)
    if not addon.Runtime.inWorld then return end
    local section
    if created then section = "crafting"
    elseif self.fishing then section = "fishing"
    elseif self.lastAction and GetTime() - self.lastAction.at < 8 then section = self.lastAction.kind end
    if section then
        local quality = select(3, addon:API("GetItemInfo", item.id))
        local key, label = "item:" .. item.id, item.name
        local catch = section == "fishing" and self.fishing and not self.fishing.caught
        if catch then self.fishing.caught = true end
        J:Record("professions", section, key, label,
            {quantity = item.quantity, catches = catch and 1 or nil,
                junk = section == "fishing" and quality == 0 and item.quantity or nil},
            {detail = true, note = created and "Crafted item" or "Correlated loot"})
    end
    if not created then self:Signal("loot", item.quantity) end
end

function F:Stop()
    self:StopFishing("Tracking ended")
    self:Window(false)
    if self.farming then J:Finish(self.farming, true, "Estimated from repeated activity", {count = 1}) end
    self.farming, self.cast, self.lastAction, self.skills = nil, nil, nil, nil
    self.signals = {}
end

function F:BeforeSettingsChanged() self:Stop() end
function F:OnSettingsChanged() self:SkillScan() end

function addon:InitializeProfessionTracker()
    J:Define("professions", {{"ranks", "Profession ranks"}, {"window", "Profession window"},
        {"fishing", "Fishing"}, {"mining", "Mining"}, {"herbalism", "Herbalism"},
        {"skinning", "Skinning"}, {"crafting", "Crafting"}, {"materials", "Recipe materials"},
        {"farming", "Estimated farming"}})
    self.TrackerManager:RegisterTracker("professions", F)
    self:On("PLAYER_ENTERING_WORLD", function() F:InitializeNames(); F:SkillScan() end)
    self:On("PLAYER_LEAVING_WORLD", function() F:Stop() end)
    self:On("PLAYER_LOGOUT", function() F:Stop() end)
    self:On("TRADE_SKILL_SHOW", function() F:Window(true) end)
    self:On("TRADE_SKILL_CLOSE", function() F:Window(false) end)
    self:On("UNIT_SPELLCAST_START", function(...) F:CastStart(...) end)
    self:On("UNIT_SPELLCAST_CHANNEL_START", function(unit, name, rank, line, id) F:CastStart(unit, name, rank, line, id, true) end)
    self:On("UNIT_SPELLCAST_SUCCEEDED", function(...) F:CastSuccess(...) end)
    for _, event in ipairs({"UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED"}) do
        self:On(event, function(unit, name)
            if unit == "player" and F.cast and F.cast.name == name then
                J:Record("professions", F.cast.kind, F.cast.kind, names[F.cast.kind], {failed = 1})
                F.cast = nil
            end
        end)
    end
    self:On("LOOT_CLOSED", function() F:StopFishing("Loot closed") end)
    for _, event in ipairs({"SKILL_LINES_CHANGED", "CHAT_MSG_SKILL", "TRADE_SKILL_UPDATE"}) do
        self:On(event, function() addon.Runtime:After("skills", 0.4, function() F:SkillScan() end) end)
    end
    self.Runtime:Every("profession maintenance", 1, function(_, now)
        local speed = addon:API("GetUnitSpeed", "player") or 0
        if F.fishing and (now - F.fishing.startedFishing > 32 or speed > 0.3) then F:StopFishing("Movement or timeout") end
        if F.farming and (F.signalZone ~= J:Context().zone or now - (F.signals[#F.signals] or now) > 30) then
            J:Finish(F.farming, true, "Estimated from repeated activity", {count = 1})
            F.farming, F.signals = nil, {}
        end
        if F.window then J:Split(F.window) end
    end)
end
