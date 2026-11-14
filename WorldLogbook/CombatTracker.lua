-- Wrath combat-log header: time, event, source GUID/name/flags, destination GUID/name/flags.
local addon = WorldLogbook
local J = addon.Journal
local C = {enemies = {}, auras = {}, playerBuffs = {}, summons = {}, casts = {}, sent = {}, castSerial = 0}
addon.CombatTracker = C
local quiet = 6
local bossIDs = {
    [36612] = true, [36855] = true, [37813] = true, [36626] = true, [36627] = true,
    [36678] = true, [37970] = true, [37972] = true, [37973] = true, [37955] = true,
    [36789] = true, [36853] = true, [36597] = true, [15989] = true, [15990] = true,
    [28860] = true, [28859] = true, [33113] = true, [33293] = true, [33288] = true,
}

local function Allowed(category, section)
    return addon.TrackerManager:CanCollect(category, section)
end

local function Has(flags, constant)
    return type(flags) == "number" and bit and bit.band and bit.band(flags, constant) ~= 0
end

local function IsPlayer(guid, flags)
    return Has(flags, COMBATLOG_OBJECT_TYPE_PLAYER or 0x400)
        or (type(guid) == "string" and guid:match("^0x0") ~= nil)
end

local function NPCID(guid)
    if type(guid) ~= "string" then return nil end
    if guid:match("^0xF1[35]0") then return tonumber(guid:sub(7, 12), 16) end
    return tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
end

function addon:RegisterBoss(npcID)
    npcID = tonumber(npcID)
    if npcID and npcID > 0 and npcID % 1 == 0 then bossIDs[npcID] = true end
end

local function Opponent(guid, name, flags)
    if not guid or guid == "" or (type(guid) == "string" and guid:match("^0x0+$")) then return end
    if IsPlayer(guid, flags) then
        if addon.Database.account.settings.playerDetails and addon:Text(name, 110) then
            return "player:" .. name, name, true
        end
        return "player:aggregate", "Enemy players", true
    end
    local id = NPCID(guid)
    local label = addon:Text(name, 110)
    if id or label then return id and ("npc:" .. id) or ("creature:" .. label), label or ("NPC " .. id), false, id end
end

local function Add(values, key, amount)
    if type(amount) == "number" and amount > 0 then values[key] = (values[key] or 0) + amount end
end

local function Count(values, key)
    values[key] = (values[key] or 0) + 1
end

local function Peak(values, key, amount)
    if type(amount) == "number" then values[key] = math.max(values[key] or 0, amount) end
end

local schools = {[1] = "Physical", [2] = "Holy", [4] = "Fire", [8] = "Nature", [16] = "Frost",
    [32] = "Shadow", [64] = "Arcane"}

function C:CloseFight()
    local fight = self.fight
    if not fight then return end
    self.fight = nil
    local duration = math.max(0, fight.last - fight.started)
    local values = fight.values
    values.count, values.seconds, values.longest, values.shortest = 1, duration, duration, duration
    local label = fight.pvp and "PvP encounter" or "PvE encounter"
    local result = fight.died and "Player died" or (values.kills and "Attributed kill" or "Ended")
    local note = result .. " | " .. (fight.context.zone or "Unknown location")
    if Allowed("combat", "encounters") then
        J:Record("combat", "encounters", fight.pvp and "pvp" or "pve", label, values,
            {detail = true, note = note, at = fight.at, context = fight.context})
    end
    if fight.boss and Allowed("combat", "bosses") then
        local boss = fight.boss
        local difficulty = fight.difficulty or "Unknown difficulty"
        local bossValues = {
            count = 1, seconds = duration, longest = duration, shortest = duration,
            kills = boss.killed and 1 or 0, deaths = fight.died and 1 or 0,
            wipes = fight.groupDefeated and not boss.killed and 1 or 0,
            damage = values.damage, taken = values.taken, healing = values.healing,
        }
        J:Record("combat", "bosses", boss.key .. "/" .. difficulty, boss.name .. " (" .. difficulty .. ")",
            bossValues, {detail = true, note = "Observed boss engagement | " .. note,
                at = fight.at, context = fight.context})
    end
    self.previousFightEnd = fight.last
end

function C:Engage(now, pvp, id, name, guid)
    if not (Allowed("combat", "encounters") or Allowed("combat", "bosses")) then return end
    local fight = self.fight
    if fight and now - fight.last > quiet then self:CloseFight(); fight = nil end
    if not fight then
        local gap = self.previousFightEnd and math.max(0, now - self.previousFightEnd) or nil
        local snapshot = addon.WorldTracker.currentSnapshot
        fight = {started = now, last = now, at = time(), context = J:Context(),
            values = {gapSeconds = gap, gapCount = gap and 1 or 0},
            difficulty = snapshot and snapshot.difficultyName}
        self.fight = fight
    end
    fight.last = now
    if pvp then fight.pvp = true end
    if id and Allowed("combat", "bosses") and not fight.boss then
        local targetBoss = guid == addon:API("UnitGUID", "target")
            and addon:API("UnitClassification", "target") == "worldboss"
        if bossIDs[id] or targetBoss then
            fight.boss = {key = "npc:" .. id, guid = guid, name = name or ("NPC " .. id)}
        end
    end
    return fight
end

function C:CloseEnemy(guid)
    local entry = self.enemies[guid]
    if not entry then return end
    self.enemies[guid] = nil
    local duration = math.max(0, entry.last - entry.started)
    entry.values.count = 1
    entry.values.seconds = duration
    entry.values.longest = duration
    entry.values.shortest = duration
    J:Record("enemies", "engagements", entry.key, entry.label, entry.values,
        {at = entry.at, context = entry.context, detail = true,
         note = entry.npc and ("Spawn " .. guid) or nil})
end

function C:TouchEnemy(guid, key, label, npc, now)
    if not key or not Allowed("enemies", "engagements") then return end
    local enemy = self.enemies[guid]
    if enemy and now - enemy.last > quiet then self:CloseEnemy(guid); enemy = nil end
    if not enemy then
        enemy = {key = key, label = label, npc = npc, started = now, at = time(),
            context = J:Context(), values = {}}
        self.enemies[guid] = enemy
    end
    enemy.last = now
    return enemy.values
end

function C:UpdateState(inCombat)
    if inCombat and Allowed("combat", "state") then
        if not self.state then
            self.state = {}
            J:Start(self.state, "combat", "state", "combat", "Combat state")
        end
    else
        if self.state then J:Finish(self.state, true, nil, {count = 1}) end
        self.state = nil
    end
end

function C:FinishAura(key)
    local timer = self.auras[key]
    if not timer then return end
    J:Finish(timer, false, nil, {count = 1})
    self.auras[key] = nil
end

function C:UpdatePet()
    local guid = addon:API("UnitGUID", "pet")
    self.pet = guid
    if self.petTimer and (guid ~= self.petTimer.guid or not Allowed("combat", "pets")) then
        J:Finish(self.petTimer)
        self.petTimer = nil
    end
    if guid and not self.petTimer and Allowed("combat", "pets") then
        local name = addon:API("UnitName", "pet") or "Pet"
        self.petTimer = {guid = guid}
        J:Start(self.petTimer, "combat", "pets", name, name)
        J:Record("combat", "pets", name, name, {summons = 1})
    end
end

local function SpellKey(id, name, rank)
    if tonumber(id) and tonumber(id) > 0 then return "spell:" .. id end
    if not name or name == "" then return end
    local link = addon:API("GetSpellLink", name)
    local fromLink = type(link) == "string" and link:match("|Hspell:(%d+)")
    return fromLink and ("spell:" .. fromLink) or ("name:" .. name .. "/" .. (rank or ""))
end

function C:UpdatePlayerBuffs()
    if not addon.Runtime.inWorld or not Allowed("spells", "playerBuffs") then return end
    local seen = {}
    for index = 1, 64 do
        local name, rank, _, _, _, _, _, _, _, _, spellID = addon:API("UnitAura", "player", index, "HELPFUL")
        if not name or name == "" then break end
        local key = SpellKey(spellID, name, rank)
        seen[key] = true
        if not self.playerBuffs[key] then
            local timer = {}
            local label = rank and rank ~= "" and (name .. " (" .. rank .. ")") or name
            J:Start(timer, "spells", "playerBuffs", key, label)
            self.playerBuffs[key] = timer
        end
    end
    -- Stacks, refreshes and simultaneous copies share one interval per spell.
    for key, timer in pairs(self.playerBuffs) do
        if not seen[key] then
            J:Finish(timer, true, nil, {count = 1})
            self.playerBuffs[key] = nil
        end
    end
end

function C:CastSent(unit, name, rank)
    if unit ~= "player" or not Allowed("spells", "casts") or not name then return end
    local key = SpellKey(nil, name, rank)
    if not key then return end
    local attempt = {name = name, key = key, at = GetTime(), rank = rank}
    self.sent[unit] = attempt
    self.castSerial = self.castSerial + 1
    attempt.serial = self.castSerial
    -- Wait for a cast event to resolve the spell ID when the client supplies one.
    addon.Runtime:After("cast-attempt-" .. unit, 2, function()
        if C.sent[unit] == attempt then
            J:Record("spells", "casts", attempt.key, name, {attempts = 1})
            attempt.recorded = true
        end
    end)
end

function C:Attempt(unit, name, rank, id)
    local attempt = self.sent[unit]
    local key = SpellKey(id, name, rank)
    if not key then return end
    if not attempt or attempt.name ~= name or GetTime() - attempt.at > 20 then
        attempt = {name = name, at = GetTime(), key = key}
        self.sent[unit] = attempt
    elseif not attempt.recorded then
        attempt.key = key
    end
    if not attempt.recorded then
        J:Record("spells", "casts", attempt.key, name, {attempts = 1})
        attempt.recorded = true
    end
    return attempt
end

function C:CastStarted(unit, name, rank, id, channel)
    if unit ~= "player" or not Allowed("spells", "casts") then return end
    local actual, actualRank, _, _, started, ended = addon:API(channel and "UnitChannelInfo" or "UnitCastingInfo", unit)
    name, rank = actual or name, actualRank or rank
    if not name then return end
    local previous = self.casts[unit]
    if previous then self:FinishCast(unit, previous, "cancelled") end
    local attempt
    if channel and self.lastSuccess and self.lastSuccess.name == name and GetTime() - self.lastSuccess.at < 0.4 then
        attempt = self.lastSuccess
        attempt.channel = true
    else
        attempt = self:Attempt(unit, name, rank, id)
    end
    local now = GetTime()
    local start = type(started) == "number" and started / 1000 or now
    local finish = type(ended) == "number" and ended / 1000 or nil
    self.casts[unit] = {name = name, key = attempt and attempt.key or SpellKey(id, name, rank),
        started = (start <= now and now - start < 2) and start or now, ends = finish, channel = channel}
end

function C:FinishCast(unit, cast, outcome)
    if self.casts[unit] ~= cast then return end
    self.casts[unit] = nil
    local ended = cast.stoppedAt or GetTime()
    if cast.ends and cast.ends >= cast.started then ended = math.min(ended, cast.ends) end
    local elapsed = math.max(0, ended - cast.started)
    local values = cast.channel and {channelSeconds = elapsed, channels = 1}
        or {castSeconds = elapsed, timedCasts = 1, longest = elapsed}
    if outcome then values[outcome] = 1 end
    J:Record("spells", "casts", cast.key, cast.name, values)
end

function C:CastOutcome(unit, name, rank, id, outcome)
    if unit ~= "player" or not name or not Allowed("spells", "casts") then return end
    local attempt = self:Attempt(unit, name, rank, id)
    if not attempt then return end
    self.sent[unit] = nil
    local cast = self.casts[unit]
    if cast and cast.name ~= name then cast = nil end
    if cast and (not cast.channel or outcome ~= "successes") then self:FinishCast(unit, cast) end
    local values = {[outcome] = 1}
    if outcome == "successes" then
        local now = GetTime()
        self.spellUses = self.spellUses or {}
        local last = self.spellUses[attempt.key]
        if last then values.gapSeconds, values.gapCount = now - last, 1 end
        self.spellUses[attempt.key] = now
        local started, duration = addon:API("GetSpellCooldown", name)
        if type(started) == "number" and started > 0 and type(duration) == "number" and duration > 1.6
            and now - started < 0.6 then values.cooldowns = 1 end
    end
    J:Record("spells", "casts", attempt.key, name, values)
    if outcome == "successes" and not cast then
        local success = {key = attempt.key, name = name, at = GetTime()}
        self.lastSuccess = success
        self.castSerial = self.castSerial + 1
        addon.Runtime:After("instant-" .. self.castSerial, 0.25, function()
            if not success.channel and not addon:API("UnitChannelInfo", "player") then
                J:Record("spells", "casts", success.key, success.name, {instant = 1})
            end
        end)
    end
end

function C:CastStopped(unit, channel)
    local cast = self.casts[unit]
    if not cast or cast.channel ~= channel then return end
    cast.stoppedAt = GetTime()
    if channel then
        self:FinishCast(unit, cast)
        self.sent[unit] = nil
    else
        addon.Runtime:After("stop-cast-" .. unit, 0.15, function()
            if self.casts[unit] == cast then
                self:FinishCast(unit, cast, "cancelled")
                self.sent[unit] = nil
            end
        end)
    end
end

function C:OnLog(_, event, source, sourceName, sourceFlags, dest, destName, destFlags, ...)
    if not addon.Runtime.inWorld or addon.TrackerManager:IsPaused() or type(event) ~= "string" then return end
    if not (Allowed("combat") or Allowed("enemies") or Allowed("spells") or Allowed("pvp", "performance")
        or Allowed("professions", "farming") or Allowed("progression", "xp")) then return end
    local player = self.player or addon:API("UnitGUID", "player")
    if not player then return end
    local now = GetTime()
    local fromPet = source and (source == self.pet or (self.summons[source] or 0) > now)
    local toPet = dest and (dest == self.pet or (self.summons[dest] or 0) > now)
    local fromUs = source == player or fromPet
    local toUs = dest == player or toPet

    if event == "UNIT_DIED" or event == "UNIT_DESTROYED" then
        for key, aura in pairs(self.auras) do
            if aura.target == dest then self:FinishAura(key) end
        end
        if self.enemies[dest] then
            Count(self.enemies[dest].values, "defeats")
            self:CloseEnemy(dest)
        end
        if toPet then
            local label = self.petTimer and self.petTimer.label or "Pet or guardian"
            J:Record("combat", "pets", label, label, {deaths = 1}, {detail = true})
        end
        return
    end
    if not fromUs and not toUs then return end
    if event == "SPELL_SUMMON" and fromUs and dest then
        if self.summons[dest] == nil and Allowed("combat", "pets") then
            local label = addon:Text(destName, 110) or "Guardian"
            J:Record("combat", "pets", label, label, {summons = 1})
        end
        self.summons[dest] = now + 180
        return
    end

    local a, b, c, d, e, f, g, h, i, j, k = ...
    local kind, amount, over, school, resisted, blocked, absorbed, crit
    local spell, spellName, effect, periodic
    if event == "SWING_DAMAGE" then
        kind, amount, over, school, resisted, blocked, absorbed, crit = "damage", a, b, c, d, e, f, g
    elseif event == "ENVIRONMENTAL_DAMAGE" then
        kind, amount, over, school, resisted, blocked, absorbed, crit = "damage", b, c, d, e, f, g, h
        effect = type(a) == "string" and a or nil
    elseif event == "SPELL_DAMAGE" or event == "RANGE_DAMAGE" or event == "SPELL_PERIODIC_DAMAGE"
        or event == "DAMAGE_SHIELD" or event == "DAMAGE_SPLIT" then
        kind, spell, spellName = "damage", a, b
        amount, over, school, resisted, blocked, absorbed, crit = d, e, f or c, g, h, i, j
        periodic = event == "SPELL_PERIODIC_DAMAGE"
    elseif event == "SPELL_HEAL" or event == "SPELL_PERIODIC_HEAL" or event == "SPELL_BUILDING_HEAL" then
        kind, spell, spellName = "heal", a, b
        amount, over, crit = d, e, (type(g) == "boolean" and g) or (type(f) == "boolean" and f)
    elseif event == "SWING_MISSED" or event == "SPELL_MISSED" or event == "RANGE_MISSED"
        or event == "SPELL_PERIODIC_MISSED" or event == "DAMAGE_SHIELD_MISSED" then
        kind = "miss"
        if event == "SWING_MISSED" then effect = a
        else spell, spellName, effect = a, b, d end
    elseif event == "PARTY_KILL" and fromUs then
        kind = "kill"
    elseif event == "SPELL_INTERRUPT" or event == "SPELL_DISPEL" or event == "SPELL_STOLEN" then
        kind, spell, spellName = event == "SPELL_INTERRUPT" and "interrupt" or "dispel", a, b
    elseif event == "SPELL_CAST_SUCCESS" and fromPet then
        local label = addon:Text(sourceName, 110) or "Pet or guardian"
        J:Record("combat", "pets", label, label, {abilities = 1})
        if a and b then J:Record("spells", "utility", SpellKey(a, b), b, {petUses = 1}) end
        return
    elseif event == "SPELL_AURA_APPLIED" or event == "SPELL_AURA_REMOVED"
        or event == "SPELL_AURA_REFRESH" then
        if not dest or not a or not b or not Allowed("spells", "auras") then return end
        local auraKey = tostring(a) .. "/" .. tostring(source or "") .. "/" .. dest
        if event == "SPELL_AURA_REMOVED" then
            self:FinishAura(auraKey)
        elseif not self.auras[auraKey] then
            local timer = {target = dest, hostile = d == "DEBUFF" and dest ~= player and not toPet}
            local label = b .. (d == "DEBUFF" and " (debuff)" or " (buff)")
            J:Start(timer, "spells", "auras", "spell:" .. a .. "/" .. tostring(d), label)
            self.auras[auraKey] = timer
        end
        return
    else
        return
    end

    local hostile = kind == "damage" or kind == "miss" or kind == "kill" or kind == "interrupt"
    local other = fromUs and dest or source
    local otherName = fromUs and destName or sourceName
    local otherFlags = fromUs and destFlags or sourceFlags
    local key, label, pvp, npc
    if hostile and not (fromUs and toUs) then key, label, pvp, npc = Opponent(other, otherName, otherFlags) end
    if IsPlayer(other, otherFlags) and Has(otherFlags, COMBATLOG_OBJECT_REACTION_FRIENDLY or 0x10) then
        key, label, pvp, npc = nil, nil, nil, nil
    end
    local fight = hostile and key and self:Engage(now, pvp, npc, label, other) or self.fight
    local enemy = key and self:TouchEnemy(other, key, label, npc, now)
    local values, spellValues = {}, {}
    local amountValue = math.max(0, tonumber(amount) or 0)
    if kind == "damage" then
        if fromUs then
            values.damage, values.hits, values.overkill = amountValue, 1, math.max(0, tonumber(over) or 0)
            values[periodic and "periodic" or "direct"] = amountValue
            values[crit and "criticalDamage" or "noncriticalDamage"] = amountValue
            Peak(values, "peak", amountValue)
            if crit then values.crits = 1; Peak(values, "peakCrit", amountValue) end
            spellValues = values
        end
        if toUs and not toPet then
            values.taken, values.hitsTaken = amountValue, 1
            if crit then values.criticalTaken = amountValue end
            values.resisted, values.blocked, values.absorbed = tonumber(resisted), tonumber(blocked), tonumber(absorbed)
            Peak(values, "peakTaken", amountValue)
            if Allowed("combat", "deaths") then
                self.lastDamage = {key = key or effect or "unknown", label = label or effect or "Unknown cause",
                    at = now, taken = amountValue, pvp = pvp}
            end
        end
        local schoolLabel = schools[school] or "Mixed or unknown"
        J:Record("combat", "damageSchools", "school:" .. tostring(school or 0), schoolLabel .. " damage", values)
    elseif kind == "heal" then
        local overheal = math.max(0, tonumber(over) or 0)
        local effective = math.max(0, amountValue - overheal)
        if fromUs then
            values.healing, values.effective, values.overhealing, values.heals = amountValue, effective, overheal, 1
            if crit then values.criticalHeals = 1 end
            Peak(values, "peakHeal", amountValue)
            spellValues = values
        end
        if toUs and not toPet then values.healingReceived = effective end
        if fromUs then
            local category = dest == player and "Self" or (toPet and "Owned unit"
                or (IsPlayer(dest, destFlags) and "Other players" or "Other units"))
            J:Record("combat", "healingTargets", category, category, values)
        end
    elseif kind == "miss" then
        values[fromUs and "misses" or "avoidances"] = 1
        if type(effect) == "string" then
            J:Record("combat", "avoidance", (fromUs and "out:" or "in:") .. effect,
                (fromUs and "Outgoing " or "Incoming ") .. effect, {count = 1})
        end
        spellValues = values
    elseif kind == "kill" then
        values.kills = 1
        self.lastKillAt = now
        if addon.ProfessionTracker and not pvp then addon.ProfessionTracker:Signal("kill", 1) end
        if fight and fight.boss and fight.boss.guid == dest then fight.boss.killed = true end
    elseif kind == "interrupt" or kind == "dispel" then
        local action = kind == "interrupt" and "interrupts" or "dispels"
        values[fromUs and action or (action .. "Taken")] = 1
        spellValues = values
    end

    if fight and (hostile or now - fight.last <= quiet) then
        for metric, value in pairs(values) do
            if metric:match("^peak") then Peak(fight.values, metric, value) else Add(fight.values, metric, value) end
        end
    end
    if enemy then
        for metric, value in pairs(values) do
            if not metric:match("^peak") then Add(enemy, metric, value) end
        end
    end
    J:Record("combat", "performance", "overall", "Player and owned units", values)
    if fromPet then
        local petLabel = self.petTimer and source == self.pet and self.petTimer.label
            or addon:Text(sourceName, 110) or "Pet or guardian"
        J:Record("combat", "pets", petLabel, petLabel, values)
    end
    if fromUs and spell and spellName and next(spellValues) then
        J:Record("spells", "output", SpellKey(spell, spellName), spellName, spellValues)
    end
    if addon.GroupTracker and (pvp or (kind == "heal" and addon.GroupTracker.match)) then
        addon.GroupTracker:Combat(values, now)
    end
    if kind == "kill" then self:CloseEnemy(dest) end
end

local function GroupDefeated()
    local raid = tonumber(addon:API("GetNumRaidMembers")) or 0
    local party = tonumber(addon:API("GetNumPartyMembers")) or 0
    if raid == 0 and party == 0 then return false end
    local prefix, count = raid > 0 and "raid" or "party", raid > 0 and raid or party
    for index = 1, count do
        local unit = prefix .. index
        if not addon:API("UnitExists", unit) or not addon:API("UnitIsDeadOrGhost", unit) then return false end
    end
    return true
end

function C:Death()
    if self.fight then
        self.fight.died = true
        if self.fight.boss then self.fight.groupDefeated = GroupDefeated() end
    end
    local damage = self.lastDamage
    if damage and GetTime() - damage.at > 12 then damage = nil end
    local label = damage and damage.label or "Unknown cause"
    local key = damage and damage.key or "unknown"
    local values = {count = 1, taken = damage and damage.taken}
    if self.lastDeath then values.gapSeconds, values.gapCount = GetTime() - self.lastDeath, 1 end
    self.lastDeath = GetTime()
    if damage and damage.pvp and addon.GroupTracker and not addon.GroupTracker.match then
        addon.GroupTracker:Combat({deaths = 1}, self.lastDeath)
    end
    J:Record("combat", "deaths", key, label, values, {detail = true, note = "Cause inferred from the last observed hit"})
end

function C:Close(category)
    if not category or category == "combat" then
        self:CloseFight()
        self:UpdateState(false)
        self.previousFightEnd, self.lastDamage = nil, nil
        if self.petTimer then J:Finish(self.petTimer) end
        self.petTimer = nil
    end
    if not category or category == "enemies" then
        for guid in pairs(self.enemies) do self:CloseEnemy(guid) end
    end
    if not category or category == "spells" then
        for key in pairs(self.auras) do self:FinishAura(key) end
        for key, timer in pairs(self.playerBuffs) do
            J:Finish(timer, true, nil, {count = 1})
            self.playerBuffs[key] = nil
        end
        for unit, cast in pairs(self.casts) do self:FinishCast(unit, cast) end
        self.sent, self.lastSuccess, self.spellUses = {}, nil, nil
    end
end

function C:BeforeSettingsChanged(category)
    self:Close(category)
end

function C:OnSettingsChanged()
    if not addon.Runtime.inWorld then return end
    self:UpdateState(addon:API("UnitAffectingCombat", "player"))
    self:UpdatePet()
    self:UpdatePlayerBuffs()
end

function addon:InitializeCombatTracker()
    J:Define("combat", {{"state", "Combat state"}, {"encounters", "Encounters"}, {"bosses", "Boss attempts"},
        {"performance", "Damage and healing"}, {"damageSchools", "Damage by school"},
        {"healingTargets", "Healing by target category"}, {"avoidance", "Misses and avoidance"},
        {"deaths", "Deaths"}, {"pets", "Pets and guardians"}})
    J:Define("enemies", {{"engagements", "Enemy engagements"}})
    J:Define("spells", {{"casts", "Casts and channels"}, {"output", "Spell output"}, {"auras", "Aura uptime"},
        {"playerBuffs", "Buffs on me"}, {"utility", "Pet abilities"}, {"consumables", "Consumables"}})
    for _, category in ipairs({"combat", "enemies", "spells"}) do self.TrackerManager:RegisterTracker(category, C) end
    self:On("PLAYER_ENTERING_WORLD", function()
        C.player = addon:API("UnitGUID", "player")
        C:OnSettingsChanged()
    end)
    self:On("PLAYER_LEAVING_WORLD", function() C:Close(); C.summons = {} end)
    self:On("PLAYER_LOGOUT", function() C:Close() end)
    self:On("PLAYER_REGEN_DISABLED", function() C:UpdateState(true) end)
    self:On("PLAYER_REGEN_ENABLED", function()
        C:UpdateState(false)
        C:CloseFight()
        for guid in pairs(C.enemies) do C:CloseEnemy(guid) end
        for key, aura in pairs(C.auras) do if aura.hostile then C:FinishAura(key) end end
    end)
    self:On("PLAYER_DEAD", function() C:Death() end)
    self:On("UNIT_PET", function(unit) if unit == "player" then C:UpdatePet() end end)
    self:On("UNIT_AURA", function(unit) if unit == "player" then C:UpdatePlayerBuffs() end end)
    self:On("COMBAT_LOG_EVENT_UNFILTERED", function(...) C:OnLog(...) end)
    self:On("UNIT_SPELLCAST_SENT", function(...) C:CastSent(...) end)
    self:On("UNIT_SPELLCAST_START", function(unit, name, rank, _, id) C:CastStarted(unit, name, rank, id, false) end)
    self:On("UNIT_SPELLCAST_CHANNEL_START", function(unit, name, rank, _, id) C:CastStarted(unit, name, rank, id, true) end)
    self:On("UNIT_SPELLCAST_STOP", function(unit) C:CastStopped(unit, false) end)
    self:On("UNIT_SPELLCAST_CHANNEL_STOP", function(unit) C:CastStopped(unit, true) end)
    for event, value in pairs({UNIT_SPELLCAST_SUCCEEDED = "successes", UNIT_SPELLCAST_FAILED = "failed",
        UNIT_SPELLCAST_INTERRUPTED = "interrupted"}) do
        local outcome = value
        self:On(event, function(unit, name, rank, _, id) C:CastOutcome(unit, name, rank, id, outcome) end)
    end
    self.Runtime:Every("combat maintenance", 1, function(_, now)
        if C.fight and now - C.fight.last > quiet then C:CloseFight() end
        for guid, enemy in pairs(C.enemies) do
            if now - enemy.last > quiet then C:CloseEnemy(guid) end
        end
        for guid, expires in pairs(C.summons) do if expires < now then C.summons[guid] = nil end end
        if C.state then J:Split(C.state) end
        if C.petTimer then J:Split(C.petTimer) end
        for _, timer in pairs(C.playerBuffs) do J:Split(timer) end
    end)
end
