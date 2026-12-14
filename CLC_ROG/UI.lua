local addonName, ns = ...
if not ns.isRogue then return end

local UI = {}
ns.UI = UI

local floor = math.floor
local sin = math.sin
local format = string.format
local GetTime = GetTime
local GetSpellInfo = GetSpellInfo
local GetSpellCooldown = GetSpellCooldown
local GetComboPoints = GetComboPoints
local GetWeaponEnchantInfo = GetWeaponEnchantInfo
local GetInventoryItemID = GetInventoryItemID
local InCombatLockdown = InCombatLockdown
local IsMounted = IsMounted
local UnitOnTaxi = UnitOnTaxi
local UnitIsDeadOrGhost = UnitIsDeadOrGhost
local UnitHasVehicleUI = UnitHasVehicleUI
local UnitInVehicle = UnitInVehicle
local UnitExists = UnitExists
local UnitIsDead = UnitIsDead
local UnitCanAttack = UnitCanAttack
local UnitHealth = UnitHealth
local UnitHealthMax = UnitHealthMax
local UnitPower = UnitPower
local UnitPowerMax = UnitPowerMax
local UnitCastingInfo = UnitCastingInfo
local UnitChannelInfo = UnitChannelInfo
local UnitName = UnitName
local UnitClass = UnitClass
local UnitIsPlayer = UnitIsPlayer
local UnitIsUnit = UnitIsUnit
local UnitGUID = UnitGUID

-- Frame geometry (442 x 112):
-- Left Grid (3x2 = 110x72) | Center Priority + CP (72 + 4 + 34 + 4 + 72 = 186x72) | Right Grid (3x2 = 110x72)
local FRAME_WIDTH = 442
local FRAME_HEIGHT = 112
local PAD = 8
local ZONE_GAP = 10
local ICON_GAP = 4
local TRACKER_SIZE = 34
local PRIMARY_SIZE = 72
local SECONDARY_SIZE = 34
local CP_SIZE = 72
local BAR_HEIGHT = 18
local CASTBAR_HEIGHT = 20
local CASTTARGET_WIDTH = 124
local CASTBAR_WIDTH = FRAME_WIDTH - CASTTARGET_WIDTH - 4 -- 314px

local GCD_PROBE_SPELL = GetSpellInfo(1752) or "Sinister Strike"

-- Flash presets: color (r,g,b) and pulse speed
local FLASH_STYLES = {
    READY  = { r = 1.00, g = 0.88, b = 0.25, speed = 7.5 },  -- Cast-queue / 5-CP gold pulse
    URGENT = { r = 1.00, g = 0.20, b = 0.15, speed = 13.0 }, -- Urgent red pulse (SnD / HfB / Defile on YOU / Missing Poison)
    PROC   = { r = 0.25, g = 0.95, b = 0.45, speed = 10.0 }, -- Active window / proc green-emerald pulse (Envenom / Dance / Overkill)
}

UI.priorityButtons = {}
UI.trackerButtons = {}
UI.cpPips = {}
UI.flashTime = 0
UI.targetCast = {
    active = false,
    isChannel = false,
    startTime = 0,
    endTime = 0,
    notInterruptible = false,
    lastTargetGUID = nil,
}

-- Format remaining timer cleanly for 34x34 icons
local function FormatTime(sec)
    if not sec or sec <= 0 then return "" end
    if sec >= 60 then
        return format("%dm", floor(sec / 60 + 0.5))
    elseif sec >= 10 then
        return format("%d", floor(sec + 0.5))
    else
        return format("%.1f", sec)
    end
end

-- Format Time-To-Die cleanly (m:ss or Xs)
local function FormatTTD(sec)
    if not sec or sec < 0 then return "" end
    local s = floor(sec + 0.5)
    if s >= 60 then
        return format("%d:%02d", floor(s / 60), s % 60)
    end
    return format("%ds", s)
end

-- Create a crisp 2.5px 4-edge glowing border + subtle inner wash for 3.3.5a
local function CreateGlowOverlay(parent)
    local glow = CreateFrame("Frame", nil, parent)
    glow:SetPoint("TOPLEFT", parent, "TOPLEFT", -2, 2)
    glow:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 2, -2)
    glow:SetFrameLevel(parent:GetFrameLevel() + 4)

    local thickness = 2.5
    local top = glow:CreateTexture(nil, "OVERLAY")
    top:SetTexture(1, 1, 1, 1)
    top:SetBlendMode("ADD")
    top:SetPoint("TOPLEFT", glow, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", glow, "TOPRIGHT", 0, 0)
    top:SetHeight(thickness)

    local bottom = glow:CreateTexture(nil, "OVERLAY")
    bottom:SetTexture(1, 1, 1, 1)
    bottom:SetBlendMode("ADD")
    bottom:SetPoint("BOTTOMLEFT", glow, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", glow, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(thickness)

    local left = glow:CreateTexture(nil, "OVERLAY")
    left:SetTexture(1, 1, 1, 1)
    left:SetBlendMode("ADD")
    left:SetPoint("TOPLEFT", glow, "TOPLEFT", 0, -thickness)
    left:SetPoint("BOTTOMLEFT", glow, "BOTTOMLEFT", 0, thickness)
    left:SetWidth(thickness)

    local right = glow:CreateTexture(nil, "OVERLAY")
    right:SetTexture(1, 1, 1, 1)
    right:SetBlendMode("ADD")
    right:SetPoint("TOPRIGHT", glow, "TOPRIGHT", 0, -thickness)
    right:SetPoint("BOTTOMRIGHT", glow, "BOTTOMRIGHT", 0, thickness)
    right:SetWidth(thickness)

    local wash = glow:CreateTexture(nil, "OVERLAY")
    wash:SetTexture(1, 1, 1, 1)
    wash:SetBlendMode("ADD")
    wash:SetPoint("TOPLEFT", parent, "TOPLEFT", 1, -1)
    wash:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -1, 1)

    glow.edges = { top, bottom, left, right }
    glow.wash = wash
    glow:Hide()

    function glow:SetGlowColor(r, g, b, alpha)
        for i = 1, 4 do
            self.edges[i]:SetVertexColor(r, g, b, alpha)
        end
        self.wash:SetVertexColor(r, g, b, alpha * 0.22)
    end

    return glow
end

-- Create an individual icon slot (used for both priority buttons and tracker buttons)
local function CreateIconButton(parent, name, size, isPrimary)
    local fontPath = ns:GetFontPath()
    local btn = CreateFrame("Frame", name, parent)
    btn:SetWidth(size)
    btn:SetHeight(size)

    -- Dark border backing
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture(0, 0, 0, 0.85)
    bg:SetAllPoints(btn)
    btn.bg = bg

    -- Spell icon texture (cropped slightly to remove Blizzard's muddy outer bevel)
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    btn.icon = icon

    -- Cooldown spiral
    local cd = CreateFrame("Cooldown", name .. "_Cooldown", btn, "CooldownFrameTemplate")
    cd:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
    cd:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
    btn.cooldown = cd

    -- Text overlay frame (sits above cooldown spiral so timers stay readable)
    local textLayer = CreateFrame("Frame", nil, btn)
    textLayer:SetAllPoints(btn)
    textLayer:SetFrameLevel(cd:GetFrameLevel() + 2)

    -- Center timer / POOL text
    local timerText = textLayer:CreateFontString(nil, "OVERLAY")
    timerText:SetFont(fontPath, isPrimary and 16 or 12, "OUTLINE")
    timerText:SetPoint("CENTER", textLayer, "CENTER", 0, 0)
    timerText:SetTextColor(1, 1, 1, 1)
    btn.timerText = timerText
    btn.timerFontSize = isPrimary and 16 or 12

    -- Bottom-right stack count / tag
    local stackText = textLayer:CreateFontString(nil, "OVERLAY")
    stackText:SetFont(fontPath, isPrimary and 14 or 11, "OUTLINE")
    stackText:SetPoint("BOTTOMRIGHT", textLayer, "BOTTOMRIGHT", -2, 2)
    stackText:SetTextColor(1, 0.9, 0.2, 1)
    btn.stackText = stackText
    btn.stackFontSize = isPrimary and 14 or 11

    -- Top-left mini label (queue index or key tag)
    local tagText = textLayer:CreateFontString(nil, "OVERLAY")
    tagText:SetFont(fontPath, isPrimary and 10 or 9, "OUTLINE")
    tagText:SetPoint("TOPLEFT", textLayer, "TOPLEFT", 2, -2)
    tagText:SetTextColor(0.95, 0.88, 0.65, 0.95)
    btn.tagText = tagText
    btn.tagFontSize = isPrimary and 10 or 9

    -- Flash glow overlay
    btn.glow = CreateGlowOverlay(btn)
    btn.flashMode = nil

    return btn
end

function UI:Initialize()
    local fontPath = ns:GetFontPath()

    local f = CreateFrame("Frame", "CLC_ROG_MainFrame", UIParent)
    f:SetWidth(FRAME_WIDTH)
    f:SetHeight(FRAME_HEIGHT)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    f:SetBackdropColor(0.06, 0.06, 0.08, 0.90)
    f:SetBackdropBorderColor(0.72, 0.58, 0.18, 0.92)

    f:SetScript("OnDragStart", function(self)
        if not ns.db.locked then
            self:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        ns.db.position = {
            point = point,
            relPoint = relPoint,
            x = floor(x + 0.5),
            y = floor(y + 0.5),
        }
    end)

    self.frame = f

    -- 1.0s Rogue Global Cooldown bar flush along the top border
    local gcdBar = CreateFrame("StatusBar", "CLC_ROG_GCDBar", f)
    gcdBar:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -2)
    gcdBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -3, -2)
    gcdBar:SetHeight(2)
    gcdBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    gcdBar:SetStatusBarColor(1.0, 0.85, 0.15, 1)
    gcdBar:SetMinMaxValues(0, 1)
    gcdBar:SetValue(0)
    gcdBar:Hide()
    self.gcdBar = gcdBar

    -- TOP ROW (Auto-hiding): Target Cast Bar (Left 314px) + Cast Target Pill (Right 124px)
    local castRow = CreateFrame("Frame", "CLC_ROG_TargetCastRow", f)
    castRow:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, 2)
    castRow:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, 2)
    castRow:SetHeight(CASTBAR_HEIGHT)
    castRow:Hide()
    self.castRow = castRow

    local castBarBg = CreateFrame("Frame", nil, castRow)
    castBarBg:SetPoint("TOPLEFT", castRow, "TOPLEFT", 0, 0)
    castBarBg:SetWidth(CASTBAR_WIDTH)
    castBarBg:SetHeight(CASTBAR_HEIGHT)
    castBarBg:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    castBarBg:SetBackdropColor(0.05, 0.05, 0.07, 0.95)
    castBarBg:SetBackdropBorderColor(0.72, 0.58, 0.18, 0.95)
    self.castBarBg = castBarBg

    local castIcon = castBarBg:CreateTexture(nil, "ARTWORK")
    castIcon:SetPoint("TOPLEFT", castBarBg, "TOPLEFT", 2, -2)
    castIcon:SetWidth(CASTBAR_HEIGHT - 4)
    castIcon:SetHeight(CASTBAR_HEIGHT - 4)
    castIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    castIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    self.castIcon = castIcon

    local castBar = CreateFrame("StatusBar", "CLC_ROG_TargetCastBar", castBarBg)
    castBar:SetPoint("TOPLEFT", castIcon, "TOPRIGHT", 2, 0)
    castBar:SetPoint("BOTTOMRIGHT", castBarBg, "BOTTOMRIGHT", -2, 2)
    castBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    castBar:SetStatusBarColor(0.95, 0.72, 0.12, 1)
    castBar:SetMinMaxValues(0, 1)
    castBar:SetValue(0)
    self.castBar = castBar

    local castTimeText = castBar:CreateFontString(nil, "OVERLAY")
    castTimeText:SetFont(fontPath, 10, "OUTLINE")
    castTimeText:SetPoint("RIGHT", castBar, "RIGHT", -4, 0)
    castTimeText:SetTextColor(1, 1, 1, 1)
    castTimeText:SetText("")
    self.castTimeText = castTimeText

    local castSpellText = castBar:CreateFontString(nil, "OVERLAY")
    castSpellText:SetFont(fontPath, 10, "OUTLINE")
    castSpellText:SetPoint("LEFT", castBar, "LEFT", 4, 0)
    castSpellText:SetPoint("RIGHT", castTimeText, "LEFT", -4, 0)
    castSpellText:SetJustifyH("LEFT")
    castSpellText:SetTextColor(1, 1, 1, 1)
    castSpellText:SetText("")
    self.castSpellText = castSpellText

    -- Target-of-Target Pill (sits flush to the right of the cast bar - catches Defile target swap!)
    local castTargetBox = CreateFrame("Frame", "CLC_ROG_TargetCastTarget", castRow)
    castTargetBox:SetPoint("TOPRIGHT", castRow, "TOPRIGHT", 0, 0)
    castTargetBox:SetWidth(CASTTARGET_WIDTH)
    castTargetBox:SetHeight(CASTBAR_HEIGHT)
    castTargetBox:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    castTargetBox:SetBackdropColor(0.06, 0.06, 0.09, 0.95)
    castTargetBox:SetBackdropBorderColor(0.65, 0.52, 0.18, 0.9)

    local castTargetText = castTargetBox:CreateFontString(nil, "OVERLAY")
    castTargetText:SetFont(fontPath, 10, "OUTLINE")
    castTargetText:SetPoint("LEFT", castTargetBox, "LEFT", 4, 0)
    castTargetText:SetPoint("RIGHT", castTargetBox, "RIGHT", -4, 0)
    castTargetText:SetJustifyH("CENTER")
    castTargetText:SetText("")
    castTargetBox.text = castTargetText
    castTargetBox.glow = CreateGlowOverlay(castTargetBox)
    castTargetBox.flashMode = nil
    self.castTargetBox = castTargetBox

    -- Drag banner (only visible while unlocked; dynamically shifts above castRow when active)
    local dragBar = CreateFrame("Frame", nil, f)
    dragBar:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 2, -1)
    dragBar:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -2, -1)
    dragBar:SetHeight(16)
    dragBar:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    dragBar:SetBackdropColor(0.22, 0.18, 0.06, 0.94)
    dragBar:SetBackdropBorderColor(0.85, 0.70, 0.22, 0.95)
    local dragText = dragBar:CreateFontString(nil, "OVERLAY")
    dragText:SetFont(fontPath, 10, "OUTLINE")
    dragText:SetPoint("CENTER", dragBar, "CENTER", 0, 0)
    dragText:SetText("|cffffd100CLC Rogue|r - Drag to move (/clcrog lock)")
    self.dragBar = dragBar
    self.dragText = dragText

    -- Subtle vertical dividers separating Left Trackers | Priority + CP | Right Trackers
    local leftGridWidth = TRACKER_SIZE * 3 + ICON_GAP * 2 -- 110
    local centerWidth = PRIMARY_SIZE + ICON_GAP + SECONDARY_SIZE + ICON_GAP + CP_SIZE -- 186
    local leftDividerX = PAD + leftGridWidth + (ZONE_GAP / 2) -- 123
    local rightDividerX = leftDividerX + (ZONE_GAP / 2) + centerWidth + (ZONE_GAP / 2) -- 319

    local divL = f:CreateTexture(nil, "ARTWORK")
    divL:SetTexture(0.72, 0.58, 0.18, 0.40)
    divL:SetWidth(1)
    divL:SetHeight(PRIMARY_SIZE)
    divL:SetPoint("TOPLEFT", f, "TOPLEFT", leftDividerX, -PAD)

    local divR = f:CreateTexture(nil, "ARTWORK")
    divR:SetTexture(0.72, 0.58, 0.18, 0.40)
    divR:SetWidth(1)
    divR:SetHeight(PRIMARY_SIZE)
    divR:SetPoint("TOPLEFT", f, "TOPLEFT", rightDividerX, -PAD)

    -- 1. LEFT TRACKER GRID (Slots 1-6: Core Buffs, Target Debuffs, Poisons)
    for i = 1, 6 do
        local col = (i - 1) % 3
        local row = floor((i - 1) / 3)
        local x = PAD + col * (TRACKER_SIZE + ICON_GAP)
        local y = -(PAD + row * (TRACKER_SIZE + ICON_GAP))

        local btn = CreateIconButton(f, "CLC_ROG_Tracker" .. i, TRACKER_SIZE, false)
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
        self.trackerButtons[i] = btn
    end

    -- 2. CENTER ZONE: 3-Slot Priority Queue + Prominent 72x72 Combo Points Box
    local centerStartX = PAD + leftGridWidth + ZONE_GAP -- 128

    local p1 = CreateIconButton(f, "CLC_ROG_Priority1", PRIMARY_SIZE, true)
    p1:SetPoint("TOPLEFT", f, "TOPLEFT", centerStartX, -PAD)
    p1.tagText:SetText("NOW")
    self.priorityButtons[1] = p1

    local p2 = CreateIconButton(f, "CLC_ROG_Priority2", SECONDARY_SIZE, false)
    p2:SetPoint("TOPLEFT", p1, "TOPRIGHT", ICON_GAP, 0)
    p2.tagText:SetText("2")
    self.priorityButtons[2] = p2

    local p3 = CreateIconButton(f, "CLC_ROG_Priority3", SECONDARY_SIZE, false)
    p3:SetPoint("TOPLEFT", p2, "BOTTOMLEFT", 0, -ICON_GAP)
    p3.tagText:SetText("3")
    self.priorityButtons[3] = p3

    -- Prominent Combo Points Box (72x72, matching Primary height)
    local cpBox = CreateFrame("Frame", "CLC_ROG_ComboBox", f)
    cpBox:SetWidth(CP_SIZE)
    cpBox:SetHeight(CP_SIZE)
    cpBox:SetPoint("TOPLEFT", p2, "TOPRIGHT", ICON_GAP, 0)
    cpBox:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 10,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    cpBox:SetBackdropColor(0.04, 0.04, 0.06, 0.95)
    cpBox:SetBackdropBorderColor(0.55, 0.45, 0.18, 0.90)

    local cpGrad = cpBox:CreateTexture(nil, "ARTWORK")
    cpGrad:SetPoint("TOPLEFT", cpBox, "TOPLEFT", 2, -2)
    cpGrad:SetPoint("BOTTOMRIGHT", cpBox, "BOTTOMRIGHT", -2, 2)
    cpGrad:SetTexture(1, 1, 1, 1)
    cpGrad:SetGradientAlpha("VERTICAL", 0.03, 0.03, 0.04, 0.95, 0.13, 0.12, 0.08, 0.95)

    -- Scaled inner frame breaks 3.3.5a's 32pt font cap so the CP numeral fills the 72x72 box cleanly
    local cpTextFrame = CreateFrame("Frame", nil, cpBox)
    cpTextFrame:SetWidth(36)
    cpTextFrame:SetHeight(36)
    cpTextFrame:SetPoint("CENTER", cpBox, "CENTER", 0, 4)
    cpTextFrame:SetScale(1.80)

    local cpText = cpTextFrame:CreateFontString(nil, "OVERLAY")
    cpText:SetPoint("CENTER", cpTextFrame, "CENTER", 0, 0)
    cpText:SetJustifyH("CENTER")
    cpText:SetFont(fontPath, 32, "THICKOUTLINE")
    cpText:SetTextColor(0.38, 0.38, 0.42, 1)
    cpText:SetText("0")

    local cpLabel = cpBox:CreateFontString(nil, "OVERLAY")
    cpLabel:SetFont(fontPath, 9, "OUTLINE")
    cpLabel:SetPoint("TOPLEFT", cpBox, "TOPLEFT", 4, -3)
    cpLabel:SetTextColor(0.75, 0.70, 0.55, 0.85)
    cpLabel:SetText("CP")

    -- 5 miniature Combo Point pip bars along the bottom edge of the CP box
    local pipTotalW = CP_SIZE - 10
    local pipGap = 2
    local pipW = floor((pipTotalW - pipGap * 4) / 5)
    for i = 1, 5 do
        local pip = cpBox:CreateTexture(nil, "OVERLAY")
        pip:SetWidth(pipW)
        pip:SetHeight(4)
        pip:SetPoint("BOTTOMLEFT", cpBox, "BOTTOMLEFT", 5 + (i - 1) * (pipW + pipGap), 4)
        pip:SetTexture(0.22, 0.22, 0.25, 0.85)
        self.cpPips[i] = pip
    end

    cpBox.text = cpText
    cpBox.label = cpLabel
    cpBox.glow = CreateGlowOverlay(cpBox)
    cpBox.flashMode = nil
    self.cpBox = cpBox

    -- 3. RIGHT TRACKER GRID (Slots 7-12: Offensive & Utility Cooldowns, Engineering Gloves, Potion)
    local rightStartX = centerStartX + centerWidth + ZONE_GAP -- 324
    for i = 7, 12 do
        local idx = i - 6
        local col = (idx - 1) % 3
        local row = floor((idx - 1) / 3)
        local x = rightStartX + col * (TRACKER_SIZE + ICON_GAP)
        local y = -(PAD + row * (TRACKER_SIZE + ICON_GAP))

        local btn = CreateIconButton(f, "CLC_ROG_Tracker" .. i, TRACKER_SIZE, false)
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
        self.trackerButtons[i] = btn
    end

    -- 4. BOTTOM ROW: ENERGY BAR (Left 316px) + SPEC / AOE / PHASE BADGE (Right 104px)
    local bottomY = -(PAD + PRIMARY_SIZE + 6) -- -86
    local execWidth = 104
    local energyWidth = FRAME_WIDTH - (PAD * 2) - execWidth - 6 -- 316

    local energyBg = CreateFrame("Frame", nil, f)
    energyBg:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, bottomY)
    energyBg:SetWidth(energyWidth)
    energyBg:SetHeight(BAR_HEIGHT)
    energyBg:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    energyBg:SetBackdropColor(0.08, 0.06, 0.02, 0.95)
    energyBg:SetBackdropBorderColor(0.65, 0.52, 0.16, 0.90)
    self.energyBg = energyBg

    local energyBar = CreateFrame("StatusBar", "CLC_ROG_EnergyBar", energyBg)
    energyBar:SetPoint("TOPLEFT", energyBg, "TOPLEFT", 2, -2)
    energyBar:SetPoint("BOTTOMRIGHT", energyBg, "BOTTOMRIGHT", -2, 2)
    energyBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    energyBar:SetStatusBarColor(0.95, 0.78, 0.10, 1)
    energyBar:SetMinMaxValues(0, 100)
    energyBar:SetValue(100)
    self.energyBar = energyBar

    -- Pooling / Near-Cap threshold tick mark on Energy Bar
    local energyTick = energyBar:CreateTexture(nil, "OVERLAY")
    energyTick:SetTexture(1, 1, 1, 0.85)
    energyTick:SetWidth(2)
    energyTick:SetHeight(BAR_HEIGHT - 4)
    self.energyTick = energyTick

    local energyText = energyBar:CreateFontString(nil, "OVERLAY")
    energyText:SetFont(fontPath, 10, "OUTLINE")
    energyText:SetPoint("CENTER", energyBar, "CENTER", 0, 0)
    energyText:SetTextColor(1, 1, 1, 1)
    energyText:SetText("100")
    self.energyText = energyText

    -- Spec / AoE / Phase Indicator Badge
    local execBox = CreateFrame("Frame", "CLC_ROG_ExecuteBox", f)
    execBox:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, bottomY)
    execBox:SetWidth(execWidth)
    execBox:SetHeight(BAR_HEIGHT)
    execBox:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    execBox:SetBackdropColor(0.10, 0.09, 0.07, 0.95)
    execBox:SetBackdropBorderColor(0.65, 0.52, 0.18, 0.85)

    local execText = execBox:CreateFontString(nil, "OVERLAY")
    execText:SetFont(fontPath, 10, "OUTLINE")
    execText:SetPoint("CENTER", execBox, "CENTER", 0, 0)
    execText:SetText("COMBAT")
    execBox.text = execText
    execBox.glow = CreateGlowOverlay(execBox)
    execBox.flashMode = nil
    self.execBox = execBox

    -- 5. SUB-ROW DOCKED BADGES (Auto-hiding below the main frame)
    -- Bottom-Right: Time-To-Die (TTD) Badge docked directly under Spec/Phase box (only visible when certain)
    local ttdBox = CreateFrame("Frame", "CLC_ROG_TTDBox", f)
    ttdBox:SetPoint("TOPRIGHT", execBox, "BOTTOMRIGHT", 0, -5)
    ttdBox:SetWidth(execWidth)
    ttdBox:SetHeight(BAR_HEIGHT)
    ttdBox:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    ttdBox:SetBackdropColor(0.06, 0.08, 0.10, 0.95)
    ttdBox:SetBackdropBorderColor(0.35, 0.65, 0.45, 0.9)
    local ttdText = ttdBox:CreateFontString(nil, "OVERLAY")
    ttdText:SetFont(fontPath, 10, "OUTLINE")
    ttdText:SetPoint("CENTER", ttdBox, "CENTER", 0, 0)
    ttdText:SetText("")
    ttdBox.text = ttdText
    ttdBox:Hide()
    self.ttdBox = ttdBox

    -- Bottom-Left: High-Priority Missing / Low Weapon Poison Banner docked under Energy Bar
    local poisonAlert = CreateFrame("Frame", "CLC_ROG_PoisonAlert", f)
    poisonAlert:SetPoint("TOPLEFT", energyBg, "BOTTOMLEFT", 0, -5)
    poisonAlert:SetWidth(energyWidth)
    poisonAlert:SetHeight(BAR_HEIGHT)
    poisonAlert:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    poisonAlert:SetBackdropColor(0.38, 0.04, 0.04, 0.95)
    poisonAlert:SetBackdropBorderColor(1.0, 0.22, 0.18, 1.0)
    local poisonAlertText = poisonAlert:CreateFontString(nil, "OVERLAY")
    poisonAlertText:SetFont(fontPath, 10, "OUTLINE")
    poisonAlertText:SetPoint("CENTER", poisonAlert, "CENTER", 0, 0)
    poisonAlertText:SetText("|cffffffffMISSING WEAPON POISONS|r")
    poisonAlert.text = poisonAlertText
    poisonAlert.glow = CreateGlowOverlay(poisonAlert)
    poisonAlert.flashMode = nil
    poisonAlert:Hide()
    self.poisonAlert = poisonAlert

    -- Apply saved settings and initialize standby state
    self:ApplyScale()
    self:ApplyFont()
    self:ResetPosition(true)
    self:SetLocked(ns.db.locked)
    self:UpdateEnergyTick()
    self:ClearAllSlots()
    self:UpdateComboPoints()
    self:UpdateEnergy()
    self:UpdateExecute()
    self:UpdateTTD()
    self:UpdatePoisonAlert()
    self:UpdateTargetCastBar()
    self:UpdateVisibility()
end

function UI:ApplyFont()
    if not self.frame then return end
    local path = ns:GetFontPath()

    if self.cpBox and self.cpBox.text then
        self.cpBox.text:SetFont(path, 32, "THICKOUTLINE")
    end
    if self.cpBox and self.cpBox.label then
        self.cpBox.label:SetFont(path, 9, "OUTLINE")
    end
    if self.energyText then
        self.energyText:SetFont(path, 10, "OUTLINE")
    end
    if self.execBox and self.execBox.text then
        self.execBox.text:SetFont(path, 10, "OUTLINE")
    end
    if self.ttdBox and self.ttdBox.text then
        self.ttdBox.text:SetFont(path, 10, "OUTLINE")
    end
    if self.poisonAlert and self.poisonAlert.text then
        self.poisonAlert.text:SetFont(path, 10, "OUTLINE")
    end
    if self.castSpellText then
        self.castSpellText:SetFont(path, 10, "OUTLINE")
    end
    if self.castTimeText then
        self.castTimeText:SetFont(path, 10, "OUTLINE")
    end
    if self.castTargetBox and self.castTargetBox.text then
        self.castTargetBox.text:SetFont(path, 10, "OUTLINE")
    end
    if self.dragText then
        self.dragText:SetFont(path, 10, "OUTLINE")
    end

    for i = 1, 3 do
        local b = self.priorityButtons[i]
        if b then
            b.timerText:SetFont(path, b.timerFontSize, "OUTLINE")
            b.stackText:SetFont(path, b.stackFontSize, "OUTLINE")
            b.tagText:SetFont(path, b.tagFontSize, "OUTLINE")
        end
    end
    for i = 1, 12 do
        local b = self.trackerButtons[i]
        if b then
            b.timerText:SetFont(path, b.timerFontSize, "OUTLINE")
            b.stackText:SetFont(path, b.stackFontSize, "OUTLINE")
            b.tagText:SetFont(path, b.tagFontSize, "OUTLINE")
        end
    end
end

function UI:UpdateDragBarAnchor()
    if not self.dragBar or not self.frame then return end
    self.dragBar:ClearAllPoints()
    if self.castRow and self.castRow:IsShown() then
        self.dragBar:SetPoint("BOTTOMLEFT", self.castRow, "TOPLEFT", 2, 2)
        self.dragBar:SetPoint("BOTTOMRIGHT", self.castRow, "TOPRIGHT", -2, 2)
    else
        self.dragBar:SetPoint("BOTTOMLEFT", self.frame, "TOPLEFT", 2, -1)
        self.dragBar:SetPoint("BOTTOMRIGHT", self.frame, "TOPRIGHT", -2, -1)
    end
end

function UI:ApplyScale()
    if self.frame then
        self.frame:SetScale(ns.db.scale or 1.0)
    end
end

function UI:ResetPosition(useSaved)
    if not self.frame then return end
    local pos = useSaved and ns.db.position or { point = "CENTER", relPoint = "CENTER", x = 0, y = -165 }
    self.frame:ClearAllPoints()
    self.frame:SetPoint(pos.point or "CENTER", UIParent, pos.relPoint or "CENTER", pos.x or 0, pos.y or -165)
end

function UI:SetLocked(locked)
    if not self.frame then return end
    self.frame:EnableMouse(not locked)
    if locked then
        self.frame:SetBackdropBorderColor(0.72, 0.58, 0.18, 0.92)
        self.dragBar:Hide()
    else
        self.frame:SetBackdropBorderColor(0.25, 1.0, 0.40, 0.95)
        self:UpdateDragBarAnchor()
        self.dragBar:Show()
    end
end

function UI:UpdateGCD()
    if not self.gcdBar then return end
    if ns.db.showGCD == false or ns.testMode then
        self.gcdBar:Hide()
        return
    end
    local start, dur = GetSpellCooldown(GCD_PROBE_SPELL)
    if not start or start == 0 or not dur or dur == 0 or dur > 1.5 then
        self.gcdBar:Hide()
        return
    end
    local progress = (GetTime() - start) / dur
    if progress >= 0 and progress < 1 then
        self.gcdBar:SetValue(progress)
        self.gcdBar:Show()
    else
        self.gcdBar:Hide()
    end
end

function UI:UpdateEnergyTick()
    if not self.energyBar or not self.energyTick then return end
    local maxE = UnitPowerMax("player", 3)
    if not maxE or maxE <= 0 then maxE = 100 end
    local buffer = ns.db.energyPoolBuffer or 15
    local pct = (maxE - buffer) / maxE
    if pct < 0 then pct = 0 end
    if pct > 1 then pct = 1 end
    local innerWidth = 312 -- 316 - 4px inset
    self.energyTick:ClearAllPoints()
    self.energyTick:SetPoint("CENTER", self.energyBar, "LEFT", innerWidth * pct, 0)
end

function UI:UpdateEnergy()
    if not self.energyBar or ns.testMode then return end
    local curr = UnitPower("player", 3) or 0
    local maxE = UnitPowerMax("player", 3)
    if not maxE or maxE <= 0 then maxE = 100 end

    self.energyBar:SetMinMaxValues(0, maxE)
    self.energyBar:SetValue(curr)
    self.energyText:SetText(format("%d / %d", curr, maxE))

    local buffer = ns.db.energyPoolBuffer or 15
    if InCombatLockdown() and curr >= (maxE - buffer) then
        self.energyBar:SetStatusBarColor(1.0, 0.48, 0.08, 1)
    else
        self.energyBar:SetStatusBarColor(0.95, 0.78, 0.10, 1)
    end
end

function UI:SetComboPointsVisual(cp)
    if not self.cpBox then return end
    cp = cp or 0
    self.cpBox.text:SetText(tostring(cp))

    for i = 1, 5 do
        local pip = self.cpPips[i]
        if pip then
            if i <= cp then
                if cp >= 5 then
                    pip:SetTexture(1.0, 0.92, 0.15, 1.0)
                elseif cp == 4 then
                    pip:SetTexture(1.0, 0.78, 0.15, 0.95)
                else
                    pip:SetTexture(0.90, 0.85, 0.65, 0.90)
                end
            else
                pip:SetTexture(0.22, 0.22, 0.25, 0.75)
            end
        end
    end

    if cp >= 5 then
        self.cpBox.text:SetTextColor(1.0, 0.96, 0.15, 1)
        self.cpBox:SetBackdropColor(0.20, 0.16, 0.03, 0.96)
        self.cpBox:SetBackdropBorderColor(1.0, 0.88, 0.20, 1.0)
        self.cpBox.flashMode = "READY"
    elseif cp == 4 then
        self.cpBox.text:SetTextColor(1.0, 0.84, 0.20, 1)
        self.cpBox:SetBackdropColor(0.12, 0.10, 0.04, 0.95)
        self.cpBox:SetBackdropBorderColor(0.90, 0.72, 0.20, 0.95)
        self.cpBox.flashMode = nil
        self.cpBox.glow:Hide()
    elseif cp >= 1 then
        self.cpBox.text:SetTextColor(0.90, 0.90, 0.94, 1)
        self.cpBox:SetBackdropColor(0.05, 0.05, 0.07, 0.95)
        self.cpBox:SetBackdropBorderColor(0.55, 0.45, 0.18, 0.90)
        self.cpBox.flashMode = nil
        self.cpBox.glow:Hide()
    else
        self.cpBox.text:SetTextColor(0.38, 0.38, 0.42, 1)
        self.cpBox:SetBackdropColor(0.04, 0.04, 0.06, 0.95)
        self.cpBox:SetBackdropBorderColor(0.45, 0.38, 0.16, 0.80)
        self.cpBox.flashMode = nil
        self.cpBox.glow:Hide()
    end
end

function UI:UpdateComboPoints()
    if ns.testMode then return end
    local cp = GetComboPoints("player", "target") or 0
    self:SetComboPointsVisual(cp)
end

function UI:UpdateExecute()
    if not self.execBox or ns.testMode then return end

    local spec = ns.spec or "COMBAT"
    local shortName = (spec == "COMBAT" and "COMBAT")
        or (spec == "ASSASSINATION" and "ASSA")
        or "SUB"
    local hasHostile = UnitExists("target") and not UnitIsDead("target") and UnitCanAttack("player", "target")

    if not hasHostile then
        self.execBox.text:SetText("|cffffd100" .. shortName .. "|r")
        self.execBox:SetBackdropColor(0.10, 0.09, 0.07, 0.95)
        self.execBox:SetBackdropBorderColor(0.65, 0.52, 0.18, 0.85)
        self.execBox.flashMode = nil
        self.execBox.glow:Hide()
        return
    end

    local hp = UnitHealth("target") or 0
    local hpMax = UnitHealthMax("target") or 1
    if hpMax <= 0 then hpMax = 1 end
    local pct = (hp / hpMax) * 100

    -- AoE Mode indicator keeps target HP% visible while signaling Fan of Knives AoE mode
    if ns.state and ns.state.aoeMode then
        self.execBox.text:SetText(format("|cff33e6ffAOE %d%%|r", floor(pct)))
        self.execBox:SetBackdropColor(0.04, 0.20, 0.26, 0.95)
        self.execBox:SetBackdropBorderColor(0.20, 0.85, 1.00, 1.0)
        self.execBox.flashMode = nil
        self.execBox.glow:Hide()
        return
    end

    if pct <= 35 then
        self.execBox.text:SetText(format("|cffff6633EXEC %d%%|r", floor(pct)))
        self.execBox:SetBackdropColor(0.32, 0.10, 0.04, 0.95)
        self.execBox:SetBackdropBorderColor(1.0, 0.40, 0.15, 1)
        self.execBox.flashMode = "READY"
    else
        self.execBox.text:SetText(format("|cffcccccc%s %d%%|r", shortName, floor(pct)))
        self.execBox:SetBackdropColor(0.10, 0.09, 0.07, 0.95)
        self.execBox:SetBackdropBorderColor(0.65, 0.52, 0.18, 0.85)
        self.execBox.flashMode = nil
        self.execBox.glow:Hide()
    end
end

-- Update docked Time-To-Die badge (strictly hidden whenever uncertain or disabled)
function UI:UpdateTTD()
    if not self.ttdBox or ns.testMode then return end

    local st = ns.state
    if ns.db.showTTD == false or not st or not st.hasHostileTarget or st.targetTTD == nil then
        self.ttdBox:Hide()
        return
    end

    local ttd = st.targetTTD
    local rupMin = ns.db.ruptureMinTTD or 12
    local label = FormatTTD(ttd)

    if ttd >= 60 then
        self.ttdBox.text:SetText("|cff66ff88TTD " .. label .. "|r")
        self.ttdBox:SetBackdropColor(0.05, 0.14, 0.08, 0.95)
        self.ttdBox:SetBackdropBorderColor(0.30, 0.78, 0.45, 0.95)
    elseif ttd >= rupMin then
        self.ttdBox.text:SetText("|cffffb833TTD " .. label .. "|r")
        self.ttdBox:SetBackdropColor(0.22, 0.14, 0.04, 0.95)
        self.ttdBox:SetBackdropBorderColor(0.95, 0.68, 0.18, 0.95)
    else
        self.ttdBox.text:SetText("|cffff4444TTD " .. label .. "|r")
        self.ttdBox:SetBackdropColor(0.28, 0.05, 0.05, 0.95)
        self.ttdBox:SetBackdropBorderColor(1.00, 0.25, 0.20, 0.95)
    end

    self.ttdBox:Show()
end

-- Update high-priority Missing / Low Weapon Poison banner below Energy Bar
function UI:UpdatePoisonAlert()
    if not self.poisonAlert or ns.testMode then return end

    local suppress = (ns.db.showPoisonAlert == false)
        or (IsMounted and IsMounted())
        or (UnitOnTaxi and UnitOnTaxi("player"))
        or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))
        or (UnitHasVehicleUI and UnitHasVehicleUI("player"))
        or (UnitInVehicle and UnitInVehicle("player"))

    if suppress then
        self.poisonAlert.flashMode = nil
        self.poisonAlert.glow:Hide()
        self.poisonAlert:Hide()
        return
    end

    -- 3.3.5a GetWeaponEnchantInfo: hasMH, mhExp(ms), mhCharges, hasOH, ohExp(ms), ohCharges
    local hasMH, mhExp, _, hasOH, ohExp = GetWeaponEnchantInfo()
    local hasMHWeapon = (GetInventoryItemID("player", 16) ~= nil)
    local hasOHWeapon = (GetInventoryItemID("player", 17) ~= nil)

    local missingMH = hasMHWeapon and (not hasMH)
    local missingOH = hasOHWeapon and (not hasOH)

    if missingMH or missingOH then
        local msg
        if missingMH and missingOH then
            msg = "|cffffffffNO POISONS - APPLY MH & OH|r"
        elseif missingMH then
            msg = "|cffffffffMISSING MAIN-HAND POISON|r"
        else
            msg = "|cffffffffMISSING OFF-HAND POISON|r"
        end
        self.poisonAlert.text:SetText(msg)
        self.poisonAlert:SetBackdropColor(0.38, 0.04, 0.04, 0.95)
        self.poisonAlert:SetBackdropBorderColor(1.0, 0.22, 0.18, 1.0)
        self.poisonAlert.flashMode = "URGENT"
        self.poisonAlert:Show()
        return
    end

    -- Out of combat: calm non-flashing heads-up if a poison has < 5 minutes left
    if not InCombatLockdown() then
        local lowMH = hasMH and mhExp and mhExp > 0 and mhExp < 300000
        local lowOH = hasOH and ohExp and ohExp > 0 and ohExp < 300000
        if lowMH or lowOH then
            local remSec = 300
            if lowMH and mhExp / 1000 < remSec then remSec = mhExp / 1000 end
            if lowOH and ohExp / 1000 < remSec then remSec = ohExp / 1000 end
            self.poisonAlert.text:SetText(format("|cffffd100POISON EXPIRING (%s)|r", FormatTime(remSec)))
            self.poisonAlert:SetBackdropColor(0.24, 0.15, 0.03, 0.95)
            self.poisonAlert:SetBackdropBorderColor(0.95, 0.68, 0.18, 0.95)
            self.poisonAlert.flashMode = nil
            self.poisonAlert.glow:Hide()
            self.poisonAlert:Show()
            return
        end
    end

    self.poisonAlert.flashMode = nil
    self.poisonAlert.glow:Hide()
    self.poisonAlert:Hide()
end

-- Update the Target-of-Target pill next to the cast bar (class-colored, flashes red ">> YOU <<" on self-target)
function UI:UpdateTargetCastTarget(force)
    if not self.castTargetBox or ns.testMode then return end
    if not self.castRow or not self.castRow:IsShown() then return end

    local ttGUID = UnitExists("targettarget") and UnitGUID("targettarget") or nil
    if not force and ttGUID == self.targetCast.lastTargetGUID then
        return
    end
    self.targetCast.lastTargetGUID = ttGUID

    if not ttGUID then
        self.castTargetBox.text:SetText("|cff777777-|r")
        self.castTargetBox:SetBackdropColor(0.06, 0.06, 0.09, 0.95)
        self.castTargetBox:SetBackdropBorderColor(0.65, 0.52, 0.18, 0.9)
        self.castTargetBox.flashMode = nil
        self.castTargetBox.glow:Hide()
        return
    end

    if UnitIsUnit("targettarget", "player") then
        self.castTargetBox.text:SetText("|cffffffff>> YOU <<|r")
        self.castTargetBox:SetBackdropColor(0.62, 0.05, 0.05, 0.98)
        self.castTargetBox:SetBackdropBorderColor(1.0, 0.22, 0.18, 1.0)
        self.castTargetBox.flashMode = "URGENT"
        return
    end

    local name = UnitName("targettarget") or ""
    local hex = "ffffff"
    if UnitIsPlayer("targettarget") then
        local _, cls = UnitClass("targettarget")
        local c = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
        if c then
            hex = format("%02x%02x%02x", floor(c.r * 255), floor(c.g * 255), floor(c.b * 255))
        end
    else
        hex = "ffd27d"
    end

    self.castTargetBox.text:SetText("|cff" .. hex .. name .. "|r")
    self.castTargetBox:SetBackdropColor(0.06, 0.06, 0.09, 0.95)
    self.castTargetBox:SetBackdropBorderColor(0.65, 0.52, 0.18, 0.9)
    self.castTargetBox.flashMode = nil
    self.castTargetBox.glow:Hide()
end

-- Inspect target cast / channel state and update the top Target Cast Bar
function UI:UpdateTargetCastBar()
    if not self.castRow or ns.testMode then return end

    if ns.db.showTargetCastBar == false or not UnitExists("target") then
        self.targetCast.active = false
        self.targetCast.lastTargetGUID = nil
        self.castTargetBox.flashMode = nil
        self.castTargetBox.glow:Hide()
        self.castRow:Hide()
        self:UpdateDragBarAnchor()
        return
    end

    -- 3.3.5a UnitCastingInfo: name, rank, text, texture, startTime, endTime, isTradeSkill, castID, notInterruptible
    local name, _, text, texture, startMS, endMS, _, _, notInterruptible = UnitCastingInfo("target")
    local isChannel = false

    if not name then
        -- 3.3.5a UnitChannelInfo: name, rank, text, texture, startTime, endTime, isTradeSkill, notInterruptible
        name, _, text, texture, startMS, endMS, _, notInterruptible = UnitChannelInfo("target")
        isChannel = (name ~= nil)
    end

    if not name or not startMS or not endMS or endMS <= startMS then
        self.targetCast.active = false
        self.targetCast.lastTargetGUID = nil
        self.castTargetBox.flashMode = nil
        self.castTargetBox.glow:Hide()
        self.castRow:Hide()
        self:UpdateDragBarAnchor()
        return
    end

    local startSec = startMS / 1000
    local endSec = endMS / 1000
    local now = GetTime()
    local rem = endSec - now
    if rem <= 0 then
        self.targetCast.active = false
        self.castRow:Hide()
        self:UpdateDragBarAnchor()
        return
    end

    self.targetCast.active = true
    self.targetCast.isChannel = isChannel
    self.targetCast.startTime = startSec
    self.targetCast.endTime = endSec
    self.targetCast.notInterruptible = notInterruptible and true or false

    self.castIcon:SetTexture(texture or "Interface\\Icons\\INV_Misc_QuestionMark")
    self.castSpellText:SetText((text and text ~= "") and text or name)
    self.castTimeText:SetText(format("%.1fs", rem))

    if notInterruptible then
        self.castBar:SetStatusBarColor(0.55, 0.55, 0.60, 1)
        self.castBarBg:SetBackdropBorderColor(0.65, 0.65, 0.72, 0.95)
    elseif isChannel then
        self.castBar:SetStatusBarColor(0.18, 0.74, 0.90, 1)
        self.castBarBg:SetBackdropBorderColor(0.35, 0.80, 0.95, 0.95)
    else
        self.castBar:SetStatusBarColor(0.95, 0.72, 0.12, 1)
        self.castBarBg:SetBackdropBorderColor(1.00, 0.82, 0.25, 0.95)
    end

    local dur = endSec - startSec
    local progress = isChannel and (rem / dur) or ((now - startSec) / dur)
    if progress < 0 then progress = 0 end
    if progress > 1 then progress = 1 end
    self.castBar:SetValue(progress)

    self.castRow:Show()
    self:UpdateTargetCastTarget(true)
    self:UpdateDragBarAnchor()
end

-- Per-frame smooth progress + Defile target-swap polling for Target Cast Bar
function UI:TickTargetCastBar(elapsed)
    if ns.testMode or not self.targetCast.active or not self.castRow then
        return
    end

    if not UnitExists("target") then
        self:UpdateTargetCastBar()
        return
    end

    local now = GetTime()
    local tc = self.targetCast
    local rem = tc.endTime - now
    if rem <= 0 then
        self:UpdateTargetCastBar()
        return
    end

    local dur = tc.endTime - tc.startTime
    if dur > 0 then
        local progress = tc.isChannel and (rem / dur) or ((now - tc.startTime) / dur)
        if progress < 0 then progress = 0 end
        if progress > 1 then progress = 1 end
        self.castBar:SetValue(progress)
    end
    self.castTimeText:SetText(format("%.1fs", rem))

    -- Lightweight GUID-cached poll catches LK Defile target snaps within 1 frame
    self:UpdateTargetCastTarget(false)
end

function UI:UpdateVisibility()
    if not self.frame then return end
    if ns.testMode or not ns.db.locked then
        self.frame:Show()
        return
    end

    local vis = ns.db.visibility or "ALWAYS"
    if vis == "ALWAYS" then
        self.frame:Show()
    elseif vis == "COMBAT" then
        if ns.inCombat then self.frame:Show() else self.frame:Hide() end
    elseif vis == "TARGET" then
        if ns.inCombat or (UnitExists("target") and UnitCanAttack("player", "target")) then
            self.frame:Show()
        else
            self.frame:Hide()
        end
    end
end

-- Public API for Rotation Engines (supports tintState: "OOR", "POOL", "LOW_ENERGY", or nil)
function UI:SetPrioritySlot(slotIdx, iconTexture, flashMode, cdStart, cdDur, subTag, tintState)
    local btn = self.priorityButtons[slotIdx]
    if not btn then return end

    if not iconTexture then
        btn.icon:SetTexture(0.08, 0.08, 0.10, 0.7)
        btn.icon:SetDesaturated(false)
        btn.icon:SetVertexColor(1, 1, 1, 1)
        btn.timerText:SetText("")
        btn.stackText:SetText("")
        btn.flashMode = nil
        btn.glow:Hide()
        CooldownFrame_SetTimer(btn.cooldown, 0, 0, 0)
        return
    end

    btn.icon:SetTexture(iconTexture)
    btn.icon:SetDesaturated(false)
    btn.icon:SetAlpha(1)
    btn.stackText:SetText(subTag or "")

    if tintState == "OOR" then
        btn.icon:SetVertexColor(0.90, 0.18, 0.18, 1)
        btn.timerText:SetText("OOR")
        btn.timerText:SetTextColor(1, 0.25, 0.25, 1)
    elseif tintState == "POOL" then
        btn.icon:SetVertexColor(0.55, 0.72, 0.95, 1)
        btn.timerText:SetText("POOL")
        btn.timerText:SetTextColor(1.0, 0.90, 0.20, 1)
    elseif tintState == "LOW_ENERGY" then
        btn.icon:SetVertexColor(0.55, 0.55, 0.65, 1)
        btn.timerText:SetText("")
    else
        btn.icon:SetVertexColor(1, 1, 1, 1)
        btn.timerText:SetText("")
    end

    btn.flashMode = flashMode
    if not flashMode then
        btn.glow:Hide()
    end

    if cdStart and cdDur and cdDur > 0 then
        CooldownFrame_SetTimer(btn.cooldown, cdStart, cdDur, 1)
    else
        CooldownFrame_SetTimer(btn.cooldown, 0, 0, 0)
    end
end

-- Public API for Tracker Engine (supports optional out-of-range red tint for Killing Spree / Tricks)
function UI:SetTrackerSlot(slotIdx, iconTexture, remaining, stacks, isActive, flashMode, cdStart, cdDur, outOfRange)
    local btn = self.trackerButtons[slotIdx]
    if not btn then return end

    if not iconTexture then
        btn.icon:SetTexture(0.08, 0.08, 0.10, 0.5)
        btn.icon:SetDesaturated(false)
        btn.icon:SetVertexColor(1, 1, 1, 1)
        btn.icon:SetAlpha(0.45)
        btn.timerText:SetText("")
        btn.stackText:SetText("")
        btn.flashMode = nil
        btn.glow:Hide()
        CooldownFrame_SetTimer(btn.cooldown, 0, 0, 0)
        return
    end

    btn.icon:SetTexture(iconTexture)
    btn.icon:SetDesaturated(not isActive)
    btn.icon:SetAlpha(isActive and 1.0 or 0.45)

    if outOfRange then
        btn.icon:SetVertexColor(0.95, 0.18, 0.18, 1)
    else
        btn.icon:SetVertexColor(1, 1, 1, 1)
    end

    local tStr = FormatTime(remaining)
    btn.timerText:SetText(tStr)
    if remaining and remaining > 0 and remaining <= 3 then
        btn.timerText:SetTextColor(1, 0.3, 0.25, 1)
    else
        btn.timerText:SetTextColor(1, 1, 1, 1)
    end

    btn.stackText:SetText((stacks and stacks > 0) and tostring(stacks) or "")
    btn.flashMode = flashMode
    if not flashMode then
        btn.glow:Hide()
    end

    if cdStart and cdDur and cdDur > 0 then
        CooldownFrame_SetTimer(btn.cooldown, cdStart, cdDur, 1)
    else
        CooldownFrame_SetTimer(btn.cooldown, 0, 0, 0)
    end
end

function UI:ClearAllSlots()
    for i = 1, 3 do
        self:SetPrioritySlot(i, nil)
    end
    for i = 1, 12 do
        self:SetTrackerSlot(i, nil)
    end
end

-- Smooth pulse driver for all flashing buttons + CP box + Execute box + Poison alert + Defile target pill
function UI:TickFlash(elapsed)
    self.flashTime = self.flashTime + elapsed

    local function updateGlow(frameObj)
        if not frameObj or not frameObj.glow then return end
        local mode = frameObj.flashMode
        if mode and FLASH_STYLES[mode] then
            local style = FLASH_STYLES[mode]
            local alpha = 0.45 + 0.55 * (0.5 + 0.5 * sin(self.flashTime * style.speed))
            frameObj.glow:SetGlowColor(style.r, style.g, style.b, alpha)
            frameObj.glow:Show()
        elseif frameObj.glow:IsShown() then
            frameObj.glow:Hide()
        end
    end

    for i = 1, 3 do
        updateGlow(self.priorityButtons[i])
    end
    for i = 1, 12 do
        updateGlow(self.trackerButtons[i])
    end
    updateGlow(self.cpBox)
    updateGlow(self.execBox)
    updateGlow(self.poisonAlert)
    updateGlow(self.castTargetBox)
end

function UI:OnSpecChanged()
    if ns.testMode then
        self:SetTestMode(true)
    else
        self:UpdateExecute()
        self:UpdatePoisonAlert()
    end
end

-- Preview Mode (/clcrog test) using real 3.3.5a Rogue spell icons + CP, Cast Bar, TTD, and Poison Alert
function UI:SetTestMode(enabled)
    if not enabled then
        self:ClearAllSlots()
        self.targetCast.active = false
        self.targetCast.lastTargetGUID = nil
        self:UpdateComboPoints()
        self:UpdateEnergy()
        self:UpdateExecute()
        self:UpdateTTD()
        self:UpdatePoisonAlert()
        self:UpdateTargetCastBar()
        self:UpdateVisibility()
        return
    end

    self.frame:Show()
    local spec = ns.spec or "COMBAT"

    -- Preview 5 Combo Points + 88/100 Energy
    self:SetComboPointsVisual(5)
    self.energyBar:SetMinMaxValues(0, 100)
    self.energyBar:SetValue(88)
    self.energyText:SetText("88 / 100")
    self.energyBar:SetStatusBarColor(1.0, 0.48, 0.08, 1)

    if spec == "COMBAT" then
        self:SetPrioritySlot(1, ns:GetSpellIcon(48668), "READY", 0, 0, "EVIS")
        self:SetPrioritySlot(2, ns:GetSpellIcon(6774), nil, 0, 0, "SND")
        self:SetPrioritySlot(3, ns:GetSpellIcon(48638), nil, 0, 0, "SS")

        self:SetTrackerSlot(1, ns:GetSpellIcon(6774), 14.2, 0, true, nil)
        self:SetTrackerSlot(2, ns:GetSpellIcon(48672), 0, 0, false, nil)
        self:SetTrackerSlot(3, ns:GetSpellIcon(8647), 21.5, 0, true, nil)
        self:SetTrackerSlot(4, ns:GetSpellIcon(2818), 9.4, 5, true, nil)
        self:SetTrackerSlot(5, ns:GetSpellIcon(57934), 0, 0, true, nil)
        self:SetTrackerSlot(6, nil)

        self:SetTrackerSlot(7, ns:GetSpellIcon(51690), 0, 0, true, "READY")
        self:SetTrackerSlot(8, ns:GetSpellIcon(13877), 11.0, 0, true, "PROC")
        self:SetTrackerSlot(9, ns:GetSpellIcon(13750), 42.0, 0, false, nil)
        self:SetTrackerSlot(10, ns:GetSpellIcon(53908), 0, 0, true, nil)
        self:SetTrackerSlot(11, ns:GetSpellIcon(54758), 8.5, 0, true, "PROC")
        self:SetTrackerSlot(12, ns:GetSpellIcon(53908), 0, 4, true, nil)

        self.execBox.text:SetText("|cffff6633EXEC 28%|r")
        self.execBox:SetBackdropColor(0.32, 0.10, 0.04, 0.95)
        self.execBox:SetBackdropBorderColor(1.0, 0.40, 0.15, 1)
        self.execBox.flashMode = "READY"

    elseif spec == "ASSASSINATION" then
        self:SetPrioritySlot(1, ns:GetSpellIcon(57993), "PROC", 0, 0, "ENV", "POOL")
        self:SetPrioritySlot(2, ns:GetSpellIcon(48666), nil, 0, 0, "MUT")
        self:SetPrioritySlot(3, ns:GetSpellIcon(51662), nil, 0, 0, "HFB")

        self:SetTrackerSlot(1, ns:GetSpellIcon(51662), 4.1, 0, true, "URGENT")
        self:SetTrackerSlot(2, ns:GetSpellIcon(6774), 16.0, 0, true, nil)
        self:SetTrackerSlot(3, ns:GetSpellIcon(57993), 3.4, 0, true, "PROC")
        self:SetTrackerSlot(4, ns:GetSpellIcon(2818), 10.2, 5, true, nil)
        self:SetTrackerSlot(5, ns:GetSpellIcon(8647), 0, 0, false, nil)
        self:SetTrackerSlot(6, ns:GetSpellIcon(57934), 14.0, 0, false, nil)

        self:SetTrackerSlot(7, ns:GetSpellIcon(14177), 0, 0, true, "READY")
        self:SetTrackerSlot(8, ns:GetSpellIcon(26889), 0, 0, true, nil)
        self:SetTrackerSlot(9, ns:GetSpellIcon(58427), 12.8, 0, true, "PROC")
        self:SetTrackerSlot(10, ns:GetSpellIcon(53908), 0, 0, true, nil)
        self:SetTrackerSlot(11, ns:GetSpellIcon(54758), 0, 0, true, nil)
        self:SetTrackerSlot(12, ns:GetSpellIcon(53908), 0, 5, true, nil)

        self.execBox.text:SetText("|cffff6633EXEC 31%|r")
        self.execBox:SetBackdropColor(0.32, 0.10, 0.04, 0.95)
        self.execBox:SetBackdropBorderColor(1.0, 0.40, 0.15, 1)
        self.execBox.flashMode = "READY"

    else -- SUBTLETY
        self:SetPrioritySlot(1, ns:GetSpellIcon(48691), "PROC", 0, 0, "AMB")
        self:SetPrioritySlot(2, ns:GetSpellIcon(48672), nil, 0, 0, "RUP")
        self:SetPrioritySlot(3, ns:GetSpellIcon(48660), nil, 0, 0, "HEM")

        self:SetTrackerSlot(1, ns:GetSpellIcon(6774), 15.6, 0, true, nil)
        self:SetTrackerSlot(2, ns:GetSpellIcon(48672), 3.2, 0, true, "URGENT")
        self:SetTrackerSlot(3, ns:GetSpellIcon(48660), 11.4, 0, true, nil)
        self:SetTrackerSlot(4, ns:GetSpellIcon(2818), 8.9, 5, true, nil)
        self:SetTrackerSlot(5, ns:GetSpellIcon(8647), 0, 0, false, nil)
        self:SetTrackerSlot(6, ns:GetSpellIcon(57934), 0, 0, true, nil)

        self:SetTrackerSlot(7, ns:GetSpellIcon(51713), 4.8, 0, true, "PROC")
        self:SetTrackerSlot(8, ns:GetSpellIcon(14185), 0, 0, true, nil)
        self:SetTrackerSlot(9, ns:GetSpellIcon(36554), 12.0, 0, false, nil)
        self:SetTrackerSlot(10, ns:GetSpellIcon(26889), 0, 0, true, nil)
        self:SetTrackerSlot(11, ns:GetSpellIcon(54758), 0, 0, true, nil)
        self:SetTrackerSlot(12, ns:GetSpellIcon(53908), 0, 3, true, nil)

        self.execBox.text:SetText("|cffccccccSUB 64%|r")
        self.execBox:SetBackdropColor(0.10, 0.09, 0.07, 0.95)
        self.execBox:SetBackdropBorderColor(0.65, 0.52, 0.18, 0.85)
        self.execBox.flashMode = nil
        self.execBox.glow:Hide()
    end

    -- Preview TTD badge
    if ns.db.showTTD ~= false then
        self.ttdBox.text:SetText("|cff66ff88TTD 2:14|r")
        self.ttdBox:SetBackdropColor(0.05, 0.14, 0.08, 0.95)
        self.ttdBox:SetBackdropBorderColor(0.30, 0.78, 0.45, 0.95)
        self.ttdBox:Show()
    else
        self.ttdBox:Hide()
    end

    -- Preview Missing Poison alert
    if ns.db.showPoisonAlert ~= false then
        self.poisonAlert.text:SetText("|cffffffffMISSING OFF-HAND POISON|r")
        self.poisonAlert:SetBackdropColor(0.38, 0.04, 0.04, 0.95)
        self.poisonAlert:SetBackdropBorderColor(1.0, 0.22, 0.18, 1.0)
        self.poisonAlert.flashMode = "URGENT"
        self.poisonAlert:Show()
    else
        self.poisonAlert.flashMode = nil
        self.poisonAlert.glow:Hide()
        self.poisonAlert:Hide()
    end

    -- Preview Top Target Cast Bar + Defile target-of-target alert
    if ns.db.showTargetCastBar ~= false then
        self.castIcon:SetTexture(ns:GetSpellIcon(72762))
        self.castSpellText:SetText("Defile")
        self.castTimeText:SetText("1.4s")
        self.castBar:SetStatusBarColor(0.55, 0.55, 0.60, 1)
        self.castBarBg:SetBackdropBorderColor(0.65, 0.65, 0.72, 0.95)
        self.castBar:SetValue(0.32)
        self.castTargetBox.text:SetText("|cffffffff>> YOU <<|r")
        self.castTargetBox:SetBackdropColor(0.62, 0.05, 0.05, 0.98)
        self.castTargetBox:SetBackdropBorderColor(1.0, 0.22, 0.18, 1.0)
        self.castTargetBox.flashMode = "URGENT"
        self.castRow:Show()
    else
        self.castTargetBox.flashMode = nil
        self.castTargetBox.glow:Hide()
        self.castRow:Hide()
    end
    self:UpdateDragBarAnchor()
end
