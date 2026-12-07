local addonName, ns = ...
if not ns.isRogue then return end

local Rot = ns.Rotation
local RS = Rot.Spells

local Assa = {}
Rot.engines.ASSASSINATION = Assa

function Assa:PickNext(sim, slot)
    local sndCut = ns.db.sndRefresh or 2.5
    local hfbCut = ns.db.hfbRefresh or 5.0
    local poolBuffer = ns.db.energyPoolBuffer or 15
    local rupMinTTD = ns.db.ruptureMinTTD or 12
    local exposeDuty = ns.db.exposeDuty and true or false

    -- 1. Hunger for Blood maintenance (requires any raid bleed on target)
    if Rot.hasHungerForBlood and (sim.hfbRem <= 0.1 or sim.hfbRem < hfbCut) then
        local flash = (sim.hfbRem <= 2.0) and "URGENT" or "READY"
        if sim.targetHasBleed then
            return RS.HUNGER_FOR_BLOOD, flash, "hfb_refresh", false
        elseif sim.isStealthed then
            return RS.GARROTE, "URGENT", "hfb_opener_garrote", false
        elseif sim.cp >= 1 then
            return RS.RUPTURE, "URGENT", "hfb_self_bleed", false
        else
            return RS.MUTILATE, "READY", "hfb_build_for_bleed", false
        end
    end

    -- 2. Stealth / Vanish opener: Garrote if no bleed is present, else fall through to Mutilate for Overkill
    if sim.isStealthed and not sim.targetHasBleed then
        return RS.GARROTE, "PROC", "stealth_garrote", false
    end

    -- 3. Slice and Dice opener or emergency refresh (if DP is missing or Cut to the Chase is not talented)
    local canRefreshViaEnvenom = (Rot.cutToChaseRank > 0) and (sim.dpStacks > 0) and (sim.sndRem > 0.1)
    if sim.cp >= 1 and (sim.sndRem <= 0.1 or (sim.sndRem < sndCut and not canRefreshViaEnvenom)) then
        return RS.SLICE_AND_DICE, "URGENT", "snd_opener_or_rescue", false
    end

    -- 4. Expose Armor Duty
    if exposeDuty and Rot:HasSufficientTTD(sim, 8) then
        if sim.cp >= 1 and (sim.eaRem <= 0.1 or sim.eaRem < 2.5) then
            return RS.EXPOSE_ARMOR, "URGENT", "expose_critical", false
        end
        if sim.cp >= 4 and sim.eaRem < 5.0 then
            return RS.EXPOSE_ARMOR, "READY", "expose_guard", false
        end
    end

    -- 5. Envenom at 4-5 CP when Deadly Poison is active (with Energy pooling to avoid clipping Envenom buff)
    if Rot.hasEnvenom and sim.cp >= 4 and sim.dpStacks > 0 then
        local shouldFire = (sim.envenomRem < 1.0)
            or (sim.sndRem < 4.0)
            or (sim.energy >= (sim.energyMax - poolBuffer))
            or (sim.coldBloodRem > 0.1)

        if shouldFire then
            -- Optional off-GCD Cold Blood right before firing Envenom on bosses
            if ns.db.suggestMajorCDs and sim.inCombat and sim.isBoss
                and Rot.hasColdBlood and sim.coldBloodCD <= 0.1 and sim.coldBloodRem <= 0.1 then
                return RS.COLD_BLOOD, "READY", "cd_cold_blood", false
            end
            local flash = (sim.sndRem < 4.0) and "URGENT" or "PROC"
            return RS.ENVENOM, flash, "envenom_fire", false
        else
            return RS.ENVENOM, nil, "envenom_pool", true
        end
    end

    -- 6. Edge case: capped at 5 CP before Deadly Poison has landed
    if sim.cp >= 5 and sim.dpStacks == 0 then
        if sim.sndRem < 6.0 then
            return RS.SLICE_AND_DICE, "READY", "5cp_no_dp_snd", false
        end
        if Rot:HasSufficientTTD(sim, rupMinTTD) then
            return RS.RUPTURE, "READY", "5cp_no_dp_rupture", false
        end
        return RS.EVISCERATE, "READY", "5cp_no_dp_evis", false
    end

    -- 7. Default builder
    if Rot.hasMutilate then
        return RS.MUTILATE, nil, "builder_mutilate", false
    end
    return RS.SINISTER_STRIKE, nil, "builder_ss_fallback", false
end
