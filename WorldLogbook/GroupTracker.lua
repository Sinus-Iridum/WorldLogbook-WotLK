local addon = WorldLogbook
local J = addon.Journal
local G = {}
addon.GroupTracker = G

local function Active(section)
    return addon.Runtime.inWorld and addon.TrackerManager:CanCollect("pvp", section)
end

function G:Group()
    local record = addon.currentCharacter
    if record and Active("groups") then
        local _, tank, healer, damage = addon:API("GetLFGRoles")
        local roles = {}
        if tank then roles[#roles + 1] = "Tank" end
        if healer then roles[#roles + 1] = "Healer" end
        if damage then roles[#roles + 1] = "Damage" end
        if #roles > 0 then record.role = table.concat(roles, "/") end
    end
    local raid = tonumber(addon:API("GetNumRaidMembers")) or 0
    local party = tonumber(addon:API("GetNumPartyMembers")) or 0
    local key, label
    if raid > 0 then key, label = "raid:" .. raid, "Raid (" .. raid .. ")"
    elseif party > 0 then key, label = "party:" .. (party + 1), "Party (" .. (party + 1) .. ")"
    else key, label = "solo", "Solo" end
    if not Active("groups") then key = nil end
    if self.group and self.group.key ~= key then
        J:Finish(self.group, true, nil, {count = 1})
        self.group = nil
    end
    if key and not self.group then
        self.group = {}
        J:Start(self.group, "pvp", "groups", key, label)
    elseif self.group then
        J:Split(self.group)
    end
end

function G:FinishMatch()
    local match = self.match
    self.match = nil
    if not match then return end
    local result = match.result or "Outcome unavailable"
    local values = {count = 1, wins = result == "Win" and 1 or nil, losses = result == "Loss" and 1 or nil}
    local score = match.score
    local baseline = match.baseline
    if score and baseline then
        for _, key in ipairs({"kills", "honorable", "deaths", "honor", "damage", "healing"}) do
            values[key] = math.max(0, (score[key] or 0) - (baseline[key] or 0))
        end
    end
    J:Finish(match, true, result .. " | Observed participation", values)
end

function G:Score()
    local match = self.match
    if not match then return end
    local name = addon:API("UnitName", "player")
    if not name then return end
    local total = math.min(tonumber(addon:API("GetNumBattlefieldScores")) or 0, 100)
    for index = 1, total do
        local player, kills, honorable, deaths, honor, faction, _, _, _, damage, healing = addon:API("GetBattlefieldScore", index)
        if type(player) == "string" and (player == name or player:match("^([^%-]+)") == name) then
            match.score = {kills = tonumber(kills), honorable = tonumber(honorable), deaths = tonumber(deaths),
                honor = tonumber(honor), damage = tonumber(damage), healing = tonumber(healing)}
            if not match.baseline then match.baseline = match.score end
            if faction == 0 or faction == 1 then match.team = faction end
            break
        end
    end
    local winner = addon:API("GetBattlefieldWinner")
    if not match.result and (winner == 0 or winner == 1) and match.team ~= nil then
        match.result = winner == match.team and "Win" or "Loss"
    end
end

function G:Match()
    local name, kind, difficulty = addon:API("GetInstanceInfo")
    local valid = (kind == "pvp" or kind == "arena") and Active("matches")
    local key = valid and (kind .. ":" .. (name or "Unknown") .. ":" .. tostring(difficulty or 0)) or nil
    if self.match and self.match.key ~= key then self:FinishMatch() end
    if key and not self.match then
        self.match = {kind = kind}
        J:Start(self.match, "pvp", "matches", key, name or (kind == "arena" and "Arena" or "Battleground"))
        self:Score()
    end
end

function G:Honor()
    if not Active("honor") then self.honor, self.hk = nil, nil; return end
    local honor = addon:API("GetHonorCurrency")
    local kills = addon:API("GetPVPLifetimeStats")
    local gained = type(honor) == "number" and self.honor and math.max(0, honor - self.honor) or 0
    local count = type(kills) == "number" and self.hk and math.max(0, kills - self.hk) or 0
    if gained > 0 or count > 0 then
        J:Record("pvp", "honor", "honor", "Honor and honorable kills", {honor = gained, honorable = count})
    end
    self.honor = type(honor) == "number" and honor or nil
    self.hk = type(kills) == "number" and kills or nil
end

function G:Combat(values, now)
    if not Active("performance") then return end
    local label = self.match and self.match.label or "World PvP"
    J:Record("pvp", "performance", label, label, values)
    local last = self.lastPvP
    if last and last.label == label and now - last.at <= 6 then
        J:Record("pvp", "performance", label, label, {seconds = math.max(0, now - last.at)})
    end
    self.lastPvP = {at = now, label = label}
end

function G:Stop()
    if self.group then J:Finish(self.group, true, nil, {count = 1}) end
    self:FinishMatch()
    self.group, self.lastPvP, self.honor, self.hk = nil, nil, nil, nil
end

function G:BeforeSettingsChanged() self:Stop() end
function G:OnSettingsChanged()
    if addon.Runtime.inWorld then self:Group(); self:Match(); self:Honor() end
end

function addon:InitializeGroupTracker()
    J:Define("pvp", {{"groups", "Solo, party and raid"}, {"matches", "Battlegrounds and arenas"},
        {"honor", "Honor and honorable kills"}, {"performance", "PvP combat"}})
    self.TrackerManager:RegisterTracker("pvp", G)
    self:On("PLAYER_ENTERING_WORLD", function() G:OnSettingsChanged() end)
    self:On("PLAYER_LEAVING_WORLD", function() G:Stop() end)
    self:On("PLAYER_LOGOUT", function() G:Stop() end)
    for _, event in ipairs({"PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE"}) do self:On(event, function() G:Group() end) end
    self:On("UPDATE_BATTLEFIELD_SCORE", function() G:Score() end)
    self:On("PLAYER_DEAD", function()
        if G.match then J:Record("pvp", "performance", G.match.label, G.match.label, {deaths = 1}) end
    end)
    for _, event in ipairs({"PLAYER_PVP_KILLS_CHANGED", "PLAYER_HONOR_GAIN", "CURRENCY_DISPLAY_UPDATE"}) do
        self:On(event, function() G:Honor() end)
    end
    self.Runtime:Every("group and match", 2, function() G:Group(); G:Match(); G:Honor() end)
end
