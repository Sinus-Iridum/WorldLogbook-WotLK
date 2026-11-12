local addon = WorldLogbook
local J = addon.Journal
local E = {windows = {}, delta = {}, lootPatterns = {}, itemActions = {}}
addon.EconomyTracker = E
local windows = {
    {"MERCHANT_SHOW", "MERCHANT_CLOSED", "MerchantFrame", "vendor", "Vendor"},
    {"AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AuctionFrame", "auction", "Auction House"},
    {"BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BankFrame", "bank", "Bank"},
    {"MAIL_SHOW", "MAIL_CLOSED", "MailFrame", "mail", "Mailbox"},
    {"TRADE_SHOW", "TRADE_CLOSED", "TradeFrame", "trade", "Trade"},
}

local function Allowed(section)
    return addon.Runtime.inWorld and addon.TrackerManager:CanCollect("economy", section)
end

local function Escape(text)
    return (text:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
end

local function Pattern(template)
    local segments, captures, start = {"^"}, {}, 1
    while start <= #template do
        local i, j = template:find("%%", start)
        if not i then segments[#segments + 1] = Escape(template:sub(start)); break end
        segments[#segments + 1] = Escape(template:sub(start, i - 1))
        local rest = template:sub(j + 1)
        local position, kind, tail = rest:match("^(%d+)%$([sd])()")
        if not kind then kind, tail = rest:match("^([sd])()") end
        if kind then
            segments[#segments + 1] = kind == "s" and "(.-)" or "(%d+)"
            captures[#captures + 1] = kind
            start = j + tail
        else
            segments[#segments + 1] = "%%"
            start = j + (rest:sub(1, 1) == "%" and 2 or 1)
        end
    end
    segments[#segments + 1] = "$"
    return table.concat(segments), captures
end

local function Item(link, quantity)
    if type(link) ~= "string" then return end
    local id = tonumber(link:match("|Hitem:(%d+)"))
    if not id or id <= 0 then return end
    local label = addon:Text(link:match("|h%[(.-)%]|h"), 130) or ("Item " .. id)
    return {id = id, name = label, quantity = math.max(1, tonumber(quantity) or 1)}
end

function E:BuildLootPatterns()
    self.lootPatterns = {}
    for _, key in ipairs({"LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF_MULTIPLE",
        "LOOT_ITEM_CREATED_SELF_MULTIPLE", "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_CREATED_SELF"}) do
        local template = _G[key]
        if type(template) == "string" and template ~= "" then
            local pattern, captures = Pattern(template)
            self.lootPatterns[#self.lootPatterns + 1] = {pattern = pattern, captures = captures,
                created = key:find("CREATED", 1, true) ~= nil}
        end
    end
end

function E:Loot(message)
    if type(message) ~= "string" or #message > 2048 or not addon.Runtime.inWorld then return end
    if not Allowed("loot") and not addon.TrackerManager:CanCollect("professions") then return end
    for _, entry in ipairs(self.lootPatterns) do
        local matched = {message:match(entry.pattern)}
        if #matched > 0 then
            local link, quantity
            for index, kind in ipairs(entry.captures) do
                if kind == "s" and matched[index]:find("|Hitem:", 1, true) then link = matched[index] end
                if kind == "d" then quantity = tonumber(matched[index]) end
            end
            local item = Item(link, quantity)
            if item then
                local price = select(11, addon:API("GetItemInfo", item.id))
                J:Record("economy", "loot", "item:" .. item.id, item.name,
                    {count = 1, quantity = item.quantity, crafted = entry.created and item.quantity or nil,
                        looted = not entry.created and item.quantity or nil,
                        vendorValue = type(price) == "number" and price * item.quantity or nil},
                    {detail = true, note = entry.created and "Crafted" or "Self loot"})
                addon.ProfessionTracker:Loot(item, entry.created)
                return
            end
        end
    end
end

local function IsVisible(name)
    local frame = _G[name]
    return frame and frame.IsVisible and frame:IsVisible()
end

function E:Mark(kind)
    if Allowed("money") then self.moneyAction = {kind = kind, at = GetTime()} end
end

function E:FlushMoney()
    local action = self.moneyAction
    for _, entry in ipairs(self.delta) do
        local kind = "unclassified"
        if action and math.abs(action.at - entry.uptime) < 1.2 then kind = action.kind
        elseif entry.hint then kind = entry.hint end
        local titles = {unclassified = "Unclassified", vendor = "Vendor context", auction = "Auction context",
            mail = "Mail context", trade = "Trade context", loot = "Loot context", repair = "Repair context"}
        local values = {count = 1, net = entry.amount, earned = math.max(0, entry.amount),
            spent = math.max(0, -entry.amount)}
        J:Record("economy", "money", kind, titles[kind], values,
            {at = entry.at, context = entry.context, detail = true, note = "Balance delta in copper"})
        if kind == "loot" and entry.amount > 0 and addon.ProfessionTracker.farming then
            addon.ProfessionTracker:Signal("gold", entry.amount)
        end
    end
    self.delta = {}
end

function E:Money()
    local collectMoney, collectBalance = Allowed("money"), Allowed("balance")
    if not collectMoney and not collectBalance then self.balance = nil; return end
    local balance = addon:API("GetMoney")
    if type(balance) ~= "number" then return end
    local previous = self.balance
    self.balance = balance
    if collectBalance and previous ~= balance then
        J:Record("economy", "balance", "wallet", "Observed wallet balance", {balance = balance})
    end
    if not collectMoney or not previous or balance == previous then return end
    local hint
    for _, entry in ipairs(windows) do
        if entry[4] ~= "bank" and IsVisible(entry[3]) then hint = entry[4]; break end
    end
    self.delta[#self.delta + 1] = {amount = balance - previous, at = time(), uptime = GetTime(),
        hint = hint, context = J:Context()}
    addon.Runtime:After("money attribution", 0.25, function() E:FlushMoney() end)
end

function E:Window(id, label, shown)
    local timer = self.windows[id]
    if timer and not shown then J:Finish(timer, true, nil, {count = 1}); self.windows[id] = nil end
    if not timer and shown and Allowed("windows") then
        timer = {}
        J:Start(timer, "economy", "windows", id, label)
        self.windows[id] = timer
        if id == "trade" and addon.Database.account.settings.tradeDetails then
            local recipient = TradeFrameRecipientNameText and TradeFrameRecipientNameText.GetText
                and TradeFrameRecipientNameText:GetText()
            recipient = addon:Text(recipient, 100)
            if recipient then J:Record("economy", "counterparties", recipient, recipient, {count = 1}, {detail = true}) end
        end
    end
end

function E:BagSnapshot()
    if not Allowed("inventory") and not addon.TrackerManager:CanCollect("spells", "consumables") then
        self.bags = nil
        return
    end
    local nextBags = {}
    for bag = 0, 4 do
        local slots = math.min(tonumber(addon:API("GetContainerNumSlots", bag)) or 0, 64)
        for slot = 1, slots do
            local link = addon:API("GetContainerItemLink", bag, slot)
            local _, quantity = addon:API("GetContainerItemInfo", bag, slot)
            local item = Item(link, quantity)
            if item then
                local prior = nextBags[item.id]
                if prior then prior.quantity = prior.quantity + item.quantity
                else nextBags[item.id] = item end
            end
        end
    end
    if self.bags then
        local function Delta(id, item, quantity)
            if quantity == 0 then return end
            local action = self.itemActions[id]
            if action and GetTime() - action.at > 3 then action = nil end
            local key, note = "bag", "Unclassified bag change"
            if action and (quantity < 0 or action.kind == "bought") then
                key, note = action.kind, action.label
            end
            J:Record("economy", "inventory", "item:" .. id, item.name,
                {count = 1, netItems = quantity, added = math.max(0, quantity), removed = math.max(0, -quantity),
                    sold = key == "sold" and math.abs(quantity) or nil,
                    used = key == "used" and math.abs(quantity) or nil,
                    destroyed = key == "destroyed" and math.abs(quantity) or nil,
                    bought = key == "bought" and math.abs(quantity) or nil},
                {detail = true, note = note})
            if key == "used" and quantity < 0 then
                J:Record("spells", "consumables", "item:" .. id, item.name, {uses = -quantity}, {detail = true})
            end
            self.itemActions[id] = nil
        end
        for id, item in pairs(nextBags) do Delta(id, item, item.quantity - (self.bags[id] and self.bags[id].quantity or 0)) end
        for id, item in pairs(self.bags) do if not nextBags[id] then Delta(id, item, -item.quantity) end end
    end
    self.bags = nextBags
end

function E:ItemAction(item, kind, label)
    if item and (Allowed("inventory") or addon.TrackerManager:CanCollect("spells", "consumables")) then
        self.itemActions[item.id] = {kind = kind, label = label, at = GetTime()}
    end
end

function E:Stop()
    self:FlushMoney()
    for id, timer in pairs(self.windows) do
        J:Finish(timer, true, nil, {count = 1})
        self.windows[id] = nil
    end
    self.balance, self.moneyAction, self.bags, self.cursor = nil, nil, nil, nil
    self.itemActions = {}
end

function E:BeforeSettingsChanged() self:Stop() end
function E:OnSettingsChanged()
    if not addon.Runtime.inWorld then return end
    self:Money()
    self:BagSnapshot()
    for _, entry in ipairs(windows) do self:Window(entry[4], entry[5], IsVisible(entry[3])) end
end

local function Hook(name, callback)
    if type(hooksecurefunc) == "function" and type(_G[name]) == "function" then
        pcall(hooksecurefunc, name, callback)
    end
end

function addon:InitializeEconomyTracker()
    J:Define("economy", {{"money", "Gold and transactions"}, {"balance", "Wallet balance"}, {"loot", "Loot and crafted items"},
        {"inventory", "Inventory changes"}, {"windows", "Trade and bank panels"}, {"counterparties", "Trade counterparties"}})
    self.TrackerManager:RegisterTracker("economy", E)
    self:On("PLAYER_ENTERING_WORLD", function() E:BuildLootPatterns(); E:OnSettingsChanged() end)
    self:On("PLAYER_LEAVING_WORLD", function() E:Stop() end)
    self:On("PLAYER_LOGOUT", function() E:Stop() end)
    self:On("PLAYER_MONEY", function() E:Money() end)
    self:On("CHAT_MSG_MONEY", function() E:Mark("loot") end)
    self:On("CHAT_MSG_LOOT", function(message) E:Loot(message) end)
    self:On("BAG_UPDATE", function()
        if Allowed("inventory") or (addon.Runtime.inWorld and addon.TrackerManager:CanCollect("spells", "consumables")) then
            addon.Runtime:After("bag changes", 0.45, function() E:BagSnapshot() end)
        end
    end)
    self:On("CURSOR_UPDATE", function()
        if not Allowed("inventory") then return end
        local kind, _, link = addon:API("GetCursorInfo")
        if kind == "item" then E.cursor = Item(link) end
    end)
    for _, entry in ipairs(windows) do
        local id, label = entry[4], entry[5]
        self:On(entry[1], function() E:Window(id, label, true) end)
        self:On(entry[2], function() E:Window(id, label, false) end)
    end
    Hook("RepairAllItems", function(guild) if not guild then E:Mark("repair") end end)
    Hook("BuyMerchantItem", function(index)
        E:Mark("vendor")
        E:ItemAction(Item(addon:API("GetMerchantItemLink", index)), "bought", "Merchant purchase context")
    end)
    Hook("UseContainerItem", function(bag, slot)
        local item = Item(addon:API("GetContainerItemLink", bag, slot))
        if IsVisible("MerchantFrame") then
            E:Mark("vendor")
            E:ItemAction(item, "sold", "Merchant sale context")
        elseif item and addon:API("GetItemSpell", item.id) then
            E:ItemAction(item, "used", "Item-use context")
        end
    end)
    Hook("DeleteCursorItem", function()
        E:ItemAction(E.cursor, "destroyed", "Cursor deletion context")
        E.cursor = nil
    end)
    self.Runtime:Every("economy windows", 2, function()
        for _, timer in pairs(E.windows) do J:Split(timer) end
        for id, item in pairs(E.itemActions) do if GetTime() - item.at > 3 then E.itemActions[id] = nil end end
    end)
end
