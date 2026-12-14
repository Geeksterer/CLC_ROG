local addonName, ns = ...
if not ns.isRogue then return end

local Trackers = {}
ns.Trackers = Trackers

local GetTime = GetTime
local GetSpellInfo = GetSpellInfo
local GetSpellCooldown = GetSpellCooldown
local IsSpellInRange = IsSpellInRange
local IsStealthed = IsStealthed
local GetComboPoints = GetComboPoints
local GetWeaponEnchantInfo = GetWeaponEnchantInfo
local UnitBuff = UnitBuff
local UnitDebuff = UnitDebuff
local UnitExists = UnitExists
local UnitIsDead = UnitIsDead
local UnitIsDeadOrGhost = UnitIsDeadOrGhost
local UnitIsFriend = UnitIsFriend
local UnitIsUnit = UnitIsUnit
local UnitCanAttack = UnitCanAttack
local UnitGUID = UnitGUID
local UnitHealth = UnitHealth
local UnitHealthMax = UnitHealthMax
local UnitPower = UnitPower
local UnitPowerMax = UnitPowerMax
local UnitCastingInfo = UnitCastingInfo
local UnitChannelInfo = UnitChannelInfo
local GetInventoryItemID = GetInventoryItemID
local GetInventoryItemCooldown = GetInventoryItemCooldown
local GetInventoryItemTexture = GetInventoryItemTexture
local GetInventoryItemLink = GetInventoryItemLink
local GetItemCount = GetItemCount
local GetItemCooldown = GetItemCooldown
local GetNumSkillLines = GetNumSkillLines
local GetSkillLineInfo = GetSkillLineInfo
local InCombatLockdown = InCombatLockdown
local tonumber = tonumber
local strlower = string.lower
local strfind = string.find
local strsub = string.sub
local wipe = wipe

local function WipeTable(t)
    if wipe then
        wipe(t)
        return
    end
    for k in pairs(t) do
        t[k] = nil
    end
end

-- Localized 3.3.5a spell names & icons cached once via GetSpellInfo
local function SpellMeta(spellID, fallbackName)
    local name, _, icon = GetSpellInfo(spellID)
    return {
        id = spellID,
        name = (name and name ~= "") and name or (fallbackName or ""),
        icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
    }
end

local S = {
    -- Core Builders & Finishers
    SINISTER_STRIKE     = SpellMeta(48638, "Sinister Strike"),
    EVISCERATE          = SpellMeta(48668, "Eviscerate"),
    SLICE_AND_DICE      = SpellMeta(6774,  "Slice and Dice"),
    RUPTURE             = SpellMeta(48672, "Rupture"),
    EXPOSE_ARMOR        = SpellMeta(8647,  "Expose Armor"),
    SUNDER_ARMOR        = SpellMeta(7386,  "Sunder Armor"),
    MUTILATE            = SpellMeta(48666, "Mutilate"),
    ENVENOM             = SpellMeta(57993, "Envenom"),
    HUNGER_FOR_BLOOD    = SpellMeta(51662, "Hunger for Blood"),
    HEMORRHAGE          = SpellMeta(48660, "Hemorrhage"),
    BACKSTAB            = SpellMeta(48657, "Backstab"),
    AMBUSH              = SpellMeta(48691, "Ambush"),
    GARROTE             = SpellMeta(48676, "Garrote"),
    GOUGE               = SpellMeta(1776,  "Gouge"),
    CHEAP_SHOT          = SpellMeta(1833,  "Cheap Shot"),
    KIDNEY_SHOT         = SpellMeta(8643,  "Kidney Shot"),
    -- Rank 1 IDs provide clean rank-free localized base names across all 3.3.5a locales
    DEADLY_POISON       = SpellMeta(2818,  "Deadly Poison"),
    WOUND_POISON        = SpellMeta(13218, "Wound Poison"),
    FAN_OF_KNIVES       = SpellMeta(51723, "Fan of Knives"),

    -- Combat Cooldowns
    KILLING_SPREE       = SpellMeta(51690, "Killing Spree"),
    BLADE_FLURRY        = SpellMeta(13877, "Blade Flurry"),
    ADRENALINE_RUSH     = SpellMeta(13750, "Adrenaline Rush"),

    -- Assassination Cooldowns & Buffs
    COLD_BLOOD          = SpellMeta(14177, "Cold Blood"),
    OVERKILL            = SpellMeta(58427, "Overkill"),
    MASTER_POISONER     = SpellMeta(58410, "Master Poisoner"),

    -- Subtlety Cooldowns & Buffs
    SHADOW_DANCE        = SpellMeta(51713, "Shadow Dance"),
    PREPARATION         = SpellMeta(14185, "Preparation"),
    SHADOWSTEP          = SpellMeta(36554, "Shadowstep"),
    PREMEDITATION       = SpellMeta(14183, "Premeditation"),
    GHOSTLY_STRIKE      = SpellMeta(14278, "Ghostly Strike"),

    -- Shared Rogue Utility & Defensives
    TRICKS              = SpellMeta(57934, "Tricks of the Trade"),
    VANISH              = SpellMeta(26889, "Vanish"),
    FEINT               = SpellMeta(48659, "Feint"),
    CLOAK_OF_SHADOWS    = SpellMeta(31224, "Cloak of Shadows"),
    EVASION             = SpellMeta(26669, "Evasion"),
    SPRINT              = SpellMeta(11305, "Sprint"),
    KICK                = SpellMeta(1766,  "Kick"),
    DISMANTLE           = SpellMeta(51722, "Dismantle"),
    BLIND               = SpellMeta(2094,  "Blind"),
    STEALTH             = SpellMeta(1784,  "Stealth"),

    -- Raid Haste Buffs (for TTD Heroism/Bloodlust normalization)
    HEROISM             = SpellMeta(32182, "Heroism"),
    BLOODLUST           = SpellMeta(2825,  "Bloodlust"),

    -- Engineering Gloves & Potions
    HYPERSPEED          = SpellMeta(54758, "Hyperspeed Acceleration"),
    PYRO_ROCKET         = SpellMeta(54757, "Pyro Rocket"),
    SPEED_BUFF          = SpellMeta(53908, "Speed"),
    INDESTRUCTIBLE_BUFF = SpellMeta(53762, "Indestructible"),

    -- Racials (3.3.5a Rogue-specific IDs)
    BLOOD_FURY          = SpellMeta(20572, "Blood Fury"),
    BERSERKING          = SpellMeta(26297, "Berserking"),
    ARCANE_TORRENT      = SpellMeta(25046, "Arcane Torrent"),
    SHADOWMELD          = SpellMeta(58984, "Shadowmeld"),
    EVERY_MAN           = SpellMeta(59752, "Every Man for Himself"),
    ESCAPE_ARTIST       = SpellMeta(20589, "Escape Artist"),
    WILL_FORSAKEN       = SpellMeta(7744,  "Will of the Forsaken"),
    STONEFORM           = SpellMeta(20594, "Stoneform"),
}
ns.Spells = S

-- Explicit 3.3.5a debuff spell-ID tables for all ranks & all client locales
local DEADLY_POISON_IDS = {
    [2818]  = true, -- Rank 1
    [2819]  = true, -- Rank 2
    [11353] = true, -- Rank 3
    [11354] = true, -- Rank 4
    [25349] = true, -- Rank 5
    [26968] = true, -- Rank 6
    [27187] = true, -- Rank 7
    [57969] = true, -- Rank 8
    [57970] = true, -- Rank 9
}

local WOUND_POISON_IDS = {
    [13218] = true, -- Rank 1
    [13222] = true, -- Rank 2
    [13223] = true, -- Rank 3
    [13224] = true, -- Rank 4
    [27189] = true, -- Rank 5
    [57974] = true, -- Rank 6
    [57975] = true, -- Rank 7
}

-- Reusable unit list for Tricks of the Trade range checks (avoids per-tick allocation)
local TRICKS_UNITS = { "target", "focus", "targettarget" }

-- Reusable aura entry pools (zero table allocations during RefreshState scans)
local buffPool = {}
local debuffPool = {}

-- Localized Engineering profession name (4036 = Apprentice Engineering)
local ENG_SKILL_NAME = GetSpellInfo(4036) or "Engineering"
local ENG_GRAND_MASTER_NAME = GetSpellInfo(51306) or ""

-- WotLK 3.3.5a Engineering Glove Tinker Enchant IDs
local ENGI_GLOVE_ENCHANTS = {
    [3604] = S.HYPERSPEED,  -- Hyperspeed Accelerators (340 haste for 12s, 60s CD)
    [3603] = S.PYRO_ROCKET, -- Hand-Mounted Pyro Rocket (45s CD, instant damage, no player buff)
}

-- Hidden tooltip used to verify Engineering tinkers on equipped gloves (slot 10)
local scanTooltip = CreateFrame("GameTooltip", "CLC_ROG_ScanTooltip", nil, "GameTooltipTemplate")
scanTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")

Trackers.hasEngGloves = false
Trackers.engGloveSpell = S.HYPERSPEED
Trackers.engGloveHasBuff = true

-- Raid-wide bleed effects that satisfy Hunger for Blood in 3.3.5a
local BLEED_NAMES = {}
do
    local bleedIDs = {
        48672, -- Rupture
        48676, -- Garrote
        47465, -- Rend
        12721, -- Deep Wounds
        49800, -- Rip
        48574, -- Rake
        48568, -- Lacerate
        49804, -- Pounce Bleed
        63468, -- Piercing Shots
        53582, -- Savage Rend (Hunter pet)
    }
    for i = 1, #bleedIDs do
        local name = GetSpellInfo(bleedIDs[i])
        if name and name ~= "" then
            BLEED_NAMES[name] = true
        end
    end
end

local POTION_ITEMS = {
    SPEED          = { itemID = 40211, buff = S.SPEED_BUFF },
    INDESTRUCTIBLE = { itemID = 40093, buff = S.INDESTRUCTIBLE_BUFF },
}

-- Detect player's usable Rogue racial once
local _, playerRace = UnitRace("player")
local PLAYER_RACIAL = nil
if playerRace == "Orc" then
    PLAYER_RACIAL = S.BLOOD_FURY
elseif playerRace == "Troll" then
    PLAYER_RACIAL = S.BERSERKING
elseif playerRace == "BloodElf" then
    PLAYER_RACIAL = S.ARCANE_TORRENT
elseif playerRace == "NightElf" then
    PLAYER_RACIAL = S.SHADOWMELD
elseif playerRace == "Human" then
    PLAYER_RACIAL = S.EVERY_MAN
elseif playerRace == "Gnome" then
    PLAYER_RACIAL = S.ESCAPE_ARTIST
elseif playerRace == "Scourge" then
    PLAYER_RACIAL = S.WILL_FORSAKEN
elseif playerRace == "Dwarf" then
    PLAYER_RACIAL = S.STONEFORM
end

-- Shared combat state snapshot (read by both Trackers UI and Rotation Engines)
ns.state = {
    now = 0,
    inCombat = false,
    hasHostileTarget = false,
    targetGUID = nil,
    targetHP = 100,
    targetTTD = nil,
    lustRemaining = 0,
    aoeMode = false,
    aoeSpell = nil,
    isBoss = false,
    isEncounterAdd = false,
    cp = 0,
    energy = 0,
    energyMax = 100,
    energyPct = 100,
    isStealthed = false,
    hasMHPoison = false,
    hasOHPoison = false,
    mhPoisonRem = 0,
    ohPoisonRem = 0,
    targetHasBleed = false,
    deadlyPoisonStacks = 0,
    deadlyPoisonRem = 0,
    castingSpell = nil,
    castEnd = 0,
    castRemaining = 0,
    isChanneling = false,
    gcdRemaining = 0,
    potionLockedInCombat = false,
    playerBuffs = {},
    myDebuffs = {},
    anyDebuffs = {},
}

-- Plain prefix helper (safe for any locale/punctuation without Lua regex patterns)
local function StartsWith(str, prefix)
    if not str or not prefix or prefix == "" then
        return false
    end
    local len = #prefix
    return #str >= len and strsub(str, 1, len) == prefix
end

-- In 3.3.5a, GetSpellInfo(spellName) returns non-nil only if the spell is learned in the active spellbook
function Trackers:PlayerKnowsSpell(spellID)
    local name = GetSpellInfo(spellID)
    if not name or name == "" then
        return false
    end
    return (GetSpellInfo(name) ~= nil)
end

-- Verify player has Engineering (>=400) AND equipped gloves (slot 10) have Hyperspeed Accelerators or Pyro Rocket
function Trackers:CheckEngineeringGloves()
    local hasEngineering = false
    local numSkills = (GetNumSkillLines and GetNumSkillLines()) or 0

    if numSkills > 0 then
        for i = 1, numSkills do
            local skillName, isHeader, _, skillRank = GetSkillLineInfo(i)
            if not isHeader and skillName == ENG_SKILL_NAME then
                if (skillRank or 0) >= 400 then
                    hasEngineering = true
                end
                break
            end
        end
    else
        if ENG_GRAND_MASTER_NAME ~= "" and GetSpellInfo(ENG_GRAND_MASTER_NAME) ~= nil then
            hasEngineering = true
        end
    end

    if not hasEngineering then
        self.hasEngGloves = false
        return false
    end

    local link = GetInventoryItemLink("player", 10)
    if not link then
        self.hasEngGloves = false
        return false
    end

    local enchantID = tonumber(link:match("item:%d+:(%d+)"))
    if enchantID and ENGI_GLOVE_ENCHANTS[enchantID] then
        self.hasEngGloves = true
        self.engGloveSpell = ENGI_GLOVE_ENCHANTS[enchantID]
        self.engGloveHasBuff = (enchantID == 3604)
        return true
    end

    -- Tooltip fallback in case of custom/non-standard enchant ID representation
    scanTooltip:ClearLines()
    scanTooltip:SetInventoryItem("player", 10)
    local hyperLower = strlower(S.HYPERSPEED.name or "hyperspeed")
    local rocketLower = strlower(S.PYRO_ROCKET.name or "pyro rocket")
    local numLines = scanTooltip:NumLines() or 0
    for i = 1, numLines do
        local left = _G["CLC_ROG_ScanTooltipTextLeft" .. i]
        local text = left and left:GetText()
        if text and text ~= "" then
            local low = strlower(text)
            if strfind(low, "hyperspeed", 1, true)
                or (hyperLower ~= "" and strfind(low, hyperLower, 1, true))
                or (strfind(low, "haste rating by 340", 1, true) and strfind(low, "use:", 1, true)) then
                self.hasEngGloves = true
                self.engGloveSpell = S.HYPERSPEED
                self.engGloveHasBuff = true
                return true
            elseif strfind(low, "pyro rocket", 1, true)
                or (rocketLower ~= "" and strfind(low, rocketLower, 1, true)) then
                self.hasEngGloves = true
                self.engGloveSpell = S.PYRO_ROCKET
                self.engGloveHasBuff = false
                return true
            end
        end
    end

    self.hasEngGloves = false
    return false
end

-- Helper: pick the better of two aura entries (prefers timed entries with longer remaining time)
local function IsBetterAura(existing, candidate)
    if not existing then return true end
    if candidate.hasTimer and not existing.hasTimer then return true end
    if existing.hasTimer and not candidate.hasTimer then return false end
    return (candidate.remaining or 0) > (existing.remaining or 0)
end

-- Query spell cooldown safely in 3.3.5a using localized spell name
function Trackers:GetSpellCD(spellName)
    if not spellName or spellName == "" then
        return 0, 0, 0
    end
    local start, duration, enabled = GetSpellCooldown(spellName)
    if not start or start == 0 or not duration or duration <= 0 or enabled == 0 then
        return 0, 0, 0
    end
    local rem = (start + duration) - GetTime()
    if rem < 0 then rem = 0 end
    return rem, start, duration
end

-- Active Heroism (32182) / Bloodlust (2825) remaining duration on player
function Trackers:GetLustRemaining()
    local buffs = ns.state.playerBuffs
    local b = buffs[32182] or buffs[2825] or buffs[S.HEROISM.name] or buffs[S.BLOODLUST.name]
    if b and b.hasTimer and b.remaining > 0 then
        return b.remaining
    end
    return 0
end

-- Check out-of-range state for Killing Spree (10yd enemy), Tricks (20yd friendly), Kick/Dismantle/Shadowstep
function Trackers:IsOutOfRange(spellName)
    if not spellName or spellName == "" then return false end

    if spellName == S.KILLING_SPREE.name then
        if ns.state.hasHostileTarget then
            return IsSpellInRange(S.KILLING_SPREE.name, "target") == 0
        end
        return false
    elseif spellName == S.TRICKS.name then
        for i = 1, 3 do
            local u = TRICKS_UNITS[i]
            if UnitExists(u) and UnitIsFriend("player", u) and (not UnitIsUnit("player", u)) and (not UnitIsDeadOrGhost(u)) then
                return IsSpellInRange(S.TRICKS.name, u) == 0
            end
        end
        return false
    elseif spellName == S.SHADOWSTEP.name or spellName == S.KICK.name or spellName == S.DISMANTLE.name then
        if ns.state.hasHostileTarget then
            return IsSpellInRange(spellName, "target") == 0
        end
        return false
    end

    return false
end

-- Single-pass aura & unit state capture (uses pooled entry tables for zero per-tick GC churn)
function Trackers:RefreshState()
    local st = ns.state
    local now = GetTime()
    st.now = now
    st.inCombat = InCombatLockdown() and true or false

    -- Player Energy & Combo Points
    local energy = UnitPower("player", 3) or 0
    local energyMax = UnitPowerMax("player", 3) or 100
    if energyMax <= 0 then energyMax = 100 end
    st.energy = energy
    st.energyMax = energyMax
    st.energyPct = (energy / energyMax) * 100
    st.cp = GetComboPoints("player", "target") or 0

    -- Weapon poisons (Main-Hand slot 16, Off-Hand slot 17)
    local hasMH, mhExp, _, hasOH, ohExp = GetWeaponEnchantInfo()
    st.hasMHPoison = (GetInventoryItemID("player", 16) ~= nil) and (hasMH and true or false)
    st.hasOHPoison = (GetInventoryItemID("player", 17) ~= nil) and (hasOH and true or false)
    st.mhPoisonRem = (hasMH and mhExp and mhExp > 0) and (mhExp / 1000) or 0
    st.ohPoisonRem = (hasOH and ohExp and ohExp > 0) and (ohExp / 1000) or 0

    -- Active cast / channel projection
    local cName, _, _, _, _, cEnd = UnitCastingInfo("player")
    if cName and cEnd then
        st.castingSpell = cName
        st.castEnd = cEnd / 1000
        st.castRemaining = st.castEnd - now
        if st.castRemaining < 0 then st.castRemaining = 0 end
        st.isChanneling = false
    else
        local chName, _, _, _, _, chEnd = UnitChannelInfo("player")
        if chName and chEnd then
            st.castingSpell = chName
            st.castEnd = chEnd / 1000
            st.castRemaining = st.castEnd - now
            if st.castRemaining < 0 then st.castRemaining = 0 end
            st.isChanneling = true
        else
            st.castingSpell = nil
            st.castEnd = 0
            st.castRemaining = 0
            st.isChanneling = false
        end
    end

    -- 1.0s Rogue GCD check via Sinister Strike
    local gcdRem = self:GetSpellCD(S.SINISTER_STRIKE.name)
    st.gcdRemaining = (gcdRem <= 1.5) and gcdRem or 0

    -- Scan player buffs (unbounded up to 100 to avoid missing buffs in full 25-man raids)
    WipeTable(st.playerBuffs)
    for i = 1, 100 do
        local name, _, icon, count, _, duration, expTime, _, _, _, spellId = UnitBuff("player", i)
        if not name then break end
        local hasTimer = (expTime ~= nil and expTime > 0)
        local rem = hasTimer and (expTime - now) or 0
        if rem < 0 then rem = 0 end

        local entry = buffPool[i]
        if not entry then
            entry = {}
            buffPool[i] = entry
        end
        entry.name = name
        entry.icon = icon
        entry.count = count or 0
        entry.duration = duration or 0
        entry.expirationTime = expTime or 0
        entry.remaining = rem
        entry.hasTimer = hasTimer
        entry.spellId = spellId

        st.playerBuffs[name] = entry
        if spellId then
            st.playerBuffs[spellId] = entry
        end
    end

    -- Keep true Stealth/Vanish separate from Shadow Dance so Dance expires cleanly in lookahead
    local hasDance = (st.playerBuffs[S.SHADOW_DANCE.name] ~= nil)
    local hasTrueStealth = (st.playerBuffs[S.STEALTH.name] ~= nil)
        or (st.playerBuffs[S.VANISH.name] ~= nil)
    st.isStealthed = hasTrueStealth or ((IsStealthed and IsStealthed() and not hasDance) and true or false)
    st.lustRemaining = self:GetLustRemaining()

    -- Sample boss1..boss4 health for TTD even while swapped onto encounter adds
    if st.inCombat and ns.BossDetect and ns.BossDetect.RecordUnitHealth then
        for i = 1, 4 do
            ns.BossDetect:RecordUnitHealth("boss" .. i, now, st.lustRemaining)
        end
    end

    -- Scan target state & debuffs (unbounded up to 100 so 25-man raid bosses never clip at 40)
    WipeTable(st.myDebuffs)
    WipeTable(st.anyDebuffs)
    st.targetHasBleed = false
    st.deadlyPoisonStacks = 0
    st.deadlyPoisonRem = 0

    local hostile = UnitExists("target") and not UnitIsDead("target") and UnitCanAttack("player", "target")
    st.hasHostileTarget = hostile and true or false

    if hostile then
        st.targetGUID = UnitGUID("target")
        local hp = UnitHealth("target") or 0
        local hpMax = UnitHealthMax("target") or 1
        if hpMax <= 0 then hpMax = 1 end
        st.targetHP = (hp / hpMax) * 100

        st.isBoss = ns.BossDetect and ns.BossDetect:IsBossUnit("target") or false
        st.isEncounterAdd = ns.BossDetect and ns.BossDetect:IsEncounterAddUnit("target") or false

        -- Record target health & compute TTD (for any hostile target during combat)
        if st.inCombat and ns.BossDetect and ns.BossDetect.RecordUnitHealth then
            ns.BossDetect:RecordUnitHealth("target", now, st.lustRemaining)
            st.targetTTD = ns.BossDetect:GetUnitTTD("target", now, st.lustRemaining)
        else
            st.targetTTD = nil
        end

        local dpBase = S.DEADLY_POISON.name
        local wpBase = S.WOUND_POISON.name
        for i = 1, 100 do
            local name, _, icon, count, _, duration, expTime, caster, _, _, spellId = UnitDebuff("target", i)
            if not name then break end
            local hasTimer = (expTime ~= nil and expTime > 0)
            local rem = hasTimer and (expTime - now) or 0
            if rem < 0 then rem = 0 end

            local entry = debuffPool[i]
            if not entry then
                entry = {}
                debuffPool[i] = entry
            end
            entry.name = name
            entry.icon = icon
            entry.count = count or 0
            entry.duration = duration or 0
            entry.expirationTime = expTime or 0
            entry.remaining = rem
            entry.hasTimer = hasTimer
            entry.caster = caster
            entry.spellId = spellId

            if BLEED_NAMES[name] then
                st.targetHasBleed = true
            end

            if IsBetterAura(st.anyDebuffs[name], entry) then
                st.anyDebuffs[name] = entry
            end
            if spellId and IsBetterAura(st.anyDebuffs[spellId], entry) then
                st.anyDebuffs[spellId] = entry
            end

            if caster == "player" then
                st.myDebuffs[name] = entry
                if spellId then
                    st.myDebuffs[spellId] = entry
                end
                -- Match Deadly / Wound Poison across all ranks and all locales via ID table + Rank 1 base-name fallback
                if (spellId and DEADLY_POISON_IDS[spellId]) or StartsWith(name, dpBase) then
                    st.deadlyPoisonStacks = (count and count > 0) and count or 1
                    st.deadlyPoisonRem = rem
                    st.myDebuffs[dpBase] = entry
                elseif (spellId and WOUND_POISON_IDS[spellId]) or StartsWith(name, wpBase) then
                    st.myDebuffs[wpBase] = entry
                end
            end
        end
    else
        st.targetGUID = nil
        st.targetHP = 100
        st.targetTTD = nil
        st.isBoss = false
        st.isEncounterAdd = false
    end

    return st
end

-- Helper: evaluate a single cooldown-bearing ability (active buff first -> CD spiral -> ready)
function Trackers:EvaluateCooldownAbility(spellMeta, buffMeta, readyOnBoss, checkRange)
    local st = ns.state
    local b = buffMeta and st.playerBuffs[buffMeta.name] or nil
    if b and b.hasTimer and b.remaining > 0 then
        local cdStart = (b.duration > 0) and (b.expirationTime - b.duration) or 0
        return spellMeta.icon, b.remaining, 0, true, "PROC", cdStart, b.duration, false
    end

    local oor = checkRange and self:IsOutOfRange(spellMeta.name) or false
    local cdRem, cdStart, cdDur = self:GetSpellCD(spellMeta.name)
    if cdDur and cdDur > 1.5 and cdRem > 0.1 then
        return spellMeta.icon, cdRem, 0, false, nil, cdStart, cdDur, oor
    end

    local flash = (readyOnBoss and st.inCombat and st.isBoss and not oor) and "READY" or nil
    return spellMeta.icon, 0, 0, true, flash, 0, 0, oor
end

-- Helper: evaluate a single tracker key -> (icon, remaining, stacks, isActive, flashMode, cdStart, cdDur, outOfRange)
function Trackers:EvaluateTracker(key)
    if not key or key == "NONE" then
        return nil
    end

    local st = ns.state
    local spec = ns.spec or "COMBAT"

    -- === SELF MAINTENANCE BUFFS & PROCS ===

    if key == "SLICE_AND_DICE" then
        local b = st.playerBuffs[S.SLICE_AND_DICE.name]
        local sndCut = ns.db.sndRefresh or 2.5
        if b and b.hasTimer and b.remaining > 0 then
            local flash = (st.inCombat and st.hasHostileTarget and b.remaining <= sndCut) and "URGENT" or nil
            return S.SLICE_AND_DICE.icon, b.remaining, 0, true, flash, b.expirationTime - b.duration, b.duration, false
        else
            local flash = (st.inCombat and st.hasHostileTarget) and "URGENT" or nil
            return S.SLICE_AND_DICE.icon, 0, 0, false, flash, 0, 0, false
        end

    elseif key == "HUNGER_FOR_BLOOD" then
        local b = st.playerBuffs[S.HUNGER_FOR_BLOOD.name]
        local hfbCut = ns.db.hfbRefresh or 5.0
        if b and b.hasTimer and b.remaining > 0 then
            local flash = (st.inCombat and st.hasHostileTarget and b.remaining <= hfbCut) and "URGENT" or nil
            return S.HUNGER_FOR_BLOOD.icon, b.remaining, 0, true, flash, b.expirationTime - b.duration, b.duration, false
        else
            local flash = (st.inCombat and st.hasHostileTarget and spec == "ASSASSINATION") and "URGENT" or nil
            return S.HUNGER_FOR_BLOOD.icon, 0, 0, false, flash, 0, 0, false
        end

    elseif key == "ENVENOM" then
        local b = st.playerBuffs[S.ENVENOM.name]
        if b and b.hasTimer and b.remaining > 0 then
            return S.ENVENOM.icon, b.remaining, 0, true, "PROC", b.expirationTime - b.duration, b.duration, false
        end
        return S.ENVENOM.icon, 0, 0, false, nil, 0, 0, false

    elseif key == "OVERKILL" then
        local b = st.playerBuffs[S.OVERKILL.name]
        if b and b.hasTimer and b.remaining > 0 then
            return S.OVERKILL.icon, b.remaining, 0, true, "PROC", b.expirationTime - b.duration, b.duration, false
        end
        return S.OVERKILL.icon, 0, 0, false, nil, 0, 0, false

    elseif key == "MASTER_POISONER" then
        local d = st.anyDebuffs[S.MASTER_POISONER.name]
        if d then
            local cdStart = (d.hasTimer and d.duration > 0) and (d.expirationTime - d.duration) or 0
            return S.MASTER_POISONER.icon, d.hasTimer and d.remaining or 0, 0, true, nil, cdStart, d.duration, false
        end
        return S.MASTER_POISONER.icon, 0, 0, false, nil, 0, 0, false

    -- === TARGET DEBUFFS & POISONS ===

    elseif key == "RUPTURE" then
        local d = st.myDebuffs[S.RUPTURE.name]
        if d then
            local flash = (d.remaining <= 2.0 and st.inCombat and st.hasHostileTarget) and "READY" or nil
            return S.RUPTURE.icon, d.remaining, 0, true, flash, d.expirationTime - d.duration, d.duration, false
        else
            local rupMin = ns.db.ruptureMinTTD or 12
            local ttdOK = (st.targetTTD == nil) or (st.targetTTD >= rupMin)
            local wantsRupture = (spec == "SUBTLETY") or (spec == "COMBAT" and ns.db.useRuptureCombat)
            local flash = (st.inCombat and st.hasHostileTarget and wantsRupture and ttdOK) and "READY" or nil
            return S.RUPTURE.icon, 0, 0, false, flash, 0, 0, false
        end

    elseif key == "EXPOSE_ARMOR" then
        local d = st.myDebuffs[S.EXPOSE_ARMOR.name] or st.anyDebuffs[S.EXPOSE_ARMOR.name]
        if not d and not ns.db.exposeDuty then
            -- When not on Expose duty, also show if a Warrior has 5-stack Sunder Armor up
            local sunder = st.anyDebuffs[S.SUNDER_ARMOR.name]
            if sunder and (sunder.count or 0) >= 5 then
                d = sunder
            end
        end
        if d then
            local flash = (ns.db.exposeDuty and st.inCombat and st.hasHostileTarget and d.hasTimer and d.remaining <= 2.5) and "URGENT" or nil
            local cdStart = (d.hasTimer and d.duration > 0) and (d.expirationTime - d.duration) or 0
            return d.icon or S.EXPOSE_ARMOR.icon, d.hasTimer and d.remaining or 0, d.count, true, flash, cdStart, d.duration, false
        else
            local flash = (ns.db.exposeDuty and st.inCombat and st.hasHostileTarget) and "URGENT" or nil
            return S.EXPOSE_ARMOR.icon, 0, 0, false, flash, 0, 0, false
        end

    elseif key == "DEADLY_POISON" then
        local d = st.myDebuffs[S.DEADLY_POISON.name]
        if d and st.deadlyPoisonStacks > 0 then
            local flash = (st.inCombat and st.hasHostileTarget and st.deadlyPoisonRem > 0 and st.deadlyPoisonRem <= 3.0) and "URGENT" or nil
            local cdStart = (d.hasTimer and d.duration > 0) and (d.expirationTime - d.duration) or 0
            return S.DEADLY_POISON.icon, st.deadlyPoisonRem, st.deadlyPoisonStacks, true, flash, cdStart, d.duration, false
        end
        return S.DEADLY_POISON.icon, 0, 0, false, nil, 0, 0, false

    elseif key == "WOUND_POISON" then
        local d = st.myDebuffs[S.WOUND_POISON.name]
        if d then
            local cdStart = (d.hasTimer and d.duration > 0) and (d.expirationTime - d.duration) or 0
            return S.WOUND_POISON.icon, d.remaining, 0, true, nil, cdStart, d.duration, false
        end
        return S.WOUND_POISON.icon, 0, 0, false, nil, 0, 0, false

    elseif key == "HEMORRHAGE" then
        local d = st.myDebuffs[S.HEMORRHAGE.name] or st.anyDebuffs[S.HEMORRHAGE.name]
        if d then
            local flash = (spec == "SUBTLETY" and st.inCombat and st.hasHostileTarget and d.remaining <= 2.5) and "READY" or nil
            local cdStart = (d.hasTimer and d.duration > 0) and (d.expirationTime - d.duration) or 0
            return S.HEMORRHAGE.icon, d.remaining, d.count, true, flash, cdStart, d.duration, false
        else
            local flash = (spec == "SUBTLETY" and st.inCombat and st.hasHostileTarget and ns.db.subBuilder == "HEMORRHAGE") and "READY" or nil
            return S.HEMORRHAGE.icon, 0, 0, false, flash, 0, 0, false
        end

    elseif key == "GARROTE" then
        local d = st.myDebuffs[S.GARROTE.name]
        if d then
            return S.GARROTE.icon, d.remaining, 0, true, nil, d.expirationTime - d.duration, d.duration, false
        end
        return S.GARROTE.icon, 0, 0, false, nil, 0, 0, false

    -- === SPEC OFFENSIVE COOLDOWNS ===

    elseif key == "KILLING_SPREE" then
        return self:EvaluateCooldownAbility(S.KILLING_SPREE, S.KILLING_SPREE, true, true)

    elseif key == "BLADE_FLURRY" then
        return self:EvaluateCooldownAbility(S.BLADE_FLURRY, S.BLADE_FLURRY, true, false)

    elseif key == "ADRENALINE_RUSH" then
        return self:EvaluateCooldownAbility(S.ADRENALINE_RUSH, S.ADRENALINE_RUSH, true, false)

    elseif key == "COLD_BLOOD" then
        return self:EvaluateCooldownAbility(S.COLD_BLOOD, S.COLD_BLOOD, true, false)

    elseif key == "VANISH" then
        -- Displays active 20s Overkill buff after Vanish, then switches to Vanish CD
        return self:EvaluateCooldownAbility(S.VANISH, S.OVERKILL, false, false)

    elseif key == "SHADOW_DANCE" then
        return self:EvaluateCooldownAbility(S.SHADOW_DANCE, S.SHADOW_DANCE, true, false)

    elseif key == "PREPARATION" then
        return self:EvaluateCooldownAbility(S.PREPARATION, nil, false, false)

    elseif key == "SHADOWSTEP" then
        return self:EvaluateCooldownAbility(S.SHADOWSTEP, S.SHADOWSTEP, false, true)

    elseif key == "PREMEDITATION" then
        return self:EvaluateCooldownAbility(S.PREMEDITATION, nil, false, false)

    elseif key == "GHOSTLY_STRIKE" then
        return self:EvaluateCooldownAbility(S.GHOSTLY_STRIKE, S.GHOSTLY_STRIKE, false, false)

    -- === SHARED UTILITY & DEFENSIVES ===

    elseif key == "TRICKS" then
        return self:EvaluateCooldownAbility(S.TRICKS, S.TRICKS, false, true)

    elseif key == "FEINT" then
        return self:EvaluateCooldownAbility(S.FEINT, S.FEINT, false, false)

    elseif key == "CLOAK_OF_SHADOWS" then
        return self:EvaluateCooldownAbility(S.CLOAK_OF_SHADOWS, S.CLOAK_OF_SHADOWS, false, false)

    elseif key == "EVASION" then
        return self:EvaluateCooldownAbility(S.EVASION, S.EVASION, false, false)

    elseif key == "SPRINT" then
        return self:EvaluateCooldownAbility(S.SPRINT, S.SPRINT, false, false)

    elseif key == "KICK" then
        return self:EvaluateCooldownAbility(S.KICK, nil, false, true)

    elseif key == "DISMANTLE" then
        return self:EvaluateCooldownAbility(S.DISMANTLE, nil, false, true)

    elseif key == "BLIND" then
        return self:EvaluateCooldownAbility(S.BLIND, nil, false, false)

    elseif key == "KIDNEY_SHOT" then
        return self:EvaluateCooldownAbility(S.KIDNEY_SHOT, nil, false, false)

    elseif key == "STEALTH" then
        return self:EvaluateCooldownAbility(S.STEALTH, S.STEALTH, false, false)

    -- === ITEMS & RACIALS ===

    elseif key == "ENG_GLOVES" then
        if not self.hasEngGloves then
            return nil
        end
        local spell = self.engGloveSpell or S.HYPERSPEED
        if self.engGloveHasBuff then
            local b = st.playerBuffs[spell.name]
            if b and b.hasTimer and b.remaining > 0 then
                return spell.icon, b.remaining, 0, true, "PROC", b.expirationTime - b.duration, b.duration, false
            end
        end
        local start, duration, enabled = GetInventoryItemCooldown("player", 10)
        if enabled == 0 then
            return spell.icon, 0, 0, false, nil, 0, 0, false
        end
        if start and start > 0 and duration and duration > 1.5 then
            local rem = (start + duration) - st.now
            if rem > 0 then
                return spell.icon, rem, 0, false, nil, start, duration, false
            end
        end
        return spell.icon, 0, 0, true, (st.inCombat and st.isBoss) and "READY" or nil, 0, 0, false

    elseif key == "POTION" then
        local choice = POTION_ITEMS[ns.db.potionChoice] or POTION_ITEMS.SPEED
        local count = GetItemCount(choice.itemID) or 0
        local b = st.playerBuffs[choice.buff.name]

        if b and b.hasTimer and b.remaining > 0 then
            return choice.buff.icon, b.remaining, count, true, "PROC", b.expirationTime - b.duration, b.duration, false
        end

        local start, duration = GetItemCooldown(choice.itemID)
        if start and start > 0 and duration and duration > 1.5 then
            local rem = (start + duration) - st.now
            if rem > 0 then
                return choice.buff.icon, rem, count, false, nil, start, duration, false
            end
        end

        local available = (count > 0) and (not st.potionLockedInCombat)
        return choice.buff.icon, 0, count, available, nil, 0, 0, false

    elseif key == "TRINKET_1" or key == "TRINKET_2" then
        local slotID = (key == "TRINKET_1") and 13 or 14
        local icon = GetInventoryItemTexture("player", slotID) or "Interface\\Icons\\INV_Misc_QuestionMark"
        local start, duration, enabled = GetInventoryItemCooldown("player", slotID)
        if enabled == 0 then
            return icon, 0, 0, false, nil, 0, 0, false
        end
        if start and start > 0 and duration and duration > 1.5 then
            local rem = (start + duration) - st.now
            if rem > 0 then
                return icon, rem, 0, false, nil, start, duration, false
            end
        end
        return icon, 0, 0, true, nil, 0, 0, false

    elseif key == "RACIAL" then
        if not PLAYER_RACIAL then return nil end
        return self:EvaluateCooldownAbility(PLAYER_RACIAL, PLAYER_RACIAL, false, false)
    end

    return nil
end

-- Called every 0.06s by Core.lua (and on coalesced aura/combat events)
function Trackers:Update()
    self:RefreshState()

    if ns.testMode or not ns.UI or not ns.UI.frame or not ns.UI.frame:IsShown() then
        return
    end

    local specSlots = ns.db.trackers and ns.db.trackers[ns.spec]
    if not specSlots then return end

    for i = 1, 12 do
        local key = specSlots[i]
        if key and key ~= "NONE" then
            local icon, rem, stacks, isActive, flash, cdStart, cdDur, oor = self:EvaluateTracker(key)
            ns.UI:SetTrackerSlot(i, icon, rem, stacks, isActive, flash, cdStart, cdDur, oor)
        else
            ns.UI:SetTrackerSlot(i, nil)
        end
    end
end

-- Track potion lockout, Engineering gloves, and target swaps
local tFrame = CreateFrame("Frame", "CLC_ROG_TrackerEvents")
tFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
tFrame:RegisterEvent("UNIT_INVENTORY_CHANGED")
tFrame:RegisterEvent("SKILL_LINES_CHANGED")
tFrame:RegisterEvent("SPELLS_CHANGED")
tFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
tFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
tFrame:RegisterEvent("PLAYER_TARGET_CHANGED")

tFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_ENTERING_WORLD" or event == "SKILL_LINES_CHANGED" or event == "SPELLS_CHANGED" then
        Trackers:CheckEngineeringGloves()

    elseif event == "UNIT_INVENTORY_CHANGED" then
        local unit = ...
        if unit == "player" then
            Trackers:CheckEngineeringGloves()
        end

    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, spellName = ...
        if unit == "player" and InCombatLockdown() then
            if spellName == S.SPEED_BUFF.name or spellName == S.INDESTRUCTIBLE_BUFF.name then
                ns.state.potionLockedInCombat = true
            end
        end

    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.state.potionLockedInCombat = false

    elseif event == "PLAYER_TARGET_CHANGED" then
        if not ns.testMode then
            Trackers:Update()
        end
    end
end)
