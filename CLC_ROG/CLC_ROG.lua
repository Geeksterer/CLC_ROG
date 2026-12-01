local ADDON_NAME = (...) or "CLC_ROG"
local ADDON_VERSION = GetAddOnMetadata(ADDON_NAME, "Version") or ""
local ADDON_AUTHOR  = GetAddOnMetadata(ADDON_NAME, "Author") or ""

local ICON_NONE  = "None"
local TRACK_ENGI = "Engineering Gloves"
local HANDS_SLOT = 10

----- Built-in Blizzard Fonts (WoW 3.3.5a) -----
local BLIZZARD_FONTS = {
	{ key = "Skurri",        name = "Skurri",        path = "Fonts\\SKURRI.TTF" },
	{ key = "FrizQuadrata",  name = "Friz Quadrata", path = "Fonts\\FRIZQT__.TTF" },
	{ key = "ArialNarrow",   name = "Arial Narrow",  path = "Fonts\\ARIALN.TTF" },
	{ key = "Morpheus",      name = "Morpheus",      path = "Fonts\\MORPHEUS.TTF" },
}

local FONT_BY_KEY = {}
local FONT_PREVIEW_OBJECTS = {}
for i = 1, #BLIZZARD_FONTS do
	local f = BLIZZARD_FONTS[i]
	FONT_BY_KEY[f.key] = f
	local fontObj = CreateFont("CLCROG_FontPreview_" .. f.key)
	fontObj:SetFont(f.path, 13, "")
	fontObj:SetTextColor(1, 1, 1)
	fontObj:SetJustifyH("LEFT")
	FONT_PREVIEW_OBJECTS[f.key] = fontObj
end

----- Spell Database (ID-backed so icons & names work across all specs) -----
local function BuildSpell(id)
	local name, _, icon = GetSpellInfo(id)
	return {
		id = id,
		name = name or "",
		icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
	}
end

local S = {
	-- Core Generators & Finishers
	SinisterStrike = BuildSpell(48638),
	Eviscerate     = BuildSpell(48668),
	SliceAndDice   = BuildSpell(6774),
	Rupture        = BuildSpell(48672),
	ExposeArmor    = BuildSpell(8647),
	Mutilate       = BuildSpell(48666),
	Envenom        = BuildSpell(57993),
	HungerForBlood = BuildSpell(51662),
	Hemorrhage     = BuildSpell(48660),
	Garrote        = BuildSpell(48676),
	DeadlyPoison   = BuildSpell(57970),

	-- Combat Cooldowns
	KillingSpree   = BuildSpell(51690),
	BladeFlurry    = BuildSpell(13877),
	AdrenalineRush = BuildSpell(13750),

	-- Assassination Cooldowns & Buffs
	ColdBlood      = BuildSpell(14177),
	Overkill       = BuildSpell(58427),

	-- Subtlety Cooldowns
	Preparation    = BuildSpell(14185),
	Shadowstep     = BuildSpell(36554),
	ShadowDance    = BuildSpell(51713),

	-- Shared Rogue Cooldowns
	Tricks         = BuildSpell(57934),
	Vanish         = BuildSpell(26889),
	Feint          = BuildSpell(48659),
	CloakOfShadows = BuildSpell(31224),
	Evasion        = BuildSpell(26669),
	Sprint         = BuildSpell(11305),
	Kick           = BuildSpell(1766),
	Dismantle      = BuildSpell(51722),
	Blind          = BuildSpell(2094),
	KidneyShot     = BuildSpell(8643),
	Stealth        = BuildSpell(1784),

	-- Engineering Gloves Buffs
	HyperspeedAccel = BuildSpell(54758),
}

-- Engineering Glove Tinker Enchant IDs (WotLK 3.3.5)
local ENGI_GLOVE_ENCHANTS = {
	[3604] = S.HyperspeedAccel.name, -- Hyperspeed Accelerators (12s haste buff, 60s CD)
	[3603] = false,                  -- Hand-Mounted Pyro Rocket (45s CD, no player buff)
}

-- Map spell name -> metadata for icon lookups
local SPELL_BY_NAME = {}
for _, data in pairs(S) do
	if data.name ~= "" then
		SPELL_BY_NAME[data.name] = data
	end
end

-- Spells tracked as pure player maintenance buffs (bright when down, timer when up)
local BUFF_MAINTENANCE = {
	[S.SliceAndDice.name]   = true,
	[S.HungerForBlood.name] = true,
}

-- Spells tracked as target maintenance debuffs
local DEBUFF_MAINTENANCE = {
	[S.ExposeArmor.name] = { playerOnly = false },
	[S.Rupture.name]     = { playerOnly = true },
	[S.Garrote.name]     = { playerOnly = true },
}

-- Cooldown spells that display an active player buff duration first before switching to cooldown
local ACTIVE_BUFF_MAP = {
	[S.KillingSpree.name]   = S.KillingSpree.name,
	[S.BladeFlurry.name]    = S.BladeFlurry.name,
	[S.AdrenalineRush.name] = S.AdrenalineRush.name,
	[S.ColdBlood.name]      = S.ColdBlood.name,
	[S.ShadowDance.name]    = S.ShadowDance.name,
	[S.Tricks.name]         = S.Tricks.name,
	[S.Vanish.name]         = S.Overkill.name, -- Shows 20s Overkill buff after Vanish
	[S.Feint.name]          = S.Feint.name,
	[S.CloakOfShadows.name] = S.CloakOfShadows.name,
	[S.Evasion.name]        = S.Evasion.name,
	[S.Sprint.name]         = S.Sprint.name,
	[S.Stealth.name]        = S.Stealth.name,
}

-- Raid-wide bleeds that satisfy Hunger for Blood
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
		if name then
			BLEED_NAMES[name] = true
		end
	end
end

----- Locals -----
local currentSpec = "combat"
local updateTimer = 0
local isRogue = false
local hasEngiGloves = false
local engiGloveBuffName = nil
local engiGloveTexture = nil
local spellbookTabs = {} -- Dynamically populated with all usable Rogue abilities for current spec
local optionsBuilt = false
local activeOptionsTab = 1

----- Main Frame (222 x 96: Energy top bar + 70x70 Priority + 70x70 Combo Points + 2x2 34x34 Timers) -----
local CLCROG = CreateFrame("Button", "CLCROG_MainFrame", UIParent)
CLCROG:SetWidth(222)
CLCROG:SetHeight(96)
CLCROG:SetFrameStrata("BACKGROUND")
CLCROG:SetBackdrop({
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	tile = false,
	tileSize = 1,
	edgeSize = 1,
	insets = { left = 0, right = 0, top = 0, bottom = 0 },
})
CLCROG:SetBackdropColor(0, 0, 0, 0.5)
CLCROG:SetBackdropBorderColor(0, 0, 0, 0)
CLCROG:RegisterForClicks("RightButtonUp")
CLCROG:EnableMouse(true)
CLCROG:SetMovable(true)
CLCROG:SetClampedToScreen(true)
_G["CLCROG"] = CLCROG

----- Utility Functions -----
local function GetSelectedFontEntry()
	local key = (CLCROG_Settings and CLCROG_Settings.Font) or "Skurri"
	return FONT_BY_KEY[key] or BLIZZARD_FONTS[1]
end

local function GetSelectedFontPath()
	return GetSelectedFontEntry().path
end

local function FormatTime(seconds)
	if seconds >= 3600 then
		return string.format("%dh", math.floor(seconds / 3600))
	elseif seconds >= 60 then
		return string.format("%dm", math.ceil(seconds / 60))
	else
		return tostring(math.ceil(seconds))
	end
end

local function OpenOptionsPanel()
	InterfaceOptionsFrame_OpenToCategory(CLCROG_OptionsPanel)
	InterfaceOptionsFrame_OpenToCategory(CLCROG_OptionsPanel)
end

local function GetActiveSpecKey()
	if currentSpec == "combat" or currentSpec == "assassination" or currentSpec == "subtlety" then
		return currentSpec
	end
	return "combat"
end

local function GetDefaultOuterCDs(specKey)
	if specKey == "assassination" then
		return {
			CD1_One = S.ColdBlood.name,
			CD1_Two = S.Vanish.name,
			CD2_One = S.Tricks.name,
			CD2_Two = S.Feint.name,
		}
	elseif specKey == "subtlety" then
		return {
			CD1_One = S.Preparation.name,
			CD1_Two = S.Shadowstep.name,
			CD2_One = S.Vanish.name,
			CD2_Two = S.Tricks.name,
		}
	else
		return {
			CD1_One = S.KillingSpree.name,
			CD1_Two = S.BladeFlurry.name,
			CD2_One = S.AdrenalineRush.name,
			CD2_Two = S.Tricks.name,
		}
	end
end

local function GetDefaultInnerTimers()
	return {
		T1 = S.SliceAndDice.name,
		T2 = S.CloakOfShadows.name,
		T3 = S.Dismantle.name,
		T4 = S.ExposeArmor.name,
	}
end

local function GetSpecCDTable()
	if not CLCROG_Settings or not CLCROG_Settings.CD then return nil end
	local key = GetActiveSpecKey()
	if type(CLCROG_Settings.CD[key]) ~= "table" then
		CLCROG_Settings.CD[key] = GetDefaultOuterCDs(key)
	end
	return CLCROG_Settings.CD[key]
end

local function GetSpecTimersTable()
	if not CLCROG_Settings then return nil end
	if type(CLCROG_Settings.TimersCfg) ~= "table" then
		CLCROG_Settings.TimersCfg = {}
	end
	local key = GetActiveSpecKey()
	if type(CLCROG_Settings.TimersCfg[key]) ~= "table" then
		CLCROG_Settings.TimersCfg[key] = GetDefaultInnerTimers()
	end
	return CLCROG_Settings.TimersCfg[key]
end

local function GetPlayerBuffRemaining(spellName)
	if not spellName or spellName == "" then return 0 end
	local name, _, _, _, _, _, expires = UnitBuff("player", spellName)
	if name and expires and expires > 0 then
		local rem = expires - GetTime()
		if rem > 0 then
			return rem
		end
	end
	return 0
end

local function GetTargetDebuffRemaining(spellName, playerOnly)
	local now = GetTime()
	for i = 1, 40 do
		local name, _, _, count, _, _, expires
		if playerOnly then
			name, _, _, count, _, _, expires = UnitDebuff("target", i, "PLAYER")
		else
			name, _, _, count, _, _, expires = UnitDebuff("target", i)
		end
		if not name then break end
		if name == spellName then
			local rem = (expires and expires > 0) and (expires - now) or 0
			return rem > 0 and rem or 0, count or 0
		end
	end
	return 0, 0
end

local function GetTargetDeadlyPoison()
	local now = GetTime()
	for i = 1, 40 do
		local name, _, _, count, _, _, expires = UnitDebuff("target", i, "PLAYER")
		if not name then break end
		if string.find(name, "^Deadly Poison") then
			local rem = (expires and expires > 0) and (expires - now) or 0
			return count or 1, rem > 0 and rem or 0
		end
	end
	return 0, 0
end

local function TargetHasAnyBleed()
	for i = 1, 40 do
		local name = UnitDebuff("target", i)
		if not name then break end
		if BLEED_NAMES[name] then
			return true
		end
	end
	return false
end

local function GetSpellEnergyCost(spellName)
	local _, _, _, cost = GetSpellInfo(spellName)
	return cost or 0
end

local function GetSpecIdleIcon()
	if currentSpec == "assassination" then
		return S.Mutilate.icon
	elseif currentSpec == "subtlety" and GetSpellTexture(S.Hemorrhage.name) then
		return S.Hemorrhage.icon
	end
	return S.SinisterStrike.icon
end

-- Check out-of-range state for Killing Spree (10yd enemy) and Tricks of the Trade (20yd friendly)
local function IsAbilityOutOfRange(spellName)
	if spellName == S.KillingSpree.name then
		if UnitCanAttack("player", "target") and not UnitIsDead("target") then
			return IsSpellInRange(S.KillingSpree.name, "target") == 0
		end
		return false
	elseif spellName == S.Tricks.name then
		local units = { "target", "focus", "targettarget" }
		for i = 1, #units do
			local u = units[i]
			if UnitExists(u) and UnitIsFriend("player", u) and (not UnitIsUnit("player", u)) and (not UnitIsDeadOrGhost(u)) then
				return IsSpellInRange(S.Tricks.name, u) == 0
			end
		end
		return false
	end
	return false
end

-- Dynamically scan Rogue spellbook tabs (Assassination, Combat, Subtlety) for all usable active abilities
local function ScanRogueSpellbook()
	spellbookTabs = {}
	local numTabs = GetNumSpellTabs() or 0
	for tab = 2, numTabs do
		local tabName, _, offset, numSpells = GetSpellTabInfo(tab)
		if tabName and offset and numSpells and numSpells > 0 then
			local seen = {}
			local list = {}
			for i = offset + 1, offset + numSpells do
				local spellName, spellRank = GetSpellName(i, BOOKTYPE_SPELL)
				if spellName and not seen[spellName] then
					local isPassive = IsPassiveSpell(i, BOOKTYPE_SPELL)
					if (not isPassive) and spellRank ~= "Passive" then
						seen[spellName] = true
						table.insert(list, spellName)
					end
				end
			end
			if #list > 0 then
				table.sort(list)
				table.insert(spellbookTabs, {
					name = tabName,
					spells = list,
				})
			end
		end
	end
end

local function RefreshEngineeringGloves()
	hasEngiGloves = false
	engiGloveBuffName = nil
	engiGloveTexture = nil

	local link = GetInventoryItemLink("player", HANDS_SLOT)
	if not link then return end

	local enchantID = tonumber(string.match(link, "item:%d+:(%d+)"))
	local _, _, enable = GetInventoryItemCooldown("player", HANDS_SLOT)

	if enchantID and ENGI_GLOVE_ENCHANTS[enchantID] ~= nil then
		hasEngiGloves = true
		engiGloveBuffName = ENGI_GLOVE_ENCHANTS[enchantID] or nil
		engiGloveTexture = GetInventoryItemTexture("player", HANDS_SLOT) or S.HyperspeedAccel.icon
	elseif enable == 1 then
		hasEngiGloves = true
		engiGloveBuffName = S.HyperspeedAccel.name
		engiGloveTexture = GetInventoryItemTexture("player", HANDS_SLOT) or S.HyperspeedAccel.icon
	end
end

----- Right-Click Quick Menu -----
local CLCROG_Menu = CreateFrame("Frame", "CLCROG_Menu", UIParent, "UIDropDownMenuTemplate")
CLCROG_Menu.displayMode = "MENU"
local menuInfo = {}

CLCROG_Menu.initialize = function(self, level)
	if not level or not CLCROG_Settings then return end
	wipe(menuInfo)
	if level == 1 then
		menuInfo.isTitle = 1
		menuInfo.text = "CLC Rogue"
		menuInfo.notCheckable = 1
		UIDropDownMenu_AddButton(menuInfo, level)

		wipe(menuInfo)
		menuInfo.text = "Lock Frame"
		menuInfo.checked = CLCROG_Settings.Locked
		menuInfo.func = function()
			CLCROG_Settings.Locked = not CLCROG_Settings.Locked
			CLCROG_OptionsRefresh()
		end
		UIDropDownMenu_AddButton(menuInfo, level)

		wipe(menuInfo)
		menuInfo.text = "Expose Armor Duty"
		menuInfo.checked = CLCROG_Settings.ExposeDuty
		menuInfo.func = function()
			CLCROG_Settings.ExposeDuty = not CLCROG_Settings.ExposeDuty
			CLCROG_OptionsRefresh()
		end
		UIDropDownMenu_AddButton(menuInfo, level)

		wipe(menuInfo)
		menuInfo.text = "Use Rupture (Combat)"
		menuInfo.checked = CLCROG_Settings.UseRupture
		menuInfo.func = function()
			CLCROG_Settings.UseRupture = not CLCROG_Settings.UseRupture
			CLCROG_OptionsRefresh()
		end
		UIDropDownMenu_AddButton(menuInfo, level)

		wipe(menuInfo)
		menuInfo.notCheckable = 1
		menuInfo.text = "Full Settings"
		menuInfo.func = function()
			OpenOptionsPanel()
		end
		UIDropDownMenu_AddButton(menuInfo, level)
	end
end

----- Drag Handlers (shared by main frame and cooldown wings when unlocked) -----
local function StartHUDDrag(button)
	if button == "LeftButton" and CLCROG_Settings and not CLCROG_Settings.Locked then
		CloseDropDownMenus()
		CLCROG:StartMoving()
	end
end

local function StopHUDDrag(button)
	if button == "LeftButton" and CLCROG_Settings and not CLCROG_Settings.Locked then
		CLCROG:StopMovingOrSizing()
		local point, _, relPoint, x, y = CLCROG:GetPoint()
		CLCROG_Settings.Point = point or "CENTER"
		CLCROG_Settings.RelPoint = relPoint or point or "CENTER"
		CLCROG_Settings.X = x or 0
		CLCROG_Settings.Y = y or -175
	end
end

CLCROG:SetScript("OnClick", function(self, button)
	if button == "RightButton" then
		ToggleDropDownMenu(1, nil, CLCROG_Menu, "cursor", 0, 0)
	end
end)

CLCROG:SetScript("OnMouseDown", function(self, button)
	StartHUDDrag(button)
end)

CLCROG:SetScript("OnMouseUp", function(self, button)
	StopHUDDrag(button)
end)

----- Raised Glass Button Builder (thin border + bevel + glass highlight) -----
local function CreateGlassButton(parent, size, isIconButton, timerFontSize, countFontSize)
	local frame = CreateFrame("Frame", nil, parent)
	frame:SetWidth(size)
	frame:SetHeight(size)
	frame:SetFrameStrata("BACKGROUND")
	frame:SetBackdrop({
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		tile = false,
		tileSize = 1,
		edgeSize = 1,
		insets = { left = 1, right = 1, top = 1, bottom = 1 },
	})
	frame:SetBackdropColor(0.04, 0.04, 0.05, 0.94)
	frame:SetBackdropBorderColor(0.04, 0.04, 0.05, 1.0)

	if isIconButton then
		frame.Icon = frame:CreateTexture(nil, "ARTWORK")
		frame.Icon:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
		frame.Icon:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
		frame.Icon:SetTexCoord(0.04, 0.96, 0.04, 0.96)
	else
		frame.BaseGrad = frame:CreateTexture(nil, "ARTWORK")
		frame.BaseGrad:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
		frame.BaseGrad:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
		frame.BaseGrad:SetTexture(1, 1, 1, 1)
		frame.BaseGrad:SetGradientAlpha("VERTICAL", 0.02, 0.02, 0.03, 0.97, 0.11, 0.12, 0.15, 0.97)
	end

	-- Raised glass sheen across top half
	frame.Gloss = frame:CreateTexture(nil, "OVERLAY")
	frame.Gloss:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
	frame.Gloss:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
	frame.Gloss:SetHeight(math.max(6, math.floor((size - 4) * 0.46)))
	frame.Gloss:SetTexture(1, 1, 1, 1)
	frame.Gloss:SetGradientAlpha("VERTICAL", 1, 1, 1, 0.03, 1, 1, 1, 0.28)

	-- Subtle inner bottom glass reflection
	frame.BottomGlow = frame:CreateTexture(nil, "OVERLAY")
	frame.BottomGlow:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 2, 2)
	frame.BottomGlow:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
	frame.BottomGlow:SetHeight(1)
	frame.BottomGlow:SetTexture(1, 1, 1, 0.14)

	-- Thin crisp raised button bevel border (light top/left, dark bottom/right)
	frame.BevelTop = frame:CreateTexture(nil, "OVERLAY")
	frame.BevelTop:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
	frame.BevelTop:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
	frame.BevelTop:SetHeight(1)
	frame.BevelTop:SetTexture(0.86, 0.89, 0.94, 0.72)

	frame.BevelLeft = frame:CreateTexture(nil, "OVERLAY")
	frame.BevelLeft:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
	frame.BevelLeft:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
	frame.BevelLeft:SetWidth(1)
	frame.BevelLeft:SetTexture(0.76, 0.79, 0.84, 0.56)

	frame.BevelBottom = frame:CreateTexture(nil, "OVERLAY")
	frame.BevelBottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
	frame.BevelBottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
	frame.BevelBottom:SetHeight(1)
	frame.BevelBottom:SetTexture(0.0, 0.0, 0.0, 0.78)

	frame.BevelRight = frame:CreateTexture(nil, "OVERLAY")
	frame.BevelRight:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
	frame.BevelRight:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
	frame.BevelRight:SetWidth(1)
	frame.BevelRight:SetTexture(0.0, 0.0, 0.0, 0.68)

	-- Separate overlay frame so timers & numbers always render cleanly above the glass sheen
	frame.Overlay = CreateFrame("Frame", nil, frame)
	frame.Overlay:SetAllPoints(frame)
	frame.Overlay:SetFrameLevel(frame:GetFrameLevel() + 2)

	if isIconButton then
		frame.TimerFontSize = timerFontSize or 18
		frame.CountFontSize = countFontSize or 10

		frame.Time = frame.Overlay:CreateFontString(nil, "OVERLAY")
		frame.Time:SetPoint("CENTER", frame.Overlay, "CENTER", 0, 0)
		frame.Time:SetJustifyH("CENTER")
		frame.Time:SetFont(GetSelectedFontPath(), frame.TimerFontSize, "THICKOUTLINE")
		frame.Time:SetTextColor(1.0, 0.90, 0.0)

		frame.Count = frame.Overlay:CreateFontString(nil, "OVERLAY")
		frame.Count:SetPoint("BOTTOMRIGHT", frame.Overlay, "BOTTOMRIGHT", -2, 2)
		frame.Count:SetJustifyH("RIGHT")
		frame.Count:SetFont(GetSelectedFontPath(), frame.CountFontSize, "OUTLINE")
	end

	return frame
end

local function ResetButtonBevel(frame)
	frame.BevelTop:SetTexture(0.86, 0.89, 0.94, 0.72)
	frame.BevelLeft:SetTexture(0.76, 0.79, 0.84, 0.56)
end

----- UI Frame Construction -----

-- Unlocked Helper Label (shown below frame only while unlocked)
CLCROG.UnlockHint = CLCROG:CreateFontString(nil, "OVERLAY")
CLCROG.UnlockHint:SetPoint("TOP", CLCROG, "BOTTOM", 0, -2)
CLCROG.UnlockHint:SetJustifyH("CENTER")
CLCROG.UnlockHint:SetFont(GetSelectedFontPath(), 10, "OUTLINE")
CLCROG.UnlockHint:SetTextColor(0.25, 1.0, 0.40)
CLCROG.UnlockHint:SetText("UNLOCKED - Drag to move")

-- Top GCD Bar (222 x 2)
CLCROG.GCD = CreateFrame("StatusBar", nil, CLCROG)
CLCROG.GCD:SetWidth(222)
CLCROG.GCD:SetHeight(2)
CLCROG.GCD:SetFrameStrata("BACKGROUND")
CLCROG.GCD:SetPoint("TOPLEFT", CLCROG, "TOPLEFT", 0, 0)
CLCROG.GCD:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
CLCROG.GCD:SetStatusBarColor(1.0, 0.78, 0.0)
CLCROG.GCD:SetMinMaxValues(0, 1)
CLCROG.GCD:Hide()

-- Full-Width Top Energy Bar (216 x 18) with thin border & glass gloss
CLCROG.Energy = CreateFrame("StatusBar", nil, CLCROG)
CLCROG.Energy:SetWidth(216)
CLCROG.Energy:SetHeight(18)
CLCROG.Energy:SetFrameStrata("BACKGROUND")
CLCROG.Energy:SetPoint("TOPLEFT", CLCROG, "TOPLEFT", 3, -3)
CLCROG.Energy:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
CLCROG.Energy:SetStatusBarColor(0.95, 0.80, 0.10)
CLCROG.Energy:SetBackdrop({
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	tile = false,
	tileSize = 1,
	edgeSize = 1,
	insets = { left = 1, right = 1, top = 1, bottom = 1 },
})
CLCROG.Energy:SetBackdropColor(0.06, 0.06, 0.07, 0.90)
CLCROG.Energy:SetBackdropBorderColor(0.35, 0.35, 0.38, 0.85)

CLCROG.Energy.Gloss = CLCROG.Energy:CreateTexture(nil, "OVERLAY")
CLCROG.Energy.Gloss:SetPoint("TOPLEFT", CLCROG.Energy, "TOPLEFT", 1, -1)
CLCROG.Energy.Gloss:SetPoint("TOPRIGHT", CLCROG.Energy, "TOPRIGHT", -1, -1)
CLCROG.Energy.Gloss:SetHeight(8)
CLCROG.Energy.Gloss:SetTexture(1, 1, 1, 1)
CLCROG.Energy.Gloss:SetGradientAlpha("VERTICAL", 1, 1, 1, 0.02, 1, 1, 1, 0.22)

CLCROG.Energy.Overlay = CreateFrame("Frame", nil, CLCROG.Energy)
CLCROG.Energy.Overlay:SetAllPoints(CLCROG.Energy)
CLCROG.Energy.Overlay:SetFrameLevel(CLCROG.Energy:GetFrameLevel() + 2)

CLCROG.Energy.Text = CLCROG.Energy.Overlay:CreateFontString(nil, "OVERLAY")
CLCROG.Energy.Text:SetPoint("CENTER", CLCROG.Energy.Overlay, "CENTER", 0, 0)
CLCROG.Energy.Text:SetJustifyH("CENTER")
CLCROG.Energy.Text:SetFont(GetSelectedFontPath(), 13, "OUTLINE")
CLCROG.Energy.Text:SetTextColor(1, 1, 1)

-- Bottom-Left Priority Queue Button (70 x 70 square)
CLCROG.PriorityFrame = CreateGlassButton(CLCROG, 70, true, 18, 11)
CLCROG.PriorityFrame:SetPoint("BOTTOMLEFT", CLCROG, "BOTTOMLEFT", 3, 3)
CLCROG.Icon = CLCROG.PriorityFrame.Icon

CLCROG.PoolText = CLCROG.PriorityFrame.Overlay:CreateFontString(nil, "OVERLAY")
CLCROG.PoolText:SetPoint("CENTER", CLCROG.PriorityFrame.Overlay, "CENTER", 0, 0)
CLCROG.PoolText:SetFont(GetSelectedFontPath(), 18, "THICKOUTLINE")
CLCROG.PoolText:SetTextColor(1.0, 0.90, 0.0)
CLCROG.PoolText:SetText("")

-- Combo Points Button (70 x 70 square, right next to Priority Queue and exact same size)
CLCROG.CPBox = CreateGlassButton(CLCROG, 70, false)
CLCROG.CPBox:SetPoint("LEFT", CLCROG.PriorityFrame, "RIGHT", 3, 0)

-- Subtle warm inner highlight used at 5 CP
CLCROG.CPBox.MaxGlow = CLCROG.CPBox:CreateTexture(nil, "ARTWORK")
CLCROG.CPBox.MaxGlow:SetPoint("TOPLEFT", CLCROG.CPBox, "TOPLEFT", 2, -2)
CLCROG.CPBox.MaxGlow:SetPoint("BOTTOMRIGHT", CLCROG.CPBox, "BOTTOMRIGHT", -2, 2)
CLCROG.CPBox.MaxGlow:SetTexture(1.0, 0.85, 0.10, 0.14)
CLCROG.CPBox.MaxGlow:Hide()

-- Scaled text frame breaks WoW 3.3.5's 32pt font size cap so the digit fills the 70x70 box cleanly
CLCROG.CPTextFrame = CreateFrame("Frame", nil, CLCROG.CPBox.Overlay)
CLCROG.CPTextFrame:SetWidth(36)
CLCROG.CPTextFrame:SetHeight(36)
CLCROG.CPTextFrame:SetPoint("CENTER", CLCROG.CPBox.Overlay, "CENTER", 0, 0)
CLCROG.CPTextFrame:SetScale(1.85)

CLCROG.CPText = CLCROG.CPTextFrame:CreateFontString(nil, "OVERLAY")
CLCROG.CPText:SetPoint("CENTER", CLCROG.CPTextFrame, "CENTER", 0, -1)
CLCROG.CPText:SetJustifyH("CENTER")
CLCROG.CPText:SetFont(GetSelectedFontPath(), 32, "THICKOUTLINE")
CLCROG.CPText:SetText("0")

-- Bottom-Right 2x2 Tracking Buttons (each 34 x 34 square, 18pt bold yellow timers)
CLCROG.Timer1 = CreateGlassButton(CLCROG, 34, true, 18, 10)
CLCROG.Timer1:SetPoint("TOPLEFT", CLCROG.CPBox, "TOPRIGHT", 3, 0)

CLCROG.Timer2 = CreateGlassButton(CLCROG, 34, true, 18, 10)
CLCROG.Timer2:SetPoint("LEFT", CLCROG.Timer1, "RIGHT", 2, 0)

CLCROG.Timer3 = CreateGlassButton(CLCROG, 34, true, 18, 10)
CLCROG.Timer3:SetPoint("TOP", CLCROG.Timer1, "BOTTOM", 0, -2)

CLCROG.Timer4 = CreateGlassButton(CLCROG, 34, true, 18, 10)
CLCROG.Timer4:SetPoint("LEFT", CLCROG.Timer3, "RIGHT", 2, 0)

-- Left Cooldown Wing (48 x 96 holding two 44 x 44 raised glass buttons, 18pt bold yellow timers)
CLCROG.CD1 = CreateFrame("Button", nil, CLCROG)
CLCROG.CD1:SetWidth(48)
CLCROG.CD1:SetHeight(96)
CLCROG.CD1:SetFrameStrata("BACKGROUND")
CLCROG.CD1:SetBackdrop({
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	tile = false,
	tileSize = 1,
	insets = { left = 0, right = 0, top = 0, bottom = 0 },
})
CLCROG.CD1:SetBackdropColor(0, 0, 0, 0.5)
CLCROG.CD1:SetPoint("TOPRIGHT", CLCROG, "TOPLEFT", 0, 0)
CLCROG.CD1:RegisterForClicks("RightButtonUp")
CLCROG.CD1:SetScript("OnMouseDown", function(self, button) StartHUDDrag(button) end)
CLCROG.CD1:SetScript("OnMouseUp", function(self, button) StopHUDDrag(button) end)
CLCROG.CD1:SetScript("OnClick", function(self, button)
	if button == "RightButton" then
		ToggleDropDownMenu(1, nil, CLCROG_Menu, "cursor", 0, 0)
	end
end)

CLCROG.CD1.One = CreateGlassButton(CLCROG.CD1, 44, true, 18, 11)
CLCROG.CD1.One:SetPoint("TOP", CLCROG.CD1, "TOP", 0, -3)
CLCROG.CD1.Two = CreateGlassButton(CLCROG.CD1, 44, true, 18, 11)
CLCROG.CD1.Two:SetPoint("TOP", CLCROG.CD1.One, "BOTTOM", 0, -2)

-- Right Cooldown Wing (48 x 96 holding two 44 x 44 raised glass buttons, 18pt bold yellow timers)
CLCROG.CD2 = CreateFrame("Button", nil, CLCROG)
CLCROG.CD2:SetWidth(48)
CLCROG.CD2:SetHeight(96)
CLCROG.CD2:SetFrameStrata("BACKGROUND")
CLCROG.CD2:SetBackdrop({
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	tile = false,
	tileSize = 1,
	insets = { left = 0, right = 0, top = 0, bottom = 0 },
})
CLCROG.CD2:SetBackdropColor(0, 0, 0, 0.5)
CLCROG.CD2:SetPoint("TOPLEFT", CLCROG, "TOPRIGHT", 0, 0)
CLCROG.CD2:RegisterForClicks("RightButtonUp")
CLCROG.CD2:SetScript("OnMouseDown", function(self, button) StartHUDDrag(button) end)
CLCROG.CD2:SetScript("OnMouseUp", function(self, button) StopHUDDrag(button) end)
CLCROG.CD2:SetScript("OnClick", function(self, button)
	if button == "RightButton" then
		ToggleDropDownMenu(1, nil, CLCROG_Menu, "cursor", 0, 0)
	end
end)

CLCROG.CD2.One = CreateGlassButton(CLCROG.CD2, 44, true, 18, 11)
CLCROG.CD2.One:SetPoint("TOP", CLCROG.CD2, "TOP", 0, -3)
CLCROG.CD2.Two = CreateGlassButton(CLCROG.CD2, 44, true, 18, 11)
CLCROG.CD2.Two:SetPoint("TOP", CLCROG.CD2.One, "BOTTOM", 0, -2)

-- Target Cast Bar (222 x 16)
CLCROG.TargetCast = CreateFrame("StatusBar", nil, CLCROG)
CLCROG.TargetCast:SetWidth(222)
CLCROG.TargetCast:SetHeight(16)
CLCROG.TargetCast:SetFrameStrata("HIGH")
CLCROG.TargetCast:SetPoint("BOTTOM", CLCROG, "TOP", 0, 2)
CLCROG.TargetCast:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
CLCROG.TargetCast:SetStatusBarColor(1.0, 0.78, 0.0)
CLCROG.TargetCast:SetBackdrop({
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	tile = false,
	tileSize = 1,
	insets = { left = -1, right = -1, top = -1, bottom = -1 },
})
CLCROG.TargetCast:SetBackdropColor(0, 0, 0, 0.65)

CLCROG.TargetCast.Name = CLCROG.TargetCast:CreateFontString(nil, "OVERLAY")
CLCROG.TargetCast.Name:SetPoint("LEFT", CLCROG.TargetCast, "LEFT", 4, 0)
CLCROG.TargetCast.Name:SetJustifyH("LEFT")
CLCROG.TargetCast.Name:SetFont(GetSelectedFontPath(), 10, "OUTLINE")

CLCROG.TargetCast.Time = CLCROG.TargetCast:CreateFontString(nil, "OVERLAY")
CLCROG.TargetCast.Time:SetPoint("RIGHT", CLCROG.TargetCast, "RIGHT", -4, 0)
CLCROG.TargetCast.Time:SetJustifyH("RIGHT")
CLCROG.TargetCast.Time:SetFont(GetSelectedFontPath(), 10, "OUTLINE")

local ALL_ICON_BUTTONS = {
	CLCROG.PriorityFrame,
	CLCROG.Timer1, CLCROG.Timer2, CLCROG.Timer3, CLCROG.Timer4,
	CLCROG.CD1.One, CLCROG.CD1.Two, CLCROG.CD2.One, CLCROG.CD2.Two,
}

local function ApplySelectedFont()
	local path = GetSelectedFontPath()
	CLCROG.CPText:SetFont(path, 32, "THICKOUTLINE")
	CLCROG.PoolText:SetFont(path, 18, "THICKOUTLINE")
	CLCROG.Energy.Text:SetFont(path, 13, "OUTLINE")
	CLCROG.TargetCast.Name:SetFont(path, 10, "OUTLINE")
	CLCROG.TargetCast.Time:SetFont(path, 10, "OUTLINE")
	CLCROG.UnlockHint:SetFont(path, 10, "OUTLINE")

	for i = 1, #ALL_ICON_BUTTONS do
		local btn = ALL_ICON_BUTTONS[i]
		if btn.Time then
			btn.Time:SetFont(path, btn.TimerFontSize or 18, "THICKOUTLINE")
		end
		if btn.Count then
			btn.Count:SetFont(path, btn.CountFontSize or 10, "OUTLINE")
		end
	end

	-- Preview the active font on the Font dropdown label itself
	if CLCROG_OptionsPanel_FontDD then
		local ddText = _G[CLCROG_OptionsPanel_FontDD:GetName() .. "Text"]
		if ddText then
			ddText:SetFont(path, 12, "")
		end
	end
end

----- Minimap Button (Killing Spree Icon) -----
local CLCROG_Minimap = CreateFrame("Button", "CLCROG_MinimapButton", Minimap)
CLCROG_Minimap:SetWidth(31)
CLCROG_Minimap:SetHeight(31)
CLCROG_Minimap:SetFrameStrata("MEDIUM")
CLCROG_Minimap:SetFrameLevel(8)
CLCROG_Minimap:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
CLCROG_Minimap:RegisterForClicks("LeftButtonUp", "RightButtonUp")
CLCROG_Minimap:RegisterForDrag("LeftButton")

local mmBg = CLCROG_Minimap:CreateTexture(nil, "BACKGROUND")
mmBg:SetWidth(20)
mmBg:SetHeight(20)
mmBg:SetPoint("CENTER", CLCROG_Minimap, "CENTER", 0, 0)
mmBg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

local mmIcon = CLCROG_Minimap:CreateTexture(nil, "ARTWORK")
mmIcon:SetWidth(18)
mmIcon:SetHeight(18)
mmIcon:SetPoint("CENTER", CLCROG_Minimap, "CENTER", 0, 1)
mmIcon:SetTexture(S.KillingSpree.icon)
mmIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

local mmBorder = CLCROG_Minimap:CreateTexture(nil, "OVERLAY")
mmBorder:SetWidth(53)
mmBorder:SetHeight(53)
mmBorder:SetPoint("TOPLEFT", CLCROG_Minimap, "TOPLEFT", 0, 0)
mmBorder:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

local function UpdateMinimapPosition()
	if not CLCROG_Settings then return end
	local angle = math.rad(CLCROG_Settings.MinimapAngle or 220)
	local radius = 80
	CLCROG_Minimap:ClearAllPoints()
	CLCROG_Minimap:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
	if CLCROG_Settings.MinimapShow then
		CLCROG_Minimap:Show()
	else
		CLCROG_Minimap:Hide()
	end
end

CLCROG_Minimap:SetScript("OnDragStart", function(self)
	self:SetScript("OnUpdate", function()
		local mx, my = Minimap:GetCenter()
		local cx, cy = GetCursorPosition()
		local scale = Minimap:GetEffectiveScale()
		cx, cy = cx / scale, cy / scale
		CLCROG_Settings.MinimapAngle = math.deg(math.atan2(cy - my, cx - mx))
		UpdateMinimapPosition()
	end)
end)

CLCROG_Minimap:SetScript("OnDragStop", function(self)
	self:SetScript("OnUpdate", nil)
end)

CLCROG_Minimap:SetScript("OnClick", function(self, button)
	if button == "RightButton" then
		ToggleDropDownMenu(1, nil, CLCROG_Menu, self, 0, 0)
	else
		OpenOptionsPanel()
	end
end)

CLCROG_Minimap:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	local header = "CLC Rogue"
	if ADDON_VERSION ~= "" then
		header = header .. " v" .. ADDON_VERSION
	end
	GameTooltip:AddLine(header, 1.0, 0.82, 0.0)
	if ADDON_AUTHOR ~= "" then
		GameTooltip:AddLine("by " .. ADDON_AUTHOR, 0.8, 0.8, 0.8)
	end
	local specLabel = (currentSpec == "combat" and "Combat")
		or (currentSpec == "assassination" and "Assassination")
		or (currentSpec == "subtlety" and "Subtlety")
		or "Unknown"
	GameTooltip:AddLine("Spec: " .. specLabel, 0.8, 0.8, 0.8)
	if CLCROG_Settings and CLCROG_Settings.Locked then
		GameTooltip:AddLine("HUD: Locked", 0.7, 0.7, 0.7)
	else
		GameTooltip:AddLine("HUD: Unlocked (Drag to move)", 0.25, 1.0, 0.40)
	end
	GameTooltip:AddLine("Left-Click: Open Options", 1, 1, 1)
	GameTooltip:AddLine("Right-Click: Quick Menu (Lock/Unlock)", 1, 1, 1)
	GameTooltip:AddLine("Drag: Move Minimap Button", 0.7, 0.7, 0.7)
	GameTooltip:Show()
end)

CLCROG_Minimap:SetScript("OnLeave", function()
	GameTooltip:Hide()
end)

----- Tabbed Options Panel Builder (General Options + Abilities) -----
local generalPage, abilitiesPage, tabBtnGeneral, tabBtnAbilities

local function StyleTabButton(btn, isActive)
	if isActive then
		btn:SetBackdropColor(0.18, 0.19, 0.23, 0.95)
		btn:SetBackdropBorderColor(0.85, 0.72, 0.20, 0.95)
		btn.Label:SetTextColor(1.0, 0.88, 0.15)
	else
		btn:SetBackdropColor(0.08, 0.08, 0.10, 0.80)
		btn:SetBackdropBorderColor(0.35, 0.35, 0.40, 0.80)
		btn.Label:SetTextColor(0.75, 0.75, 0.78)
	end
end

local function SelectOptionsTab(tabIndex)
	activeOptionsTab = tabIndex
	if not generalPage or not abilitiesPage then return end
	CloseDropDownMenus()

	if tabIndex == 1 then
		generalPage:Show()
		abilitiesPage:Hide()
		StyleTabButton(tabBtnGeneral, true)
		StyleTabButton(tabBtnAbilities, false)
	else
		generalPage:Hide()
		abilitiesPage:Show()
		StyleTabButton(tabBtnGeneral, false)
		StyleTabButton(tabBtnAbilities, true)
	end
end

local function CreateOptionsTabButton(parent, name, labelText, width)
	local btn = CreateFrame("Button", name, parent)
	btn:SetWidth(width)
	btn:SetHeight(24)
	btn:SetBackdrop({
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		tile = false,
		tileSize = 1,
		edgeSize = 1,
		insets = { left = 1, right = 1, top = 1, bottom = 1 },
	})
	btn.Label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	btn.Label:SetPoint("CENTER", btn, "CENTER", 0, 0)
	btn.Label:SetText(labelText)
	return btn
end

local function CreateLabeledDropdown(parent, name, labelText, width)
	local dd = CreateFrame("Frame", name, parent, "UIDropDownMenuTemplate")
	UIDropDownMenu_SetWidth(dd, width or 150)
	local lbl = dd:CreateFontString(name .. "Label", "ARTWORK", "GameFontHighlight")
	lbl:SetPoint("BOTTOMLEFT", dd, "TOPLEFT", 20, 2)
	lbl:SetText(labelText)
	return dd
end

local function BuildTabbedOptionsUI()
	if optionsBuilt or not CLCROG_OptionsPanel then return end
	optionsBuilt = true

	local panel = CLCROG_OptionsPanel

	-- Tab Buttons under header
	tabBtnGeneral = CreateOptionsTabButton(panel, "CLCROG_TabGeneral", "General Options", 130)
	tabBtnGeneral:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -42)
	tabBtnGeneral:SetScript("OnClick", function() SelectOptionsTab(1) end)

	tabBtnAbilities = CreateOptionsTabButton(panel, "CLCROG_TabAbilities", "Abilities", 110)
	tabBtnAbilities:SetPoint("LEFT", tabBtnGeneral, "RIGHT", 6, 0)
	tabBtnAbilities:SetScript("OnClick", function() SelectOptionsTab(2) end)

	local tabLine = panel:CreateTexture(nil, "ARTWORK")
	tabLine:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -68)
	tabLine:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -68)
	tabLine:SetHeight(1)
	tabLine:SetTexture(0.45, 0.45, 0.50, 0.70)

	-- Tab 1 Container: General Options
	generalPage = CreateFrame("Frame", "CLCROG_GeneralPage", panel)
	generalPage:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -74)
	generalPage:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -16, 46)

	-- Tab 2 Container: Abilities
	abilitiesPage = CreateFrame("Frame", "CLCROG_AbilitiesPage", panel)
	abilitiesPage:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -74)
	abilitiesPage:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -16, 46)

	-- Hide unused Visibility dropdown from original XML
	if CLCROG_OptionsPanel_ViewDD then
		CLCROG_OptionsPanel_ViewDD:Hide()
	end

	-- Reparent General controls onto General Options page
	local generalLeft = {
		{ frame = CLCROG_OptionsPanel_Castbar,    y = -6 },
		{ frame = CLCROG_OptionsPanel_Priority,   y = -32 },
		{ frame = CLCROG_OptionsPanel_GCD,        y = -58 },
		{ frame = CLCROG_OptionsPanel_CP,         y = -84 },
		{ frame = CLCROG_OptionsPanel_Energy,     y = -110 },
		{ frame = CLCROG_OptionsPanel_Timers,     y = -136 },
		{ frame = CLCROG_OptionsPanel_UseRupture, y = -174 },
		{ frame = CLCROG_OptionsPanel_ExposeDuty, y = -200 },
	}
	for i = 1, #generalLeft do
		local entry = generalLeft[i]
		if entry.frame then
			entry.frame:SetParent(generalPage)
			entry.frame:ClearAllPoints()
			entry.frame:SetPoint("TOPLEFT", generalPage, "TOPLEFT", 0, entry.y)
		end
	end

	if CLCROG_OptionsPanel_Locked then
		CLCROG_OptionsPanel_Locked:SetParent(generalPage)
		CLCROG_OptionsPanel_Locked:ClearAllPoints()
		CLCROG_OptionsPanel_Locked:SetPoint("TOPLEFT", generalPage, "TOPLEFT", 265, -6)
	end
	if CLCROG_OptionsPanel_MinimapShow then
		CLCROG_OptionsPanel_MinimapShow:SetParent(generalPage)
		CLCROG_OptionsPanel_MinimapShow:ClearAllPoints()
		CLCROG_OptionsPanel_MinimapShow:SetPoint("TOPLEFT", generalPage, "TOPLEFT", 265, -32)
	end

	-- Font Dropdown (with live Blizzard font preview) on General Options page
	local fontDD = CreateLabeledDropdown(generalPage, "CLCROG_OptionsPanel_FontDD", "Addon Font", 150)
	fontDD:SetPoint("TOPLEFT", generalPage, "TOPLEFT", 250, -82)

	if CLCROG_OptionsPanel_Scale then
		CLCROG_OptionsPanel_Scale:SetParent(generalPage)
		CLCROG_OptionsPanel_Scale:ClearAllPoints()
		CLCROG_OptionsPanel_Scale:SetPoint("TOPLEFT", generalPage, "TOPLEFT", 274, -132)
	end
	if CLCROG_OptionsPanel_Trans then
		CLCROG_OptionsPanel_Trans:SetParent(generalPage)
		CLCROG_OptionsPanel_Trans:ClearAllPoints()
		CLCROG_OptionsPanel_Trans:SetPoint("TOPLEFT", generalPage, "TOPLEFT", 274, -164)
	end

	-- Reparent Outer Cooldown Wing controls onto Abilities page
	local outerHeader = abilitiesPage:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	outerHeader:SetPoint("TOPLEFT", abilitiesPage, "TOPLEFT", 0, -4)
	outerHeader:SetText("Outer Cooldown Wings (Saved Per Spec)")

	if CLCROG_OptionsPanel_CD1 then
		CLCROG_OptionsPanel_CD1:SetParent(abilitiesPage)
		CLCROG_OptionsPanel_CD1:ClearAllPoints()
		CLCROG_OptionsPanel_CD1:SetPoint("TOPLEFT", abilitiesPage, "TOPLEFT", 0, -24)
	end
	if CLCROG_OptionsPanel_CD1_One then
		CLCROG_OptionsPanel_CD1_One:SetParent(abilitiesPage)
		CLCROG_OptionsPanel_CD1_One:ClearAllPoints()
		CLCROG_OptionsPanel_CD1_One:SetPoint("TOPLEFT", abilitiesPage, "TOPLEFT", -15, -68)
		UIDropDownMenu_SetWidth(CLCROG_OptionsPanel_CD1_One, 155)
	end
	if CLCROG_OptionsPanel_CD1_Two then
		CLCROG_OptionsPanel_CD1_Two:SetParent(abilitiesPage)
		CLCROG_OptionsPanel_CD1_Two:ClearAllPoints()
		CLCROG_OptionsPanel_CD1_Two:SetPoint("TOPLEFT", abilitiesPage, "TOPLEFT", -15, -116)
		UIDropDownMenu_SetWidth(CLCROG_OptionsPanel_CD1_Two, 155)
	end

	if CLCROG_OptionsPanel_CD2 then
		CLCROG_OptionsPanel_CD2:SetParent(abilitiesPage)
		CLCROG_OptionsPanel_CD2:ClearAllPoints()
		CLCROG_OptionsPanel_CD2:SetPoint("TOPLEFT", abilitiesPage, "TOPLEFT", 230, -24)
	end
	if CLCROG_OptionsPanel_CD2_One then
		CLCROG_OptionsPanel_CD2_One:SetParent(abilitiesPage)
		CLCROG_OptionsPanel_CD2_One:ClearAllPoints()
		CLCROG_OptionsPanel_CD2_One:SetPoint("TOPLEFT", abilitiesPage, "TOPLEFT", 215, -68)
		UIDropDownMenu_SetWidth(CLCROG_OptionsPanel_CD2_One, 155)
	end
	if CLCROG_OptionsPanel_CD2_Two then
		CLCROG_OptionsPanel_CD2_Two:SetParent(abilitiesPage)
		CLCROG_OptionsPanel_CD2_Two:ClearAllPoints()
		CLCROG_OptionsPanel_CD2_Two:SetPoint("TOPLEFT", abilitiesPage, "TOPLEFT", 215, -116)
		UIDropDownMenu_SetWidth(CLCROG_OptionsPanel_CD2_Two, 155)
	end

	-- Divider between Outer Wings and Inner 2x2 Tracking Buttons
	local midLine = abilitiesPage:CreateTexture(nil, "ARTWORK")
	midLine:SetPoint("TOPLEFT", abilitiesPage, "TOPLEFT", 0, -158)
	midLine:SetPoint("TOPRIGHT", abilitiesPage, "TOPRIGHT", 0, -158)
	midLine:SetHeight(1)
	midLine:SetTexture(0.40, 0.40, 0.45, 0.55)

	-- Inner 2x2 Tracking Dropdowns (4 buttons)
	local innerHeader = abilitiesPage:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	innerHeader:SetPoint("TOPLEFT", abilitiesPage, "TOPLEFT", 0, -168)
	innerHeader:SetText("Inner Tracking Buttons - 2x2 Grid (Saved Per Spec)")

	local t1DD = CreateLabeledDropdown(abilitiesPage, "CLCROG_OptionsPanel_T1", "Top-Left Slot", 155)
	t1DD:SetPoint("TOPLEFT", abilitiesPage, "TOPLEFT", -15, -206)

	local t2DD = CreateLabeledDropdown(abilitiesPage, "CLCROG_OptionsPanel_T2", "Top-Right Slot", 155)
	t2DD:SetPoint("TOPLEFT", abilitiesPage, "TOPLEFT", 215, -206)

	local t3DD = CreateLabeledDropdown(abilitiesPage, "CLCROG_OptionsPanel_T3", "Bottom-Left Slot", 155)
	t3DD:SetPoint("TOPLEFT", abilitiesPage, "TOPLEFT", -15, -254)

	local t4DD = CreateLabeledDropdown(abilitiesPage, "CLCROG_OptionsPanel_T4", "Bottom-Right Slot", 155)
	t4DD:SetPoint("TOPLEFT", abilitiesPage, "TOPLEFT", 215, -254)

	SelectOptionsTab(1)
end

local function ApplyOptionsPanelMetadata()
	if not CLCROG_OptionsPanel then return end

	if CLCROG_OptionsPanel_Title then
		if ADDON_AUTHOR ~= "" then
			CLCROG_OptionsPanel_Title:SetText("CLC Rogue by " .. ADDON_AUTHOR)
		else
			CLCROG_OptionsPanel_Title:SetText("CLC Rogue")
		end
	end

	-- Update bottom-right Author & Version labels directly from the TOC file
	local regions = { CLCROG_OptionsPanel:GetRegions() }
	for i = 1, #regions do
		local region = regions[i]
		if region and region.GetObjectType and region:GetObjectType() == "FontString" then
			local text = region:GetText()
			if text then
				if string.find(text, "^Version:") then
					region:SetText(ADDON_VERSION ~= "" and ("Version: " .. ADDON_VERSION) or "")
				elseif string.find(text, "^Author:") then
					region:SetText(ADDON_AUTHOR ~= "" and ("Author: " .. ADDON_AUTHOR) or "")
				end
			end
		end
	end
end

----- Lock Visuals & Position Refresh -----
local function ApplyLockState()
	if not CLCROG_Settings then return end
	local unlocked = not CLCROG_Settings.Locked
	CLCROG:EnableMouse(unlocked)
	CLCROG.CD1:EnableMouse(unlocked)
	CLCROG.CD2:EnableMouse(unlocked)

	if unlocked then
		CLCROG:SetBackdropBorderColor(0.25, 1.0, 0.40, 0.90)
		CLCROG.UnlockHint:Show()
	else
		CLCROG:SetBackdropBorderColor(0, 0, 0, 0)
		CLCROG.UnlockHint:Hide()
	end

	-- Always keep HUD visible on a Rogue regardless of lock state
	if isRogue then
		CLCROG:Show()
		CLCROG:SetAlpha(1)
	end
end

function CLCROG_UpdatePosition()
	if not CLCROG_Settings then return end
	local point = CLCROG_Settings.Point or "CENTER"
	local relPoint = CLCROG_Settings.RelPoint or point
	CLCROG:ClearAllPoints()
	CLCROG:SetPoint(point, UIParent, relPoint, CLCROG_Settings.X or 0, CLCROG_Settings.Y or -175)
	CLCROG:SetScale(CLCROG_Settings.Scale or 1.0)
	local trans = CLCROG_Settings.Trans or 0.5
	CLCROG:SetBackdropColor(0, 0, 0, trans)
	CLCROG.CD1:SetBackdropColor(0, 0, 0, trans)
	CLCROG.CD2:SetBackdropColor(0, 0, 0, trans)
	ApplyLockState()
	UpdateMinimapPosition()
end

----- Unified Ability Slot Updater (Works for all 4 Outer + 4 Inner Buttons) -----
local function UpdateEngineeringGlovesSlot(slotFrame)
	if not hasEngiGloves then
		slotFrame:SetAlpha(0)
		return
	end

	slotFrame:SetAlpha(1)
	slotFrame.Icon:SetTexture(engiGloveTexture or S.HyperspeedAccel.icon)
	slotFrame.Count:SetText("")

	-- 1. Active Hyperspeed Acceleration buff (12s haste)
	if engiGloveBuffName then
		local buffRem = GetPlayerBuffRemaining(engiGloveBuffName)
		if buffRem > 0 then
			slotFrame.Icon:SetVertexColor(1, 1, 1, 1)
			slotFrame.Time:SetTextColor(1.0, 0.92, 0.0)
			slotFrame.Time:SetText(FormatTime(buffRem))
			slotFrame.BevelTop:SetTexture(0.25, 1.0, 0.35, 0.90)
			slotFrame.BevelLeft:SetTexture(0.25, 1.0, 0.35, 0.75)
			return
		end
	end

	ResetButtonBevel(slotFrame)

	-- 2. Glove cooldown remaining
	local start, duration, enable = GetInventoryItemCooldown("player", HANDS_SLOT)
	if start and start > 0 and duration and duration > 1.5 and enable == 1 then
		local rem = (start + duration) - GetTime()
		if rem > 0 then
			slotFrame.Icon:SetVertexColor(0.38, 0.38, 0.38, 1)
			slotFrame.Time:SetTextColor(1.0, 0.90, 0.0)
			slotFrame.Time:SetText(FormatTime(rem))
			return
		end
	end

	-- 3. Ready
	slotFrame.Icon:SetVertexColor(1, 1, 1, 1)
	slotFrame.Time:SetText("")
end

local function UpdateTrackedSlot(slotFrame, abilityName, hasEnemy, dpStacks, dpRem)
	if not abilityName or abilityName == ICON_NONE or abilityName == "" then
		slotFrame:SetAlpha(0)
		return
	end

	-- Special: Engineering Gloves
	if abilityName == TRACK_ENGI then
		UpdateEngineeringGlovesSlot(slotFrame)
		return
	end

	-- Special: Deadly Poison debuff & stack tracker
	if abilityName == S.DeadlyPoison.name then
		slotFrame:SetAlpha(1)
		ResetButtonBevel(slotFrame)
		slotFrame.Icon:SetTexture(S.DeadlyPoison.icon)
		if hasEnemy and dpRem > 0 then
			slotFrame.Icon:SetVertexColor(0.42, 0.42, 0.42, 1)
			slotFrame.Time:SetTextColor(1.0, 0.90, 0.0)
			slotFrame.Time:SetText(string.format("%d", math.ceil(dpRem)))
			slotFrame.Count:SetText(dpStacks > 0 and tostring(dpStacks) or "")
			slotFrame.Count:SetTextColor(0.2, 1.0, 0.2)
		elseif hasEnemy then
			slotFrame.Icon:SetVertexColor(1, 1, 1, 1)
			slotFrame.Time:SetText("")
			slotFrame.Count:SetText("")
		else
			slotFrame:SetAlpha(0.40)
			slotFrame.Icon:SetVertexColor(0.45, 0.45, 0.45, 1)
			slotFrame.Time:SetText("")
			slotFrame.Count:SetText("")
		end
		return
	end

	local data = SPELL_BY_NAME[abilityName]
	local texture = GetSpellTexture(abilityName) or (data and data.icon)
	if not texture then
		slotFrame:SetAlpha(0)
		return
	end

	slotFrame:SetAlpha(1)
	slotFrame.Icon:SetTexture(texture)
	slotFrame.Count:SetText("")

	-- 1. Pure player maintenance buffs (Slice and Dice, Hunger for Blood)
	if BUFF_MAINTENANCE[abilityName] then
		ResetButtonBevel(slotFrame)
		local rem = GetPlayerBuffRemaining(abilityName)
		if rem > 0 then
			slotFrame.Icon:SetVertexColor(0.42, 0.42, 0.42, 1)
			slotFrame.Time:SetTextColor(1.0, 0.90, 0.0)
			slotFrame.Time:SetText(string.format("%d", math.ceil(rem)))
		else
			slotFrame.Icon:SetVertexColor(1, 1, 1, 1)
			slotFrame.Time:SetText("")
		end
		return
	end

	-- 2. Envenom buff window (bright when active, dim when inactive)
	if abilityName == S.Envenom.name then
		local envRem = GetPlayerBuffRemaining(S.Envenom.name)
		if envRem > 0 then
			slotFrame.Icon:SetVertexColor(1, 1, 1, 1)
			slotFrame.Time:SetTextColor(1.0, 0.90, 0.0)
			slotFrame.Time:SetText(string.format("%d", math.ceil(envRem)))
			slotFrame.BevelTop:SetTexture(0.25, 1.0, 0.35, 0.90)
			slotFrame.BevelLeft:SetTexture(0.25, 1.0, 0.35, 0.75)
		else
			ResetButtonBevel(slotFrame)
			slotFrame.Icon:SetVertexColor(0.40, 0.40, 0.40, 1)
			slotFrame.Time:SetText("")
		end
		return
	end

	-- 3. Target maintenance debuffs (Expose Armor, Rupture, Garrote)
	local debuffInfo = DEBUFF_MAINTENANCE[abilityName]
	if debuffInfo then
		ResetButtonBevel(slotFrame)
		if hasEnemy then
			local rem = GetTargetDebuffRemaining(abilityName, debuffInfo.playerOnly)
			if rem > 0 then
				slotFrame.Icon:SetVertexColor(0.42, 0.42, 0.42, 1)
				slotFrame.Time:SetTextColor(1.0, 0.90, 0.0)
				slotFrame.Time:SetText(string.format("%d", math.ceil(rem)))
			else
				slotFrame.Icon:SetVertexColor(1, 1, 1, 1)
				slotFrame.Time:SetText("")
			end
		else
			slotFrame:SetAlpha(0.40)
			slotFrame.Icon:SetVertexColor(0.45, 0.45, 0.45, 1)
			slotFrame.Time:SetText("")
		end
		return
	end

	-- 4. Active buff duration for cooldown-bearing abilities (green bevel + yellow timer)
	local buffName = ACTIVE_BUFF_MAP[abilityName]
	if buffName then
		local buffRem = GetPlayerBuffRemaining(buffName)
		if buffRem > 0 then
			slotFrame.Icon:SetVertexColor(1, 1, 1, 1)
			slotFrame.Time:SetTextColor(1.0, 0.92, 0.0)
			slotFrame.Time:SetText(FormatTime(buffRem))
			slotFrame.BevelTop:SetTexture(0.25, 1.0, 0.35, 0.90)
			slotFrame.BevelLeft:SetTexture(0.25, 1.0, 0.35, 0.75)
			return
		end
	end

	local outOfRange = IsAbilityOutOfRange(abilityName)

	-- 5. Spell cooldown remaining (ignore 1.0s GCD)
	local start, duration, enabled = GetSpellCooldown(abilityName)
	if start and start > 0 and duration and duration > 1.5 and enabled == 1 then
		local rem = (start + duration) - GetTime()
		if rem > 0 then
			if outOfRange then
				slotFrame.Icon:SetVertexColor(0.58, 0.12, 0.12, 1)
				slotFrame.BevelTop:SetTexture(0.90, 0.18, 0.18, 0.85)
				slotFrame.BevelLeft:SetTexture(0.90, 0.18, 0.18, 0.70)
			else
				ResetButtonBevel(slotFrame)
				slotFrame.Icon:SetVertexColor(0.38, 0.38, 0.38, 1)
			end
			slotFrame.Time:SetTextColor(1.0, 0.90, 0.0)
			slotFrame.Time:SetText(FormatTime(rem))
			return
		end
	end

	-- 6. Ready (red tint if Tricks of the Trade or Killing Spree is out of range)
	if outOfRange then
		slotFrame.Icon:SetVertexColor(0.95, 0.15, 0.15, 1)
		slotFrame.BevelTop:SetTexture(1.0, 0.20, 0.20, 0.95)
		slotFrame.BevelLeft:SetTexture(1.0, 0.20, 0.20, 0.80)
	else
		ResetButtonBevel(slotFrame)
		slotFrame.Icon:SetVertexColor(1, 1, 1, 1)
	end
	slotFrame.Time:SetText("")
end

----- Priority Engine (No big situational cooldowns) -----
local function GetCombatMove(cp, sndRem, rupRem, eaRem)
	-- 1. Slice and Dice missing or critical
	if cp >= 1 and (sndRem == 0 or sndRem < 2.5) then
		return S.SliceAndDice, false
	end

	-- 2. Expose Armor missing or critical (if Expose Duty enabled)
	if CLCROG_Settings.ExposeDuty and cp >= 1 and (eaRem == 0 or eaRem < 2.5) then
		return S.ExposeArmor, false
	end

	-- 3. Finisher protection guard at 4-5 CP
	if cp >= 4 then
		if sndRem < 5.0 then
			return S.SliceAndDice, false
		end
		if CLCROG_Settings.ExposeDuty and eaRem < 5.0 then
			return S.ExposeArmor, false
		end
	end

	-- 4. Rupture at 5 CP (if enabled and not ticking)
	if CLCROG_Settings.UseRupture and cp == 5 and rupRem == 0 then
		return S.Rupture, false
	end

	-- 5. Eviscerate at 5 CP
	if cp == 5 then
		return S.Eviscerate, false
	end

	-- 6. Default builder
	return S.SinisterStrike, false
end

local function GetAssassinationMove(cp, energy, maxEnergy, sndRem, hfbRem, envRem, eaRem, dpStacks)
	-- 1. Hunger for Blood missing or < 5s (requires any raid bleed on target)
	if hfbRem == 0 or hfbRem < 5.0 then
		if TargetHasAnyBleed() then
			return S.HungerForBlood, false
		elseif cp >= 1 then
			return S.Rupture, false
		else
			return S.Mutilate, false
		end
	end

	-- 2. Slice and Dice opener or emergency refresh if Deadly Poison isn't up for Envenom
	if cp >= 1 and (sndRem == 0 or (sndRem < 3.0 and dpStacks == 0)) then
		return S.SliceAndDice, false
	end

	-- 3. Expose Armor Duty
	if CLCROG_Settings.ExposeDuty then
		if cp >= 1 and (eaRem == 0 or eaRem < 2.5) then
			return S.ExposeArmor, false
		end
		if cp >= 4 and eaRem < 5.0 then
			return S.ExposeArmor, false
		end
	end

	-- 4. Envenom at 4-5 CP (requires Deadly Poison on target)
	if cp >= 4 and dpStacks > 0 then
		if envRem < 1.0 or sndRem < 4.0 or energy >= (maxEnergy - 15) then
			return S.Envenom, false
		else
			return S.Envenom, true -- Pool Energy rather than clipping Envenom buff
		end
	end

	-- 5. Edge case: capped at 5 CP before Deadly Poison lands
	if cp == 5 and dpStacks == 0 then
		if sndRem < 6.0 then
			return S.SliceAndDice, false
		end
		return S.Rupture, false
	end

	-- 6. Default builder
	return S.Mutilate, false
end

local function GetFallbackMove(cp, sndRem, eaRem)
	if cp >= 1 and (sndRem == 0 or sndRem < 2.5) then
		return S.SliceAndDice, false
	end
	if CLCROG_Settings.ExposeDuty and cp >= 1 and (eaRem == 0 or eaRem < 2.5) then
		return S.ExposeArmor, false
	end
	if cp >= 4 and sndRem < 5.0 then
		return S.SliceAndDice, false
	end
	if cp == 5 then
		return S.Eviscerate, false
	end
	if GetSpellTexture(S.Hemorrhage.name) then
		return S.Hemorrhage, false
	end
	return S.SinisterStrike, false
end

----- Main UI Update -----
function CLCROG:UpdateUI()
	CLCROG:Show()
	CLCROG:SetAlpha(1)

	local hasEnemy = UnitCanAttack("player", "target") and (not UnitIsDead("target"))
	local cp = GetComboPoints("player", "target") or 0
	local energy = UnitPower("player", 3) or 0
	local maxEnergy = UnitPowerMax("player", 3)
	if not maxEnergy or maxEnergy <= 0 then maxEnergy = 100 end

	-- Gather core rogue timers for priority & poison tracking
	local sndRem = GetPlayerBuffRemaining(S.SliceAndDice.name)
	local hfbRem = (currentSpec == "assassination") and GetPlayerBuffRemaining(S.HungerForBlood.name) or 0
	local envRem = (currentSpec == "assassination") and GetPlayerBuffRemaining(S.Envenom.name) or 0
	local rupRem = hasEnemy and GetTargetDebuffRemaining(S.Rupture.name, true) or 0
	local eaRem  = (hasEnemy and CLCROG_Settings.ExposeDuty) and GetTargetDebuffRemaining(S.ExposeArmor.name, false) or 0
	local dpStacks, dpRem = 0, 0
	if hasEnemy then
		dpStacks, dpRem = GetTargetDeadlyPoison()
	end

	-- Combo Points Button (70x70, full-size scaled digit: 0 dim grey, 1-3 crisp grey, 4-5 bright yellow)
	if CLCROG_Settings.CP then
		CLCROG.CPBox:SetAlpha(1)
		CLCROG.CPText:SetText(tostring(cp))
		if cp >= 5 then
			CLCROG.CPText:SetTextColor(1.0, 1.0, 0.0)
			CLCROG.CPBox.BevelTop:SetTexture(1.0, 0.96, 0.15, 0.95)
			CLCROG.CPBox.BevelLeft:SetTexture(1.0, 0.96, 0.15, 0.80)
			CLCROG.CPBox.MaxGlow:Show()
		elseif cp == 4 then
			CLCROG.CPText:SetTextColor(1.0, 0.95, 0.0)
			CLCROG.CPBox.BevelTop:SetTexture(1.0, 0.92, 0.20, 0.85)
			CLCROG.CPBox.BevelLeft:SetTexture(1.0, 0.92, 0.20, 0.68)
			CLCROG.CPBox.MaxGlow:Hide()
		elseif cp >= 1 then
			CLCROG.CPText:SetTextColor(0.82, 0.84, 0.88)
			ResetButtonBevel(CLCROG.CPBox)
			CLCROG.CPBox.MaxGlow:Hide()
		else
			CLCROG.CPText:SetTextColor(0.38, 0.38, 0.42)
			ResetButtonBevel(CLCROG.CPBox)
			CLCROG.CPBox.MaxGlow:Hide()
		end
	else
		CLCROG.CPBox:SetAlpha(0)
	end

	-- Full-Width Top Energy Bar (only shifts to near-cap orange while in combat)
	if CLCROG_Settings.Energy then
		CLCROG.Energy:SetAlpha(1)
		CLCROG.Energy:SetMinMaxValues(0, maxEnergy)
		CLCROG.Energy:SetValue(energy)
		CLCROG.Energy.Text:SetText(tostring(energy))
		if InCombatLockdown() and energy >= (maxEnergy - 15) then
			CLCROG.Energy:SetStatusBarColor(1.0, 0.55, 0.05)
		else
			CLCROG.Energy:SetStatusBarColor(0.95, 0.80, 0.10)
		end
	else
		CLCROG.Energy:SetAlpha(0)
	end

	-- GCD Bar (1.0s Rogue GCD)
	if CLCROG_Settings.GCD then
		CLCROG.GCD:SetAlpha(1)
		local start, dur = GetSpellCooldown(S.SinisterStrike.name)
		if not start or start == 0 or not dur or dur == 0 or dur > 1.5 then
			CLCROG.GCD:Hide()
		else
			local progress = (GetTime() - start) / dur
			if progress < 1 then
				CLCROG.GCD:SetValue(progress)
				CLCROG.GCD:Show()
			else
				CLCROG.GCD:Hide()
			end
		end
	else
		CLCROG.GCD:Hide()
	end

	-- Priority Icon & Target Castbar
	if hasEnemy then
		if CLCROG_Settings.Priority then
			local move, isPool
			if currentSpec == "combat" then
				move, isPool = GetCombatMove(cp, sndRem, rupRem, eaRem)
			elseif currentSpec == "assassination" then
				move, isPool = GetAssassinationMove(cp, energy, maxEnergy, sndRem, hfbRem, envRem, eaRem, dpStacks)
			else
				move, isPool = GetFallbackMove(cp, sndRem, eaRem)
			end

			if move then
				CLCROG.PriorityFrame:SetAlpha(1)
				CLCROG.Icon:SetTexture(move.icon)

				local outOfRange = (IsSpellInRange(move.name, "target") == 0)
				local cost = GetSpellEnergyCost(move.name)

				if outOfRange then
					CLCROG.Icon:SetVertexColor(0.85, 0.15, 0.15, 1)
					CLCROG.PoolText:SetText("")
				elseif isPool then
					CLCROG.Icon:SetVertexColor(0.45, 0.60, 0.85, 1)
					CLCROG.PoolText:SetText("POOL")
				elseif energy < cost then
					CLCROG.Icon:SetVertexColor(0.50, 0.50, 0.65, 1)
					CLCROG.PoolText:SetText("")
				else
					CLCROG.Icon:SetVertexColor(1, 1, 1, 1)
					CLCROG.PoolText:SetText("")
				end
			else
				CLCROG.PriorityFrame:SetAlpha(0)
			end
		else
			CLCROG.PriorityFrame:SetAlpha(0)
		end

		-- Target Cast Bar (Gold if interruptible, Gray if uninterruptible)
		if CLCROG_Settings.CastBar then
			local spell, _, displayName, _, startTime, endTime, _, _, notInterruptible = UnitCastingInfo("target")
			if not spell then
				spell, _, displayName, _, startTime, endTime, _, notInterruptible = UnitChannelInfo("target")
			end
			if spell and startTime and endTime then
				local sTime = startTime / 1000
				local eTime = endTime / 1000
				local castDur = eTime - sTime
				if castDur > 0 then
					local elapsed = math.min(GetTime() - sTime, castDur)
					CLCROG.TargetCast:SetAlpha(1)
					CLCROG.TargetCast:SetMinMaxValues(0, castDur)
					CLCROG.TargetCast:SetValue(elapsed)
					if notInterruptible then
						CLCROG.TargetCast:SetStatusBarColor(0.55, 0.55, 0.55)
					else
						CLCROG.TargetCast:SetStatusBarColor(1.0, 0.78, 0.0)
					end
					local label = displayName or spell
					if string.len(label) > 26 then
						label = string.sub(label, 1, 25) .. "."
					end
					CLCROG.TargetCast.Name:SetText(label)
					CLCROG.TargetCast.Time:SetText(string.format("%.1f", math.max(0, castDur - elapsed)))
				else
					CLCROG.TargetCast:SetAlpha(0)
				end
			else
				CLCROG.TargetCast:SetAlpha(0)
			end
		else
			CLCROG.TargetCast:SetAlpha(0)
		end
	else
		-- Out of combat / no enemy target: keep dimmed spec icon in the raised glass button
		if CLCROG_Settings.Priority then
			CLCROG.PriorityFrame:SetAlpha(1)
			CLCROG.Icon:SetTexture(GetSpecIdleIcon())
			CLCROG.Icon:SetVertexColor(0.35, 0.35, 0.35, 1)
			CLCROG.PoolText:SetText("")
		else
			CLCROG.PriorityFrame:SetAlpha(0)
		end
		CLCROG.TargetCast:SetAlpha(0)
	end

	-- Inner 2x2 Tracking Buttons (User-Configurable Per Spec)
	local specTimers = GetSpecTimersTable()
	if CLCROG_Settings.Timers and specTimers then
		UpdateTrackedSlot(CLCROG.Timer1, specTimers.T1, hasEnemy, dpStacks, dpRem)
		UpdateTrackedSlot(CLCROG.Timer2, specTimers.T2, hasEnemy, dpStacks, dpRem)
		UpdateTrackedSlot(CLCROG.Timer3, specTimers.T3, hasEnemy, dpStacks, dpRem)
		UpdateTrackedSlot(CLCROG.Timer4, specTimers.T4, hasEnemy, dpStacks, dpRem)
	else
		CLCROG.Timer1:SetAlpha(0)
		CLCROG.Timer2:SetAlpha(0)
		CLCROG.Timer3:SetAlpha(0)
		CLCROG.Timer4:SetAlpha(0)
	end

	-- Outer Flanking Cooldown Wings (User-Configurable Per Spec)
	local specCDs = GetSpecCDTable()
	if CLCROG_Settings.CD.Left and specCDs then
		CLCROG.CD1:SetAlpha(1)
		UpdateTrackedSlot(CLCROG.CD1.One, specCDs.CD1_One, hasEnemy, dpStacks, dpRem)
		UpdateTrackedSlot(CLCROG.CD1.Two, specCDs.CD1_Two, hasEnemy, dpStacks, dpRem)
	else
		CLCROG.CD1:SetAlpha(0)
		CLCROG.CD1.One:SetAlpha(0)
		CLCROG.CD1.Two:SetAlpha(0)
	end

	if CLCROG_Settings.CD.Right and specCDs then
		CLCROG.CD2:SetAlpha(1)
		UpdateTrackedSlot(CLCROG.CD2.One, specCDs.CD2_One, hasEnemy, dpStacks, dpRem)
		UpdateTrackedSlot(CLCROG.CD2.Two, specCDs.CD2_Two, hasEnemy, dpStacks, dpRem)
	else
		CLCROG.CD2:SetAlpha(0)
		CLCROG.CD2.One:SetAlpha(0)
		CLCROG.CD2.Two:SetAlpha(0)
	end
end

----- Spec Detection (Talent Tree Points) -----
function CLCROG:CheckSpec()
	local _, _, assaPts = GetTalentTabInfo(1)
	local _, _, combPts = GetTalentTabInfo(2)
	local _, _, subtPts = GetTalentTabInfo(3)

	assaPts = assaPts or 0
	combPts = combPts or 0
	subtPts = subtPts or 0

	if combPts >= assaPts and combPts >= subtPts and combPts > 0 then
		currentSpec = "combat"
	elseif assaPts >= combPts and assaPts >= subtPts and assaPts > 0 then
		currentSpec = "assassination"
	elseif subtPts > 0 then
		currentSpec = "subtlety"
	else
		currentSpec = "combat"
	end

	ScanRogueSpellbook()

	if CLCROG_Settings then
		CLCROG_InitAllDropdowns()
		CLCROG_OptionsRefresh()
	end
end

----- Settings Defaults Helper (non-destructive) -----
local function EnsureSettingsDefaults()
	if type(CLCROG_Settings) ~= "table" then
		CLCROG_SetDefaults()
		return
	end

	local defaults = {
		Locked       = false,
		Point        = "CENTER",
		RelPoint     = "CENTER",
		X            = 0,
		Y            = -175,
		Scale        = 1.0,
		Trans        = 0.5,
		Font         = "Skurri",
		MinimapShow  = true,
		MinimapAngle = 220,
		CastBar      = true,
		Priority     = true,
		GCD          = true,
		CP           = true,
		Energy       = true,
		Timers       = true,
		UseRupture   = false,
		ExposeDuty   = false,
	}

	for k, v in pairs(defaults) do
		if CLCROG_Settings[k] == nil then
			CLCROG_Settings[k] = v
		end
	end

	if not FONT_BY_KEY[CLCROG_Settings.Font] then
		CLCROG_Settings.Font = "Skurri"
	end

	if type(CLCROG_Settings.CD) ~= "table" then
		CLCROG_Settings.CD = {}
	end
	if CLCROG_Settings.CD.Left == nil then CLCROG_Settings.CD.Left = true end
	if CLCROG_Settings.CD.Right == nil then CLCROG_Settings.CD.Right = true end
	for _, specKey in ipairs({ "combat", "assassination", "subtlety" }) do
		if type(CLCROG_Settings.CD[specKey]) ~= "table" then
			CLCROG_Settings.CD[specKey] = GetDefaultOuterCDs(specKey)
		end
	end

	if type(CLCROG_Settings.TimersCfg) ~= "table" then
		CLCROG_Settings.TimersCfg = {}
	end
	for _, specKey in ipairs({ "combat", "assassination", "subtlety" }) do
		if type(CLCROG_Settings.TimersCfg[specKey]) ~= "table" then
			CLCROG_Settings.TimersCfg[specKey] = GetDefaultInnerTimers()
		end
	end
end

----- Events & OnUpdate -----
CLCROG:RegisterEvent("PLAYER_LOGIN")
CLCROG:RegisterEvent("PLAYER_ENTERING_WORLD")
CLCROG:RegisterEvent("PLAYER_TALENT_UPDATE")
CLCROG:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
CLCROG:RegisterEvent("SPELLS_CHANGED")
CLCROG:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
CLCROG:RegisterEvent("UNIT_INVENTORY_CHANGED")

CLCROG:SetScript("OnEvent", function(self, event, arg1)
	if event == "PLAYER_LOGIN" then
		CLCROG:Login()
	elseif isRogue then
		if event == "PLAYER_EQUIPMENT_CHANGED" then
			if arg1 == HANDS_SLOT then
				RefreshEngineeringGloves()
			end
		elseif event == "UNIT_INVENTORY_CHANGED" then
			if arg1 == "player" then
				RefreshEngineeringGloves()
			end
		elseif event == "SPELLS_CHANGED" then
			ScanRogueSpellbook()
			if CLCROG_Settings then
				CLCROG_InitAllDropdowns()
			end
		else
			RefreshEngineeringGloves()
			CLCROG:CheckSpec()
		end
	end
end)

function CLCROG:Login()
	local _, englishClass = UnitClass("player")
	if englishClass == "ROGUE" then
		isRogue = true

		EnsureSettingsDefaults()
		BuildTabbedOptionsUI()
		ApplyOptionsPanelMetadata()
		RefreshEngineeringGloves()
		CLCROG:CheckSpec()
		ApplySelectedFont()

		InterfaceOptions_AddCategory(CLCROG_OptionsPanel)
		CLCROG_UpdatePosition()
		CLCROG_OptionsRefresh()
		CLCROG:UpdateUI()

		-- Always visible on Rogue characters regardless of combat or lock state
		CLCROG:SetScript("OnUpdate", function()
			local now = GetTime()
			if (now - updateTimer) >= 0.05 then
				updateTimer = now
				if CLCROG_Settings then
					CLCROG:UpdateUI()
				end
			end
		end)
	else
		isRogue = false
		CLCROG:UnregisterAllEvents()
		CLCROG:SetScript("OnUpdate", nil)
		CLCROG:Hide()
		CLCROG_Minimap:Hide()
		CLCROG_OptionsPanel:UnregisterAllEvents()
		CLCROG_OptionsPanel:Hide()
	end
end

----- Slash Commands -----
SLASH_CLCROG1 = "/clcrog"
SLASH_CLCROG2 = "/clcrogue"
SlashCmdList["CLCROG"] = function(msg)
	if not isRogue or not CLCROG_Settings then return end
	local cmd = string.lower(strtrim(msg or ""))
	if cmd == "lock" then
		CLCROG_Settings.Locked = true
		CLCROG_OptionsRefresh()
		DEFAULT_CHAT_FRAME:AddMessage("|cffffd100CLC Rogue:|r Frame locked.")
	elseif cmd == "unlock" then
		CLCROG_Settings.Locked = false
		CLCROG_OptionsRefresh()
		DEFAULT_CHAT_FRAME:AddMessage("|cffffd100CLC Rogue:|r Frame unlocked. Drag the HUD to position it, then use /clcrog lock.")
	elseif cmd == "reset" then
		CLCROG_Settings.Point = "CENTER"
		CLCROG_Settings.RelPoint = "CENTER"
		CLCROG_Settings.X = 0
		CLCROG_Settings.Y = -175
		CLCROG_UpdatePosition()
		DEFAULT_CHAT_FRAME:AddMessage("|cffffd100CLC Rogue:|r Position reset to default.")
	else
		OpenOptionsPanel()
	end
end

----- Settings & Options Panel Logic -----
function CLCROG_SetDefaults()
	CLCROG_Settings = {
		Locked       = false,
		Point        = "CENTER",
		RelPoint     = "CENTER",
		X            = 0,
		Y            = -175,
		Scale        = 1.0,
		Trans        = 0.5,
		Font         = "Skurri",
		MinimapShow  = true,
		MinimapAngle = 220,

		CastBar      = true,
		Priority     = true,
		GCD          = true,
		CP           = true,
		Energy       = true,
		Timers       = true,
		UseRupture   = false,
		ExposeDuty   = false,

		CD = {
			Left          = true,
			Right         = true,
			combat        = GetDefaultOuterCDs("combat"),
			assassination = GetDefaultOuterCDs("assassination"),
			subtlety      = GetDefaultOuterCDs("subtlety"),
		},

		TimersCfg = {
			combat        = GetDefaultInnerTimers(),
			assassination = GetDefaultInnerTimers(),
			subtlety      = GetDefaultInnerTimers(),
		},
	}

	ApplySelectedFont()
	CLCROG_InitAllDropdowns()
	CLCROG_OptionsRefresh()
	CLCROG_UpdatePosition()
end

function CLCROG_OptionsRefresh()
	if not CLCROG_Settings then return end

	BuildTabbedOptionsUI()
	ApplyOptionsPanelMetadata()

	if currentSpec == "combat" then
		CLCROG_OptionsPanel_Title_Spec:SetText("(Combat)")
	elseif currentSpec == "assassination" then
		CLCROG_OptionsPanel_Title_Spec:SetText("(Assassination)")
	elseif currentSpec == "subtlety" then
		CLCROG_OptionsPanel_Title_Spec:SetText("(Subtlety)")
	else
		CLCROG_OptionsPanel_Title_Spec:SetText("(Rogue)")
	end

	ApplyLockState()
	ApplySelectedFont()

	CLCROG_OptionsPanel_Castbar:SetChecked(CLCROG_Settings.CastBar)
	CLCROG_OptionsPanel_Priority:SetChecked(CLCROG_Settings.Priority)
	CLCROG_OptionsPanel_GCD:SetChecked(CLCROG_Settings.GCD)
	CLCROG_OptionsPanel_CP:SetChecked(CLCROG_Settings.CP)
	CLCROG_OptionsPanel_Energy:SetChecked(CLCROG_Settings.Energy)
	CLCROG_OptionsPanel_Timers:SetChecked(CLCROG_Settings.Timers)
	CLCROG_OptionsPanel_UseRupture:SetChecked(CLCROG_Settings.UseRupture)
	CLCROG_OptionsPanel_ExposeDuty:SetChecked(CLCROG_Settings.ExposeDuty)

	CLCROG_OptionsPanel_CD1:SetChecked(CLCROG_Settings.CD.Left)
	CLCROG_OptionsPanel_CD2:SetChecked(CLCROG_Settings.CD.Right)

	local specCDs = GetSpecCDTable()
	if specCDs then
		UIDropDownMenu_SetSelectedValue(CLCROG_OptionsPanel_CD1_One, specCDs.CD1_One)
		UIDropDownMenu_SetText(CLCROG_OptionsPanel_CD1_One, specCDs.CD1_One)
		UIDropDownMenu_SetSelectedValue(CLCROG_OptionsPanel_CD1_Two, specCDs.CD1_Two)
		UIDropDownMenu_SetText(CLCROG_OptionsPanel_CD1_Two, specCDs.CD1_Two)
		UIDropDownMenu_SetSelectedValue(CLCROG_OptionsPanel_CD2_One, specCDs.CD2_One)
		UIDropDownMenu_SetText(CLCROG_OptionsPanel_CD2_One, specCDs.CD2_One)
		UIDropDownMenu_SetSelectedValue(CLCROG_OptionsPanel_CD2_Two, specCDs.CD2_Two)
		UIDropDownMenu_SetText(CLCROG_OptionsPanel_CD2_Two, specCDs.CD2_Two)
	end

	local specTimers = GetSpecTimersTable()
	if specTimers and CLCROG_OptionsPanel_T1 then
		UIDropDownMenu_SetSelectedValue(CLCROG_OptionsPanel_T1, specTimers.T1)
		UIDropDownMenu_SetText(CLCROG_OptionsPanel_T1, specTimers.T1)
		UIDropDownMenu_SetSelectedValue(CLCROG_OptionsPanel_T2, specTimers.T2)
		UIDropDownMenu_SetText(CLCROG_OptionsPanel_T2, specTimers.T2)
		UIDropDownMenu_SetSelectedValue(CLCROG_OptionsPanel_T3, specTimers.T3)
		UIDropDownMenu_SetText(CLCROG_OptionsPanel_T3, specTimers.T3)
		UIDropDownMenu_SetSelectedValue(CLCROG_OptionsPanel_T4, specTimers.T4)
		UIDropDownMenu_SetText(CLCROG_OptionsPanel_T4, specTimers.T4)
	end

	if CLCROG_OptionsPanel_FontDD then
		local f = GetSelectedFontEntry()
		UIDropDownMenu_SetSelectedValue(CLCROG_OptionsPanel_FontDD, f.key)
		UIDropDownMenu_SetText(CLCROG_OptionsPanel_FontDD, f.name)
	end

	CLCROG_OptionsPanel_Locked:SetChecked(CLCROG_Settings.Locked)
	CLCROG_OptionsPanel_MinimapShow:SetChecked(CLCROG_Settings.MinimapShow)

	CLCROG_OptionsPanel_Scale:SetText(string.format("%.2g", CLCROG_Settings.Scale))
	CLCROG_OptionsPanel_Scale:SetCursorPosition(0)
	CLCROG_OptionsPanel_Trans:SetText(string.format("%.2g", CLCROG_Settings.Trans))
	CLCROG_OptionsPanel_Trans:SetCursorPosition(0)
end

function CLCROG_OptionsOkay()
	if not CLCROG_Settings then return end

	local scaleVal = tonumber(CLCROG_OptionsPanel_Scale:GetText())
	if scaleVal and scaleVal >= 0.5 and scaleVal <= 5.0 then
		CLCROG_Settings.Scale = scaleVal
	end

	local transVal = tonumber(CLCROG_OptionsPanel_Trans:GetText())
	if transVal and transVal >= 0 and transVal <= 1.0 then
		CLCROG_Settings.Trans = transVal
	end

	CLCROG_OptionsRefresh()
	CLCROG_UpdatePosition()
end

----- Font Dropdown Initializer (Shows Each Font in Its Own Typeface) -----
local function InitFontDropdown(self, level)
	if not level or level ~= 1 then return end
	local currentKey = (CLCROG_Settings and CLCROG_Settings.Font) or "Skurri"

	for i = 1, #BLIZZARD_FONTS do
		local f = BLIZZARD_FONTS[i]
		local info = UIDropDownMenu_CreateInfo()
		info.text = f.name
		info.value = f.key
		info.fontObject = FONT_PREVIEW_OBJECTS[f.key]
		info.checked = (currentKey == f.key)
		info.func = function()
			CLCROG_Settings.Font = f.key
			UIDropDownMenu_SetSelectedValue(self, f.key)
			UIDropDownMenu_SetText(self, f.name)
			ApplySelectedFont()
		end
		UIDropDownMenu_AddButton(info, level)
	end
end

----- Ability Dropdown Initializer (None + Specials + All Usable Rogue Spellbook Abilities) -----
local function CreateAbilityDropdownInitializer(getTableFunc, slotKey)
	return function(self, level, menuList)
		if not level then return end
		local tbl = getTableFunc()
		local currentVal = (tbl and tbl[slotKey]) or ICON_NONE

		local function SelectSpell(spellName)
			local t = getTableFunc()
			if t then
				t[slotKey] = spellName
			end
			UIDropDownMenu_SetSelectedValue(self, spellName)
			UIDropDownMenu_SetText(self, spellName)
			CloseDropDownMenus()
		end

		if level == 1 then
			-- None option
			local info = UIDropDownMenu_CreateInfo()
			info.text = ICON_NONE
			info.value = ICON_NONE
			info.checked = (currentVal == ICON_NONE)
			info.func = function() SelectSpell(ICON_NONE) end
			UIDropDownMenu_AddButton(info, level)

			-- Special trackers
			info = UIDropDownMenu_CreateInfo()
			info.text = S.DeadlyPoison.name
			info.value = S.DeadlyPoison.name
			info.checked = (currentVal == S.DeadlyPoison.name)
			info.func = function() SelectSpell(S.DeadlyPoison.name) end
			UIDropDownMenu_AddButton(info, level)

			info = UIDropDownMenu_CreateInfo()
			info.text = TRACK_ENGI
			info.value = TRACK_ENGI
			info.checked = (currentVal == TRACK_ENGI)
			info.func = function() SelectSpell(TRACK_ENGI) end
			UIDropDownMenu_AddButton(info, level)

			-- Separator
			local sep = UIDropDownMenu_CreateInfo()
			sep.text = "-------------------------"
			sep.notCheckable = 1
			sep.disabled = 1
			UIDropDownMenu_AddButton(sep, level)

			-- Submenus for every Rogue spellbook tab (prevents 3.3.5a's 32-item dropdown cap)
			for i = 1, #spellbookTabs do
				local tab = spellbookTabs[i]
				info = UIDropDownMenu_CreateInfo()
				info.text = tab.name
				info.value = tab.name
				info.hasArrow = 1
				info.notCheckable = 1
				info.menuList = tab.spells
				UIDropDownMenu_AddButton(info, level)
			end
		elseif level == 2 and menuList then
			for i = 1, #menuList do
				local spellName = menuList[i]
				local info = UIDropDownMenu_CreateInfo()
				info.text = spellName
				info.value = spellName
				info.checked = (currentVal == spellName)
				info.func = function() SelectSpell(spellName) end
				UIDropDownMenu_AddButton(info, level)
			end
		end
	end
end

function CLCROG_InitAllDropdowns()
	if CLCROG_OptionsPanel_FontDD then
		UIDropDownMenu_Initialize(CLCROG_OptionsPanel_FontDD, InitFontDropdown)
	end

	-- Outer 4 cooldown wing dropdowns
	if CLCROG_OptionsPanel_CD1_One then
		UIDropDownMenu_Initialize(CLCROG_OptionsPanel_CD1_One, CreateAbilityDropdownInitializer(GetSpecCDTable, "CD1_One"))
	end
	if CLCROG_OptionsPanel_CD1_Two then
		UIDropDownMenu_Initialize(CLCROG_OptionsPanel_CD1_Two, CreateAbilityDropdownInitializer(GetSpecCDTable, "CD1_Two"))
	end
	if CLCROG_OptionsPanel_CD2_One then
		UIDropDownMenu_Initialize(CLCROG_OptionsPanel_CD2_One, CreateAbilityDropdownInitializer(GetSpecCDTable, "CD2_One"))
	end
	if CLCROG_OptionsPanel_CD2_Two then
		UIDropDownMenu_Initialize(CLCROG_OptionsPanel_CD2_Two, CreateAbilityDropdownInitializer(GetSpecCDTable, "CD2_Two"))
	end

	-- Inner 4 tracking button dropdowns
	if CLCROG_OptionsPanel_T1 then
		UIDropDownMenu_Initialize(CLCROG_OptionsPanel_T1, CreateAbilityDropdownInitializer(GetSpecTimersTable, "T1"))
	end
	if CLCROG_OptionsPanel_T2 then
		UIDropDownMenu_Initialize(CLCROG_OptionsPanel_T2, CreateAbilityDropdownInitializer(GetSpecTimersTable, "T2"))
	end
	if CLCROG_OptionsPanel_T3 then
		UIDropDownMenu_Initialize(CLCROG_OptionsPanel_T3, CreateAbilityDropdownInitializer(GetSpecTimersTable, "T3"))
	end
	if CLCROG_OptionsPanel_T4 then
		UIDropDownMenu_Initialize(CLCROG_OptionsPanel_T4, CreateAbilityDropdownInitializer(GetSpecTimersTable, "T4"))
	end
end
