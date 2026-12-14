local addonName, ns = ...
if not ns.isRogue then return end

local Rotation = {}
ns.Rotation = Rotation
Rotation.engines = {}
Rotation.lastQueue = {}

local GetTime = GetTime
local GetSpellInfo = GetSpellInfo
local GetNumTalents = GetNumTalents
local GetTalentInfo = GetTalentInfo
local IsSpellInRange = IsSpellInRange
local tonumber = tonumber
local max = math.max
local min = math.min

local AOE_GRACE_SECONDS = 4.5
local ROGUE_GCD = 1.0
local KILLING_SPREE_DURATION = 2.0

-- Persistent reusable simulation and queue tables (zero per-tick allocations)
local simState = {}
local queuePool = { {}, {}, {} }

-- File-level helpers (hoisted out of hot-path functions to avoid per-tick closure allocations)
local function DecTimer(v, dt)
    v = (v or 0) - dt
    return (v > 0) and v or 0
end

local function MyBuffRem(st, spellMeta)
    local b = st.playerBuffs[spellMeta.name]
    return (b and b.hasTimer) and (b.remaining or 0) or 0
end

local function MyDebuffRem(st, spellMeta)
    local d = st.myDebuffs[spellMeta.name]
    return (d and d.hasTimer) and (d.remaining or 0) or 0
end

local function AnyDebuffRem(st, spellMeta)
    local d = st.myDebuffs[spellMeta.name] or st.anyDebuffs[spellMeta.name]
    return (d and d.hasTimer) and (d.remaining or 0) or 0
end

local function ActiveCD(spellMeta)
    local rem, _, dur = ns.Trackers:GetSpellCD(spellMeta.name)
    return (dur and dur > 1.5) and rem or 0
end

local function SpellMeta(spellID, tag, isTargeted, isOffGCD, cpDelta, isFinisher)
    local name, _, icon = GetSpellInfo(spellID)
    return {
        id = spellID,
        name = name or "",
        icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
        tag = tag or "",
        isTargeted = isTargeted and true or false,
        isOffGCD = isOffGCD and true or false,
        cpDelta = cpDelta or 0,
        isFinisher = isFinisher and true or false,
    }
end

-- Core rotational spell catalog (localized 3.3.5a names + icons via GetSpellInfo)
local RS = {
    -- Builders
    SINISTER_STRIKE  = SpellMeta(48638, "SS",   true,  false, 1, false),
    MUTILATE         = SpellMeta(48666, "MUT",  true,  false, 2, false),
    HEMORRHAGE       = SpellMeta(48660, "HEM",  true,  false, 1, false),
    BACKSTAB         = SpellMeta(48657, "BS",   true,  false, 1, false),
    AMBUSH           = SpellMeta(48691, "AMB",  true,  false, 2, false),
    GARROTE          = SpellMeta(48676, "GAR",  true,  false, 1, false),

    -- Finishers
    SLICE_AND_DICE   = SpellMeta(6774,  "SND",  false, false, 0, true),
    EVISCERATE       = SpellMeta(48668, "EVIS", true,  false, 0, true),
    RUPTURE          = SpellMeta(48672, "RUP",  true,  false, 0, true),
    ENVENOM          = SpellMeta(57993, "ENV",  true,  false, 0, true),
    EXPOSE_ARMOR     = SpellMeta(8647,  "EA",   true,  false, 0, true),

    -- Buffs & AoE
    HUNGER_FOR_BLOOD = SpellMeta(51662, "HFB",  false, false, 0, false),
    FAN_OF_KNIVES    = SpellMeta(51723, "FOK",  false, false, 0, false),

    -- Optional Major Cooldowns & Off-GCD Abilities
    KILLING_SPREE    = SpellMeta(51690, "KS",   true,  false, 0, false),
    BLADE_FLURRY     = SpellMeta(13877, "BF",   false, false, 0, false),
    ADRENALINE_RUSH  = SpellMeta(13750, "AR",   false, false, 0, false),
    COLD_BLOOD       = SpellMeta(14177, "CB",   false, true,  0, false),
    SHADOW_DANCE     = SpellMeta(51713, "SD",   false, true,  0, false),
    PREMEDITATION    = SpellMeta(14183, "PRE",  true,  true,  2, false),
}
Rotation.Spells = RS

local AOE_TRIGGERS = {
    [RS.FAN_OF_KNIVES.name] = RS.FAN_OF_KNIVES,
}

-- Single-target builders/finishers break out of AoE Mode immediately.
-- Hunger for Blood, Slice and Dice, and Envenom are intentionally excluded so weaving them
-- during Fan of Knives spam preserves AoE Mode.
local SINGLE_TARGET_BREAKERS = {
    [RS.SINISTER_STRIKE.name] = true,
    [RS.MUTILATE.name]        = true,
    [RS.HEMORRHAGE.name]      = true,
    [RS.BACKSTAB.name]        = true,
    [RS.AMBUSH.name]          = true,
    [RS.GARROTE.name]         = true,
    [RS.EVISCERATE.name]      = true,
    [RS.RUPTURE.name]         = true,
    [RS.EXPOSE_ARMOR.name]    = true,
}

local AOE_WEAVE_KEEPERS = {
    [RS.HUNGER_FOR_BLOOD.name] = true,
    [RS.SLICE_AND_DICE.name]   = true,
    [RS.ENVENOM.name]          = true,
}

-- Talent names via 3.3.5a Spell IDs for localization safety
local TALENT_VITALITY       = GetSpellInfo(61329) or "Vitality"
local TALENT_IMP_SND        = GetSpellInfo(14165) or "Improved Slice and Dice"
local TALENT_CUT_TO_CHASE   = GetSpellInfo(51664) or "Cut to the Chase"
local TALENT_RELENTLESS     = GetSpellInfo(14179) or "Relentless Strikes"

Rotation.vitalityRank = 0
Rotation.impSndRank = 0
Rotation.cutToChaseRank = 0
Rotation.relentlessRank = 0

Rotation.hasMutilate = false
Rotation.hasHemorrhage = false
Rotation.hasBackstab = false
Rotation.hasAmbush = false
Rotation.hasEnvenom = false
Rotation.hasHungerForBlood = false
Rotation.hasKillingSpree = false
Rotation.hasBladeFlurry = false
Rotation.hasAdrenalineRush = false
Rotation.hasColdBlood = false
Rotation.hasShadowDance = false
Rotation.hasPremeditation = false
Rotation.hasFanOfKnives = false

Rotation.aoeModeUntil = 0
Rotation.aoeSpell = nil

local function KnowsSpellMeta(meta)
    return (meta and meta.name and meta.name ~= "" and GetSpellInfo(meta.name) ~= nil) and true or false
end

local function FindTalentRank(tabIndex, talentName, activeGroup)
    local num = GetNumTalents(tabIndex) or 0
    for i = 1, num do
        local name, _, _, _, rank = GetTalentInfo(tabIndex, i, false, false, activeGroup)
        if name == talentName then
            return tonumber(rank) or 0
        end
    end
    return 0
end

function Rotation:CheckTalents()
    self.hasMutilate       = KnowsSpellMeta(RS.MUTILATE)
    self.hasHemorrhage     = KnowsSpellMeta(RS.HEMORRHAGE)
    self.hasBackstab       = KnowsSpellMeta(RS.BACKSTAB)
    self.hasAmbush         = KnowsSpellMeta(RS.AMBUSH)
    self.hasEnvenom        = KnowsSpellMeta(RS.ENVENOM)
    self.hasHungerForBlood = KnowsSpellMeta(RS.HUNGER_FOR_BLOOD)
    self.hasKillingSpree   = KnowsSpellMeta(RS.KILLING_SPREE)
    self.hasBladeFlurry    = KnowsSpellMeta(RS.BLADE_FLURRY)
    self.hasAdrenalineRush = KnowsSpellMeta(RS.ADRENALINE_RUSH)
    self.hasColdBlood      = KnowsSpellMeta(RS.COLD_BLOOD)
    self.hasShadowDance    = KnowsSpellMeta(RS.SHADOW_DANCE)
    self.hasPremeditation  = KnowsSpellMeta(RS.PREMEDITATION)
    self.hasFanOfKnives    = KnowsSpellMeta(RS.FAN_OF_KNIVES)

    local activeGroup = (GetActiveTalentGroup and GetActiveTalentGroup(false, false)) or 1
    self.cutToChaseRank = FindTalentRank(1, TALENT_CUT_TO_CHASE, activeGroup)
    self.impSndRank     = FindTalentRank(2, TALENT_IMP_SND, activeGroup)
    self.vitalityRank   = FindTalentRank(2, TALENT_VITALITY, activeGroup)
    self.relentlessRank = FindTalentRank(3, TALENT_RELENTLESS, activeGroup)
end

function Rotation:GetEnergyCost(spell)
    if not spell or not spell.name or spell.name == "" then
        return 0
    end
    local _, _, _, cost = GetSpellInfo(spell.name)
    return cost or 0
end

-- Estimate current passive Energy/sec regeneration in 3.3.5a
function Rotation:GetEnergyRegen(sim)
    local mult = 1.0
    if self.vitalityRank == 1 then
        mult = mult * 1.08
    elseif self.vitalityRank == 2 then
        mult = mult * 1.16
    elseif self.vitalityRank >= 3 then
        mult = mult * 1.25
    end

    if sim.overkillRem > 0.1 then
        mult = mult * 1.30
    end
    if sim.adrenalineRushRem > 0.1 then
        mult = mult * 2.00
    end

    return 10.0 * mult
end

-- Slice and Dice duration in 3.3.5a (base 6 + 3*CP, scaled by Improved Slice and Dice)
function Rotation:GetSnDDuration(cp)
    cp = max(1, min(5, cp or 1))
    local base = 6 + (3 * cp)
    local mult = 1.0 + (0.25 * (self.impSndRank or 0))
    return base * mult
end

-- Check whether target's remaining TTD supports a DoT/debuff of minSec duration
function Rotation:HasSufficientTTD(sim, minSec)
    if sim.targetTTD == nil then
        return true
    end
    local projected = sim.targetTTD - (sim.timeOffset or 0)
    return projected >= minSec
end

-- Check whether AoE Mode is currently active (Fan of Knives)
function Rotation:IsAoEModeActive(now)
    now = now or GetTime()
    local st = ns.state
    if self.aoeModeUntil and self.aoeModeUntil > now and self.aoeSpell then
        st.aoeMode = true
        st.aoeSpell = self.aoeSpell
        return true
    end
    self.aoeModeUntil = 0
    self.aoeSpell = nil
    st.aoeMode = false
    st.aoeSpell = nil
    return false
end

-- Evaluate critical buff upkeep while Fan of Knives AoE Mode is active
function Rotation:PickAoENext(sim, spec)
    local sndCut = ns.db.sndRefresh or 2.5
    local hfbCut = ns.db.hfbRefresh or 5.0

    -- 1. Assassination: keep Hunger for Blood rolling during AoE if target has a bleed
    if spec == "ASSASSINATION" and self.hasHungerForBlood and sim.hfbRem <= hfbCut and sim.targetHasBleed then
        local flash = (sim.hfbRem <= 2.0) and "URGENT" or "READY"
        return RS.HUNGER_FOR_BLOOD, flash, "aoe_hfb", false
    end

    -- 2. Keep Slice and Dice up when combo points are available
    if sim.cp >= 1 and (sim.sndRem <= 0.1 or sim.sndRem < sndCut) then
        return RS.SLICE_AND_DICE, "URGENT", "aoe_snd", false
    end

    -- 3. Assassination: weave 4-5 CP Envenom during FoK to keep Envenom's +15% poison proc buff up
    if spec == "ASSASSINATION" and self.hasEnvenom and sim.cp >= 4 and sim.dpStacks > 0 and sim.envenomRem <= 1.0 then
        return RS.ENVENOM, "PROC", "aoe_envenom_buff", false
    end

    -- Calm Fan of Knives standby (no flash)
    return self.aoeSpell or RS.FAN_OF_KNIVES, "NONE", "aoe_standby", false
end

function Rotation:AdvanceSim(sim, dt)
    if not dt or dt <= 0 then return end
    sim.timeOffset = sim.timeOffset + dt

    local regen = self:GetEnergyRegen(sim)
    sim.energy = min(sim.energyMax, sim.energy + (regen * dt))

    sim.sndRem             = DecTimer(sim.sndRem, dt)
    sim.hfbRem             = DecTimer(sim.hfbRem, dt)
    sim.envenomRem         = DecTimer(sim.envenomRem, dt)
    sim.overkillRem        = DecTimer(sim.overkillRem, dt)
    sim.coldBloodRem       = DecTimer(sim.coldBloodRem, dt)
    sim.rupRem             = DecTimer(sim.rupRem, dt)
    sim.eaRem              = DecTimer(sim.eaRem, dt)
    sim.hemoRem            = DecTimer(sim.hemoRem, dt)
    sim.dpRem              = DecTimer(sim.dpRem, dt)
    sim.killingSpreeRem    = DecTimer(sim.killingSpreeRem, dt)
    sim.bladeFlurryRem     = DecTimer(sim.bladeFlurryRem, dt)
    sim.adrenalineRushRem  = DecTimer(sim.adrenalineRushRem, dt)
    sim.shadowDanceRem     = DecTimer(sim.shadowDanceRem, dt)

    sim.killingSpreeCD     = DecTimer(sim.killingSpreeCD, dt)
    sim.bladeFlurryCD      = DecTimer(sim.bladeFlurryCD, dt)
    sim.adrenalineRushCD   = DecTimer(sim.adrenalineRushCD, dt)
    sim.coldBloodCD        = DecTimer(sim.coldBloodCD, dt)
    sim.shadowDanceCD      = DecTimer(sim.shadowDanceCD, dt)
    sim.premedCD           = DecTimer(sim.premedCD, dt)

    if sim.dpRem <= 0 then sim.dpStacks = 0 end
end

function Rotation:ApplySpellOutcome(sim, spell, spec, isPool)
    if not spell then return end

    -- Off-GCD abilities: update state immediately without consuming a 1.0s GCD
    if spell.isOffGCD then
        if spell == RS.COLD_BLOOD then
            sim.coldBloodCD = 180
            sim.coldBloodRem = 30
        elseif spell == RS.SHADOW_DANCE then
            sim.shadowDanceCD = 60
            sim.shadowDanceRem = 6
        elseif spell == RS.PREMEDITATION then
            sim.premedCD = 20
            sim.cp = min(5, sim.cp + 2)
        end
        return
    end

    local regen = self:GetEnergyRegen(sim)

    -- If pooling Envenom in Assassination, advance to when pooling resolves so slots 2 & 3 project cleanly
    if isPool and spell == RS.ENVENOM then
        local poolBuffer = ns.db.energyPoolBuffer or 15
        local capTarget = max(0, sim.energyMax - poolBuffer)
        local timeToCap = (sim.energy < capTarget and regen > 0) and ((capTarget - sim.energy) / regen) or 0
        local timeToEnvFade = (sim.envenomRem > 1.0) and (sim.envenomRem - 0.9) or 0
        local timeToSndLow = (sim.sndRem > 4.0) and (sim.sndRem - 3.9) or 0
        local waitPool = min(timeToCap, timeToEnvFade)
        if timeToSndLow < waitPool then
            waitPool = timeToSndLow
        end
        if waitPool > 0.05 then
            self:AdvanceSim(sim, waitPool)
        end
    end

    -- Wait for sufficient energy to cast the ability
    local cost = self:GetEnergyCost(spell)
    if sim.energy < cost and regen > 0 then
        local waitForEnergy = (cost - sim.energy) / regen
        self:AdvanceSim(sim, waitForEnergy)
    end

    sim.energy = max(0, sim.energy - cost)

    local spentCP = sim.cp

    -- Apply spell effects before advancing the 1.0s GCD
    if spell.isFinisher then
        -- Relentless Strikes energy refund (expected value at 5 CP = 25 energy at 5/5)
        if self.relentlessRank > 0 and spentCP > 0 then
            local chance = (spentCP / 5) * (self.relentlessRank / 5)
            sim.energy = min(sim.energyMax, sim.energy + (25 * chance))
        end

        if spell == RS.SLICE_AND_DICE then
            sim.sndRem = self:GetSnDDuration(spentCP)
        elseif spell == RS.RUPTURE then
            sim.rupRem = 6 + (2 * spentCP)
            sim.targetHasBleed = true
        elseif spell == RS.EXPOSE_ARMOR then
            sim.eaRem = 6 * spentCP
        elseif spell == RS.ENVENOM then
            sim.envenomRem = 1 + spentCP
            sim.coldBloodRem = 0
            if self.cutToChaseRank > 0 and sim.sndRem > 0.1 then
                sim.sndRem = self:GetSnDDuration(5)
            end
        elseif spell == RS.EVISCERATE then
            sim.coldBloodRem = 0
            if self.cutToChaseRank > 0 and sim.sndRem > 0.1 then
                sim.sndRem = self:GetSnDDuration(5)
            end
        end

        sim.cp = 0

    elseif spell == RS.HUNGER_FOR_BLOOD then
        sim.hfbRem = 60

    elseif spell == RS.KILLING_SPREE then
        sim.killingSpreeCD = 120
        sim.killingSpreeRem = KILLING_SPREE_DURATION

    elseif spell == RS.BLADE_FLURRY then
        sim.bladeFlurryCD = 120
        sim.bladeFlurryRem = 15

    elseif spell == RS.ADRENALINE_RUSH then
        sim.adrenalineRushCD = 180
        sim.adrenalineRushRem = 15

    elseif spell == RS.GARROTE then
        sim.targetHasBleed = true
        if sim.shadowDanceRem <= 0.1 then
            sim.isStealthed = false
        end
        sim.cp = min(5, sim.cp + 1)

    elseif spell == RS.AMBUSH then
        if sim.shadowDanceRem <= 0.1 then
            sim.isStealthed = false
        end
        sim.cp = min(5, sim.cp + 2)

    elseif spell == RS.HEMORRHAGE then
        sim.hemoRem = 15
        sim.cp = min(5, sim.cp + 1)

    elseif spell.cpDelta and spell.cpDelta > 0 then
        sim.cp = min(5, sim.cp + spell.cpDelta)
    end

    -- Advance by 1.0s Rogue GCD (or 2.0s for Killing Spree's 5 strikes at 0.0..2.0s)
    local step = (spell == RS.KILLING_SPREE) and KILLING_SPREE_DURATION or ROGUE_GCD
    self:AdvanceSim(sim, step)
end

function Rotation:BuildSimState(spec)
    local st = ns.state
    local S = ns.Spells
    local sim = simState

    sim.timeOffset = 0
    sim.inCombat = st.inCombat
    sim.targetHP = st.targetHP
    sim.targetTTD = st.targetTTD
    sim.isBoss = st.isBoss
    sim.isEncounterAdd = st.isEncounterAdd
    sim.isStealthed = st.isStealthed
    sim.cp = st.cp
    sim.energy = st.energy
    sim.energyMax = st.energyMax
    sim.targetHasBleed = st.targetHasBleed
    sim.dpStacks = st.deadlyPoisonStacks
    sim.dpRem = st.deadlyPoisonRem

    -- Player Buffs
    sim.sndRem = MyBuffRem(st, S.SLICE_AND_DICE)
    sim.hfbRem = MyBuffRem(st, S.HUNGER_FOR_BLOOD)
    sim.envenomRem = MyBuffRem(st, S.ENVENOM)
    sim.overkillRem = MyBuffRem(st, S.OVERKILL)
    sim.coldBloodRem = st.playerBuffs[S.COLD_BLOOD.name] and 30 or 0
    sim.killingSpreeRem = MyBuffRem(st, S.KILLING_SPREE)
    sim.bladeFlurryRem = MyBuffRem(st, S.BLADE_FLURRY)
    sim.adrenalineRushRem = MyBuffRem(st, S.ADRENALINE_RUSH)
    sim.shadowDanceRem = MyBuffRem(st, S.SHADOW_DANCE)

    -- Target Debuffs
    sim.rupRem = MyDebuffRem(st, S.RUPTURE)
    sim.eaRem = AnyDebuffRem(st, S.EXPOSE_ARMOR)
    sim.hemoRem = AnyDebuffRem(st, S.HEMORRHAGE)

    -- Cooldowns
    sim.killingSpreeCD = ActiveCD(S.KILLING_SPREE)
    sim.bladeFlurryCD = ActiveCD(S.BLADE_FLURRY)
    sim.adrenalineRushCD = ActiveCD(S.ADRENALINE_RUSH)
    sim.coldBloodCD = ActiveCD(S.COLD_BLOOD)
    sim.shadowDanceCD = ActiveCD(S.SHADOW_DANCE)
    sim.premedCD = ActiveCD(S.PREMEDITATION)

    -- Project forward past remaining active 1.0s GCD so Slot 1 shows what to press next
    if st.gcdRemaining and st.gcdRemaining > 0.05 then
        self:AdvanceSim(sim, st.gcdRemaining)
    end

    return sim
end

function Rotation:ResolvePrimaryFlash(suggestedFlash, tintState)
    if suggestedFlash == "NONE" then
        return nil
    end
    if tintState == "OOR" or tintState == "POOL" or tintState == "LOW_ENERGY" then
        return nil
    end

    local st = ns.state
    if not st.inCombat and not st.hasHostileTarget then
        return nil
    end

    if suggestedFlash == "URGENT" or suggestedFlash == "PROC" then
        return suggestedFlash
    end

    if st.inCombat then
        return suggestedFlash or "READY"
    end

    return suggestedFlash
end

function Rotation:ResolvePrimaryTint(spell, isPool)
    if not spell then return nil end

    if spell.isTargeted and ns.state.hasHostileTarget then
        if IsSpellInRange(spell.name, "target") == 0 then
            return "OOR"
        end
    end

    if isPool then
        return "POOL"
    end

    local cost = self:GetEnergyCost(spell)
    if cost > 0 and (ns.state.energy or 0) < cost then
        return "LOW_ENERGY"
    end

    return nil
end

function Rotation:Update()
    if ns.testMode or not ns.UI or not ns.UI.frame or not ns.UI.frame:IsShown() then
        return
    end

    local st = ns.state
    local spec = ns.spec or "COMBAT"
    local aoeActive = self:IsAoEModeActive(st.now)

    -- Out of combat with no hostile target: keep priority queue clean
    if not st.hasHostileTarget then
        for i = 1, 3 do
            ns.UI:SetPrioritySlot(i, nil)
            self.lastQueue[i] = nil
        end
        return
    end

    local engine = self.engines[spec]
    if not engine or not engine.PickNext then
        return
    end

    local sim = self:BuildSimState(spec)
    local aoeStandbyShown = false

    for slot = 1, 3 do
        if aoeStandbyShown then
            ns.UI:SetPrioritySlot(slot, nil)
            self.lastQueue[slot] = nil
        else
            local spell, flashHint, reason, isPool

            if aoeActive then
                spell, flashHint, reason, isPool = self:PickAoENext(sim, spec)
                if reason == "aoe_standby" then
                    aoeStandbyShown = true
                end
            else
                spell, flashHint, reason, isPool = engine:PickNext(sim, slot)
            end

            if spell then
                local _, cdStart, cdDur = ns.Trackers:GetSpellCD(spell.name)
                local tintState = nil
                local flashMode = nil

                if slot == 1 then
                    tintState = self:ResolvePrimaryTint(spell, isPool)
                    flashMode = self:ResolvePrimaryFlash(flashHint, tintState)
                elseif slot == 2 and (flashHint == "URGENT" or flashHint == "PROC") then
                    flashMode = flashHint
                end

                ns.UI:SetPrioritySlot(slot, spell.icon, flashMode, cdStart, cdDur, spell.tag, tintState)

                local q = queuePool[slot]
                q.tag = spell.tag
                q.name = spell.name
                q.reason = reason or "rotation"
                self.lastQueue[slot] = q

                if not aoeStandbyShown then
                    self:ApplySpellOutcome(sim, spell, spec, isPool)
                end
            else
                ns.UI:SetPrioritySlot(slot, nil)
                self.lastQueue[slot] = nil
            end
        end
    end
end

function Rotation:HandlePlayerCastSignal(spellName)
    if not spellName or spellName == "" then return end
    local now = GetTime()

    local aoeMeta = AOE_TRIGGERS[spellName]
    if aoeMeta then
        self.aoeSpell = aoeMeta
        self.aoeModeUntil = now + AOE_GRACE_SECONDS
        return
    end

    if self.aoeModeUntil and self.aoeModeUntil > now then
        if AOE_WEAVE_KEEPERS[spellName] then
            -- Refresh AoE grace window when weaving HfB / SnD / Envenom during Fan of Knives spam
            self.aoeModeUntil = now + AOE_GRACE_SECONDS
            return
        end
        if SINGLE_TARGET_BREAKERS[spellName] then
            -- Any single-target builder/finisher breaks out of AoE Mode immediately
            self.aoeModeUntil = 0
            self.aoeSpell = nil
        end
    end
end

local rFrame = CreateFrame("Frame", "CLC_ROG_RotationEvents")
rFrame:Hide()
rFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
rFrame:RegisterEvent("PLAYER_TALENT_UPDATE")
rFrame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
rFrame:RegisterEvent("SPELLS_CHANGED")
rFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
rFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
rFrame:RegisterEvent("UNIT_AURA")
rFrame:RegisterEvent("UNIT_COMBO_POINTS")
rFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")

-- Coalesce bursty combat/aura events (including 25-man target UNIT_AURA) into a single next-frame refresh
local function MarkDirty()
    if not ns.testMode then
        rFrame:Show()
    end
end

rFrame:SetScript("OnUpdate", function(self)
    self:Hide()
    if ns.testMode then return end
    if ns.Trackers and ns.Trackers.Update then
        ns.Trackers:Update()
    end
    Rotation:Update()
end)

rFrame:SetScript("OnEvent", function(_, event, unit, spellName)
    if event == "PLAYER_ENTERING_WORLD"
        or event == "PLAYER_TALENT_UPDATE"
        or event == "ACTIVE_TALENT_GROUP_CHANGED"
        or event == "SPELLS_CHANGED" then
        Rotation:CheckTalents()
        MarkDirty()

    elseif event == "PLAYER_REGEN_ENABLED" then
        Rotation.aoeModeUntil = 0
        Rotation.aoeSpell = nil
        ns.state.aoeMode = false
        ns.state.aoeSpell = nil
        MarkDirty()

    elseif event == "PLAYER_TARGET_CHANGED" then
        MarkDirty()

    elseif event == "UNIT_AURA" then
        if unit == "player" or unit == "target" then
            MarkDirty()
        end

    elseif event == "UNIT_COMBO_POINTS" then
        if unit == "player" or unit == "vehicle" then
            MarkDirty()
        end

    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if unit == "player" then
            Rotation:HandlePlayerCastSignal(spellName)
            MarkDirty()
        end
    end
end)
