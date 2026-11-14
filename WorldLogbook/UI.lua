local addon = WorldLogbook
local WIDTH, HEIGHT = 1080, 704
local BODY_WIDTH, BODY_HEIGHT = 850, 590
local FONT = "Fonts\\FRIZQT__.TTF"

local navigation = {
    {"Dashboard", {"Overview"}},
    {"Time", {"Time & Activity", "Sessions"}},
    {"Combat", {"Combat", "Enemies", "Abilities"}},
    {"Character", {"Character Stats", "Progression", "Professions"}},
    {"World", {"World & Travel", "Movement"}},
    {"Account", {"Account", "Economy", "Group & PvP"}},
    {"System", {"Privacy & Tracking", "Data Management", "Settings", "Diagnostics"}},
}

local function Safe(value)
    return (tostring(value or ""):gsub("|", "||"))
end

local function Duration(seconds)
    return seconds ~= nil and addon.Clock:FormatDuration(seconds) or "-"
end

local function DateTime(timestamp)
    return timestamp and date("%b %d, %H:%M", timestamp) or "-"
end

local function SetColor(texture, color)
    texture:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
end

-- Keep scaling with the window. Older client load lists already include this file.
local minimum, maximum = 0.65, 1.65
local margin = 12

local function Clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

local function CreateWindowScale(window, grip, readout)
    local guide = CreateFrame("Frame", nil, UIParent)
    guide:SetSize(1, 1)
    local width, height = window:GetWidth(), window:GetHeight()
    local controller = {}
    local function Settings()
        return addon.Database.account.settings
    end

    local function Bounds()
        local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
        if not screenWidth or not screenHeight or screenWidth <= 2 * margin or screenHeight <= 2 * margin then
            return minimum, maximum
        end
        local fit = math.min(maximum, (screenWidth - 2 * margin) / width, (screenHeight - 2 * margin) / height)
        return math.min(minimum, fit), fit, screenWidth, screenHeight
    end

    local function CurrentCorner()
        local left, top = window:GetLeft(), window:GetTop()
        if not left or not top then return end
        local ratio = window:GetEffectiveScale() / UIParent:GetEffectiveScale()
        return left * ratio - (UIParent:GetLeft() or 0), top * ratio - (UIParent:GetBottom() or 0)
    end

    function controller:Apply(requested, left, top)
        local low, high, screenWidth, screenHeight = Bounds()
        requested = tonumber(requested) or 1
        if requested ~= requested then requested = 1 end
        local scale = Clamp(requested, low, high)
        if not left then left, top = CurrentCorner() end
        window:SetScale(scale)
        if left and top and screenWidth then
            -- Anchor through an unscaled point so the top-left stays put while the
            -- bottom-right follows the cursor. Shift it only to keep the window visible.
            local x = Clamp(left, margin, screenWidth - margin - width * scale)
            local y = Clamp(top, margin + height * scale, screenHeight - margin)
            guide:ClearAllPoints()
            guide:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
            window:ClearAllPoints()
            window:SetPoint("TOPLEFT", guide, "BOTTOMLEFT", 0, 0)
        end
        self.scale = scale
        readout:SetText(string.format("Scale %d%%", math.floor(scale * 100 + 0.5)))
    end

    local drag
    local function Update()
        if not drag then return end
        local x, y = GetCursorPosition()
        local horizontal = (x - drag.x) / drag.rootScale
        local vertical = (drag.y - y) / drag.rootScale
        local delta = (horizontal * width + vertical * height) / (width * width + height * height)
        controller:Apply(drag.scale + delta, drag.left, drag.top)
    end

    function controller:Stop(commit)
        if not drag then return end
        if commit then
            Update()
            if math.abs(self.scale - drag.scale) > 0.0001 then
                Settings().uiScale = Clamp(self.scale, minimum, maximum)
                if self.onChange then self.onChange() end
            end
        end
        drag = nil
        grip:SetScript("OnUpdate", nil)
    end

    grip:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or drag then return end
        local left, top = CurrentCorner()
        if not left then return end
        local x, y = GetCursorPosition()
        drag = {x = x, y = y, left = left, top = top, scale = controller.scale,
            rootScale = UIParent:GetEffectiveScale()}
        grip:SetScript("OnUpdate", function()
            if type(IsMouseButtonDown) == "function" and not IsMouseButtonDown("LeftButton") then
                controller:Stop(true)
            else
                Update()
            end
        end)
    end)
    grip:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then controller:Stop(true) end
    end)

    local function Refit()
        controller:Stop(false)
        controller:Apply(Settings().uiScale)
    end
    addon:On("DISPLAY_SIZE_CHANGED", Refit)
    addon:On("UI_SCALE_CHANGED", Refit)
    controller:Apply(Settings().uiScale)
    return controller
end

function addon:CreateUI()
    local C = self.Theme:GetColors()
    local pages, refreshers, navButtons = {}, {}, {}
    local selectPage, reportUI, scale

    local function Texture(parent, layer, color)
        local texture = parent:CreateTexture(nil, layer or "BACKGROUND")
        texture:SetTexture("Interface\\Buttons\\WHITE8X8")
        if color then SetColor(texture, color) end
        return texture
    end

    local function Fill(parent, layer, color)
        local texture = Texture(parent, layer, color)
        texture:SetAllPoints(parent)
        return texture
    end

    local function Line(parent, x, y, width, color)
        local line = Texture(parent, "BORDER", color or C.borderSoft)
        line:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        line:SetSize(width, 1)
    end

    local function Backdrop(frame, color, bordered)
        Fill(frame, "BACKGROUND", color)
        if not bordered then return end
        for _, edge in ipairs({{"TOPLEFT", "TOPRIGHT", 0, 1}, {"BOTTOMLEFT", "BOTTOMRIGHT", 0, 1},
            {"TOPLEFT", "BOTTOMLEFT", 1, 0}, {"TOPRIGHT", "BOTTOMRIGHT", 1, 0}}) do
            local border = Texture(frame, "BORDER", C.border)
            border:SetPoint(edge[1], frame, edge[1], 0, 0)
            border:SetPoint(edge[2], frame, edge[2], 0, 0)
            if edge[3] == 1 then border:SetWidth(1) else border:SetHeight(1) end
        end
    end

    local function Panel(parent, width, height, color, bordered)
        local frame = CreateFrame("Frame", nil, parent)
        frame:SetSize(width, height)
        Backdrop(frame, color or C.panel, bordered)
        return frame
    end

    local function Text(parent, value, size, color, point, relative, relativePoint, x, y, justify, width, wrap)
        local text = parent:CreateFontString(nil, "OVERLAY")
        text:SetFont(FONT, size or 13, "")
        text:SetText(value or "")
        local tint = color or C.text
        text:SetTextColor(tint[1], tint[2], tint[3], tint[4] or 1)
        text:SetJustifyH(justify or "LEFT")
        text:SetWordWrap(wrap == true)
        if width then text:SetWidth(width) end
        text:SetPoint(point or "TOPLEFT", relative or parent, relativePoint or point or "TOPLEFT", x or 0, y or 0)
        return text
    end

    local function At(parent, value, size, color, x, y, width, justify, wrap)
        return Text(parent, value, size, color, "TOPLEFT", parent, "TOPLEFT", x, -y, justify, width, wrap)
    end

    local function Button(parent, label, width, height, callback, compact)
        local button = CreateFrame("Button", nil, parent)
        button:SetSize(width, height)
        button.background = Fill(button, "BACKGROUND", C.panelRaised)
        button.accent = Texture(button, "ARTWORK", C.purple)
        button.accent:SetPoint("TOPLEFT", button, "TOPLEFT", 0, -2)
        button.accent:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 2)
        button.accent:SetWidth(3)
        button.accent:Hide()
        button.labelText = Text(button, label, compact and 12 or 13, C.text,
            "CENTER", button, "CENTER", 0, 0, "CENTER", width - 12)
        button:SetScript("OnEnter", function(widget)
            if not widget.selected then SetColor(widget.background, C.panelHover) end
        end)
        button:SetScript("OnLeave", function(widget)
            SetColor(widget.background, widget.selected and C.purpleDark or C.panelRaised)
        end)
        if callback then button:SetScript("OnClick", callback) end
        return button
    end

    local function Select(button, active)
        button.selected = active
        SetColor(button.background, active and C.purpleDark or C.panelRaised)
        if active then button.accent:Show() else button.accent:Hide() end
    end

    local function PlaceButton(parent, label, x, y, width, action)
        local button = Button(parent, label, width, 32, action)
        button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
        return button
    end

    local main = CreateFrame("Frame", "WorldLogbookMainFrame", UIParent)
    main:Hide()
    main:SetSize(WIDTH, HEIGHT)
    main:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    main:SetFrameStrata("DIALOG")
    main:SetToplevel(true)
    main:SetMovable(true)
    main:EnableMouse(true)
    main:SetClampedToScreen(true)
    Backdrop(main, C.window, true)

    local header = Panel(main, WIDTH - 2, 61, C.header)
    header:SetPoint("TOPLEFT", main, "TOPLEFT", 1, -1)
    header:EnableMouse(true)
    local moving
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        moving = true
        main:StartMoving()
    end)
    header:SetScript("OnDragStop", function()
        moving = nil
        main:StopMovingOrSizing()
        scale:Apply(addon.Database.account.settings.uiScale)
    end)
    At(header, "WorldLogbook", 23, C.text, 19, 17, 340)
    local character = At(header, "", 14, C.text, 494, 22, 355, "RIGHT")
    local tracking = At(header, "", 12, C.muted, 867, 23, 153, "RIGHT")
    PlaceButton(header, "X", 1034, 14, 31, function() main:Hide() end)
    Line(header, 0, -60, WIDTH - 2)

    local footer = Panel(main, WIDTH - 2, 33, C.header)
    footer:SetPoint("BOTTOMLEFT", main, "BOTTOMLEFT", 1, 1)
    Line(footer, 0, 0, WIDTH - 2)
    At(footer, "v" .. addon.version, 12, C.muted, 16, 9, 165)
    local scaleText = At(footer, "", 12, C.muted, 876, 9, 155, "RIGHT")
    local grip = CreateFrame("Button", "WorldLogbookScaleGrip", footer)
    grip:SetSize(34, 32)
    grip:SetPoint("BOTTOMRIGHT", footer, "BOTTOMRIGHT", -1, 0)
    grip:EnableMouse(true)
    local gripHover = Fill(grip, "BACKGROUND", C.panelHover)
    gripHover:Hide()
    for length = 2, 4 do
        for step = 1, length do
            local mark = Texture(grip, "ARTWORK", C.purpleLight)
            mark:SetSize(2, 2)
            mark:SetPoint("BOTTOMRIGHT", grip, "BOTTOMRIGHT", -6 - (step - 1) * 4, 5 + (length - step) * 4)
        end
    end
    grip:SetScript("OnEnter", function(widget)
        gripHover:Show()
        if GameTooltip then
            GameTooltip:SetOwner(widget, "ANCHOR_TOPLEFT")
            GameTooltip:SetText("Drag to scale WorldLogbook")
            GameTooltip:Show()
        end
    end)
    grip:SetScript("OnLeave", function()
        gripHover:Hide()
        if GameTooltip then GameTooltip:Hide() end
    end)
    scale = CreateWindowScale(main, grip, scaleText)
    scale.onChange = function() if reportUI then reportUI:RefreshScaleField() end end

    local sidebar = Panel(main, 197, HEIGHT - 97, C.sidebar)
    sidebar:SetPoint("TOPLEFT", main, "TOPLEFT", 1, -63)
    local railHeight = HEIGHT - 154
    At(sidebar, "Browse", 15, C.text, 15, 13, 160)
    At(sidebar, "Scroll for more pages", 11, C.dim, 15, railHeight + 42, 166)
    local navScroll = CreateFrame("ScrollFrame", nil, sidebar)
    navScroll:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 11, -40)
    navScroll:SetSize(175, railHeight)
    navScroll:EnableMouseWheel(true)
    local navChild = CreateFrame("Frame", nil, navScroll)
    navChild:SetWidth(175)
    navScroll:SetScrollChild(navChild)
    local rail = Texture(sidebar, "ARTWORK", C.borderSoft)
    rail:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 188, -40)
    rail:SetSize(4, railHeight)
    local thumb = Texture(sidebar, "OVERLAY", C.purpleLight)
    thumb:SetWidth(4)
    local navY = 0
    for _, group in ipairs(navigation) do
        At(navChild, group[1], 12, C.muted, 6, navY + 3, 160)
        navY = navY + 24
        for _, page in ipairs(group[2]) do
            local pageName = page
            local button = Button(navChild, pageName, 174, 32, function() selectPage(pageName) end)
            button.labelText:ClearAllPoints()
            button.labelText:SetPoint("LEFT", button, "LEFT", 11, 0)
            button.labelText:SetJustifyH("LEFT")
            button.labelText:SetWidth(155)
            button:SetPoint("TOPLEFT", navChild, "TOPLEFT", 0, -navY)
            button.offset = navY
            navButtons[pageName] = button
            navY = navY + 35
        end
        navY = navY + 9
    end
    navChild:SetHeight(navY)
    local navMax = math.max(0, navY - railHeight)
    local function UpdateThumb()
        local size = math.max(36, railHeight * math.min(1, railHeight / navY))
        local offset = navMax > 0 and (navScroll:GetVerticalScroll() or 0) * (railHeight - size) / navMax or 0
        thumb:SetHeight(size)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", rail, "TOP", 0, -offset)
    end
    navScroll:SetScript("OnVerticalScroll", UpdateThumb)
    local function ScrollNavigation(_, delta)
        local nextOffset = (navScroll:GetVerticalScroll() or 0) - delta * 52
        navScroll:SetVerticalScroll(math.max(0, math.min(navMax, nextOffset)))
        UpdateThumb()
    end
    navScroll:SetScript("OnMouseWheel", ScrollNavigation)
    sidebar:EnableMouseWheel(true)
    sidebar:SetScript("OnMouseWheel", ScrollNavigation)
    UpdateThumb()

    local body = CreateFrame("Frame", nil, main)
    body:SetSize(BODY_WIDTH, BODY_HEIGHT)
    body:SetPoint("TOPLEFT", main, "TOPLEFT", 214, -78)

    local function RefreshHeader()
        local name, level = UnitName("player"), UnitLevel("player")
        local summary = name and Safe(name) or ""
        if name and level and level > 0 then summary = summary .. "  /  Level " .. level end
        character:SetText(summary)
        local manager = addon.TrackerManager
        if manager.privateSession then tracking:SetText("Private session")
        elseif manager:IsPaused() then tracking:SetText("Tracking paused")
        else tracking:SetText("Tracking enabled") end
    end

    local function Page(name, description)
        local frame = CreateFrame("Frame", nil, body)
        frame:SetAllPoints(body)
        pages[name] = frame
        At(frame, name, 25, C.text, 0, 1, 400)
        At(frame, description, 12, C.muted, 1, 35, BODY_WIDTH - 2)
        return frame
    end

    local function ObservePage(page, name, update, interval)
        refreshers[name] = update
        local elapsed = 0
        page:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + delta
            if elapsed >= (interval or 1) then
                elapsed = 0
                update()
            end
        end)
    end

    local cardWidth, cardGap = 202, 14
    local function Cards(page, definitions)
        local cards = {}
        for index, entry in ipairs(definitions) do
            local frame = Panel(page, cardWidth, 90, C.panel, true)
            frame:SetPoint("TOPLEFT", page, "TOPLEFT", (index - 1) * (cardWidth + cardGap), -62)
            local edge = Texture(frame, "ARTWORK", entry[3])
            edge:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
            edge:SetSize(cardWidth, 2)
            cards[entry[1]] = {frame = frame,
                value = At(frame, "-", 25, C.text, 13, 35, cardWidth - 26),
                note = At(frame, "", 11, C.muted, 13, 69, cardWidth - 26)}
            At(frame, entry[2], 13, C.muted, 13, 12, cardWidth - 26)
        end
        return cards
    end

    local playtimeCards = {
        {"lifetime", "Character played", C.purple}, {"session", "Current session", C.cyan},
        {"level", "Current level", C.magenta}, {"account", "Account played", C.amber},
    }

    local function RefreshPlaytime(cards)
        local T = addon.TimeTracker
        local account, count = T:GetAccountPlaytime()
        cards.lifetime.value:SetText(Duration(T:GetServerPlaytime()))
        cards.lifetime.note:SetText("Server snapshot")
        cards.session.value:SetText(Duration(T:GetCurrentSessionDuration()))
        cards.session.note:SetText("Observed locally")
        cards.level.value:SetText(Duration(T:GetCurrentLevelPlaytime()))
        cards.level.note:SetText("Server snapshot")
        cards.account.value:SetText(count > 0 and Duration(account) or "-")
        cards.account.note:SetText(count .. (count == 1 and " known character" or " known characters"))
    end

    local function Section(parent, width, height, x, y, title)
        local panel = Panel(parent, width, height, C.panel, true)
        panel:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
        At(panel, title, 16, C.text, 15, 13, width - 30)
        Line(panel, 15, -42, width - 30)
        return panel
    end

    local function SummaryRows(panel, labels, width, top, step)
        local values = {}
        for index, label in ipairs(labels) do
            local y = top + (index - 1) * step
            At(panel, label, 13, C.muted, 15, y, math.floor(width * 0.6) - 20)
            values[index] = At(panel, "-", 14, C.text, math.floor(width * 0.6), y, math.floor(width * 0.4) - 15, "RIGHT")
        end
        return values
    end

    local refreshOverviewCards
    local function BuildOverview()
        local page = Page("Overview", "Playtime, recent sessions, and activity at a glance")
        PlaceButton(page, "Account insights", 697, 3, 153, function() selectPage("Account") end)
        local cards = Cards(page, playtimeCards)
        refreshOverviewCards = function()
            local settings = addon.Database.account.settings
            local offset = math.floor(tonumber(settings.cardOffset) or 0) % #playtimeCards
            local column = 0
            for index = 1, #playtimeCards do
                local key = playtimeCards[(index - 1 + offset) % #playtimeCards + 1][1]
                local frame = cards[key].frame
                if settings.hiddenCards[key] then frame:Hide()
                else
                    frame:ClearAllPoints()
                    frame:SetPoint("TOPLEFT", page, "TOPLEFT", column * (cardWidth + cardGap), -62)
                    frame:Show()
                    column = column + 1
                end
            end
        end
        refreshOverviewCards()

        local chart = Section(page, 501, 236, 0, 166, "Recent session duration")
        local empty = At(chart, "Session history will appear here.", 13, C.muted, 15, 101, 471, "CENTER")
        local bars, chartLabels = {}, {}
        Line(chart, 20, -197, 461)
        for index = 1, 7 do
            local x = 31 + (index - 1) * 66
            local bar = Texture(chart, "ARTWORK", C.purple)
            bar:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", x, 39)
            bar:SetWidth(36)
            bars[index] = bar
            chartLabels[index] = At(chart, "", 11, C.muted, x - 12, 206, 60, "CENTER")
        end

        local activity = Section(page, 335, 236, 515, 166, "Activity and combat")
        local stats = SummaryRows(activity, {"Inferred active", "Blizzard AFK", "Combat state", "Attributed kills"}, 335, 56, 41)
        local recent = Section(page, 501, 160, 0, 416, "Latest sessions")
        local dates, durations = {}, {}
        for index = 1, 3 do
            dates[index] = At(recent, "", 13, C.muted, 15, 54 + (index - 1) * 33, 280)
            durations[index] = At(recent, "", 14, C.text, 325, 54 + (index - 1) * 33, 161, "RIGHT")
        end
        local sessionPanel = Section(page, 335, 160, 515, 416, "Observed sessions")
        local session = SummaryRows(sessionPanel, {"Session count", "Average session", "Longest session"}, 335, 54, 33)
        local nextStats = 0
        ObservePage(page, "Overview", function()
            RefreshPlaytime(cards)
            local T = addon.TimeTracker
            local history = T:GetRecentSessions(7)
            local maximum = 0
            for _, record in ipairs(history) do maximum = math.max(maximum, T:GetSessionDuration(record)) end
            if #history > 0 then empty:Hide() else empty:Show() end
            for index, bar in ipairs(bars) do
                local record = history[index]
                if record then
                    local duration = T:GetSessionDuration(record)
                    bar:SetHeight(math.max(2, maximum > 0 and 130 * duration / maximum or 2))
                    bar:Show()
                    chartLabels[index]:SetText("#" .. record.id)
                else
                    bar:Hide()
                    chartLabels[index]:SetText("")
                end
            end
            for index = 1, 3 do
                local record = history[#history - index + 1]
                dates[index]:SetText(record and DateTime(record.startedAt) or (index == 1 and "No sessions recorded" or ""))
                durations[index]:SetText(record and Duration(T:GetSessionDuration(record)) or "")
            end
            session[1]:SetText(tostring(T:GetSessionCount()))
            session[2]:SetText(Duration(T:GetAverageSessionSeconds()))
            session[3]:SetText(Duration(T:GetLongestSessionSeconds()))
            if addon.currentCharacter and GetTime() >= nextStats then
                nextStats = GetTime() + 6
                local values = addon.Reports:AccountValues({key = addon.characterKey, record = addon.currentCharacter}, {})
                for index, metric in ipairs({"active", "afk", "combat", "kills"}) do
                    stats[index]:SetText(addon.Reports:Format(metric, values[metric]))
                end
            end
        end)
        return page
    end

    local function BuildTime()
        local page = Page("Time & Activity", "Server playtime and sessions observed by WorldLogbook")
        PlaceButton(page, "ACTIVITY DETAILS", 681, 3, 169, function() selectPage("Activity Details") end)
        local cards = Cards(page, playtimeCards)
        local sessions = Section(page, 418, 275, 0, 166, "Session summary")
        local values = SummaryRows(sessions, {"Recorded sessions", "Average duration", "Longest session", "Total observed"}, 418, 55, 39)
        PlaceButton(sessions, "Open sessions", 15, 224, 156, function() selectPage("Sessions") end)

        local server = Section(page, 418, 275, 432, 166, "Server playtime")
        local sync = SummaryRows(server, {"Last successful sync", "Tracking status"}, 418, 55, 39)
        local feedback = At(server, "", 12, C.muted, 15, 182, 386, "LEFT", true)
        PlaceButton(server, "Sync playtime", 15, 132, 144, function()
            local ok, reason = addon.TimeTracker:RequestServerPlaytime()
            local messages = {
                tracking_disabled = "Enable server playtime tracking and resume collection.",
                api_unavailable = "Server playtime is unavailable on this client.",
                throttled = "Wait a few seconds before trying again.",
            }
            feedback:SetText(ok and "Waiting for the server response." or (messages[reason] or "Server request unavailable."))
        end)
        At(page, "Account totals use the last available playtime snapshot for each known character.",
            12, C.muted, 0, 457, BODY_WIDTH, "LEFT", true)
        ObservePage(page, "Time & Activity", function()
            RefreshPlaytime(cards)
            local T = addon.TimeTracker
            values[1]:SetText(tostring(T:GetSessionCount()))
            values[2]:SetText(Duration(T:GetAverageSessionSeconds()))
            values[3]:SetText(Duration(T:GetLongestSessionSeconds()))
            values[4]:SetText(Duration(T:GetTotalObservedSeconds()))
            sync[1]:SetText(DateTime(T:GetLastServerSync()))
            local M = addon.TrackerManager
            sync[2]:SetText(M:IsPaused() and "Paused" or (M:CanCollect("time", "playtime") and "Enabled" or "Disabled"))
        end)
        return page
    end

    local instanceTypes = {party = "Dungeon", raid = "Raid", arena = "Arena", pvp = "Battleground"}
    local function LocationLabel(entry, kind)
        if kind == "subzones" and entry.zone and entry.zone ~= entry.name then
            return entry.name .. " / " .. entry.zone
        end
        if kind == "instances" then
            local detail = instanceTypes[entry.instanceType]
            if entry.difficultyName and entry.difficultyName ~= "" then
                detail = detail and (detail .. ", " .. entry.difficultyName) or entry.difficultyName
            end
            if detail then return entry.name .. " (" .. detail .. ")" end
        end
        return entry.name or "Unknown location"
    end

    local function BuildWorld()
        local page = Page("World & Travel", "Recorded time and visits across zones, subzones, and instances")
        local kind, scope = "zones", "character"
        local update
        PlaceButton(page, "Location history", 486, 3, 134, function() selectPage("Location History") end)
        local person = PlaceButton(page, "Character", 628, 3, 110, function() scope = "character"; update() end)
        local account = PlaceButton(page, "Account", 746, 3, 104, function() scope = "account"; update() end)
        local cards = Cards(page, {{"total", "Recorded time", C.purple}, {"zones", "Unique zones", C.cyan},
            {"instances", "Unique instances", C.magenta}, {"instanceTime", "Instance time", C.amber}})

        local current = Panel(page, BODY_WIDTH, 55, C.panelRaised, true)
        current:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -163)
        At(current, "Current location", 12, C.muted, 15, 9, 500)
        local currentName = At(current, "", 15, C.text, 15, 28, 590)
        local currentTime = At(current, "", 14, C.cyan, 624, 20, 210, "RIGHT")

        local tablePanel = Panel(page, BODY_WIDTH, 345, C.panel, true)
        tablePanel:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -230)
        local tabs = {}
        for index, entry in ipairs({{"zones", "Zones"}, {"subzones", "Subzones"}, {"instances", "Instances"}}) do
            local key = entry[1]
            tabs[key] = PlaceButton(tablePanel, entry[2], 13 + (index - 1) * 117, 10, 108, function() kind = key; update() end)
        end
        At(tablePanel, "Ranked by recorded time", 12, C.dim, 575, 20, 258, "RIGHT")
        local columns = {{"Location", 16, 389, "LEFT"}, {"Total time", 416, 135, "RIGHT"},
            {"Visits", 575, 80, "RIGHT"}, {"Avg. visit", 679, 154, "RIGHT"}}
        for _, column in ipairs(columns) do
            At(tablePanel, column[1], 12, C.muted, column[2], 53, column[3], column[4])
        end
        Line(tablePanel, 13, -72, BODY_WIDTH - 26)
        local rows = {}
        for index = 1, 8 do
            local row = Panel(tablePanel, BODY_WIDTH - 18, 32, index % 2 == 0 and C.panelRaised or C.panel)
            row:SetPoint("TOPLEFT", tablePanel, "TOPLEFT", 9, -75 - (index - 1) * 33)
            local cells = {}
            for number, column in ipairs(columns) do
                local tint = number == 2 and C.purpleLight or (number == 4 and C.cyan or C.text)
                cells[number] = At(row, "", 14, tint, column[2] - 9, 8, column[3], column[4])
            end
            rows[index] = {frame = row, cells = cells}
        end
        local empty = At(tablePanel, "", 14, C.muted, 16, 100, 816)
        local footerNote = At(page, "", 11, C.muted, 1, 578, BODY_WIDTH - 2)
        update = function()
            local W = addon.WorldTracker
            local stats = W:GetStats(scope)
            cards.total.value:SetText(Duration(stats.totalTrackedSeconds))
            cards.total.note:SetText("Zones and instances")
            cards.zones.value:SetText(tostring(stats.zoneCount))
            cards.zones.note:SetText("Outdoor zones")
            cards.instances.value:SetText(tostring(stats.instanceCount))
            cards.instances.note:SetText(stats.instanceVisits .. " visits")
            cards.instanceTime.value:SetText(Duration(stats.totalInstanceSeconds))
            cards.instanceTime.note:SetText("Included in recorded time")
            Select(person, scope == "character")
            Select(account, scope == "account")
            for key, tab in pairs(tabs) do Select(tab, key == kind) end

            local location = W:GetCurrentLocation()
            if location then
                local name, seconds, label = location.name, location.zoneSeconds, "Zone visit"
                if location.instanceName then
                    seconds, label = location.instanceSeconds, "Instance visit"
                elseif location.subzone and location.subzone ~= location.zone then
                    name = location.zone .. " / " .. location.subzone
                    if W.active.subzones then seconds, label = location.subzoneSeconds, "Subzone visit" end
                end
                currentName:SetText(Safe(name))
                currentTime:SetText(label .. "  " .. Duration(seconds))
            else
                currentName:SetText("Waiting for location")
                currentTime:SetText("")
            end
            local entries = W:GetTop(kind, #rows, scope)
            for index, row in ipairs(rows) do
                local entry = entries[index]
                if entry then
                    local visits = tonumber(entry.visitCount) or 0
                    row.cells[1]:SetText(Safe(LocationLabel(entry, kind)))
                    row.cells[2]:SetText(Duration(entry.totalSeconds))
                    row.cells[3]:SetText(tostring(visits))
                    row.cells[4]:SetText(Duration(visits > 0 and entry.totalSeconds / visits or nil))
                    row.frame:Show()
                else row.frame:Hide() end
            end
            empty:SetText(#entries == 0 and ("No " .. kind .. " recorded for this selection.") or "")
            local total = kind == "zones" and stats.zoneCount or (kind == "subzones" and stats.subzoneCount or stats.instanceCount)
            footerNote:SetText(#entries < total and ("Showing " .. #entries .. " of " .. total .. ". Open Location history to browse all records.")
                or "Open Location history for dates, filters, and detailed records.")
        end
        ObservePage(page, "World & Travel", update)
        return page
    end

    local function BuildDiagnostics()
        local page = Page("Diagnostics", "Check the client APIs, event registration, and tracking state")
        local kind, index, result = "apis", 1
        local render
        PlaceButton(page, "Refresh checks", 699, 3, 151, function() result = addon.Diagnostics:Run(); render() end)
        local summary = Panel(page, BODY_WIDTH, 61, C.panelRaised, true)
        summary:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -62)
        local summaryText = At(summary, "", 14, C.text, 15, 11, 816)
        local location = At(summary, "", 12, C.muted, 15, 35, 816)
        local list = Panel(page, BODY_WIDTH, 389, C.panel, true)
        list:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -138)
        local apis = PlaceButton(list, "API functions", 14, 12, 133, function() kind, index = "apis", 1; render() end)
        local events = PlaceButton(list, "Game events", 156, 12, 133, function() kind, index = "events", 1; render() end)
        Line(list, 14, -56, 822)
        local rows = {}
        for i = 1, 10 do
            local y = 65 + (i - 1) * 31
            rows[i] = {At(list, "", 14, C.text, 15, y, 592), At(list, "", 13, C.muted, 638, y, 195, "RIGHT")}
            if i < 10 then Line(list, 15, -y - 24, 818) end
        end
        local indicator = At(page, "", 12, C.muted, 0, 546, 440)
        PlaceButton(page, "Previous", 629, 535, 105, function() index = math.max(1, index - 1); render() end)
        PlaceButton(page, "Next", 745, 535, 105, function() index = index + 1; render() end)
        render = function()
            Select(apis, kind == "apis")
            Select(events, kind == "events")
            summaryText:SetText(Safe(result.character) .. "  /  " .. result.characterCount .. " known  /  Schema " .. result.schemaVersion)
            local timeState = result.timeTrackerEnabled and (result.trackingPaused and "paused" or "enabled") or "disabled"
            local worldState = result.worldTrackerEnabled and (result.trackingPaused and "paused" or "enabled") or "disabled"
            location:SetText("Runtime " .. Safe(result.session) .. "  /  Time " .. timeState .. "  /  World "
                .. worldState .. "  /  " .. Safe(result.worldLocation or "Unknown location"))
            local items = result[kind]
            local maximum = math.max(1, math.ceil(#items / #rows))
            index = math.min(index, maximum)
            for i, row in ipairs(rows) do
                local item = items[(index - 1) * #rows + i]
                row[1]:SetText(item and Safe(item.name) or "")
                row[2]:SetText(item and (item.available and "Available" or "Unavailable") or "")
                if item then
                    local tint = item.available and C.green or C.amber
                    row[2]:SetTextColor(tint[1], tint[2], tint[3], 1)
                end
            end
            indicator:SetText("Page " .. index .. " of " .. maximum .. "  /  " .. #items .. " checks")
        end
        refreshers.Diagnostics = function() result = addon.Diagnostics:Run(); render() end
        return page
    end

    local builders = {Overview = BuildOverview, ["Time & Activity"] = BuildTime,
        ["World & Travel"] = BuildWorld, Diagnostics = BuildDiagnostics}
    selectPage = function(name)
        if not builders[name] and not addon.Reports.pages[name] and name ~= "Privacy & Tracking"
            and name ~= "Settings" and name ~= "Data Management" then name = "Overview" end
        for _, frame in pairs(pages) do frame:Hide() end
        if reportUI then reportUI.root:Hide(); reportUI:Clear() end
        local parentPage = name == "Activity Details" and "Time & Activity"
            or (name == "Location History" and "World & Travel" or name)
        for key, button in pairs(navButtons) do Select(button, key == parentPage) end
        local active = navButtons[parentPage]
        if active then
            local offset = navScroll:GetVerticalScroll() or 0
            if active.offset < offset then offset = active.offset
            elseif active.offset + 32 > offset + railHeight then offset = active.offset + 32 - railHeight end
            navScroll:SetVerticalScroll(math.min(offset, navMax))
            UpdateThumb()
        end
        if builders[name] then
            local page = pages[name] or builders[name]()
            page:Show()
            refreshers[name]()
        else
            if not reportUI then
                reportUI = addon:CreateReportUI(main, body, selectPage, {
                    panel = Panel, text = Text, texture = Texture, button = Button, select = Select,
                    refreshOverview = function() if refreshOverviewCards then refreshOverviewCards() end end,
                    applyScale = function(value) scale:Apply(value) end,
                })
            end
            reportUI:Show(name)
        end
    end

    self.OpenPage = selectPage
    self.mainFrame = main
    self.RefreshWorldUI = function()
        if pages["World & Travel"] and pages["World & Travel"]:IsVisible() then refreshers["World & Travel"]() end
    end
    self.RefreshLiveUI = function()
        for _, name in ipairs({"Overview", "Time & Activity", "World & Travel"}) do
            if pages[name] and pages[name]:IsVisible() then refreshers[name]() end
        end
    end

    if type(UISpecialFrames) ~= "table" then UISpecialFrames = {} end
    local registered
    for _, name in ipairs(UISpecialFrames) do if name == "WorldLogbookMainFrame" then registered = true end end
    if not registered then table.insert(UISpecialFrames, "WorldLogbookMainFrame") end

    main:SetScript("OnHide", function()
        if moving then
            moving = nil
            main:StopMovingOrSizing()
        end
        scale:Stop(true)
        if reportUI then reportUI:DismissOverlays() end
    end)

    addon:On("PLAYER_LOGIN", RefreshHeader)
    addon.Runtime:Every("window header", 1, function() if main:IsShown() then RefreshHeader() end end)

    function self:ToggleUI(action)
        local show = action == "show" or (action ~= "hide" and not main:IsShown())
        if show then
            main:Show()
            scale:Apply(addon.Database.account.settings.uiScale)
            if not self.openedOnce then
                self.openedOnce = true
                selectPage(addon.Database.account.settings.landingPage)
            end
            RefreshHeader()
            self.RefreshLiveUI()
            if reportUI and reportUI.root:IsShown() then reportUI:RefreshVisible() end
            if type(main.Raise) == "function" then pcall(main.Raise, main) end
            self:Print("Interface opened.")
        else
            main:Hide()
            self:Print("Interface closed.")
        end
        return true
    end
end
