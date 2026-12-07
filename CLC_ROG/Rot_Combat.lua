local addonName, ns = ...
if not ns.isRogue then return end

local Rot = ns.Rotation
local RS = Rot.Spells

local Combat = {}
Rot.engines.COMBAT = Combat

function Combat:PickNext(sim, slot)
    local sndCut = ns.db.sndRefresh or 2.5
    local rupMinTTD = ns.db.ruptureMinTTD or 12
    local exposeDuty = ns.db.exposeDuty and true or false
    local useRupture = ns.db.useRuptureCombat and true or false

    -- 1. Slice and Dice missing or critical
    if sim.cp >= 1 and (sim.sndRem <= 0.1 or sim.sndRem < sndCut) then
        return RS.SLICE_AND_DICE, "URGENT", "snd_critical", false
    end

    -- 2. Expose Armor Duty (missing or critical; skip on mobs dying in < 8s)
    if exposeDuty and sim.cp >= 1 and (sim.eaRem <= 0.1 or sim.eaRem < 2.5) and Rot:HasSufficientTTD(sim, 8) then
        return RS.EXPOSE_ARMOR, "URGENT", "expose_critical", false
    end

    -- 3. Optional Major Boss Cooldowns (if enabled in Options)
    if ns.db.suggestMajorCDs and sim.inCombat and sim.isBoss and sim.sndRem > 3.5 then
        -- Dump energy before Killing Spree and never overlap with Adrenaline Rush
        if Rot.hasKillingSpree and sim.killingSpreeCD <= 0.1 and sim.adrenalineRushRem <= 0.1 and sim.energy <= 40 then
            return RS.KILLING_SPREE, "READY", "cd_killing_spree", false
        end
        if Rot.hasBladeFlurry and sim.bladeFlurryCD <= 0.1 then
            return RS.BLADE_FLURRY, "READY", "cd_blade_flurry", false
        end
        if Rot.hasAdrenalineRush and sim.adrenalineRushCD <= 0.1 and sim.killingSpreeRem <= 0.1 and sim.energy <= 45 then
            return RS.ADRENALINE_RUSH, "READY", "cd_adrenaline_rush", false
        end
    end

    -- 4. Finisher protection guard at 4-5 CP so SnD / Expose never drop during finisher cycles
    if sim.cp >= 4 then
        if sim.sndRem < 5.0 then
            return RS.SLICE_AND_DICE, "READY", "snd_guard", false
        end
        if exposeDuty and sim.eaRem < 5.0 and Rot:HasSufficientTTD(sim, 8) then
            return RS.EXPOSE_ARMOR, "READY", "expose_guard", false
        end
    end

    -- 5. Rupture at 5 CP (when enabled and target will live long enough for ticks)
    if useRupture and sim.cp >= 5 and sim.rupRem <= 0.1 and Rot:HasSufficientTTD(sim, rupMinTTD) then
        return RS.RUPTURE, "READY", "rupture_5cp", false
    end

    -- 6. Eviscerate at 5 CP
    if sim.cp >= 5 then
        return RS.EVISCERATE, "READY", "eviscerate_5cp", false
    end

    -- 7. Default builder
    return RS.SINISTER_STRIKE, nil, "builder_ss", false
end
