local addon = WorldLogbook
local R, D = addon.Reports, addon.DataManager
local V = {}
V.__index = V
local pages = {"Overview", "Time & Activity", "Sessions", "Combat", "Enemies", "Abilities",
    "Character Stats", "Progression", "Professions", "World & Travel", "Movement", "Account",
    "Economy", "Group & PvP", "Privacy & Tracking", "Data Management", "Settings", "Diagnostics"}
local modeNames = {total = "Totals", records = "Records", day = "By day", week = "By week",
    month = "By month", year = "By year", hour = "By start hour", weekday = "By weekday",
    zone = "By location", level = "By level", session = "By session",
    class = "By class", race = "By race", bracket = "By level bracket", role = "By LFG role"}
local modes = {"total", "records", "day", "week", "month", "year", "hour", "weekday", "zone", "level", "session"}
local accountModes = {"total", "class", "race", "bracket", "role"}
local menuWidth, menuRowHeight, menuMaxRows = 266, 30, 12
local columnLabels = {weightedAverage = "Weighted avg.", damagePerHour = "Damage / hour",
    killsPerHour = "Kills / hour", xpPerHour = "XP / hour"}

local function Safe(text)
    return (tostring(text or ""):gsub("|", "||"))
end

local function Next(list, value)
    for index, item in ipairs(list) do if item == value then return list[index % #list + 1] end end
    return list[1]
end

local function Timestamp(value)
    if type(value) == "number" and value > 0 then return date("%Y-%m-%d %H:%M", value) end
    return "-"
end

function V:Text(parent, label, size, color, x, y, width)
    return self.widgets.text(parent, label, size, color, "TOPLEFT", parent, "TOPLEFT", x, y, "LEFT", width, false)
end

function V:Button(parent, label, x, y, width, callback)
    local button = self.widgets.button(parent, label, width, 32, callback)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    return button
end

function V:Input(parent, x, y, width, maxLetters, enter)
    local C = self.colors
    local background = self.widgets.panel(parent, width, 30, C.panelRaised, true)
    background:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local box = CreateFrame("EditBox", nil, background)
    box:SetPoint("TOPLEFT", background, "TOPLEFT", 2, 0)
    box:SetSize(width - 4, 30)
    box:SetFont("Fonts\\FRIZQT__.TTF", 13, "")
    box:SetTextColor(C.text[1], C.text[2], C.text[3], 1)
    box:SetTextInsets(8, 8, 0, 0)
    box:SetAutoFocus(false)
    box.inputBackground = background
    box:SetMaxLetters(maxLetters or 120)
    box:EnableMouse(true)
    self.inputs[#self.inputs + 1] = box
    box:SetScript("OnEscapePressed", function(widget) widget:ClearFocus(); self.main:Hide() end)
    box:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        if enter then enter() end
    end)
    return box
end

function V:Panel()
    local frame = CreateFrame("Frame", nil, self.root)
    frame:SetAllPoints(self.root)
    frame:Hide()
    self.panels[#self.panels + 1] = frame
    return frame
end

function V:DismissOverlays()
    for _, input in ipairs(self.inputs) do input:ClearFocus() end
    if self.dialog then self.dialog:Hide() end
    if self.transfer then self.transfer:Hide() end
    if self.reportMenu then self.reportMenu.layer:Hide() end
end

function V:Clear()
    self:DismissOverlays()
    for _, panel in ipairs(self.panels) do panel:Hide() end
end

function V:Dialog(title, message, actions)
    if self.manualInput then self.manualInput.inputBackground:Hide() end
    if not self.dialog then
        local frame = self.widgets.panel(self.main, 780, 456, self.colors.panelRaised, true)
        frame:SetPoint("CENTER", self.main, "CENTER", 0, 0)
        frame:SetFrameStrata("FULLSCREEN_DIALOG")
        frame:EnableMouse(true)
        self.dialog = frame
        frame:SetScript("OnHide", function() if self.manualInput then self.manualInput:ClearFocus() end end)
        self.dialogTitle = self:Text(frame, "", 21, self.colors.text, 16, -15, 648)
        self:Button(frame, "CLOSE", 680, -12, 84, function() frame:Hide() end)
        local scroll = CreateFrame("ScrollFrame", nil, frame)
        scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -60)
        scroll:SetSize(746, 327)
        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(746, 327)
        scroll:SetScrollChild(child)
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(self, delta)
            self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - delta * 32)))
        end)
        self.dialogScroll, self.dialogChild = scroll, child
        self.dialogText = self.widgets.text(child, "", 14, self.colors.text, "TOPLEFT", child, "TOPLEFT",
            0, 0, "LEFT", 728, true)
        self.dialogButtons = {}
        for index = 1, 3 do
            local buttonIndex = index
            self.dialogButtons[index] = self:Button(frame, "", 16 + (index - 1) * 226, -407, 214, function()
                local action = self.dialogActions and self.dialogActions[buttonIndex]
                if action then action[2]() end
            end)
        end
    end
    self.dialogTitle:SetText(Safe(title))
    self.dialogText:SetText(Safe(message))
    local height = self.dialogText.GetStringHeight and self.dialogText:GetStringHeight() or 327
    self.dialogChild:SetHeight(math.max(327, (height or 327) + 12))
    self.dialogScroll:SetVerticalScroll(0)
    self.dialogActions = actions
    for index, button in ipairs(self.dialogButtons) do
        if actions and actions[index] then button.labelText:SetText(actions[index][1]); button:Show()
        else button:Hide() end
    end
    self.dialog:Show()
end

function V:ConfirmErase(spec)
    local plan, errorMessage = D:Preview(spec)
    if not plan then self:Dialog("Review the selection", errorMessage); return end
    local f = plan.filter
    local labels = {f.character or "All characters", f.category or "All tracking categories"}
    if f.section then labels[#labels + 1] = addon.Journal:Title(f.category, f.section) end
    if f.key then labels[#labels + 1] = "Selected entry" end
    if f.id then labels[#labels + 1] = "Record #" .. f.id end
    if f.from or f.to then labels[#labels + 1] = (f.from or "Any start") .. " to " .. (f.to or "Any end") end
    local summary = table.concat(labels, " | ") .. "\n\n" .. plan.characters .. " character record(s), "
        .. plan.rows .. " matching history row(s) or rollup(s)."
    if plan.legacy > 0 then
        summary = summary .. "\n" .. plan.legacy .. " legacy character(s) will apply pending history changes when they log in."
    end
    if f.detailOnly then summary = summary .. "\nLifetime totals remain available." end
    self:Dialog(f.detailOnly and "Remove selected detail" or "Delete selected data", summary, {
        {"BACK UP SCOPE", function()
            local text, failure = D:Export(f)
            if text then self:ShowTransfer(text) else self:Dialog("Export", failure) end
        end},
        {"CONFIRM DELETE", function()
            local ok, failure = D:Erase(f)
            self.dialog:Hide()
            if ok then self:RefreshVisible("Selection cleared.") else self:Dialog("Delete failed", failure) end
        end},
    })
end

function V:ShowTransfer(text)
    if not self.transfer then
        local frame = self.widgets.panel(self.main, 810, 500, self.colors.panelRaised, true)
        frame:SetPoint("CENTER", self.main, "CENTER", 0, 0)
        frame:SetFrameStrata("FULLSCREEN_DIALOG")
        frame:EnableMouse(true)
        self.transfer = frame
        self:Text(frame, "WorldLogbook backup", 21, self.colors.text, 16, -15, 610)
        self:Button(frame, "CLOSE", 706, -12, 88, function() frame:Hide() end)
        self.transferLabel = self:Text(frame, "", 13, self.colors.muted, 16, -53, 777)
        local area = self.widgets.panel(frame, 778, 357, self.colors.window, true)
        area:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -78)
        local scroll = CreateFrame("ScrollFrame", nil, area)
        scroll:SetPoint("TOPLEFT", area, "TOPLEFT", 6, -6)
        scroll:SetSize(764, 342)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetWidth(760)
        edit:SetHeight(342)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetMaxLetters(D.MAX_BYTES + 64)
        edit:SetFont("Fonts\\FRIZQT__.TTF", 12, "")
        edit:SetTextColor(0.9, 0.93, 1, 1)
        self.inputs[#self.inputs + 1] = edit
        edit:SetScript("OnEscapePressed", function(widget) widget:ClearFocus(); self.main:Hide() end)
        frame:SetScript("OnHide", function() edit:ClearFocus() end)
        edit:SetScript("OnTextChanged", function(self)
            local length = #self:GetText()
            self:SetHeight(math.max(342, math.min(300000, math.ceil(length / 100) * 16 + 20)))
        end)
        scroll:SetScrollChild(edit)
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(self, delta)
            self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - delta * 60)))
        end)
        self.transferInput = edit
        self:Button(frame, "SELECT ALL", 16, -449, 139, function() edit:SetFocus(); edit:HighlightText() end)
        self:Button(frame, "PREVIEW IMPORT", 166, -449, 175, function()
            local raw = edit:GetText()
            local plan, err = D:InspectImport(raw)
            if not plan then self.transferLabel:SetText(Safe(err)); return end
            frame:Hide()
            self:Dialog("Review backup restore", plan.characters .. " character(s), " .. plan.rows .. " journal row(s).\n\n"
                .. "Restoring replaces the recorded data in the exported scope. Other characters and scopes remain available.", {
                {"RESTORE SCOPE", function()
                    local ok, failure = D:Import(raw)
                    self.dialog:Hide()
                    if ok then self:RefreshVisible("Backup restored."); self:ApplySettings()
                    else self:Dialog("Import failed", failure) end
                end},
            })
        end)
    end
    if self.dialog then self.dialog:Hide() end
    self.transfer:Show()
    self.transferInput:SetText(text or "")
    self.transferInput:SetCursorPosition(0)
    self.transferLabel:SetText(text and (#text .. " bytes. Use Select All, then Ctrl+C to copy.")
        or "Paste a WLOG2 backup, then choose Preview Import.")
end

function V:ScopeList()
    local values = {"current", "account"}
    if #self.selected > 0 then values[#values + 1] = "selected" end
    for _, character in ipairs(R:Characters({})) do
        if character.key ~= addon.characterKey then values[#values + 1] = character.key end
    end
    return values
end

function V:ScopeLabel(scope)
    if scope == "current" then return "Current character" end
    if scope == "account" then return "Account" end
    if scope == "selected" then return "Selected (" .. #self.selected .. ")" end
    local record = addon.Database.account.characters[scope]
    return record and record.name or scope
end

function V:ScopeOptions(scope)
    if scope == "current" then return {character = addon.characterKey or "<current unavailable>"}
    elseif scope == "selected" then return {selected = self.selected}
    elseif scope ~= "account" then return {character = scope} end
    return {}
end


function V:MenuButton(parent, x, y, width, callback)
    local button = self:Button(parent, "", x, y, width, callback)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button.labelText:ClearAllPoints()
    button.labelText:SetPoint("LEFT", button, "LEFT", 10, 0)
    button.labelText:SetJustifyH("LEFT")
    button.labelText:SetWidth(width - 33)
    for row = 0, 2 do
        local mark = self.widgets.texture(button, "ARTWORK", self.colors.muted)
        mark:SetPoint("CENTER", button, "RIGHT", -14, 2 - row * 2)
        mark:SetSize(10 - row * 4, 2)
    end
    return button
end

function V:MakeReportMenu()
    local browser = self.browser.frame
    local layer = CreateFrame("Frame", nil, browser)
    layer:SetPoint("TOPLEFT", browser, "TOPLEFT", 0, -174)
    layer:SetPoint("BOTTOMRIGHT", browser, "BOTTOMRIGHT", 0, 0)
    layer:SetFrameLevel(browser:GetFrameLevel() + 8)
    layer:EnableMouse(true)
    layer:SetScript("OnMouseDown", function(widget) widget:Hide() end)
    layer:Hide()

    local C = self.colors
    local panel = self.widgets.panel(layer, menuWidth, 30, C.header, true)
    panel:EnableMouse(true)
    local rail = self.widgets.texture(panel, "ARTWORK", C.border)
    rail:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -5, -6)
    rail:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -5, 6)
    rail:SetWidth(3)
    local thumb = self.widgets.texture(panel, "OVERLAY", C.purpleLight)
    thumb:SetWidth(3)

    local menu = {layer = layer, panel = panel, rows = {}, rail = rail, thumb = thumb}
    self.reportMenu = menu
    local function Scroll(_, delta)
        self:RenderReportMenu(menu.offset - delta * 3)
    end
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", Scroll)
    for index = 1, menuMaxRows do
        local row = self.widgets.button(panel, "", menuWidth - 18, menuRowHeight - 2, function(button)
            layer:Hide()
            menu.choose(button.value, button.index)
        end)
        row:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, -6 - (index - 1) * menuRowHeight)
        row.labelText:ClearAllPoints()
        row.labelText:SetPoint("LEFT", row, "LEFT", 10, 0)
        row.labelText:SetJustifyH("LEFT")
        row:SetScript("OnMouseWheel", Scroll)
        row:EnableMouseWheel(true)
        menu.rows[index] = row
    end
end

function V:RenderReportMenu(offset)
    local menu = self.reportMenu
    local count = #menu.values
    local visible = math.min(count, menuMaxRows)
    local maxOffset = count - visible
    menu.offset = math.max(0, math.min(maxOffset, offset))
    menu.panel:SetHeight(12 + visible * menuRowHeight)
    for index, row in ipairs(menu.rows) do
        local itemIndex = index + menu.offset
        local value = menu.values[itemIndex]
        if value then
            row.value, row.index = value, itemIndex
            row.labelText:SetText(Safe(menu.label(value)))
            self.widgets.select(row, value == menu.selected)
            row:Show()
        else
            row:Hide()
        end
    end
    if maxOffset > 0 then
        local height = visible * menuRowHeight
        local thumbHeight = math.max(18, height * visible / count)
        menu.thumb:ClearAllPoints()
        menu.thumb:SetPoint("TOPRIGHT", menu.panel, "TOPRIGHT", -5,
            -6 - (height - thumbHeight) * menu.offset / maxOffset)
        menu.thumb:SetHeight(thumbHeight)
        menu.rail:Show()
        menu.thumb:Show()
    else
        menu.rail:Hide()
        menu.thumb:Hide()
    end
end

function V:ToggleReportMenu(anchor, values, selected, label, choose)
    if not self.reportMenu then self:MakeReportMenu() end
    local menu = self.reportMenu
    if menu.layer:IsShown() and menu.anchor == anchor then
        menu.layer:Hide()
        return
    end
    for _, input in ipairs(self.inputs) do input:ClearFocus() end
    menu.anchor, menu.values, menu.selected, menu.label, menu.choose = anchor, values, selected, label, choose
    menu.panel:ClearAllPoints()
    menu.panel:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
    local offset = 0
    for index, value in ipairs(values) do
        if value == selected then offset = math.max(0, index - menuMaxRows); break end
    end
    self:RenderReportMenu(offset)
    menu.layer:Show()
end

function V:MakeBrowser()
    local C = self.colors
    local frame = self:Panel()
    local B = {frame = frame, rows = {}, cards = {}}
    self.browser = B
    B.title = self:Text(frame, "", 25, C.text, 0, -1, 630)
    B.note = self:Text(frame, "", 12, C.muted, 1, -35, 848)
    B.back = self:Button(frame, "Back", 747, -3, 103, function()
        self.open(self.page == "Location History" and "World & Travel" or "Time & Activity")
    end)
    for index = 1, 3 do
        local card = self.widgets.panel(frame, 276, 69, C.panel, true)
        card:SetPoint("TOPLEFT", frame, "TOPLEFT", (index - 1) * 287, -60)
        B.cards[index] = {self:Text(card, "", 12, C.muted, 13, -10, 250),
            self:Text(card, "", 22, C.purpleLight, 13, -32, 250)}
    end

    self:Button(frame, "<", 0, -141, 30, function() self:ChangeTab(-1) end)
    B.tab = self:MenuButton(frame, 36, -141, 205, function(button)
        self:ToggleReportMenu(button, B.tabs, B.tabs[B.tabIndex], function(tab) return tab.label end,
            function(_, index) self:SelectTab(index) end)
    end)
    self:Button(frame, ">", 247, -141, 30, function() self:ChangeTab(1) end)
    B.scope = self:MenuButton(frame, 287, -141, 165, function(button)
        self:ToggleReportMenu(button, self:ScopeList(), B.scopeValue, function(value)
            return self:ScopeLabel(value)
        end, function(value)
            B.scopeValue, B.pageIndex = value, 1
            self:RefreshBrowser()
        end)
    end)
    B.mode = self:MenuButton(frame, 462, -141, 144, function(button)
        local choices = self.page == "Account" and accountModes or modes
        self:ToggleReportMenu(button, choices, B.modeValue, function(value) return modeNames[value] end,
            function(value)
                B.modeValue, B.pageIndex = value, 1
                self:RefreshBrowser()
            end)
    end)
    self:Button(frame, "Refresh", 616, -141, 96, function() self:ApplyFilters() end)
    B.manual = self:Button(frame, "TIMERS", 722, -141, 128, function()
        if self.reportMenu then self.reportMenu.layer:Hide() end
        if self.page == "Account" then self:CompareDialog() else self:ManualDialog() end
    end)

    self:Text(frame, "Search names, notes, or locations", 12, C.muted, 1, -183, 296)
    self:Text(frame, "From (YYYY-MM-DD)", 12, C.muted, 311, -183, 146)
    self:Text(frame, "To (YYYY-MM-DD)", 12, C.muted, 468, -183, 146)
    self:Text(frame, "Session #", 12, C.muted, 625, -183, 86)
    local apply = function() self:ApplyFilters() end
    B.search = self:Input(frame, 0, -201, 298, 110, apply)
    B.from = self:Input(frame, 310, -201, 146, 10, apply)
    B.to = self:Input(frame, 467, -201, 146, 10, apply)
    B.session = self:Input(frame, 624, -201, 86, 10, apply)
    self:Button(frame, "Clear filters", 722, -200, 128, function()
        for _, box in ipairs({B.search, B.from, B.to, B.session}) do box:SetText("") end
        self:ApplyFilters()
    end)

    local tablePanel = self.widgets.panel(frame, 850, 309, C.panel, true)
    tablePanel:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -242)
    B.header = {}
    local columns = {{"Name", 8, 323, "label"}, {"Value", 340, 146, "value"},
        {"Count", 495, 140, "other"}, {"Last seen", 644, 198, "last"}}
    for index, definition in ipairs(columns) do
        local sortKey = definition[4]
        local button = self:Button(tablePanel, definition[1], definition[2], -5, definition[3], function()
            if B.sort == sortKey then B.ascending = not B.ascending
            else B.sort, B.ascending = sortKey, sortKey == "label" end
            B.pageIndex = 1
            self:RenderBrowser()
        end)
        button.labelText:ClearAllPoints()
        button.labelText:SetPoint("LEFT", button, "LEFT", 7, 0)
        button.labelText:SetJustifyH("LEFT")
        B.header[index] = button
    end
    for index = 1, 8 do
        local rowIndex = index
        local row = self:Button(tablePanel, "", 8, -41 - (index - 1) * 33, 834, function()
            if B.rows[rowIndex].value then self:InspectRow(B.rows[rowIndex].value) end
        end)
        row.labelText:Hide()
        local bar = self.widgets.texture(row, "BORDER", C.purpleDark)
        bar:SetPoint("LEFT", row, "LEFT", 0, 0)
        bar:SetHeight(32)
        B.rows[index] = {frame = row, bar = bar,
            name = self:Text(row, "", 13, C.text, 7, -8, 317),
            metric = self:Text(row, "", 13, C.purpleLight, 339, -8, 132),
            other = self:Text(row, "", 13, C.cyan, 494, -8, 131),
            date = self:Text(row, "", 12, C.muted, 643, -9, 186)}
    end
    B.empty = self:Text(tablePanel, "No records in this selection.", 14, C.muted, 16, -62, 810)
    B.status = self:Text(frame, "", 11, C.muted, 1, -569, 630)
    B.pageLabel = self:Text(frame, "", 12, C.muted, 644, -569, 100)
    self:Button(frame, "<", 752, -558, 44, function()
        B.pageIndex = math.max(1, B.pageIndex - 1)
        self:RenderBrowser()
    end)
    self:Button(frame, ">", 806, -558, 44, function()
        B.pageIndex = math.min(B.pageCount or 1, B.pageIndex + 1)
        self:RenderBrowser()
    end)
    tablePanel:EnableMouseWheel(true)
    tablePanel:SetScript("OnMouseWheel", function(_, delta)
        B.pageIndex = math.max(1, math.min(B.pageCount or 1, B.pageIndex - delta))
        self:RenderBrowser()
    end)
    frame:SetScript("OnUpdate", function(_, elapsed)
        B.elapsed = (B.elapsed or 0) + elapsed
        if B.elapsed >= 4 then
            B.elapsed = 0
            if not (self.dialog and self.dialog:IsShown()) and not (self.transfer and self.transfer:IsShown()) then
                self:RefreshBrowser()
            end
        end
    end)
end

function V:ApplyFilters()
    if self.reportMenu then self.reportMenu.layer:Hide() end
    local B = self.browser
    local filter, err = D:Filter({from = B.from:GetText(), to = B.to:GetText()})
    local raw = B.session:GetText()
    local id = tonumber(raw)
    if not filter or (raw ~= "" and (not id or id <= 0 or id % 1 ~= 0)) then
        B.status:SetText(Safe(err or "Enter a positive session number."))
        return
    end
    B.fromValue, B.toValue, B.sessionValue = filter.from, filter.to, id
    B.searchValue = B.search:GetText()
    B.pageIndex = 1
    self:RefreshBrowser()
end

function V:ChangeTab(delta)
    local B = self.browser
    self:SelectTab((B.tabIndex - 1 + delta) % #B.tabs + 1)
end

function V:SelectTab(index)
    if self.reportMenu then self.reportMenu.layer:Hide() end
    local B = self.browser
    B.tabIndex, B.pageIndex = index, 1
    if self.page == "Location History" then B.modeValue = B.tabIndex > 5 and "zone" or "total" end
    if self.page == "Sessions" then B.modeValue = "records" end
    self:RefreshBrowser()
end

function V:RefreshBrowser()
    local B = self.browser
    if not B or not B.frame:IsShown() then return end
    local tab = B.tabs[B.tabIndex]
    local options = self:ScopeOptions(B.scopeValue)
    options.from, options.to, options.search = B.fromValue, B.toValue, B.searchValue
    options.session, options.mode = B.sessionValue, B.modeValue
    B.tab.labelText:SetText(Safe(tab.label))
    B.scope.labelText:SetText(Safe(self:ScopeLabel(B.scopeValue)))
    B.mode.labelText:SetText(modeNames[B.modeValue])
    local rows, summary = R:Rows(self.page, tab, options)
    B.results, B.summary = rows, summary
    self:RenderBrowser()
end

function V:RenderBrowser()
    local B = self.browser
    if not B or not B.results then return end
    local tab = B.tabs[B.tabIndex]
    local metric, secondary = tab.metric, tab.alternate or "count"
    local field = B.sort
    local function SortValue(row)
        if field == "label" then return row.label:lower() end
        if field == "last" then return row.last or row.at end
        if field == "other" then return row.values[secondary] end
        return row.values[metric]
    end
    table.sort(B.results, function(a, b)
        local x, y = SortValue(a), SortValue(b)
        if x == y then
            if a.label ~= b.label then return a.label < b.label end
            return (a.id or 0) > (b.id or 0)
        end
        if x == nil then return false end
        if y == nil then return true end
        if B.ascending then return x < y end
        return x > y
    end)
    B.header[2].labelText:SetText(Safe(columnLabels[metric] or R:Label(metric)))
    B.header[3].labelText:SetText(Safe(columnLabels[secondary] or R:Label(secondary)))
    local maximum, total, measured = 0, 0, 0
    for _, row in ipairs(B.results) do
        local value = row.values[metric]
        if type(value) == "number" then
            maximum = math.max(maximum, value)
            total, measured = total + value, measured + 1
        end
    end
    local nonAdditive = metric == "latest" or metric:find("PerHour", 1, true) ~= nil
    B.cards[1][1]:SetText(nonAdditive and "VALUES IN VIEW" or Safe(R:Label(metric):upper()))
    B.cards[1][2]:SetText(nonAdditive and tostring(measured) or R:Format(metric, measured > 0 and total or nil))
    B.cards[2][1]:SetText("MATCHING ROWS")
    B.cards[2][2]:SetText(tostring(#B.results))
    B.cards[3][1]:SetText("CHARACTERS IN SCOPE")
    B.cards[3][2]:SetText(tostring(B.summary.characters or 0))
    if tab.category == "professions" and tab.section == "fishing" then
        local catches = 0
        for _, row in ipairs(B.results) do catches = catches + (row.values.catches or 0) end
        B.cards[2][1]:SetText("OBSERVED CATCHES")
        B.cards[2][2]:SetText(tostring(catches))
        B.cards[3][1]:SetText("EST. TIME PER CATCH")
        B.cards[3][2]:SetText(R:Format("seconds", catches > 0 and total / catches or nil))
    end
    B.pageCount = math.max(1, math.ceil(#B.results / #B.rows))
    B.pageIndex = math.min(B.pageCount, B.pageIndex)
    local offset = (B.pageIndex - 1) * #B.rows
    for index, widget in ipairs(B.rows) do
        local row = B.results[offset + index]
        widget.value = row
        if row then
            local label = row.label
            if row.characterLabel and self.page ~= "Account" and B.scopeValue ~= "current" then
                label = label .. " / " .. row.characterLabel
            end
            widget.name:SetText(Safe(label))
            widget.metric:SetText(R:Format(metric, row.values[metric]))
            widget.other:SetText(R:Format(secondary, row.values[secondary]))
            widget.date:SetText(Timestamp(row.last or row.at))
            local value = row.values[metric]
            if maximum > 0 and type(value) == "number" and value > 0 then
                widget.bar:SetWidth(math.max(1, widget.frame:GetWidth() * value / maximum))
                widget.bar:Show()
            else widget.bar:Hide() end
            widget.frame:Show()
        else widget.frame:Hide() end
    end
    if #B.results == 0 then B.empty:Show() else B.empty:Hide() end
    B.status:SetText(Safe(tab.reliability .. "  /  Click a row for details"))
    B.pageLabel:SetText(B.pageIndex .. " / " .. B.pageCount)
end

function V:InspectRow(row)
    local B = self.browser
    local lines = {}
    if row.characterLabel then lines[#lines + 1] = row.characterLabel end
    if row.note then lines[#lines + 1] = row.note end
    if row.at and row.at > 0 then lines[#lines + 1] = "First recorded  " .. Timestamp(row.at) end
    if row.last then lines[#lines + 1] = "Last recorded  " .. Timestamp(row.last) end
    local context = row.context or {}
    if context.zone then lines[#lines + 1] = "Location  " .. context.zone end
    if context.level then lines[#lines + 1] = "Level  " .. context.level end
    if context.session then lines[#lines + 1] = "Session  #" .. context.session end
    local metrics = {}
    for key, value in pairs(row.values) do
        if key ~= "weighted" and key ~= "weight" and type(value) == "number" then metrics[#metrics + 1] = key end
    end
    table.sort(metrics)
    if #metrics > 0 then lines[#lines + 1] = "" end
    for _, key in ipairs(metrics) do lines[#lines + 1] = R:Label(key) .. "  " .. R:Format(key, row.values[key]) end
    if row.points then
        local names = {}
        for name in pairs(row.points) do names[#names + 1] = name end
        table.sort(names)
        lines[#lines + 1] = ""
        for _, name in ipairs(names) do lines[#lines + 1] = name .. "  " .. R:Format("latest", row.points[name]) end
    end
    local actions = {}
    if row.profile then
        actions[#actions + 1] = {"TOGGLE COMPARISON", function()
            local matched
            for index, key in ipairs(self.selected) do
                if key == row.character then table.remove(self.selected, index); matched = true; break end
            end
            if not matched then
                if #self.selected >= 2 then table.remove(self.selected, 1) end
                self.selected[#self.selected + 1] = row.character
            end
            if #self.selected == 2 then B.scopeValue = "selected"
            else B.scopeValue = "account" end
            B.pageIndex = 1
            self.dialog:Hide()
            self:RefreshBrowser()
        end}
    end
    if row.kind == "session" then
        actions[#actions + 1] = {"SESSION TIMELINE", function()
            B.tabIndex, B.modeValue, B.sessionValue = 2, "records", row.id
            B.scopeValue = row.character == addon.characterKey and "current" or row.character
            B.session:SetText(tostring(row.id))
            self.dialog:Hide()
            self:RefreshBrowser()
        end}
    end
    if row.category and row.section and (row.id and row.character or (B.modeValue == "total" and row.character)) then
        local spec = {category = row.category, section = row.section, character = row.character,
            id = row.id, kind = row.kind, key = row.key, from = B.fromValue, to = B.toValue}
        if row.section == "sessions" and not row.id then spec.key = nil end
        if row.note ~= "In progress" and row.section ~= "playtime" then
            actions[#actions + 1] = {"DELETE ENTRY", function() self:ConfirmErase(spec) end}
        end
    end
    self:Dialog(row.label, table.concat(lines, "\n"), actions)
end

function V:CompareDialog()
    local characters = R:Characters({selected = self.selected})
    if #self.selected ~= 2 or #characters ~= 2 then
        self:Dialog("Compare two characters", "Open two character profiles in Account and choose Toggle Comparison for each.")
        return
    end
    local B = self.browser
    local options = {from = B.fromValue, to = B.toValue}
    local left, right = R:AccountValues(characters[1], options), R:AccountValues(characters[2], options)
    local lines = {characters[1].label .. "  |  " .. characters[2].label, ""}
    for _, metric in ipairs({"playtime", "observed", "active", "afk", "combat", "kills", "damage", "healing",
        "distance", "completed", "fishing", "farming", "earned", "deaths", "xpPerHour", "damagePerHour", "killsPerHour"}) do
        lines[#lines + 1] = R:Label(metric) .. "  " .. R:Format(metric, left[metric]) .. "  |  " .. R:Format(metric, right[metric])
    end
    self:Dialog("Character comparison", table.concat(lines, "\n"))
end

function V:ManualDialog()
    local A = addon.ActivityTracker
    local current = A.manual
    if current then
        self:Dialog("Manual activity", current.label .. "  " .. addon.Clock:FormatDuration(GetTime() - current.started), {
            {"STOP TIMER", function() A:StopManual(); self.dialog:Hide(); self:RefreshBrowser() end},
        })
    else
        self:Dialog("Manual activity", "Enter a name such as Farming, Fishing, or Addon setup.", {
            {"START TIMER", function()
                local ok, err = A:StartManual(self.manualInput:GetText())
                self.manualInput.inputBackground:Hide()
                if ok then self.dialog:Hide(); self:RefreshBrowser()
                else self:Dialog("Manual activity", err) end
            end},
        })
        if not self.manualInput then self.manualInput = self:Input(self.dialog, 16, -106, 490, 72) end
        self.manualInput:SetText("")
        self.manualInput.inputBackground:Show()
        self.manualInput:SetFocus()
    end
end

function V:MakePrivacy()
    local C = self.colors
    local frame = self:Panel()
    self.privacy = {frame = frame, rows = {}, index = 1}
    local P = self.privacy
    self:Text(frame, "Privacy & Tracking", 25, C.text, 0, -1, 650)
    P.status = self:Text(frame, "", 12, C.muted, 1, -35, 848)
    P.pause = self:Button(frame, "", 0, -62, 174, function()
        local M = addon.TrackerManager
        M:SetPaused(not addon.Database.account.settings.trackingPaused)
        self:RefreshPrivacy()
    end)
    P.private = self:Button(frame, "", 184, -62, 222, function()
        addon.TrackerManager:SetPrivate(not addon.TrackerManager.privateSession)
        self:RefreshPrivacy()
    end)
    P.back = self:Button(frame, "All trackers", 663, -62, 187, function()
        P.category, P.index = nil, 1
        self:RefreshPrivacy()
    end)
    for index = 1, 10 do
        local row = self.widgets.panel(frame, 850, 38, index % 2 == 0 and C.panelRaised or C.panel, true)
        row:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -108 - (index - 1) * 42)
        local value = {frame = row, label = self:Text(row, "", 14, C.text, 13, -10, 385)}
        value.toggle = self:Button(row, "", 419, -3, 76, function()
            if not value.id then return end
            local M = addon.TrackerManager
            if P.category then
                M:SetSectionEnabled(P.category, value.id, not M:IsSectionEnabled(P.category, value.id))
            else
                M:SetEnabled(value.id, not M:IsEnabled(value.id))
            end
            self:RefreshPrivacy()
        end)
        value.detail = self:Button(row, "", 512, -3, 147, function()
            if not value.id then return end
            local settings = addon.Database.account.settings.detailMode
            settings[value.id] = settings[value.id] == "aggregate" and "detail" or "aggregate"
            self:RefreshPrivacy()
        end)
        value.sections = self:Button(row, "Sections", 678, -3, 158, function()
            P.category, P.index = value.id, 1
            self:RefreshPrivacy()
        end)
        P.rows[index] = value
    end
    P.page = self:Text(frame, "", 12, C.muted, 1, -556, 604)
    self:Button(frame, "Previous", 629, -546, 107, function() P.index = math.max(1, P.index - 1); self:RefreshPrivacy() end)
    self:Button(frame, "Next", 747, -546, 103, function() P.index = P.index + 1; self:RefreshPrivacy() end)
end

function V:RefreshPrivacy()
    local P, M, settings = self.privacy, addon.TrackerManager, addon.Database.account.settings
    P.pause.labelText:SetText(settings.trackingPaused and "RESUME ALL" or "PAUSE ALL")
    P.private.labelText:SetText(M.privateSession and "END PRIVATE SESSION" or "START PRIVATE SESSION")
    P.status:SetText(P.category and Safe(M.definitionsByID[P.category].name .. " / Sections")
        or (M:IsPaused() and "Collection paused. Saved records are still visible." or "Independent controls for all 14 tracking categories."))
    if P.category then P.back:Show() else P.back:Hide() end
    local list = P.category and addon.Journal.sections[P.category] or M.definitions
    list = list or {}
    local pages = math.max(1, math.ceil(#list / #P.rows))
    P.index = math.min(P.index, pages)
    for index, row in ipairs(P.rows) do
        local entry = list[(P.index - 1) * #P.rows + index]
        if entry then
            local id = P.category and entry or entry.id
            local label = P.category and addon.Journal:Title(P.category, id) or entry.name
            local enabled
            if P.category then enabled = M:IsSectionEnabled(P.category, id) else enabled = M:IsEnabled(id) end
            row.id = id
            row.label:SetText(Safe(label))
            row.toggle.labelText:SetText(enabled and "ON" or "OFF")
            if P.category then
                row.detail:Hide(); row.sections:Hide()
            else
                row.detail.labelText:SetText(settings.detailMode[id] == "aggregate" and "AGGREGATE" or "DETAIL")
                if id == "time" or id == "world" then row.detail:Hide() else row.detail:Show() end
                row.sections:Show()
            end
            row.frame:Show()
        else
            row.id = nil
            row.frame:Hide()
        end
    end
    P.page:SetText(P.index .. " / " .. pages .. "  |  Detail mode keeps bounded recent history.")
end


function V:MakeData()
    local C = self.colors
    local frame = self:Panel()
    self.data = {frame = frame, scope = "current"}
    local S = self.data
    self:Text(frame, "Data Management", 25, C.text, 0, -1, 650)
    self:Text(frame, "Choose which records to export, delete, or summarize.", 12, C.muted, 1, -35, 848)

    local filters = self.widgets.panel(frame, 850, 187, C.panel, true)
    filters:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -62)
    self:Text(filters, "Character or account", 13, C.muted, 16, -12, 250)
    self:Text(filters, "Category", 13, C.muted, 287, -12, 250)
    self:Text(filters, "Section", 13, C.muted, 555, -12, 275)
    S.scopeButton = self:Button(filters, "", 16, -34, 255, function()
        local values = {"current", "account"}
        for _, character in ipairs(R:Characters({})) do
            if character.key ~= addon.characterKey then values[#values + 1] = character.key end
        end
        S.scope = Next(values, S.scope)
        self:RefreshData()
    end)
    S.categoryButton = self:Button(filters, "", 287, -34, 252, function()
        local list = {"all"}
        for _, item in ipairs(addon.TrackerManager.definitions) do list[#list + 1] = item.id end
        S.category, S.section = Next(list, S.category or "all"), nil
        self:RefreshData()
    end)
    S.sectionButton = self:Button(filters, "", 555, -34, 279, function()
        local list = {"all"}
        for _, section in ipairs(addon.Journal.sections[S.category] or {}) do list[#list + 1] = section end
        S.section = Next(list, S.section or "all")
        self:RefreshData()
    end)
    self:Text(filters, "From (YYYY-MM-DD)", 12, C.muted, 16, -80, 170)
    self:Text(filters, "To (YYYY-MM-DD)", 12, C.muted, 198, -80, 170)
    S.from = self:Input(filters, 16, -99, 169, 10, function() self:RefreshData() end)
    S.to = self:Input(filters, 198, -99, 169, 10, function() self:RefreshData() end)
    self:Button(filters, "Review scope", 383, -98, 147, function() self:RefreshData() end)
    S.summary = self:Text(filters, "", 14, C.text, 16, -142, 815)
    S.info = self:Text(filters, "", 12, C.muted, 16, -165, 815)

    local function Scope(detail)
        local spec = self:ScopeOptions(S.scope)
        if S.category ~= "all" then spec.category = S.category end
        if S.section ~= "all" then spec.section = S.section end
        spec.from, spec.to, spec.detailOnly = S.from:GetText(), S.to:GetText(), detail
        return spec
    end
    S.spec = Scope

    local actions = self.widgets.panel(frame, 850, 151, C.panel, true)
    actions:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -267)
    self:Text(actions, "Backups and history", 16, C.text, 16, -15, 818)
    self:Text(actions, "Use a smaller scope when a backup exceeds the text limit.", 12, C.muted, 16, -43, 818)
    self:Button(actions, "EXPORT SCOPE", 16, -69, 196, function()
        local backup, err = D:Export(Scope())
        if backup then self:ShowTransfer(backup) else self:Dialog("Export", err) end
    end)
    self:Button(actions, "Import backup", 223, -69, 196, function() self:ShowTransfer() end)
    self:Button(actions, "Delete data", 430, -69, 196, function() self:ConfirmErase(Scope()) end)
    self:Button(actions, "Remove detail", 637, -69, 196, function() self:ConfirmErase(Scope(true)) end)
    self:Text(actions, "Remove detail keeps lifetime totals. Delete data removes the selected contributions.",
        12, C.muted, 16, -118, 818)
    self:Text(frame, "Legacy character history becomes portable after that character logs into v2.",
        12, C.muted, 1, -438, 848)

    self:Button(frame, "Reset settings", 0, -481, 176, function()
        self:Dialog("Reset settings", "Restore the default settings.", {
            {"RESET SETTINGS", function()
                local ok, err = D:ResetSettings()
                self.dialog:Hide()
                if ok then self:ApplySettings(); self:RefreshData("Settings restored.")
                else self:Dialog("Settings", err) end
            end},
        })
    end)
end

function V:RefreshData(message)
    local S = self.data
    S.scopeButton.labelText:SetText(Safe(self:ScopeLabel(S.scope)))
    local definition = addon.TrackerManager.definitionsByID[S.category]
    S.categoryButton.labelText:SetText(definition and definition.name or "All categories")
    S.sectionButton.labelText:SetText(S.section and S.section ~= "all" and addon.Journal:Title(S.category, S.section) or "All sections")
    local plan, err = D:Preview(S.spec())
    S.summary:SetText(Safe(message or (plan and (plan.characters .. " character(s)  |  " .. plan.rows .. " matching rows") or err)))
    S.info:SetText("Account schema " .. addon:GetDatabaseSchemaVersion() .. "  |  Last update "
        .. Timestamp(addon.Database.character.updatedAt))
end

local numericSettings = {
    {"idleSeconds", "Idle threshold (seconds)"}, {"movementInterval", "Movement sample interval (seconds)"},
    {"statInterval", "Stat update interval (seconds)"}, {"detailDays", "Keep detail for (days)"},
    {"detailLimit", "Detailed rows per category"}, {"uiScale", "Window scale (0.65 to 1.65)"},
}

function V:MakeSettings()
    local C = self.colors
    local frame = self:Panel()
    self.settings = {frame = frame, fields = {}, buttons = {}}
    local S = self.settings
    self:Text(frame, "Settings", 25, C.text, 0, -1, 650)
    S.note = self:Text(frame, "Tune collection, storage, and the in-game dashboard.", 12, C.muted, 1, -35, 848)
    for index, entry in ipairs(numericSettings) do
        local column = (index - 1) % 3
        local x, y = column * 287, -64 - math.floor((index - 1) / 3) * 61
        self:Text(frame, entry[2], 13, C.muted, x + 1, y, 275)
        S.fields[entry[1]] = self:Input(frame, x, y - 20, 276, 8)
    end
    self:Button(frame, "APPLY NUMBERS", 0, -190, 184, function()
        local settings = addon.Database.account.settings
        local values = {}
        for _, entry in ipairs(numericSettings) do
            local value = tonumber(S.fields[entry[1]]:GetText())
            if not value or value ~= value or math.abs(value) == math.huge then
                S.note:SetText("Enter a valid number in every field.")
                return
            end
            values[entry[1]] = value
        end
        addon.TrackerManager:WithCollectorsStopped(function()
            for key, value in pairs(values) do settings[key] = value end
            addon:NormalizeSettings(settings)
            addon.Journal:Maintain()
        end)
        self:ApplySettings()
        self:RefreshSettings()
    end)
    S.landing = self:Button(frame, "", 195, -190, 322, function()
        local settings = addon.Database.account.settings
        settings.landingPage = Next(pages, settings.landingPage)
        self:RefreshSettings()
    end)
    S.theme = self:Button(frame, "", 528, -190, 322, function()
        local themes = {}
        for key in pairs(addon.Theme.themes) do themes[#themes + 1] = key end
        table.sort(themes)
        addon.Theme:SetTheme(Next(themes, addon.Theme:GetCurrentName()))
        self:RefreshSettings()
    end)
    self:Text(frame, "Activity signals", 16, C.text, 0, -249, 510)
    local signals = {"cast", "target", "interaction", "equipment", "movement"}
    for index, signal in ipairs(signals) do
        local token = signal
        S.buttons[signal] = self:Button(frame, "", (index - 1) * 172, -275, 162, function()
            local settings = addon.Database.account.settings
            settings.signals[token] = settings.signals[token] == false
            self:RefreshSettings()
        end)
    end
    self:Text(frame, "Optional identity detail", 16, C.text, 0, -333, 560)
    for index, item in ipairs({{"playerDetails", "Enemy player names"}, {"tradeDetails", "Trade counterparties"}}) do
        local key, label = item[1], item[2]
        S.buttons[key] = self:Button(frame, "", (index - 1) * 287, -359, 276, function()
            addon.TrackerManager:WithCollectorsStopped(function()
                local settings = addon.Database.account.settings
                settings[key] = not settings[key]
            end)
            self:RefreshSettings()
        end)
        S.buttons[key].settingLabel = label
    end
    self:Text(frame, "Overview cards", 16, C.text, 0, -417, 530)
    for index, item in ipairs({{"lifetime", "Character played"}, {"session", "Current session"},
        {"level", "Current level"}, {"account", "Account played"}}) do
        local key, label = item[1], item[2]
        S.buttons[key] = self:Button(frame, "", (index - 1) * 216, -443, 202, function()
            local hidden = addon.Database.account.settings.hiddenCards
            hidden[key] = not hidden[key]
            self:ApplySettings()
            self:RefreshSettings()
        end)
        S.buttons[key].cardLabel = label
    end
    self:Text(frame, "Drag the bottom-right grip to change the window scale.", 12, C.muted, 1, -545, 848)
    self:Button(frame, "Rotate card order", 0, -488, 191, function()
        local settings = addon.Database.account.settings
        settings.cardOffset = ((tonumber(settings.cardOffset) or 0) + 1) % 4
        self:ApplySettings()
    end)
end

function V:ApplySettings()
    self.widgets.applyScale(addon.Database.account.settings.uiScale)
    if self.widgets.refreshOverview then self.widgets.refreshOverview() end
end

function V:RefreshScaleField()
    if self.settings and self.settings.frame:IsShown() then
        self.settings.fields.uiScale:SetText(string.format("%.2f", addon.Database.account.settings.uiScale))
    end
end

function V:RefreshSettings()
    local S, settings = self.settings, addon.Database.account.settings
    for key, box in pairs(S.fields) do box:SetText(tostring(settings[key])) end
    self:RefreshScaleField()
    S.landing.labelText:SetText(Safe("Landing  /  " .. settings.landingPage))
    S.theme.labelText:SetText(Safe("Theme on reload  /  " .. addon.Theme:GetCurrentName()))
    for key, button in pairs(S.buttons) do
        local label = button.settingLabel or button.cardLabel or R:Label(key)
        local enabled
        if button.settingLabel then enabled = settings[key]
        elseif button.cardLabel then enabled = not settings.hiddenCards[key]
        else enabled = settings.signals[key] ~= false end
        button.labelText:SetText(Safe(label .. (enabled and "  ON" or "  OFF")))
    end
end

function V:RefreshVisible(message)
    if self.page == "Data Management" then self:RefreshData(message)
    elseif self.page == "Privacy & Tracking" then self:RefreshPrivacy()
    elseif self.page == "Settings" then self:RefreshSettings()
    else self:RefreshBrowser() end
    if message then addon:Print(message) end
end

function V:Show(page)
    self:Clear()
    self.page = page
    self.root:Show()
    if page == "Privacy & Tracking" then
        if not self.privacy then self:MakePrivacy() end
        self.privacy.frame:Show()
        self:RefreshPrivacy()
    elseif page == "Data Management" then
        if not self.data then self:MakeData() end
        self.data.frame:Show()
        self:RefreshData()
    elseif page == "Settings" then
        if not self.settings then self:MakeSettings() end
        self.settings.frame:Show()
        self:RefreshSettings()
    else
        if not self.browser then self:MakeBrowser() end
        local B = self.browser
        B.tabs = R.pages[page]
        B.tabIndex, B.pageIndex = 1, 1
        B.scopeValue = page == "Account" and "account" or "current"
        B.modeValue = page == "Sessions" and "records" or "total"
        B.sort, B.ascending = page == "Sessions" and "last" or "value", false
        B.searchValue, B.fromValue, B.toValue, B.sessionValue = nil, nil, nil, nil
        for _, box in ipairs({B.search, B.from, B.to, B.session}) do box:SetText("") end
        B.title:SetText(Safe(page))
        B.note:SetText(page == "Account" and "Compare characters, click a profile to select it, and sort by share or rate."
            or "Use the report selector, scope, and filters to browse recorded statistics.")
        if page == "Activity Details" or page == "Location History" then B.back:Show() else B.back:Hide() end
        if page == "Activity Details" or page == "Account" then
            B.manual.labelText:SetText(page == "Account" and "COMPARE TWO" or "TIMERS")
            B.manual:Show()
        else B.manual:Hide() end
        B.frame:Show()
        self:RefreshBrowser()
    end
end

function addon:CreateReportUI(main, parent, open, widgets)
    local root = CreateFrame("Frame", nil, parent)
    root:SetAllPoints(parent)
    root:Hide()
    return setmetatable({main = main, root = root, open = open, widgets = widgets,
        colors = self.Theme:GetColors(), panels = {}, selected = {}, inputs = {}}, V)
end
