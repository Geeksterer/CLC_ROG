local addonName, ns = ...
if not ns.isRogue then return end

local Options = {}
ns.Options = Options

local floor = math.floor
local format = string.format
local cos = math.cos
local sin = math.sin
local rad = math.rad
local deg = math.deg
local atan2 = math.atan2
local tinsert = table.insert

-- Ordered tracker catalog organized by category for clean 2-level 3.3.5a dropdowns
local TRACKER_CATEGORIES = {
    {
        id = "BUFFS",
        label = "Self Buffs & Procs",
        items = {
            { key = "SLICE_AND_DICE",   label = "Slice and Dice" },
            { key = "HUNGER_FOR_BLOOD", label = "Hunger for Blood" },
            { key = "ENVENOM",          label = "Envenom Buff" },
            { key = "OVERKILL",         label = "Overkill Proc" },
            { key = "STEALTH",          label = "Stealth" },
        },
    },
    {
        id = "DEBUFFS",
        label = "Target Debuffs & Poisons",
        items = {
            { key = "RUPTURE",          label = "Rupture" },
            { key = "EXPOSE_ARMOR",     label = "Expose Armor / Sunder" },
            { key = "DEADLY_POISON",    label = "Deadly Poison (Stacks)" },
            { key = "WOUND_POISON",     label = "Wound Poison" },
            { key = "HEMORRHAGE",       label = "Hemorrhage Debuff" },
            { key = "GARROTE",          label = "Garrote" },
            { key = "MASTER_POISONER",  label = "Master Poisoner (Crit)" },
        },
    },
    {
        id = "OFFENSIVE",
        label = "Offensive Cooldowns",
        items = {
            { key = "KILLING_SPREE",    label = "Killing Spree (Range)" },
            { key = "BLADE_FLURRY",     label = "Blade Flurry" },
            { key = "ADRENALINE_RUSH",  label = "Adrenaline Rush" },
            { key = "COLD_BLOOD",       label = "Cold Blood" },
            { key = "VANISH",           label = "Vanish / Overkill" },
            { key = "SHADOW_DANCE",     label = "Shadow Dance" },
            { key = "PREPARATION",      label = "Preparation" },
            { key = "SHADOWSTEP",       label = "Shadowstep (Range)" },
            { key = "PREMEDITATION",    label = "Premeditation" },
            { key = "GHOSTLY_STRIKE",   label = "Ghostly Strike" },
        },
    },
    {
        id = "UTILITY",
        label = "Utility & Defensives",
        items = {
            { key = "TRICKS",           label = "Tricks of the Trade (Range)" },
            { key = "FEINT",            label = "Feint" },
            { key = "CLOAK_OF_SHADOWS", label = "Cloak of Shadows" },
            { key = "EVASION",          label = "Evasion" },
            { key = "SPRINT",           label = "Sprint" },
            { key = "KICK",             label = "Kick (Range)" },
            { key = "DISMANTLE",        label = "Dismantle (Range)" },
            { key = "BLIND",            label = "Blind" },
            { key = "KIDNEY_SHOT",      label = "Kidney Shot" },
        },
    },
    {
        id = "ITEMS",
        label = "Items & Racials",
        items = {
            { key = "ENG_GLOVES",       label = "Engineering Gloves (Slot 10)" },
            { key = "POTION",           label = "Combat Potion" },
            { key = "TRINKET_1",        label = "Trinket 1 (Top)" },
            { key = "TRINKET_2",        label = "Trinket 2 (Bottom)" },
            { key = "RACIAL",           label = "Racial Cooldown" },
        },
    },
}

local TRACKER_LABELS = { NONE = "(Empty / Hidden)" }
for _, cat in ipairs(TRACKER_CATEGORIES) do
    for _, item in ipairs(cat.items) do
        TRACKER_LABELS[item.key] = item.label
    end
end

local VISIBILITY_OPTIONS = {
    { key = "ALWAYS", label = "Always Show" },
    { key = "COMBAT", label = "In Combat Only" },
    { key = "TARGET", label = "Combat or Hostile Target" },
}

local POTION_OPTIONS = {
    { key = "SPEED",          label = "Potion of Speed" },
    { key = "INDESTRUCTIBLE", label = "Indestructible Potion" },
}

local SUB_BUILDER_OPTIONS = {
    { key = "HEMORRHAGE", label = "Hemorrhage (Default)" },
    { key = "BACKSTAB",   label = "Backstab (+ Hemo Debuff)" },
}

local SPEC_TABS = {
    { id = "GENERAL",       label = "General" },
    { id = "COMBAT",        label = "Combat" },
    { id = "ASSASSINATION", label = "Assassination" },
    { id = "SUBTLETY",      label = "Subtlety" },
}

-- Live typeface preview Font objects for the Blizzard font selector
local FONT_PREVIEW_OBJECTS = {}
if ns.FONTS then
    for i = 1, #ns.FONTS do
        local f = ns.FONTS[i]
        local fontObj = CreateFont("CLC_ROG_FontPreview_" .. f.key)
        fontObj:SetFont(f.path, 12, "")
        fontObj:SetTextColor(1, 1, 1)
        fontObj:SetJustifyH("LEFT")
        FONT_PREVIEW_OBJECTS[f.key] = fontObj
    end
end

local function GetOptionLabel(list, key)
    for _, opt in ipairs(list) do
        if opt.key == key then
            return opt.label
        end
    end
    return tostring(key or "")
end

local function ApplyLiveRefresh()
    if ns.UI then
        ns.UI:ApplyFont()
        ns.UI:UpdateEnergyTick()
        ns.UI:UpdateEnergy()
        ns.UI:UpdateGCD()
        if ns.testMode then
            ns.UI:SetTestMode(true)
        else
            ns.UI:UpdateComboPoints()
            ns.UI:UpdateExecute()
            ns.UI:UpdateTTD()
            ns.UI:UpdatePoisonAlert()
            ns.UI:UpdateTargetCastBar()
            ns.UI:UpdateVisibility()
        end
    end
    if not ns.testMode then
        if ns.Trackers and ns.Trackers.Update then
            ns.Trackers:Update()
        end
        if ns.Rotation and ns.Rotation.Update then
            ns.Rotation:Update()
        end
    end
end

-- === MINIMAP BUTTON (Killing Spree Icon, Saved Position) ===

local MINIMAP_RADIUS = 80

function Options:UpdateMinimapPosition()
    if not self.minimapBtn then return end
    local angle = (ns.db and ns.db.minimap and ns.db.minimap.angle) or 225
    local a = rad(angle)
    local x = cos(a) * MINIMAP_RADIUS
    local y = sin(a) * MINIMAP_RADIUS
    self.minimapBtn:ClearAllPoints()
    self.minimapBtn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function Options:UpdateMinimapVisibility()
    if not self.minimapBtn then return end
    if ns.db and ns.db.minimap and ns.db.minimap.hide then
        self.minimapBtn:Hide()
    else
        self.minimapBtn:Show()
    end
end

function Options:CreateMinimapButton()
    if self.minimapBtn then return end

    local btn = CreateFrame("Button", "CLC_ROG_MinimapButton", Minimap)
    btn:SetWidth(31)
    btn:SetHeight(31)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:SetMovable(true)
    btn:EnableMouse(true)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetWidth(20)
    bg:SetHeight(20)
    bg:SetPoint("CENTER", btn, "CENTER", 0, 0)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    local ksIcon = (ns.GetSpellIcon and ns:GetSpellIcon(51690)) or "Interface\\Icons\\Ability_Rogue_MurderSpree"
    icon:SetTexture(ksIcon)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon:SetWidth(18)
    icon:SetHeight(18)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 1)
    btn.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetWidth(53)
    border:SetHeight(53)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)

    btn:SetScript("OnMouseDown", function(self)
        self.icon:SetPoint("CENTER", self, "CENTER", 1, 0)
    end)

    btn:SetScript("OnMouseUp", function(self)
        self.icon:SetPoint("CENTER", self, "CENTER", 0, 1)
    end)

    btn:SetScript("OnDragStart", function(self)
        self.isDragging = true
        self:LockHighlight()
        self:SetScript("OnUpdate", function()
            local mx, my = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            mx = mx / scale
            my = my / scale
            local cx, cy = Minimap:GetCenter()
            local angle = deg(atan2(my - cy, mx - cx))
            if angle < 0 then angle = angle + 360 end
            ns.db.minimap.angle = floor(angle + 0.5)
            Options:UpdateMinimapPosition()
        end)
    end)

    btn:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self:UnlockHighlight()
        self.isDragging = false
        self.icon:SetPoint("CENTER", self, "CENTER", 0, 1)
    end)

    btn:SetScript("OnClick", function(self, button)
        if self.isDragging then return end
        if button == "LeftButton" then
            Options:Toggle()
        elseif button == "RightButton" then
            ns.db.locked = not ns.db.locked
            if ns.UI then ns.UI:SetLocked(ns.db.locked) end
            Options:RefreshActiveTab()
            ns:Print(ns.db.locked and "Frame locked (click-through enabled)." or "Frame unlocked. Drag anywhere on the bar to move it.")
        end
    end)

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cffffd100CLC Rogue|r |cff888888v" .. (ns.version or "") .. "|r")
        GameTooltip:AddLine("Active Spec: |cffffffff" .. tostring(ns.spec or "ROGUE") .. "|r", 0.85, 0.85, 0.85)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cffffff00Left-Click:|r Open / close configuration", 1, 1, 1)
        GameTooltip:AddLine("|cffffff00Right-Click:|r Lock / unlock HUD frame", 1, 1, 1)
        GameTooltip:AddLine("|cffffff00Drag:|r Move minimap button", 1, 1, 1)
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    self.minimapBtn = btn
    self:UpdateMinimapPosition()
    self:UpdateMinimapVisibility()
end

-- === WIDGET HELPERS (3.3.5a Native) ===

local function CreateSectionHeader(parent, text, x, y)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetText("|cffffd100" .. text .. "|r")
    return fs
end

local function CreateCheckbox(parent, name, label, tooltip, x, y, getter, setter)
    local cb = CreateFrame("CheckButton", name, parent, "InterfaceOptionsCheckButtonTemplate")
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local textObj = _G[name .. "Text"]
    if textObj then
        textObj:SetText(label)
        textObj:SetFontObject("GameFontHighlightSmall")
    end
    cb:SetScript("OnClick", function(self)
        local checked = self:GetChecked() and true or false
        setter(checked)
        ApplyLiveRefresh()
    end)
    if tooltip then
        cb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(label, 1, 1, 1)
            GameTooltip:AddLine(tooltip, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    cb.Refresh = function(self)
        self:SetChecked(getter() and true or false)
    end
    return cb
end

local function CreateSlider(parent, name, label, minVal, maxVal, step, width, x, y, suffix, getter, setter)
    local slider = CreateFrame("Slider", name, parent, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    slider:SetWidth(width)
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)

    local textObj = _G[name .. "Text"]
    local lowObj  = _G[name .. "Low"]
    local highObj = _G[name .. "High"]

    if lowObj then lowObj:SetText(tostring(minVal) .. (suffix or "")) end
    if highObj then highObj:SetText(tostring(maxVal) .. (suffix or "")) end

    local function UpdateTitle(val)
        if not textObj then return end
        if step < 0.1 then
            textObj:SetText(format("%s: |cffffffff%.2f%s|r", label, val, suffix or ""))
        elseif step < 1 then
            textObj:SetText(format("%s: |cffffffff%.1f%s|r", label, val, suffix or ""))
        else
            textObj:SetText(format("%s: |cffffffff%d%s|r", label, floor(val + 0.5), suffix or ""))
        end
    end

    slider:SetScript("OnValueChanged", function(self, value)
        if self.isRefreshing then return end
        local rounded
        if step < 1 then
            rounded = floor((value / step) + 0.5) * step
            rounded = floor(rounded * 100 + 0.5) / 100
        else
            rounded = floor(value + 0.5)
        end
        UpdateTitle(rounded)
        setter(rounded)
        ApplyLiveRefresh()
    end)

    slider.Refresh = function(self)
        self.isRefreshing = true
        local v = getter()
        if v < minVal then v = minVal end
        if v > maxVal then v = maxVal end
        self:SetValue(v)
        UpdateTitle(v)
        self.isRefreshing = false
    end

    return slider
end

local function CreateSimpleDropdown(parent, name, labelText, optionList, width, x, y, getter, setter)
    local lbl = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    lbl:SetText(labelText)

    local dd = CreateFrame("Frame", name, parent, "UIDropDownMenuTemplate")
    dd:SetPoint("TOPLEFT", parent, "TOPLEFT", x - 16, y - 14)
    UIDropDownMenu_SetWidth(dd, width)
    UIDropDownMenu_JustifyText(dd, "LEFT")

    UIDropDownMenu_Initialize(dd, function(self, level)
        local current = getter()
        for _, opt in ipairs(optionList) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = opt.label
            info.value = opt.key
            info.checked = (opt.key == current)
            info.func = function()
                setter(opt.key)
                UIDropDownMenu_SetText(dd, opt.label)
                ApplyLiveRefresh()
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)

    dd.Refresh = function(self)
        UIDropDownMenu_SetText(self, GetOptionLabel(optionList, getter()))
    end

    return dd
end

local function CreateFontDropdown(parent, name, labelText, width, x, y)
    local lbl = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    lbl:SetText(labelText)

    local dd = CreateFrame("Frame", name, parent, "UIDropDownMenuTemplate")
    dd:SetPoint("TOPLEFT", parent, "TOPLEFT", x - 16, y - 14)
    UIDropDownMenu_SetWidth(dd, width)
    UIDropDownMenu_JustifyText(dd, "LEFT")

    local function UpdateDropdownFontPreview()
        local ddText = _G[name .. "Text"]
        if ddText then
            ddText:SetFont(ns:GetFontPath(), 11, "")
        end
    end

    UIDropDownMenu_Initialize(dd, function(self, level)
        local current = (ns.db and ns.db.font) or "FrizQuadrata"
        for _, f in ipairs(ns.FONTS or {}) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = f.label
            info.value = f.key
            info.fontObject = FONT_PREVIEW_OBJECTS[f.key]
            info.checked = (f.key == current)
            info.func = function()
                ns.db.font = f.key
                UIDropDownMenu_SetText(dd, f.label)
                UpdateDropdownFontPreview()
                ApplyLiveRefresh()
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)

    dd.Refresh = function(self)
        local key = (ns.db and ns.db.font) or "FrizQuadrata"
        local entry = ns.FONT_MAP and ns.FONT_MAP[key]
        UIDropDownMenu_SetText(self, entry and entry.label or key)
        UpdateDropdownFontPreview()
    end

    return dd
end

local function CreateTrackerDropdown(parent, name, slotIndex, specKey, x, y)
    local lbl = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 6)
    lbl:SetWidth(46)
    lbl:SetJustifyH("LEFT")
    lbl:SetText(format("Slot %d:", slotIndex))

    local dd = CreateFrame("Frame", name, parent, "UIDropDownMenuTemplate")
    dd:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 36, y)
    UIDropDownMenu_SetWidth(dd, 172)
    UIDropDownMenu_JustifyText(dd, "LEFT")

    UIDropDownMenu_Initialize(dd, function(self, level)
        local current = ns.db.trackers[specKey][slotIndex] or "NONE"

        if level == 1 then
            local noneInfo = UIDropDownMenu_CreateInfo()
            noneInfo.text = TRACKER_LABELS.NONE
            noneInfo.value = "NONE"
            noneInfo.checked = (current == "NONE")
            noneInfo.func = function()
                ns.db.trackers[specKey][slotIndex] = "NONE"
                UIDropDownMenu_SetText(dd, TRACKER_LABELS.NONE)
                CloseDropDownMenus()
                ApplyLiveRefresh()
            end
            UIDropDownMenu_AddButton(noneInfo, 1)

            for _, cat in ipairs(TRACKER_CATEGORIES) do
                local catInfo = UIDropDownMenu_CreateInfo()
                catInfo.text = cat.label
                catInfo.value = cat.id
                catInfo.hasArrow = true
                catInfo.notCheckable = true
                UIDropDownMenu_AddButton(catInfo, 1)
            end

        elseif level == 2 then
            local catId = UIDROPDOWNMENU_MENU_VALUE
            for _, cat in ipairs(TRACKER_CATEGORIES) do
                if cat.id == catId then
                    for _, item in ipairs(cat.items) do
                        local itemInfo = UIDropDownMenu_CreateInfo()
                        itemInfo.text = item.label
                        itemInfo.value = item.key
                        itemInfo.checked = (current == item.key)
                        itemInfo.func = function()
                            ns.db.trackers[specKey][slotIndex] = item.key
                            UIDropDownMenu_SetText(dd, item.label)
                            CloseDropDownMenus()
                            ApplyLiveRefresh()
                        end
                        UIDropDownMenu_AddButton(itemInfo, 2)
                    end
                    break
                end
            end
        end
    end)

    dd.Refresh = function(self)
        local key = ns.db.trackers[specKey][slotIndex] or "NONE"
        UIDropDownMenu_SetText(self, TRACKER_LABELS[key] or key)
    end

    return dd
end

-- === TAB BUILDERS ===

function Options:BuildGeneralTab(pane)
    local controls = {}

    -- Left Column: Frame & Display
    CreateSectionHeader(pane, "Frame & Display", 14, -12)

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_ROG_Opt_Lock", "Lock Frame (Click-Through)",
        "Prevent accidental dragging and make the HUD click-through.",
        12, -32,
        function() return ns.db.locked end,
        function(v)
            ns.db.locked = v
            if ns.UI then ns.UI:SetLocked(v) end
        end
    )

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_ROG_Opt_Minimap", "Show Minimap Button",
        "Display the Killing Spree minimap button (Left-click for Config, Right-click to Lock/Unlock, Drag to move).",
        12, -56,
        function() return not (ns.db.minimap and ns.db.minimap.hide) end,
        function(v)
            ns.db.minimap.hide = not v
            Options:UpdateMinimapVisibility()
        end
    )

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_ROG_Opt_GCD", "Show 1.0s GCD Bar",
        "Display a slim Global Cooldown sweep bar along the top border of the HUD.",
        12, -80,
        function() return ns.db.showGCD ~= false end,
        function(v) ns.db.showGCD = v end
    )

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_ROG_Opt_TargetCastBar", "Show Target Cast Bar & Cast Target",
        "Display an auto-hiding cast bar above the HUD with the boss's current target beside it (flashes red if targeting you).",
        12, -104,
        function() return ns.db.showTargetCastBar ~= false end,
        function(v) ns.db.showTargetCastBar = v end
    )

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_ROG_Opt_ShowTTD", "Show Time-To-Die (TTD) Badge",
        "Display a Heroism/Bloodlust-adjusted Time-To-Die readout beneath the Spec/Phase badge once the estimate is certain.",
        12, -128,
        function() return ns.db.showTTD ~= false end,
        function(v) ns.db.showTTD = v end
    )

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_ROG_Opt_PoisonAlert", "Show Missing / Low Poison Alert",
        "Display a docked warning banner below the Energy bar when a Main-Hand or Off-Hand poison is missing (or < 5 min out of combat).",
        12, -152,
        function() return ns.db.showPoisonAlert ~= false end,
        function(v) ns.db.showPoisonAlert = v end
    )

    controls[#controls + 1] = CreateSimpleDropdown(
        pane, "CLC_ROG_Opt_Visibility", "Visibility Rule:",
        VISIBILITY_OPTIONS, 200, 14, -184,
        function() return ns.db.visibility or "ALWAYS" end,
        function(v) ns.db.visibility = v end
    )

    controls[#controls + 1] = CreateFontDropdown(
        pane, "CLC_ROG_Opt_Font", "HUD Font:",
        200, 14, -234
    )

    controls[#controls + 1] = CreateSimpleDropdown(
        pane, "CLC_ROG_Opt_Potion", "Tracked Combat Potion:",
        POTION_OPTIONS, 200, 14, -284,
        function() return ns.db.potionChoice or "SPEED" end,
        function(v) ns.db.potionChoice = v end
    )

    controls[#controls + 1] = CreateSlider(
        pane, "CLC_ROG_Opt_Scale", "Frame Scale",
        0.5, 2.0, 0.05, 220, 16, -352, "x",
        function() return ns.db.scale or 1.0 end,
        function(v)
            ns.db.scale = v
            if ns.UI then ns.UI:ApplyScale() end
        end
    )

    -- Right Column: Shared Rotation Thresholds
    CreateSectionHeader(pane, "Shared Rotation Settings", 296, -12)

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_ROG_Opt_ExposeDuty", "Expose Armor Duty",
        "Recommend maintaining Expose Armor on your target across all specs (skipped on short-lived adds).",
        294, -32,
        function() return ns.db.exposeDuty and true or false end,
        function(v) ns.db.exposeDuty = v end
    )

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_ROG_Opt_MajorCDs", "Suggest Major DPS CDs in Queue",
        "Opt-in: include boss DPS cooldowns (Killing Spree, Blade Flurry, Adrenaline Rush, Cold Blood, Shadow Dance) in the priority queue.",
        294, -56,
        function() return ns.db.suggestMajorCDs and true or false end,
        function(v) ns.db.suggestMajorCDs = v end
    )

    controls[#controls + 1] = CreateSlider(
        pane, "CLC_ROG_Opt_PoolBuffer", "Energy Pool / Cap Buffer",
        5, 40, 1, 225, 298, -100, " E",
        function() return ns.db.energyPoolBuffer or 15 end,
        function(v) ns.db.energyPoolBuffer = v end
    )

    controls[#controls + 1] = CreateSlider(
        pane, "CLC_ROG_Opt_SnDRefresh", "Slice and Dice Urgent Refresh",
        1.0, 6.0, 0.5, 225, 298, -152, "s",
        function() return ns.db.sndRefresh or 2.5 end,
        function(v) ns.db.sndRefresh = v end
    )

    controls[#controls + 1] = CreateSlider(
        pane, "CLC_ROG_Opt_RupMinTTD", "Rupture Minimum TTD",
        0, 30, 1, 225, 298, -204, "s",
        function() return ns.db.ruptureMinTTD or 12 end,
        function(v) ns.db.ruptureMinTTD = v end
    )

    -- Quick Reference Card
    local noteBox = CreateFrame("Frame", nil, pane)
    noteBox:SetPoint("TOPLEFT", pane, "TOPLEFT", 296, -250)
    noteBox:SetWidth(240)
    noteBox:SetHeight(140)
    noteBox:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 10,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    noteBox:SetBackdropColor(0.08, 0.07, 0.05, 0.88)
    noteBox:SetBackdropBorderColor(0.65, 0.52, 0.18, 0.85)

    local noteText = noteBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    noteText:SetPoint("TOPLEFT", noteBox, "TOPLEFT", 10, -10)
    noteText:SetPoint("BOTTOMRIGHT", noteBox, "BOTTOMRIGHT", -10, 10)
    noteText:SetJustifyH("LEFT")
    noteText:SetJustifyV("TOP")
    noteText:SetText(
        "|cffffd100Auto-Spec & Fan of Knives AoE:|r\n" ..
        "Specs swap on Dual Spec. Casting Fan of Knives enters AoE Mode (maintains HfB, SnD & Envenom buff); single-target strikes exit immediately.\n\n" ..
        "|cffffd100Energy Pooling & TTD:|r\n" ..
        "Assassination pools Energy before Envenom up to your Cap Buffer. Rupture & Expose skip targets dying too fast."
    )

    pane.controls = controls
end

function Options:BuildSpecTab(pane, specKey, specTitle)
    local controls = {}

    -- Top Rotation Settings Row
    CreateSectionHeader(pane, specTitle .. " Rotation Settings", 14, -10)

    if specKey == "COMBAT" then
        controls[#controls + 1] = CreateCheckbox(
            pane, "CLC_ROG_Opt_UseRupture", "Use Rupture in Combat Rotation",
            "Include 5-CP Rupture (gated by Minimum TTD). Leave unchecked for pure Eviscerate high-ArP builds.",
            12, -34,
            function() return ns.db.useRuptureCombat and true or false end,
            function(v) ns.db.useRuptureCombat = v end
        )
        local info = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        info:SetPoint("TOPLEFT", pane, "TOPLEFT", 286, -32)
        info:SetWidth(250)
        info:SetJustifyH("LEFT")
        info:SetText("|cffaaaaaaMaintains Slice and Dice, optional Expose Armor & Rupture, 5-CP Eviscerate, and Sinister Strike. Killing Spree & Tricks slots tint red out of range.|r")

    elseif specKey == "ASSASSINATION" then
        controls[#controls + 1] = CreateSlider(
            pane, "CLC_ROG_Opt_HfBRefresh", "Hunger for Blood Refresh",
            1.0, 15.0, 0.5, 225, 16, -46, "s",
            function() return ns.db.hfbRefresh or 5.0 end,
            function(v) ns.db.hfbRefresh = v end
        )
        local info = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        info:SetPoint("TOPLEFT", pane, "TOPLEFT", 286, -32)
        info:SetWidth(250)
        info:SetJustifyH("LEFT")
        info:SetText("|cffaaaaaaMaintains Hunger for Blood (checks raid-wide bleeds), Slice and Dice via Cut to the Chase, Energy-pooled 4-5 CP Envenom, and Mutilate.|r")

    else -- SUBTLETY
        controls[#controls + 1] = CreateSimpleDropdown(
            pane, "CLC_ROG_Opt_SubBuilder", "Primary Combo Builder:",
            SUB_BUILDER_OPTIONS, 200, 14, -28,
            function() return ns.db.subBuilder or "HEMORRHAGE" end,
            function(v) ns.db.subBuilder = v end
        )
        local info = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        info:SetPoint("TOPLEFT", pane, "TOPLEFT", 286, -32)
        info:SetWidth(250)
        info:SetJustifyH("LEFT")
        info:SetText("|cffaaaaaaHandles Stealth & Shadow Dance (Premeditation + Ambush burst), Slice and Dice, TTD-gated Rupture, Eviscerate, and Hemorrhage debuff upkeep.|r")
    end

    -- Subtle divider between Rotation Settings and 12-Slot Tracker Grid
    local sep = pane:CreateTexture(nil, "ARTWORK")
    sep:SetTexture(0.72, 0.58, 0.18, 0.45)
    sep:SetHeight(1)
    sep:SetPoint("TOPLEFT", pane, "TOPLEFT", 12, -88)
    sep:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -12, -88)

    -- 12 Configurable Tracker Slots (Left 1-6 | Right 7-12)
    CreateSectionHeader(pane, "Left Grid â€” Slots 1â€“6 (Buffs & Debuffs)", 14, -96)
    CreateSectionHeader(pane, "Right Grid â€” Slots 7â€“12 (CDs & Items)", 286, -96)

    for i = 1, 6 do
        local rowY = -118 - ((i - 1) * 38)
        controls[#controls + 1] = CreateTrackerDropdown(
            pane, "CLC_ROG_Opt_" .. specKey .. "_Slot" .. i, i, specKey, 14, rowY
        )
    end

    for i = 7, 12 do
        local rowY = -118 - ((i - 7) * 38)
        controls[#controls + 1] = CreateTrackerDropdown(
            pane, "CLC_ROG_Opt_" .. specKey .. "_Slot" .. i, i, specKey, 286, rowY
        )
    end

    -- Per-Spec Reset Button
    local resetBtn = CreateFrame("Button", nil, pane, "UIPanelButtonTemplate")
    resetBtn:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -12, 10)
    resetBtn:SetWidth(215)
    resetBtn:SetHeight(22)
    resetBtn:SetText("Reset " .. specTitle .. " Slots to Default")
    resetBtn:SetScript("OnClick", function()
        local def = ns.defaults.trackers[specKey]
        if def then
            for i = 1, 12 do
                ns.db.trackers[specKey][i] = def[i]
            end
        end
        Options:RefreshActiveTab()
        ApplyLiveRefresh()
        ns:Print(specTitle .. " tracker slots reset to default.")
    end)

    pane.controls = controls
end

-- === MAIN CONFIG FRAME ===

function Options:SelectTab(tabId)
    self.activeTab = tabId
    CloseDropDownMenus()

    for id, pane in pairs(self.panes) do
        if id == tabId then
            pane:Show()
        else
            pane:Hide()
        end
    end

    for id, btn in pairs(self.tabButtons) do
        if id == tabId then
            btn:SetBackdropColor(0.32, 0.25, 0.08, 1.0)
            btn:SetBackdropBorderColor(0.95, 0.78, 0.25, 1.0)
            btn.label:SetTextColor(1, 0.94, 0.50, 1)
        else
            btn:SetBackdropColor(0.10, 0.09, 0.08, 0.90)
            btn:SetBackdropBorderColor(0.48, 0.40, 0.18, 0.85)
            btn.label:SetTextColor(0.85, 0.85, 0.88, 1)
        end
    end

    self:RefreshActiveTab()
end

function Options:RefreshActiveTab()
    if not self.frame then return end

    if self.specBadge then
        local pts = ns.talentPoints or { 0, 0, 0 }
        self.specBadge:SetText(format("Active Spec: |cffffd100%s|r (%d/%d/%d)",
            tostring(ns.spec or "COMBAT"), pts[1] or 0, pts[2] or 0, pts[3] or 0))
    end

    if self.testBtn then
        self.testBtn:SetText(ns.testMode and "Test Mode: ON" or "Test Mode: OFF")
    end

    local pane = self.panes[self.activeTab]
    if pane and pane.controls then
        for _, ctrl in ipairs(pane.controls) do
            if ctrl.Refresh then
                ctrl:Refresh()
            end
        end
    end
end

function Options:BuildWindow()
    if self.frame then return end

    local f = CreateFrame("Frame", "CLC_ROG_OptionsFrame", UIParent)
    f:SetWidth(590)
    f:SetHeight(535)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 16, edgeSize = 24,
        insets = { left = 6, right = 6, top = 6, bottom = 6 },
    })
    f:SetBackdropColor(0.06, 0.06, 0.08, 0.96)
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetScript("OnShow", function()
        Options:RefreshActiveTab()
    end)
    f:SetScript("OnHide", function()
        CloseDropDownMenus()
    end)
    f:Hide()

    -- Allow pressing Escape to close
    tinsert(UISpecialFrames, "CLC_ROG_OptionsFrame")
    self.frame = f

    -- Title & Version (from .toc)
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -16)
    title:SetText("|cffffd100CLC Rogue|r |cff888888v" .. (ns.version or "") .. "|r")

    local specBadge = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    specBadge:SetPoint("TOPRIGHT", f, "TOPRIGHT", -42, -20)
    self.specBadge = specBadge

    local closeX = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeX:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)

    -- Navigation Tabs
    self.tabButtons = {}
    self.panes = {}

    local tabWidth = 132
    local tabGap = 8
    local tabStartX = 18

    for idx, tab in ipairs(SPEC_TABS) do
        local btn = CreateFrame("Button", "CLC_ROG_OptTab_" .. tab.id, f)
        btn:SetWidth(tabWidth)
        btn:SetHeight(24)
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", tabStartX + (idx - 1) * (tabWidth + tabGap), -44)
        btn:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 10,
            insets = { left = 2, right = 2, top = 2, bottom = 2 },
        })
        local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lbl:SetPoint("CENTER", btn, "CENTER", 0, 0)
        lbl:SetText(tab.label)
        btn.label = lbl
        btn:SetScript("OnClick", function()
            Options:SelectTab(tab.id)
        end)
        self.tabButtons[tab.id] = btn

        -- Corresponding content pane
        local pane = CreateFrame("Frame", "CLC_ROG_OptPane_" .. tab.id, f)
        pane:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -72)
        pane:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 44)
        pane:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        pane:SetBackdropColor(0.04, 0.04, 0.05, 0.90)
        pane:SetBackdropBorderColor(0.55, 0.45, 0.18, 0.90)
        pane:Hide()
        self.panes[tab.id] = pane
    end

    self:BuildGeneralTab(self.panes.GENERAL)
    self:BuildSpecTab(self.panes.COMBAT,        "COMBAT",        "Combat")
    self:BuildSpecTab(self.panes.ASSASSINATION, "ASSASSINATION", "Assassination")
    self:BuildSpecTab(self.panes.SUBTLETY,      "SUBTLETY",      "Subtlety")

    -- Footer Controls
    local testBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    testBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 14)
    testBtn:SetWidth(128)
    testBtn:SetHeight(22)
    testBtn:SetText("Test Mode: OFF")
    testBtn:SetScript("OnClick", function()
        ns.testMode = not ns.testMode
        if ns.UI then ns.UI:SetTestMode(ns.testMode) end
        Options:RefreshActiveTab()
    end)
    self.testBtn = testBtn

    local resetPosBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    resetPosBtn:SetPoint("LEFT", testBtn, "RIGHT", 8, 0)
    resetPosBtn:SetWidth(156)
    resetPosBtn:SetHeight(22)
    resetPosBtn:SetText("Reset Position & Scale")
    resetPosBtn:SetScript("OnClick", function()
        ns.db.scale = 1.0
        ns.db.position = { point = "CENTER", relPoint = "CENTER", x = 0, y = -165 }
        if ns.UI then
            ns.UI:ApplyScale()
            ns.UI:ResetPosition()
        end
        Options:RefreshActiveTab()
        ns:Print("Position and scale reset to default.")
    end)

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 14)
    closeBtn:SetWidth(90)
    closeBtn:SetHeight(22)
    closeBtn:SetText("Close")
    closeBtn:SetScript("OnClick", function()
        f:Hide()
    end)

    self:SelectTab("GENERAL")
end

-- Lightweight Blizzard Interface Options launcher (Esc -> Interface -> AddOns -> CLC Rogue)
function Options:RegisterBlizzardPanel()
    if self.blizzPanel then return end

    local panel = CreateFrame("Frame", "CLC_ROG_BlizzOptionsPanel", UIParent)
    panel.name = "CLC Rogue"

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("|cffffd100CLC Rogue|r  |cff888888v" .. (ns.version or "") .. "|r")

    local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    sub:SetWidth(540)
    sub:SetJustifyH("LEFT")
    sub:SetText("Predictive 3-slot priority queue, prominent combo points, Fan of Knives AoE mode, and 12-slot per-spec tracker for Combat, Assassination, and Subtlety Rogues.\n\nUse the button below, click the Killing Spree minimap button, or type /clcrog config to open the movable configuration window.")

    local openBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openBtn:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -18)
    openBtn:SetWidth(210)
    openBtn:SetHeight(26)
    openBtn:SetText("Open CLC Rogue Config")
    openBtn:SetScript("OnClick", function()
        HideUIPanel(InterfaceOptionsFrame)
        Options:Show()
    end)

    local testBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    testBtn:SetPoint("LEFT", openBtn, "RIGHT", 12, 0)
    testBtn:SetWidth(150)
    testBtn:SetHeight(26)
    testBtn:SetText("Toggle Test Mode")
    testBtn:SetScript("OnClick", function()
        ns.testMode = not ns.testMode
        if ns.UI then ns.UI:SetTestMode(ns.testMode) end
        Options:RefreshActiveTab()
    end)

    InterfaceOptions_AddCategory(panel)
    self.blizzPanel = panel
end

function Options:Show(tabId)
    if not self.frame then
        self:BuildWindow()
    end
    if tabId and self.panes[tabId] then
        self:SelectTab(tabId)
    else
        self:RefreshActiveTab()
    end
    self.frame:Show()
end

function Options:Toggle()
    if not self.frame then
        self:BuildWindow()
    end
    if self.frame:IsShown() then
        self.frame:Hide()
    else
        self:Show()
    end
end

-- Initialize Blizzard Interface Options entry & Minimap button once SavedVariables are ready
local initFrame = CreateFrame("Frame", "CLC_ROG_OptionsInit")
initFrame:RegisterEvent("PLAYER_LOGIN")
initFrame:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    Options:RegisterBlizzardPanel()
    Options:CreateMinimapButton()
end)
