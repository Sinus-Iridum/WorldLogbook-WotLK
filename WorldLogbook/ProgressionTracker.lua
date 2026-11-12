local addon = WorldLogbook
local J = addon.Journal
local P = {questActions = {}}
addon.ProgressionTracker = P

local function Read(name, ...)
    return addon:API(name, ...)
end

local function Active(section)
    return addon.Runtime.inWorld and addon.TrackerManager:CanCollect("progression", section)
end

function P:XP(newLevel)
    if not Active("xp") then self.lastXP = nil; return end
    local level = tonumber(newLevel) or Read("UnitLevel", "player")
    local xp, cap = Read("UnitXP", "player"), Read("UnitXPMax", "player")
    if type(xp) ~= "number" or type(cap) ~= "number" or not level then return end
    local old = self.lastXP
    self.lastXP = {level = level, xp = xp, cap = cap}
    if not old then return end
    if old.level == level and xp < old.xp then
        -- Level-up and XP events can arrive in either order.
        self.lastXP = old
        return
    end
    local amount = old.level == level and xp - old.xp or (math.max(0, old.cap - old.xp) + xp)
    if amount <= 0 or level < old.level then return end
    local now = GetTime()
    local quest = self.rewardXP and now - self.rewardXP < 3
    local combat = addon.CombatTracker
    local kill = combat.lastKillAt and now - combat.lastKillAt < 2
    local key = quest and "quest" or (kill and "kill" or "unclassified")
    local labels = {quest = "XP near quest turn-in", kill = "XP near attributed kill", unclassified = "Unclassified XP"}
    J:Record("progression", "xp", key, labels[key], {xp = amount, count = 1})
end

function P:Level(level)
    level = tonumber(level) or Read("UnitLevel", "player")
    if not level then return end
    local character = addon.currentCharacter
    if character then
        character.level = level
        addon.Database.character.identity.level = level
    end
    if self.level and self.level.key ~= tostring(level) then
        J:Finish(self.level)
        self.level = nil
    end
    if not self.level and Active("levels") then
        self.level = {}
        J:Start(self.level, "progression", "levels", tostring(level), "Level " .. level)
    end
end

local function QuestID(link)
    return type(link) == "string" and tonumber(link:match("|Hquest:(%d+)")) or nil
end

function P:ReadQuests()
    local quests, complete = {}, true
    local total = math.min(tonumber(Read("GetNumQuestLogEntries")) or 0, 100)
    for index = 1, total do
        local title, _, _, _, header, collapsed, _, daily, id = Read("GetQuestLogTitle", index)
        if header and collapsed then complete = false end
        if title and not header then
            if type(id) ~= "number" or id <= 0 then id = QuestID(Read("GetQuestLink", index)) end
            local key = id and ("quest:" .. id) or ("title:" .. title)
            quests[key] = {key = key, name = title, daily = daily == 1 or daily == true, id = id}
        end
    end
    return quests, complete
end

function P:FindQuest(title, id)
    local quests = self.quests or self.visibleQuests or {}
    if id and id > 0 and quests["quest:" .. id] then return quests["quest:" .. id] end
    for _, item in pairs(quests) do if item.name == title then return item end end
    if id and id > 0 then return {key = "quest:" .. id, name = title or ("Quest " .. id)} end
    if title then return {key = "title:" .. title, name = title} end
end

function P:QuestAction(item, action)
    if not item or not Active("quests") then return end
    local now = GetTime()
    local recent = self.questActions[item.key]
    if recent and recent.action == action and now - recent.at < 3 then return end
    self.questActions[item.key] = {action = action, at = now}
    local values = {[action] = 1}
    if action == "completed" and item.daily then values.dailies = 1 end
    J:Record("progression", "quests", item.key, item.name, values,
        {detail = true, note = action .. (item.daily and " | Daily" or "")})
end

function P:QuestUpdate()
    if not Active("quests") then self.quests = nil; return end
    local current, complete = self:ReadQuests()
    if not complete then
        self.quests = nil
        self.visibleQuests = current
        return
    end
    self.visibleQuests = nil
    if self.quests then
        for key, item in pairs(current) do
            if not self.quests[key] then self:QuestAction(item, "accepted") end
        end
        for key, item in pairs(self.quests) do
            if not current[key] then
                local recent = self.questActions[key]
                if not recent or GetTime() - recent.at > 4
                    or (recent.action ~= "completed" and recent.action ~= "abandoned") then
                    self:QuestAction(item, "removed")
                end
            end
        end
    end
    self.quests = current
end

function P:Reward()
    if not (Active("quests") or Active("xp")) then return end
    local item = self.rewardQuest
    if not item then item = self:FindQuest(Read("GetTitleText"), tonumber(Read("GetQuestID"))) end
    self.rewardQuest = nil
    self.rewardXP = GetTime()
    self:QuestAction(item, "completed")
end

function P:Reputation()
    if not Active("reputation") then self.factions = nil; return end
    local previous = self.factions
    local current = {}
    local count = math.min(tonumber(Read("GetNumFactions")) or 0, 150)
    for index = 1, count do
        local name, _, standing, _, _, value, _, _, header, _, hasRep = Read("GetFactionInfo", index)
        if name and type(value) == "number" and (not header or hasRep) then
            current[name] = value
            local old = previous and previous[name]
            if old == nil or value ~= old then
                local delta = old and value - old or 0
                J:Record("progression", "reputation", name, name,
                    {latest = value, standing = tonumber(standing), reputation = math.max(0, delta),
                        lostReputation = math.max(0, -delta), count = old and 1 or 0},
                    {detail = true, note = old and ("Standing change " .. delta) or "Observed standing"})
            end
        end
    end
    self.factions = current
end

function P:Achievements(id)
    if not Active("achievements") or not tonumber(id) then return end
    local _, name, points = Read("GetAchievementInfo", id)
    local category = Read("GetAchievementCategory", id)
    local categoryName = category and Read("GetCategoryInfo", category)
    J:Record("progression", "achievements", "achievement:" .. id, name or ("Achievement " .. id),
        {count = 1, points = tonumber(points)}, {detail = true, note = categoryName})
end

function P:Criteria()
    if not Active("criteria") then self.criteria = nil; return end
    local ids = {Read("GetTrackedAchievements")}
    if type(ids[1]) == "table" then ids = ids[1] end
    self.criteria = self.criteria or {}
    for _, id in ipairs(ids) do
        if tonumber(id) then
            local _, achievement = Read("GetAchievementInfo", id)
            local count = math.min(tonumber(Read("GetAchievementNumCriteria", id)) or 0, 80)
            for index = 1, count do
                local label, _, done, amount, required = Read("GetAchievementCriteriaInfo", id, index)
                if label and type(amount) == "number" then
                    local key = id .. ":" .. index
                    local signature = amount .. "/" .. tostring(required) .. "/" .. tostring(done)
                    if self.criteria[key] ~= signature then
                        self.criteria[key] = signature
                        J:Record("progression", "criteria", key, (achievement or tostring(id)) .. " / " .. label,
                            {latest = amount, high = tonumber(required), count = 1}, {detail = true})
                    end
                end
            end
        end
    end
end

function P:Learned()
    if not Active("learned") then self.known = nil; return end
    local current = {}
    local total = math.min(tonumber(Read("GetNumTitles")) or 0, 300)
    for index = 1, total do
        if Read("IsTitleKnown", index) then
            current["title:" .. index] = Read("GetTitleName", index) or ("Title " .. index)
        end
    end
    for tab = 1, math.min(tonumber(Read("GetNumSpellTabs")) or 0, 12) do
        local _, _, offset, spells = Read("GetSpellTabInfo", tab)
        if type(offset) == "number" and type(spells) == "number" then
            for slot = offset + 1, offset + math.min(spells, 400) do
                local name, rank = Read("GetSpellName", slot, BOOKTYPE_SPELL or "spell")
                local link = name and Read("GetSpellLink", slot, BOOKTYPE_SPELL or "spell")
                local id = type(link) == "string" and link:match("|Hspell:(%d+)")
                if name then
                    local label = name .. (rank and rank ~= "" and (" (" .. rank .. ")") or "")
                    current["spell:" .. (id or label)] = label
                end
            end
        end
    end
    if self.known then
        for key, name in pairs(current) do
            if not self.known[key] then
                J:Record("progression", "learned", key, name, {count = 1}, {detail = true,
                    note = key:match("^title:") and "Title acquired" or "Spell learned"})
            end
        end
    end
    self.known = current
end

function P:Stop()
    if self.level then J:Finish(self.level) end
    self.level, self.lastXP, self.quests, self.factions, self.known = nil, nil, nil, nil, nil
    self.rewardQuest, self.rewardXP, self.abandonQuest, self.criteria, self.visibleQuests = nil, nil, nil, nil, nil
    self.questActions = {}
end

function P:BeforeSettingsChanged() self:Stop() end
function P:OnSettingsChanged()
    if not addon.Runtime.inWorld then return end
    self:Level()
    self:XP()
    self:QuestUpdate()
    self:Reputation()
    self:Learned()
    self:Criteria()
end

function addon:InitializeProgressionTracker()
    J:Define("progression", {{"levels", "Level history"}, {"xp", "Experience"},
        {"quests", "Quests"}, {"achievements", "Achievements"}, {"criteria", "Tracked achievement progress"},
        {"reputation", "Reputation"}, {"learned", "Spells and titles learned"}, {"skills", "Other skill lines"}})
    self.TrackerManager:RegisterTracker("progression", P)
    self:On("PLAYER_ENTERING_WORLD", function() P:OnSettingsChanged() end)
    self:On("PLAYER_LEAVING_WORLD", function() P:Stop() end)
    self:On("PLAYER_LOGOUT", function() P:Stop() end)
    self:On("PLAYER_LEVEL_UP", function(level)
        P:XP(level)
        P:Level(level)
        J:Record("progression", "levels", tostring(level), "Level " .. tostring(level),
            {count = 1}, {detail = true, note = "Level reached"})
    end)
    self:On("PLAYER_XP_UPDATE", function(unit) if not unit or unit == "player" then P:XP() end end)
    self:On("QUEST_LOG_UPDATE", function()
        addon.Runtime:After("quest-log", 0.2, function() P:QuestUpdate() end)
    end)
    self:On("QUEST_ACCEPTED", function(index, id)
        if not Active("quests") then return end
        local name, _, _, _, header, _, _, _, logID = Read("GetQuestLogTitle", index)
        if name and not header then P:QuestAction(P:FindQuest(name, tonumber(id or logID)), "accepted") end
    end)
    self:On("QUEST_COMPLETE", function()
        if Active("quests") or Active("xp") then
            P.rewardQuest = P:FindQuest(Read("GetTitleText"), tonumber(Read("GetQuestID")))
        end
    end)
    self:On("QUEST_FINISHED", function()
        addon.Runtime:After("quest-finished", 0.1, function() P.rewardQuest = nil end)
    end)
    self:On("QUEST_TURNED_IN", function(id)
        P.rewardXP = GetTime()
        P:QuestAction(P:FindQuest(Read("GetTitleText"), tonumber(id)), "completed")
    end)
    self:On("UPDATE_FACTION", function()
        addon.Runtime:After("reputation", 0.4, function() P:Reputation() end)
    end)
    self:On("ACHIEVEMENT_EARNED", function(id) P:Achievements(id) end)
    self:On("CRITERIA_UPDATE", function()
        addon.Runtime:After("achievement-progress", 1, function() P:Criteria() end)
    end)
    for _, event in ipairs({"NEW_TITLE_EARNED", "LEARNED_SPELL_IN_TAB", "SPELLS_CHANGED"}) do
        self:On(event, function() addon.Runtime:After("learned", 0.4, function() P:Learned() end) end)
    end
    if type(hooksecurefunc) == "function" then
        if type(AcceptQuest) == "function" then
            pcall(hooksecurefunc, "AcceptQuest", function()
                if Active("quests") then
                    P:QuestAction(P:FindQuest(Read("GetTitleText"), tonumber(Read("GetQuestID"))), "accepted")
                end
            end)
        end
        if type(GetQuestReward) == "function" then pcall(hooksecurefunc, "GetQuestReward", function() P:Reward() end) end
        if type(SetAbandonQuest) == "function" then
            pcall(hooksecurefunc, "SetAbandonQuest", function()
                if Active("quests") then P.abandonQuest = P:FindQuest(Read("GetAbandonQuestName")) end
            end)
        end
        if type(AbandonQuest) == "function" then
            pcall(hooksecurefunc, "AbandonQuest", function()
                if P.abandonQuest then P:QuestAction(P.abandonQuest, "abandoned") end
                P.abandonQuest = nil
            end)
        end
    end
    self.Runtime:Every("progression maintenance", 3, function()
        if P.level then J:Split(P.level) end
        for key, info in pairs(P.questActions) do
            if GetTime() - info.at > 8 then P.questActions[key] = nil end
        end
    end)
end
