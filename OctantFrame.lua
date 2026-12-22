local _, OctantTable = ...

local BUTTON_ANCHORS = {
	{ "BOTTOMRIGHT", "TOPLEFT",    -1,  1 }, -- 1: Top-Left
	{ "BOTTOM",      "TOP",         0,  1 }, -- 2: Top-Center
	{ "BOTTOMLEFT",  "TOPRIGHT",    1,  1 }, -- 3: Top-Right
	{ "RIGHT",       "LEFT",       -1,  0 }, -- 4: Middle-Left
	{ "LEFT",        "RIGHT",       1,  0 }, -- 5: Middle-Right
	{ "TOPRIGHT",    "BOTTOMLEFT", -1, -1 }, -- 6: Bottom-Left
	{ "TOP",         "BOTTOM",      0, -1 }, -- 7: Bottom-Center
	{ "TOPLEFT",     "BOTTOMRIGHT", 1, -1 }, -- 8: Bottom-Right
}

local GCD_SPELL_ID = 61304
local pendingAction

local function GetQueueWindowSeconds()
	return ((tonumber(GetCVar("SpellQueueWindow")) or 400) / 1000) + 0.05
end

local function PollActionSuccess(check)
	if pendingAction ~= check then return end

	if not OctantHeader:IsVisible() or InCombatLockdown() then
		pendingAction = nil
		return
	end

	-- While the ground-target reticle is active, keep the check alive until placed or canceled
	if SpellIsTargeting() then
		check.expires = GetTime() + GetQueueWindowSeconds()
		C_Timer.After(0.05, function()
			PollActionSuccess(check)
		end)
		return
	end

	if GetTime() > check.expires then
		pendingAction = nil
		return
	end

	if UnitCastingInfo("player") or UnitChannelInfo("player") then
		pendingAction = nil
		OctantHeader:Hide()
		return
	end

	local actionCD = C_ActionBar.GetActionCooldown(check.actionID)
	local newActionStart = actionCD and actionCD.startTime or 0
	if newActionStart > 0 and newActionStart ~= check.actionStart then
		pendingAction = nil
		OctantHeader:Hide()
		return
	end

	local gcdCD = C_Spell.GetSpellCooldown(GCD_SPELL_ID)
	local newGcdStart = gcdCD and gcdCD.startTime or 0
	if newGcdStart > 0 and newGcdStart ~= check.gcdStart then
		pendingAction = nil
		OctantHeader:Hide()
		return
	end

	C_Timer.After(0.05, function()
		PollActionSuccess(check)
	end)
end

local function OnButtonPreClick(self)
	if not Octant["AutoHide"] or InCombatLockdown() or not OctantHeader:IsVisible() then
		return
	end

	local actionID = self:GetAttribute("action")
	if not actionID or not HasAction(actionID) then
		return
	end

	local expires = GetTime() + GetQueueWindowSeconds()

	-- Refresh expiration window without overwriting baseline startTimes when spam-clicking/queueing
	if pendingAction and pendingAction.actionID == actionID then
		pendingAction.expires = expires
		return
	end

	local actionCD = C_ActionBar.GetActionCooldown(actionID)
	local gcdCD = C_Spell.GetSpellCooldown(GCD_SPELL_ID)

	pendingAction = {
		actionID = actionID,
		actionStart = actionCD and actionCD.startTime or 0,
		gcdStart = gcdCD and gcdCD.startTime or 0,
		expires = expires,
	}
end

local function OnButtonPostClick()
	local check = pendingAction
	if not check or check.polling then return end
	check.polling = true
	C_Timer.After(0, function()
		PollActionSuccess(check)
	end)
end


function OctantTable.CreateFrames()
	local header = CreateFrame("Button", "OctantHeader", UIParent, "SecureHandlerClickTemplate")
	header:Hide()
	header:SetFrameStrata("HIGH")
	header:HookScript("OnHide", function()
		pendingAction = nil
	end)

	local center = CreateFrame("Frame", nil, header)
	center:SetSize(36, 36)
	center:SetPoint("CENTER", header, "CENTER", 0, 0)
	OctantTable.Center = center

	local buttons = {}
	OctantTable.Buttons = buttons

	for i = 1, 8 do
		local button = CreateFrame("CheckButton", "OctantButton" .. i, header, "ActionBarButtonTemplate")

		-- In combat, hide immediately on click even when a ground-targeting reticle is active
		-- Out of combat, defer hiding to the cooldown/cast polling hooks
		header:WrapScript(button, "OnClick", "return nil, true", [[
			if not down and self:GetParent():GetAttribute("autohide") and PlayerInCombat() then
				self:GetParent():Hide()
			end
		]])

		button:HookScript("PreClick", OnButtonPreClick)
		button:HookScript("PostClick", OnButtonPostClick)

		local actionID = Octant["ButtonIDs"][i]
		button:SetAttribute("type", "action")
		button:SetAttribute("action", actionID)

		local buttonNumberLabel = button:CreateFontString(nil, "OVERLAY")
		buttonNumberLabel:SetFont(STANDARD_TEXT_FONT, 15, "OUTLINE")
		buttonNumberLabel:SetTextColor(1, 0.82, 0)
		buttonNumberLabel:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 4, 4)
		buttonNumberLabel:SetText(i)
		button.buttonNumberLabel = buttonNumberLabel

		local actionIDLabel = button:CreateFontString(nil, "OVERLAY")
		actionIDLabel:SetFont(STANDARD_TEXT_FONT, 15, "OUTLINE")
		actionIDLabel:SetTextColor(0.33, 0.87, 0.87)
		actionIDLabel:SetPoint("TOP", button, "TOP", 0, -8)
		actionIDLabel:SetText(actionID)
		button.actionIDLabel = actionIDLabel

		buttons[i] = button
	end

	OctantTable.UpdatePositions()
end

function OctantTable.UpdatePositions()
	local center = OctantTable.Center
	local buttons = OctantTable.Buttons
	local padding = Octant["Padding"]

	for i = 1, 8 do
		local point, relativePoint, xDir, yDir = unpack(BUTTON_ANCHORS[i])
		local button = buttons[i]
		button:ClearAllPoints()
		button:SetPoint(point, center, relativePoint, xDir * padding, yDir * padding)
	end
end
