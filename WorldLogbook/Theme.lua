-- WorldLogbook Theme Manager
-- All interface colors are centralized here. Violet is the only shipped theme in 1.04.000; the token system is ready for later themes.

local addon = WorldLogbook

local themes = {
    violet = {
        window       = {0.012, 0.018, 0.036, 0.99},
        header       = {0.018, 0.026, 0.052, 1},
        sidebar      = {0.016, 0.023, 0.046, 1},
        panel        = {0.027, 0.038, 0.071, 1},
        panelRaised  = {0.039, 0.052, 0.092, 1},
        panelHover   = {0.060, 0.060, 0.115, 1},
        border       = {0.125, 0.145, 0.225, 0.95},
        borderSoft   = {0.080, 0.100, 0.165, 0.9},
        text         = {0.925, 0.935, 0.970, 1},
        muted        = {0.730, 0.770, 0.855, 1},
        dim          = {0.618, 0.665, 0.760, 1},
        purple       = {0.620, 0.275, 0.940, 1},
        purpleLight  = {0.815, 0.640, 1.000, 1},
        purpleDark   = {0.160, 0.096, 0.256, 1},
        cyan         = {0.180, 0.690, 0.900, 1},
        magenta      = {0.890, 0.270, 0.770, 1},
        green        = {0.220, 0.760, 0.535, 1},
        amber        = {0.920, 0.610, 0.245, 1},
        red          = {0.850, 0.285, 0.340, 1},
    },
}

addon.Theme = {
    themes = themes,
    current = "violet",
}

function addon:InitializeTheme()
    local requested = "violet"
    if self.Database and self.Database.account and self.Database.account.settings then
        requested = self.Database.account.settings.theme or "violet"
    end
    if not self.Theme.themes[requested] then
        requested = "violet"
    end
    self.Theme.current = requested
end

function addon.Theme:GetColors()
    return self.themes[self.current] or self.themes.violet
end

function addon.Theme:GetCurrentName()
    return self.current
end

function addon.Theme:RegisterTheme(name, colors)
    if type(name) ~= "string" or type(colors) ~= "table" then
        return false
    end
    self.themes[name] = colors
    return true
end

function addon.Theme:SetTheme(name)
    if not self.themes[name] then
        return false
    end
    self.current = name
    if addon.Database and addon.Database.account and addon.Database.account.settings then
        addon.Database.account.settings.theme = name
    end
    return true
end
