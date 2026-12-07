local addonName, ns = ...
CLC_ROG = ns

local _, playerClass = UnitClass("player")
ns.isRogue = (playerClass == "ROGUE")
ns.addonName = addonName
ns.longName = "CLC Rogue"
ns.version = GetAddOnMetadata(addonName, "Version") or ""
ns.spec = "COMBAT"
ns.specSource = "INIT"
ns.inCombat = false
ns.testMode = false

-- Built-in 3.3.5a Blizzard fonts
ns.FONTS = {
    { key = "FrizQuadrata", label = "Friz Quadrata", path = "Fonts\\FRIZQT__.TTF" },
    { key = "Skurri",       label = "Skurri",        path = "Fonts\\SKURRI.TTF" },
    { key = "ArialNarrow",  label = "Arial Narrow",  path = "Fonts\\ARIALN.TTF" },
    { key = "Morpheus",     label = "Morpheus",      path = "Fonts\\MORPHEUS.TTF" },
}

ns.FONT_MAP = {}
for i = 1, #ns.FONTS do
    ns.FONT_MAP[ns.FONTS[i].key] = ns.FONTS[i]
end

function ns:GetFontPath()
    local key = (ns.db and ns.db.font) or "FrizQuadrata"
    local entry = ns.FONT_MAP[key] or ns.FONTS[1]
    return entry.path
end

-- 3.3.5a safe icon helper using GetSpellInfo (avoids GetSpellTexture spellID quirks)
function ns:GetSpellIcon(spellID)
    if not spellID then
        return "Interface\\Icons\\INV_Misc_QuestionMark"
    end
    local _, _, icon = GetSpellInfo(spellID)
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- In 3.3.5a, GetSpellInfo(spellName) returns non-nil only if the spell is in the player's spellbook
local function PlayerKnowsSpell(spellID)
    local name = GetSpellInfo(spellID)
    if not name or name == "" then
        return false
    end
    return (GetSpellInfo(name) ~= nil)
end

-- Default SavedVariables schema
ns.defaults = {
    locked = false,
    scale = 1.0,
    font = "FrizQuadrata",
    visibility = "ALWAYS", -- "ALWAYS", "COMBAT", "TARGET"
    showGCD = true, -- 1.0s Global Cooldown bar along top edge
    showTargetCastBar = true, -- Auto-hiding top target cast bar + target-of-target pill
    showTTD = true, -- Docked Time-To-Die badge below Spec/Phase badge (only shown when certain)
    showPoisonAlert = true, -- Docked missing/low weapon poison alert below Energy bar
    position = {
        point = "CENTER",
        relPoint = "CENTER",
        x = 0,
        y = -165,
    },
    minimap = {
        hide = false,
        angle = 225,
    },
    -- Shared & Spec Rotation Settings
    energyPoolBuffer = 15, -- Energy remaining from cap where pooling ends / near-cap warning triggers
    sndRefresh = 2.5, -- Seconds remaining on Slice and Dice before urgent refresh
    hfbRefresh = 5.0, -- Seconds remaining on Hunger for Blood before refresh
    ruptureMinTTD = 12, -- Minimum target TTD (seconds) required to recommend Rupture
    useRuptureCombat = false, -- Include Rupture in Combat rotation (uncheck for high-ArP Eviscerate)
    exposeDuty = false, -- Maintain Expose Armor on target across specs
    subBuilder = "HEMORRHAGE", -- "HEMORRHAGE" or "BACKSTAB" for Subtlety
    suggestMajorCDs = false, -- Optional inclusion of major DPS CDs in priority queue
    potionChoice = "SPEED", -- "SPEED" or "INDESTRUCTIBLE"
    -- 12 configurable tracker slots per spec (Slots 1-6 Left / Slots 7-12 Right)
    trackers = {
        COMBAT = {
            "SLICE_AND_DICE", "RUPTURE", "EXPOSE_ARMOR", "DEADLY_POISON", "TRICKS", "NONE",
            "KILLING_SPREE", "BLADE_FLURRY", "ADRENALINE_RUSH", "TRINKET_1", "ENG_GLOVES", "POTION",
        },
        ASSASSINATION = {
            "HUNGER_FOR_BLOOD", "SLICE_AND_DICE", "ENVENOM", "DEADLY_POISON", "EXPOSE_ARMOR", "TRICKS",
            "COLD_BLOOD", "VANISH", "OVERKILL", "TRINKET_1", "ENG_GLOVES", "POTION",
        },
        SUBTLETY = {
            "SLICE_AND_DICE", "RUPTURE", "HEMORRHAGE", "DEADLY_POISON", "EXPOSE_ARMOR", "TRICKS",
            "SHADOW_DANCE", "PREPARATION", "SHADOWSTEP", "VANISH", "ENG_GLOVES", "POTION",
        },
    },
}

local function MergeDefaults(target, defaults)
    if type(target) ~= "table" then
        target = {}
    end
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            target[k] = MergeDefaults(target[k], v)
        elseif target[k] == nil then
            target[k] = v
        end
    end
    return target
end

-- Always output to General chat tab (ChatFrame1) with fallback to DEFAULT_CHAT_FRAME
function ns:Print(msg)
    local chat = ChatFrame1 or DEFAULT_CHAT_FRAME
    if chat and chat.AddMessage then
        chat:AddMessage("|cffffd100[CLC Rogue]|r " .. tostring(msg))
    end
end

function ns:AnnounceLoaded()
    local specName = ns.spec or "ROGUE"
    ns:Print("v" .. ns.version .. " loaded (Spec: |cffffffff" .. specName .. "|r).")
    ns:Print("  |cffffff00Commands (/clcrog or /clcr):|r |cfffffffftest|r (preview), |cfffffffflock|r/|cffffffffunlock|r, |cffffffffscale|r <0.5-2.0>, |cffffffffvis|r <always|combat|target>, |cffffffffspec|r, |cffffffffreset|r.")
end

function ns:InitDB()
    CLCROGDB = MergeDefaults(CLCROGDB, ns.defaults)
    ns.db = CLCROGDB
    if not ns.FONT_MAP[ns.db.font] then
        ns.db.font = "FrizQuadrata"
    end
end

-- Auto-detect active Rogue spec via active Dual Spec talent group + spellbook failsafe
function ns:DetectSpec(silent)
    local activeGroup = (GetActiveTalentGroup and GetActiveTalentGroup(false, false)) or 1
    local _, _, assaPts = GetTalentTabInfo(1, false, false, activeGroup)
    local _, _, combPts = GetTalentTabInfo(2, false, false, activeGroup)
    local _, _, subtPts = GetTalentTabInfo(3, false, false, activeGroup)

    assaPts = tonumber(assaPts) or 0
    combPts = tonumber(combPts) or 0
    subtPts = tonumber(subtPts) or 0

    local totalPts = assaPts + combPts + subtPts
    local detected = ns.spec or "COMBAT"
    local source = "TALENTS"

    if totalPts > 0 then
        if combPts >= assaPts and combPts >= subtPts then
            detected = "COMBAT"
        elseif assaPts >= combPts and assaPts >= subtPts then
            detected = "ASSASSINATION"
        else
            detected = "SUBTLETY"
        end
    else
        -- Talent cache not populated yet: fall back to mutually exclusive spec spells
        source = "SPELLBOOK"
        if PlayerKnowsSpell(13877) or PlayerKnowsSpell(51690) then
            -- Blade Flurry / Killing Spree
            detected = "COMBAT"
        elseif PlayerKnowsSpell(1329) or PlayerKnowsSpell(51662) then
            -- Mutilate / Hunger for Blood
            detected = "ASSASSINATION"
        elseif PlayerKnowsSpell(36554) or PlayerKnowsSpell(51713) then
            -- Shadowstep / Shadow Dance
            detected = "SUBTLETY"
        else
            source = "FALLBACK"
        end
    end

    local changed = (ns.spec ~= detected)
    ns.spec = detected
    ns.specSource = source
    ns.activeTalentGroup = activeGroup
    ns.talentPoints = { assaPts, combPts, subtPts }

    if changed and not silent then
        ns:Print("Active spec detected: |cffffffff" .. detected .. "|r (Group " .. activeGroup .. ": " .. assaPts .. "/" .. combPts .. "/" .. subtPts .. ")")
    end

    if ns.Rotation and ns.Rotation.CheckTalents then
        ns.Rotation:CheckTalents()
    end
    if ns.UI and ns.UI.OnSpecChanged then
        ns.UI:OnSpecChanged(detected)
    end
    if not ns.testMode then
        if ns.Trackers and ns.Trackers.Update then
            ns.Trackers:Update()
        end
        if ns.Rotation and ns.Rotation.Update then
            ns.Rotation:Update()
        end
        if ns.UI then
            ns.UI:UpdatePoisonAlert()
            ns.UI:UpdateTTD()
        end
    end

    return detected
end

-- Slash Commands
SLASH_CLCROG1 = "/clcrog"
SLASH_CLCROG2 = "/clcr"
SlashCmdList["CLCROG"] = function(input)
    if not ns.isRogue then
        ns:Print("This addon only activates on Rogue characters.")
        return
    end

    local cmd, arg = strsplit(" ", strtrim(input or ""), 2)
    cmd = strlower(cmd or "")
    arg = arg and strtrim(arg) or nil

    if cmd == "config" or cmd == "options" or cmd == "opt" or cmd == "gui" or cmd == "menu" then
        if ns.Options and ns.Options.Show then
            local tabMap = {
                general = "GENERAL",
                combat = "COMBAT",
                comb = "COMBAT",
                assassination = "ASSASSINATION",
                assa = "ASSASSINATION",
                muti = "ASSASSINATION",
                subtlety = "SUBTLETY",
                sub = "SUBTLETY",
            }
            local targetTab = arg and tabMap[strlower(arg)] or nil
            ns.Options:Show(targetTab)
        else
            ns:Print("Configuration GUI will be enabled in Phase 4. Available now: /clcrog test, lock, unlock, scale, vis, reset.")
        end
    elseif cmd == "minimap" or cmd == "mm" then
        ns.db.minimap.hide = not ns.db.minimap.hide
        if ns.Options and ns.Options.UpdateMinimapVisibility then
            ns.Options:UpdateMinimapVisibility()
        end
        if ns.Options and ns.Options.RefreshActiveTab then
            ns.Options:RefreshActiveTab()
        end
        ns:Print("Minimap button " .. (ns.db.minimap.hide and "|cffff5555HIDDEN|r" or "|cff00ff00SHOWN|r") .. ".")
    elseif cmd == "lock" then
        ns.db.locked = true
        ns.UI:SetLocked(true)
        if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
        ns:Print("Frame locked (click-through enabled).")
    elseif cmd == "unlock" then
        ns.db.locked = false
        ns.UI:SetLocked(false)
        if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
        ns:Print("Frame unlocked. Drag anywhere on the bar to move it.")
    elseif cmd == "test" then
        ns.testMode = not ns.testMode
        ns.UI:SetTestMode(ns.testMode)
        if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
        ns:Print("Test mode " .. (ns.testMode and "|cff00ff00ENABLED|r" or "|cffff5555DISABLED|r") .. ".")
    elseif cmd == "scale" then
        local num = tonumber(arg)
        if num and num >= 0.5 and num <= 2.0 then
            ns.db.scale = num
            ns.UI:ApplyScale()
            if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
            ns:Print("Scale set to " .. num .. ".")
        else
            ns:Print("Usage: /clcrog scale <0.5 - 2.0> (current: " .. ns.db.scale .. ")")
        end
    elseif cmd == "vis" or cmd == "visibility" then
        local mode = arg and strupper(arg) or ""
        if mode == "ALWAYS" or mode == "COMBAT" or mode == "TARGET" then
            ns.db.visibility = mode
            ns.UI:UpdateVisibility()
            if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
            ns:Print("Visibility set to: " .. mode)
        else
            ns:Print("Usage: /clcrog vis <always|combat|target> (current: " .. ns.db.visibility .. ")")
        end
    elseif cmd == "reset" then
        ns.db.scale = 1.0
        ns.db.position = { point = "CENTER", relPoint = "CENTER", x = 0, y = -165 }
        ns.UI:ApplyScale()
        ns.UI:ResetPosition()
        if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
        ns:Print("Position and scale reset to default.")
    elseif cmd == "spec" then
        local s = ns:DetectSpec(true)
        local pts = ns.talentPoints or { 0, 0, 0 }
        local grp = ns.activeTalentGroup or 1
        ns:Print("Detected spec: |cffffffff" .. s .. "|r (Group " .. grp .. ": " .. pts[1] .. "/" .. pts[2] .. "/" .. pts[3] .. ", via " .. (ns.specSource or "?") .. ")")
    elseif cmd == "debug" then
        if ns.Trackers and ns.Trackers.RefreshState then ns.Trackers:RefreshState() end
        local st = ns.state or {}
        local ttdStr = st.targetTTD and string.format("%.1fs", st.targetTTD) or "uncertain"
        local cp = GetComboPoints("player", "target") or 0
        local energy = UnitPower("player", 3) or 0
        local maxEnergy = UnitPowerMax("player", 3) or 100
        ns:Print("--- Debug Snapshot ---")
        ns:Print(string.format("Spec: %s | Combat: %s | Energy: %d/%d | CP: %d | AoE: %s",
            tostring(ns.spec), tostring(st.inCombat), energy, maxEnergy, cp, tostring(st.aoeMode)))
        ns:Print(string.format("Target: HP=%.1f%% | Boss=%s | TTD=%s | Lust=%.1fs",
            st.targetHP or 0, tostring(st.isBoss), ttdStr, st.lustRemaining or 0))
        if ns.Rotation and ns.Rotation.lastQueue then
            for i = 1, 3 do
                local q = ns.Rotation.lastQueue[i]
                if q then
                    ns:Print(string.format("Queue[%d]: %s (%s) -> reason: %s", i, q.name, q.tag, q.reason))
                end
            end
        end
    else
        ns:Print("Commands (v" .. ns.version .. "):")
        ns:Print("  |cffffff00/clcrog config|r - Open configuration window (Phase 4)")
        ns:Print("  |cffffff00/clcrog test|r - Toggle test preview (icons, CP, timers, cast bar, flashing)")
        ns:Print("  |cffffff00/clcrog lock|r / |cffffff00unlock|r - Lock or unlock HUD dragging")
        ns:Print("  |cffffff00/clcrog scale <0.5-2.0>|r - Resize the HUD frame")
        ns:Print("  |cffffff00/clcrog vis <always|combat|target>|r - Set visibility rule")
        ns:Print("  |cffffff00/clcrog spec|r / |cffffff00debug|r / |cffffff00reset|r - Diagnostics & reset")
    end
end

-- Event & Update Driver
local driver = CreateFrame("Frame", "CLC_ROG_Driver")
driver:RegisterEvent("ADDON_LOADED")

local logicElapsed = 0
local LOGIC_INTERVAL = 0.06 -- ~16.6 Hz updates for crisp Energy/CP/tracker responsiveness
local pendingSpecCheck = nil
local pendingAnnounce = nil
local hasAnnounced = false

driver:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= addonName then return end
        self:UnregisterEvent("ADDON_LOADED")

        -- Hard Rogue-only guard: stay completely dormant on all other classes
        if not ns.isRogue then
            return
        end

        ns:InitDB()
        ns.UI:Initialize()

        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("PLAYER_TALENT_UPDATE")
        self:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
        self:RegisterEvent("CHARACTER_POINTS_CHANGED")
        self:RegisterEvent("SPELLS_CHANGED")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:RegisterEvent("PLAYER_TARGET_CHANGED")
        self:RegisterEvent("UNIT_COMBO_POINTS")
        self:RegisterEvent("UNIT_ENERGY")
        self:RegisterEvent("UNIT_MAXENERGY")
        self:RegisterEvent("UNIT_DISPLAYPOWER")
        self:RegisterEvent("UNIT_HEALTH")
        self:RegisterEvent("UNIT_MAXHEALTH")
        self:RegisterEvent("UNIT_INVENTORY_CHANGED")
        self:RegisterEvent("UNIT_TARGET")
        self:RegisterEvent("UNIT_SPELLCAST_START")
        self:RegisterEvent("UNIT_SPELLCAST_STOP")
        self:RegisterEvent("UNIT_SPELLCAST_FAILED")
        self:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
        self:RegisterEvent("UNIT_SPELLCAST_DELAYED")
        self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
        self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
        self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_UPDATE")
        self:RegisterEvent("UNIT_SPELLCAST_INTERRUPTIBLE")
        self:RegisterEvent("UNIT_SPELLCAST_NOT_INTERRUPTIBLE")

        self:SetScript("OnUpdate", function(_, elapsed)
            -- Delayed post-login spec sync once server finishes sending talent data
            if pendingSpecCheck then
                pendingSpecCheck = pendingSpecCheck - elapsed
                if pendingSpecCheck <= 0 then
                    pendingSpecCheck = nil
                    ns:DetectSpec(true)
                end
            end

            -- Delayed General-tab load announcement (fires once after entering world & other addons settle)
            if pendingAnnounce then
                pendingAnnounce = pendingAnnounce - elapsed
                if pendingAnnounce <= 0 then
                    pendingAnnounce = nil
                    hasAnnounced = true
                    ns:DetectSpec(true)
                    ns:AnnounceLoaded()
                end
            end

            -- Smooth flash animations + Target Cast Bar + 1.0s GCD bar every frame
            if ns.UI and ns.UI.frame and ns.UI.frame:IsShown() then
                ns.UI:TickFlash(elapsed)
                ns.UI:TickTargetCastBar(elapsed)
                ns.UI:UpdateGCD()
            end

            logicElapsed = logicElapsed + elapsed
            if logicElapsed < LOGIC_INTERVAL then return end
            logicElapsed = 0

            if ns.testMode then return end

            -- Hooks for Trackers, Rotation, and HUD state widgets
            if ns.Trackers and ns.Trackers.Update then
                ns.Trackers:Update()
            end
            if ns.Rotation and ns.Rotation.Update then
                ns.Rotation:Update()
            end
            if ns.UI then
                ns.UI:UpdateComboPoints()
                ns.UI:UpdateEnergy()
                ns.UI:UpdateExecute()
                ns.UI:UpdateTTD()
                ns.UI:UpdatePoisonAlert()
            end
        end)

    elseif event == "PLAYER_ENTERING_WORLD" then
        ns.inCombat = InCombatLockdown() and true or false
        ns:DetectSpec(true)
        pendingSpecCheck = 1.5
        if not hasAnnounced then
            pendingAnnounce = 3.0
        end
        ns.UI:UpdateComboPoints()
        ns.UI:UpdateEnergy()
        ns.UI:UpdateExecute()
        ns.UI:UpdateTTD()
        ns.UI:UpdatePoisonAlert()
        ns.UI:UpdateTargetCastBar()
        ns.UI:UpdateVisibility()

    elseif event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "CHARACTER_POINTS_CHANGED" or event == "SPELLS_CHANGED" then
        ns:DetectSpec(event == "SPELLS_CHANGED")
        ns.UI:UpdateExecute()
        ns.UI:UpdatePoisonAlert()

    elseif event == "PLAYER_REGEN_DISABLED" then
        ns.inCombat = true
        ns.UI:UpdateVisibility()
        ns.UI:UpdatePoisonAlert()

    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.inCombat = false
        ns.UI:UpdateExecute()
        ns.UI:UpdateTTD()
        ns.UI:UpdatePoisonAlert()
        ns.UI:UpdateVisibility()

    elseif event == "PLAYER_TARGET_CHANGED" then
        ns.UI:UpdateComboPoints()
        ns.UI:UpdateExecute()
        ns.UI:UpdateTTD()
        ns.UI:UpdateTargetCastBar()
        ns.UI:UpdateVisibility()

    elseif event == "UNIT_COMBO_POINTS" then
        if arg1 == "player" or arg1 == "vehicle" then
            ns.UI:UpdateComboPoints()
        end

    elseif event == "UNIT_ENERGY" or event == "UNIT_MAXENERGY" or event == "UNIT_DISPLAYPOWER" then
        if arg1 == "player" then
            ns.UI:UpdateEnergy()
        end

    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        if arg1 == "target" then
            ns.UI:UpdateExecute()
        end

    elseif event == "UNIT_INVENTORY_CHANGED" then
        if arg1 == "player" then
            ns.UI:UpdatePoisonAlert()
        end

    elseif event == "UNIT_TARGET" then
        if arg1 == "target" then
            ns.UI:UpdateTargetCastTarget()
        end

    elseif event == "UNIT_SPELLCAST_START"
        or event == "UNIT_SPELLCAST_STOP"
        or event == "UNIT_SPELLCAST_FAILED"
        or event == "UNIT_SPELLCAST_INTERRUPTED"
        or event == "UNIT_SPELLCAST_DELAYED"
        or event == "UNIT_SPELLCAST_CHANNEL_START"
        or event == "UNIT_SPELLCAST_CHANNEL_STOP"
        or event == "UNIT_SPELLCAST_CHANNEL_UPDATE"
        or event == "UNIT_SPELLCAST_INTERRUPTIBLE"
        or event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" then
        if arg1 == "target" then
            ns.UI:UpdateTargetCastBar()
        end
    end
end)
