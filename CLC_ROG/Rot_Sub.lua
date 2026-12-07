local addonName, ns = ...
if not ns.isRogue then return end

local Rot = ns.Rotation
local RS = Rot.Spells

local Sub = {}
Rot.engines.SUBTLETY = Sub

function Sub:PickNext(sim, slot)
    local sndCut = ns.db.sndRefresh or 2.5
    local rupMinTTD = ns.db.ruptureMinTTD or 12
    local exposeDuty = ns.db.exposeDuty and true or false
    local inDanceOrStealth = sim.isStealthed or (sim.shadowDanceRem > 0.1)

    -- 1. Stealth / Shadow Dance priority: off-GCD Premeditation + Ambush burst
    if inDanceOrStealth then
        if Rot.hasPremeditation and sim.premedCD <= 0.1 and sim.cp <= 3 then
            return RS.PREMEDITATION, "PROC", "dance_premed", false
        end
        -- Only drop out of Ambush spam at 5 CP (or if SnD is completely down)
        if sim.cp < 5 and (sim.sndRem > 0.1 or sim.cp == 0) and Rot.hasAmbush then
            return RS.AMBUSH, "PROC", "dance_ambush", false
        end
    end

    -- 2. Slice and Dice missing or critical
    if sim.cp >= 1 and (sim.sndRem <= 0.1 or sim.sndRem < sndCut) then
        return RS.SLICE_AND_DICE, "URGENT", "snd_critical", false
    end

    -- 3. Expose Armor Duty
    if exposeDuty and Rot:HasSufficientTTD(sim, 8) then
        if sim.cp >= 1 and (sim.eaRem <= 0.1 or sim.eaRem < 2.5) then
            return RS.EXPOSE_ARMOR, "URGENT", "expose_critical", false
        end
        if sim.cp >= 4 and sim.eaRem < 5.0 then
            return RS.EXPOSE_ARMOR, "READY", "expose_guard", false
        end
    end

    -- 4. Optional Major Boss Cooldown: off-GCD Shadow Dance when SnD & Rupture are healthy
    if ns.db.suggestMajorCDs and sim.inCombat and sim.isBoss and not inDanceOrStealth then
        if Rot.hasShadowDance and sim.shadowDanceCD <= 0.1
            and sim.sndRem > 7.0 and (sim.rupRem > 7.0 or not Rot:HasSufficientTTD(sim, rupMinTTD))
            and sim.energy >= 60 and sim.cp <= 3 then
            return RS.SHADOW_DANCE, "READY", "cd_shadow_dance", false
        end
    end

    -- 5. Finisher protection guard at 4-5 CP
    if sim.cp >= 4 and sim.sndRem < 5.0 then
        return RS.SLICE_AND_DICE, "READY", "snd_guard", false
    end

    -- 6. Rupture at 5 CP (core Subtlety PvE finisher when target will live for ticks)
    if sim.cp >= 5 and sim.rupRem <= 0.1 and Rot:HasSufficientTTD(sim, rupMinTTD) then
        return RS.RUPTURE, "READY", "rupture_5cp", false
    end

    -- 7. Eviscerate at 5 CP
    if sim.cp >= 5 then
        return RS.EVISCERATE, "READY", "eviscerate_5cp", false
    end

    -- 8. Maintain Hemorrhage debuff even when using Backstab as primary builder
    if ns.db.subBuilder == "BACKSTAB" and Rot.hasBackstab then
        if Rot.hasHemorrhage and sim.hemoRem <= 0.1 then
            return RS.HEMORRHAGE, "READY", "hemo_debuff_refresh", false
        end
        return RS.BACKSTAB, nil, "builder_backstab", false
    end

    -- 9. Default Subtlety builder: Hemorrhage (fallback to Sinister Strike if not talented)
    if Rot.hasHemorrhage then
        return RS.HEMORRHAGE, nil, "builder_hemo", false
    end
    return RS.SINISTER_STRIKE, nil, "builder_ss_fallback", false
end
