local addon = WorldLogbook
local J = addon.Journal
local S = {equipment = {}, dirty = true, buildDirty = true, cooldowns = {}}
addon.CharacterTracker = S

local function Read(name, ...)
    return addon:API(name, ...)
end

local function Put(target, section, id, label, value)
    if type(value) == "number" and value == value then
        target[section .. "/" .. id] = {section = section, id = id, label = label, value = value}
    end
end

local function Parts(target, section, id, label, base, effective, positive, negative)
    Put(target, section, id, label, effective or base)
    Put(target, section, id .. "_base", label .. " (base)", base)
    Put(target, section, id .. "_positive", label .. " (positive modifier)", positive)
    Put(target, section, id .. "_negative", label .. " (negative modifier)", negative)
end

local attributes = {"Strength", "Agility", "Stamina", "Intellect", "Spirit"}
local resistances = {"Holy", "Fire", "Nature", "Frost", "Shadow", "Arcane"}
local ratings = {
    {"melee", "CR_HIT_MELEE", "Melee hit"}, {"melee", "CR_CRIT_MELEE", "Melee crit"},
    {"melee", "CR_HASTE_MELEE", "Melee haste"}, {"melee", "CR_WEAPON_SKILL", "Weapon skill"},
    {"melee", "CR_WEAPON_SKILL_MAINHAND", "Main-hand weapon skill"},
    {"melee", "CR_WEAPON_SKILL_OFFHAND", "Off-hand weapon skill"},
    {"melee", "CR_EXPERTISE", "Expertise"}, {"melee", "CR_ARMOR_PENETRATION", "Armor penetration"},
    {"ranged", "CR_HIT_RANGED", "Ranged hit"}, {"ranged", "CR_CRIT_RANGED", "Ranged crit"},
    {"ranged", "CR_HASTE_RANGED", "Ranged haste"}, {"ranged", "CR_WEAPON_SKILL_RANGED", "Ranged weapon skill"},
    {"spell", "CR_HIT_SPELL", "Spell hit"}, {"spell", "CR_CRIT_SPELL", "Spell crit"},
    {"spell", "CR_HASTE_SPELL", "Spell haste"}, {"defense", "CR_DEFENSE_SKILL", "Defense"},
    {"defense", "CR_DODGE", "Dodge"}, {"defense", "CR_PARRY", "Parry"}, {"defense", "CR_BLOCK", "Block"},
    {"defense", "CR_HIT_TAKEN_MELEE", "Melee hit taken"}, {"defense", "CR_HIT_TAKEN_RANGED", "Ranged hit taken"},
    {"defense", "CR_HIT_TAKEN_SPELL", "Spell hit taken"}, {"defense", "CR_CRIT_TAKEN_MELEE", "Melee crit taken"},
    {"defense", "CR_CRIT_TAKEN_RANGED", "Ranged crit taken"}, {"defense", "CR_CRIT_TAKEN_SPELL", "Spell crit taken"},
}
local resourceNames = {[0] = "Mana", [1] = "Rage", [2] = "Focus", [3] = "Energy", [6] = "Runic power"}
local classPower = {WARRIOR = 1, ROGUE = 3, DEATHKNIGHT = 6}
local function SumPower(base, positive, negative)
    if type(base) == "number" then return base + (positive or 0) + (negative or 0) end
end

function S:ReadStats()
    local values = {}
    for index, name in ipairs(attributes) do
        Parts(values, "attributes", name:lower(), name, Read("UnitStat", "player", index))
    end
    Put(values, "attributes", "health", "Maximum health", Read("UnitHealthMax", "player"))
    Put(values, "attributes", "healthRegen", "Health regeneration", Read("GetUnitHealthRegenRateFromSpirit", "player"))
    local power = Read("UnitPowerType", "player")
    local current = addon.currentCharacter
    local natural = current and (classPower[current.classFile] or 0)
    for id, name in pairs(resourceNames) do
        if id == power or id == natural then
            Put(values, "attributes", "power" .. id, "Maximum " .. name:lower(),
                Read("UnitPowerMax", "player", id) or Read("UnitManaMax", "player"))
        end
    end
    local mana, casting = Read("GetManaRegen")
    if natural == 0 then
        Put(values, "spell", "manaRegen", "Mana regeneration outside casting", mana)
        Put(values, "spell", "manaCasting", "Mana regeneration while casting", casting)
    end

    local mainSpeed, offSpeed = Read("UnitAttackSpeed", "player")
    local low, high, offLow, offHigh = Read("UnitDamage", "player")
    for _, hand in ipairs({{"Main hand", "main", low, high, mainSpeed},
        {"Off hand", "off", offLow, offHigh, offSpeed}}) do
        local label, key, minDamage, maxDamage, speed = unpack(hand, 1, 5)
        if type(speed) == "number" and speed > 0 then
            Put(values, "melee", key .. "Speed", label .. " speed", speed)
            Put(values, "melee", key .. "Min", label .. " minimum damage", minDamage)
            Put(values, "melee", key .. "Max", label .. " maximum damage", maxDamage)
            if minDamage and maxDamage then
                Put(values, "melee", key .. "DPS", label .. " DPS", (minDamage + maxDamage) / (2 * speed))
            end
        end
    end
    local mainSkill, mainBonus, offSkill, offBonus = Read("UnitAttackBothHands", "player")
    Put(values, "melee", "mainSkill", "Main-hand weapon skill", SumPower(mainSkill, mainBonus))
    if offSpeed then Put(values, "melee", "offSkill", "Off-hand weapon skill", SumPower(offSkill, offBonus)) end
    Put(values, "melee", "ap", "Attack power", SumPower(Read("UnitAttackPower", "player")))
    Put(values, "melee", "crit", "Melee critical chance (%)", Read("GetCritChance"))
    Put(values, "melee", "expertise", "Expertise", Read("GetExpertise"))
    Put(values, "melee", "expertisePercent", "Expertise reduction (%)", Read("GetExpertisePercent"))
    Put(values, "melee", "armorPen", "Armor penetration (%)", Read("GetArmorPenetration"))

    local ranged = Read("GetInventoryItemLink", "player", 18)
    if ranged and select(9, Read("GetItemInfo", ranged)) == "INVTYPE_RELIC" then ranged = nil end
    if ranged then
        local speed, minDamage, maxDamage = Read("UnitRangedDamage", "player")
        if speed and speed > 0 and minDamage and maxDamage then
            Put(values, "ranged", "speed", "Ranged attack speed", speed)
            Put(values, "ranged", "min", "Minimum ranged damage", minDamage)
            Put(values, "ranged", "max", "Maximum ranged damage", maxDamage)
            Put(values, "ranged", "dps", "Ranged DPS", (minDamage + maxDamage) / (2 * speed))
        end
        local skill, bonus = Read("UnitRangedAttack", "player")
        Put(values, "ranged", "skill", "Ranged weapon skill", SumPower(skill, bonus))
        Put(values, "ranged", "ap", "Ranged attack power", SumPower(Read("UnitRangedAttackPower", "player")))
        Put(values, "ranged", "crit", "Ranged critical chance (%)", Read("GetRangedCritChance"))
    end

    for _, info in ipairs(ratings) do
        local section, token, label = unpack(info)
        local index = _G[token]
        if index and (section ~= "ranged" or ranged) then
            Put(values, section, token, label .. " rating", Read("GetCombatRating", index))
            Put(values, section, token .. "Bonus", label .. " bonus", Read("GetCombatRatingBonus", index))
        end
    end
    local base, effective, _, pos, neg = Read("UnitArmor", "player")
    Parts(values, "defense", "armor", "Armor", base, effective, pos, neg)
    local defense, bonus = Read("UnitDefense", "player")
    Put(values, "defense", "defense", "Defense skill", SumPower(defense, bonus))
    for _, entry in ipairs({{"GetDodgeChance", "Dodge chance (%)"}, {"GetParryChance", "Parry chance (%)"},
        {"GetBlockChance", "Block chance (%)"}, {"GetShieldBlock", "Shield block value"}}) do
        Put(values, "defense", entry[1], entry[2], Read(entry[1]))
    end
    if CR_CRIT_TAKEN_MELEE and CR_CRIT_TAKEN_RANGED and CR_CRIT_TAKEN_SPELL then
        local melee = Read("GetCombatRating", CR_CRIT_TAKEN_MELEE)
        local range = Read("GetCombatRating", CR_CRIT_TAKEN_RANGED)
        local spell = Read("GetCombatRating", CR_CRIT_TAKEN_SPELL)
        if melee and range and spell then
            Put(values, "defense", "resilience", "Resilience", math.min(melee, range, spell))
        end
    end
    Put(values, "spell", "healing", "Bonus healing", Read("GetSpellBonusHealing"))
    Put(values, "spell", "penetration", "Spell penetration", Read("GetSpellPenetration"))
    for index, name in ipairs(resistances) do
        Put(values, "spell", "power" .. index, name .. " spell damage", Read("GetSpellBonusDamage", index + 1))
        Put(values, "spell", "crit" .. index, name .. " critical chance (%)", Read("GetSpellCritChance", index + 1))
        if index > 1 then
            Parts(values, "resistance", name:lower(), name .. " resistance", Read("UnitResistance", "player", index))
        end
    end
    return values
end

function S:FlushStats()
    if not self.stats then return end
    local duration = math.max(0, GetTime() - self.statStarted)
    if duration > 0 then
        for _, stat in pairs(self.stats) do
            J:Record("characterStats", stat.section, stat.id, stat.label,
                {weighted = stat.value * duration, weight = duration}, {context = self.statContext, at = self.statAt})
        end
    end
    self.statStarted, self.statContext, self.statAt = GetTime(), J:Context(), time()
end

function S:UpdateStats()
    if not addon.TrackerManager:CanCollect("characterStats") then return end
    if self.statAt and (addon:Day(self.statAt) ~= addon:Day()
        or self.statContext.zone ~= J:Context().zone) then self:FlushStats() end
    if not self.dirty then return end
    self.dirty = false
    local current = self:ReadStats()
    local changed = {}
    local previous = self.stats or {}
    for key, stat in pairs(current) do
        local before = previous[key]
        if (not before or before.value ~= stat.value)
            and addon.TrackerManager:CanCollect("characterStats", stat.section) then
            changed[#changed + 1] = stat
        end
    end
    local removed = false
    for key in pairs(previous) do if not current[key] then removed = true; break end end
    if #changed == 0 and not removed and self.stats then return end
    self:FlushStats()
    self.stats, self.statStarted, self.statContext, self.statAt = current, GetTime(), J:Context(), time()
    local summary, points = {}, {}
    table.sort(changed, function(a, b) return a.label < b.label end)
    for _, stat in ipairs(changed) do
        local value = stat.value
        J:Record("characterStats", stat.section, stat.id, stat.label,
            {count = 1, latest = value, firstValue = value, low = value, high = value})
        points[stat.label] = value
        if #summary < 8 then summary[#summary + 1] = stat.label .. " " .. string.format("%.2f", value) end
    end
    if #changed > 0 then
        J:Record("characterStats", "snapshots", "stat-change", "Character sheet change",
            {count = 1, changed = #changed}, {detail = true, note = table.concat(summary, " | "), points = points})
    end
end

local function ItemName(link, id)
    return type(link) == "string" and link:match("%[(.-)%]") or "Item " .. id
end

function S:UpdateEquipment()
    if not self.buildDirty or not addon.TrackerManager:CanCollect("characterStats") then return end
    self.buildDirty = false
    local gearIDs, itemLevel, items = {}, 0, 0
    for slot = 1, 19 do
        local link = Read("GetInventoryItemLink", "player", slot)
        local id = type(link) == "string" and link:match("|Hitem:(%d+)")
        local old = self.equipment[slot]
        if old and (old.itemLink ~= link or not addon.TrackerManager:CanCollect("characterStats", "equipment")) then
            J:Finish(old)
            self.equipment[slot] = nil
        end
        if id then
            gearIDs[#gearIDs + 1] = slot .. ":" .. id
            local _, _, _, level = Read("GetItemInfo", link)
            if type(level) == "number" then itemLevel, items = itemLevel + level, items + 1 end
            if not self.equipment[slot] and addon.TrackerManager:CanCollect("characterStats", "equipment") then
                local name = ItemName(link, id)
                local timer = {itemLink = link}
                J:Start(timer, "characterStats", "equipment", "slot:" .. slot .. "/item:" .. id, name)
                self.equipment[slot] = timer
                local current, maxDurability = Read("GetInventoryItemDurability", slot)
                timer.durability = current
                J:Record("characterStats", "equipment", timer.key, name, {count = 1,
                    latest = current, high = maxDurability, itemLevel = level},
                    {detail = true, note = "Equipment slot " .. slot})
            elseif self.equipment[slot] then
                local timer = self.equipment[slot]
                local current, maximum = Read("GetInventoryItemDurability", slot)
                if type(current) == "number" and timer.durability ~= current then
                    timer.durability = current
                    J:Record("characterStats", "equipment", timer.key, timer.label,
                        {latest = current, high = maximum}, {detail = true, note = "Durability change"})
                end
            end
        end
    end
    local group = Read("GetActiveTalentGroup") or 1
    local talent, parts = {}, {}
    for tab = 1, (Read("GetNumTalentTabs") or 0) do
        local label, _, points = Read("GetTalentTabInfo", tab, false, false, group)
        if label and points then talent[#talent + 1] = label .. " " .. points end
    end
    for index = 1, (Read("GetNumGlyphSockets") or 0) do
        local _, _, _, spell = Read("GetGlyphSocketInfo", index)
        if type(spell) == "number" then parts[#parts + 1] = tostring(spell) end
    end
    local key = table.concat(gearIDs, ",") .. "/" .. group .. "/" .. table.concat(talent, ",")
        .. "/" .. table.concat(parts, ",")
    if self.build and self.build.signature ~= key then
        J:Finish(self.build)
        self.build = nil
    end
    if not self.build and addon.TrackerManager:CanCollect("characterStats", "builds") then
        local label = #talent > 0 and table.concat(talent, " / ") or ("Build " .. group)
        self.build = {signature = key}
        J:Start(self.build, "characterStats", "builds", key, label)
        J:Record("characterStats", "builds", key, label,
            {count = 1, latest = items > 0 and itemLevel / items or nil},
            {detail = true, note = "Gear " .. table.concat(gearIDs, ", ") .. " | Glyph IDs " .. table.concat(parts, ", ")})
    end
end

function S:Trinkets(unit, spellName)
    if unit ~= "player" or not spellName or not addon.TrackerManager:CanCollect("characterStats", "equipment") then return end
    for slot = 13, 14 do
        local link = Read("GetInventoryItemLink", "player", slot)
        local id = type(link) == "string" and link:match("|Hitem:(%d+)")
        local itemSpell = id and Read("GetItemSpell", tonumber(id))
        if itemSpell == spellName then
            J:Record("characterStats", "equipment", "slot:" .. slot .. "/item:" .. id, ItemName(link, id), {uses = 1})
        end
    end
end

function S:Stop()
    self:FlushStats()
    self.stats, self.statAt, self.statContext = nil, nil, nil
    for _, timer in pairs(self.equipment) do J:Finish(timer) end
    self.equipment = {}
    if self.build then J:Finish(self.build) end
    self.build = nil
    self.dirty, self.buildDirty = true, true
end

function S:BeforeSettingsChanged() self:Stop() end
function S:OnSettingsChanged()
    if addon.Runtime.inWorld then
        self:UpdateStats()
        self:UpdateEquipment()
    end
end

function addon:InitializeCharacterTracker()
    J:Define("characterStats", {{"attributes", "Base stats"}, {"melee", "Melee"}, {"ranged", "Ranged"},
        {"spell", "Spell combat"}, {"defense", "Defenses"}, {"resistance", "Resistances"},
        {"snapshots", "Stat timeline"}, {"equipment", "Equipment"}, {"builds", "Gear and builds"}})
    self.TrackerManager:RegisterTracker("characterStats", S)
    self:On("PLAYER_ENTERING_WORLD", function() S:OnSettingsChanged() end)
    self:On("PLAYER_LEAVING_WORLD", function() S:Stop() end)
    self:On("PLAYER_LOGOUT", function() S:Stop() end)
    for _, event in ipairs({"UNIT_STATS", "UNIT_RESISTANCES", "UNIT_ATTACK_POWER", "UNIT_RANGED_ATTACK_POWER",
        "UNIT_DAMAGE", "UNIT_ATTACK_SPEED", "UNIT_AURA", "UNIT_MAXHEALTH", "UNIT_MAXMANA"}) do
        self:On(event, function(unit) if unit == "player" then S.dirty = true end end)
    end
    for _, event in ipairs({"PLAYER_EQUIPMENT_CHANGED", "COMBAT_RATING_UPDATE", "PLAYER_TALENT_UPDATE",
        "ACTIVE_TALENT_GROUP_CHANGED", "GLYPH_UPDATED", "PLAYER_LEVEL_UP", "UPDATE_INVENTORY_DURABILITY"}) do
        self:On(event, function() S.dirty, S.buildDirty = true, true end)
    end
    self:On("UNIT_SPELLCAST_SUCCEEDED", function(...) S:Trinkets(...) end)
    self.Runtime:Every("character stats", function() return addon.Database.account.settings.statInterval end,
        function()
            S:UpdateStats()
            S:UpdateEquipment()
            for _, timer in pairs(S.equipment) do J:Split(timer) end
            if S.build then J:Split(S.build) end
        end)
end
