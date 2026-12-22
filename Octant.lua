-- Octant - Copyright (C) 2026 Advize
-- Licensed under the GNU General Public License v3.0 (see LICENSE.txt file)

local addonName, OctantTable = ...

local ADDON_LABEL = "|cFF55DDDDOctant|r" -- soft cyan

_G["BINDING_NAME_CLICK OctantHeader:LeftButton"] = ADDON_LABEL .. " - Show Buttons"

function OctantTable.InitializeSavedVariables()
	if Octant == nil then Octant = {} end
	if Octant["Scale"] == nil then Octant["Scale"] = 1 end
	if Octant["Padding"] == nil then Octant["Padding"] = 10 end
	if Octant["ToggleMode"] == nil then Octant["ToggleMode"] = true end
	if Octant["AutoHide"] == nil then Octant["AutoHide"] = true end
	if Octant["Guide"] == nil then Octant["Guide"] = false end
	if Octant["ButtonIDs"] == nil then Octant["ButtonIDs"] = {} end

	for i = 1, 8 do
		if Octant["ButtonIDs"][i] == nil then
			Octant["ButtonIDs"][i] = OctantTable.ButtonIDs[i]
		end
	end
end

function OctantTable.RegisterSettings()
	local category, layout = Settings.RegisterVerticalLayoutCategory("Octant")
	local bindingAction = "CLICK OctantHeader:LeftButton"
	OctantTable.SettingsCategory = category
	
	-- 1. Keybind Status Notice
	do
		local activeNoticeFrame

		local function GetKeybindNoticeText()
			local key1, key2 = GetBindingKey(bindingAction)
			if key1 or key2 then
				local boundKey = GetBindingText(key1 or key2, "KEY_")
				return "|cFF00FF00Keybind Assigned:|r Currently bound to |cFFFFD100" .. boundKey .. "|r."
			else
				return "|cFFFF2020Keybind Required:|r Assign a keybind below or under |cFFFFD100Options > Keybindings > AddOns|r."
			end
		end

		local initializer = Settings.CreateElementInitializer("SettingsListSectionHeaderTemplate", {
			name = ""
		})

		local baseInit = initializer.InitFrame
		function initializer:InitFrame(frame)
			baseInit(self, frame)
			activeNoticeFrame = frame

			frame.Title:SetFontObject("GameFontHighlight")
			frame.Title:SetJustifyH("LEFT")
			frame.Title:SetWordWrap(true)
			frame.Title:ClearAllPoints()
			frame.Title:SetPoint("TOPLEFT", frame, "TOPLEFT", 7, -6)
			frame.Title:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -7, -6)
			frame.Title:SetText(GetKeybindNoticeText())

			if not frame.OctantDivider then
				frame.OctantDivider = frame:CreateTexture(nil, "ARTWORK")
				frame.OctantDivider:SetAtlas("Options_HorizontalDivider", false)
				frame.OctantDivider:SetHeight(1)
				frame.OctantDivider:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 7, 10)
				frame.OctantDivider:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -7, 10)
			end
		end

		local eventFrame = CreateFrame("Frame")
		eventFrame:RegisterEvent("UPDATE_BINDINGS")
		eventFrame:SetScript("OnEvent", function()
			if activeNoticeFrame and activeNoticeFrame:IsVisible() then
				activeNoticeFrame.Title:SetText(GetKeybindNoticeText())
			end
		end)

		layout:AddInitializer(initializer)
	end
	
	-- 2. Keybinding Control
	do
		local bindingIndex = C_KeyBindings.GetBindingIndex(bindingAction)

		if bindingIndex then
			local initializer = CreateKeybindingEntryInitializer(bindingIndex, true)
			initializer:AddSearchTags(GetBindingName(bindingAction))
			layout:AddInitializer(initializer)
		end
	end

	-- 3. Scale Slider
	do
		local setting = Settings.RegisterAddOnSetting(
			category, "OCTANT_SCALE", "Scale", Octant, "number", "Scale", 1
		)
		setting:SetValueChangedCallback(function(_, value)
			OctantTable.SetScale(tonumber(string.format("%.2f", value)))
		end)

		local options = Settings.CreateSliderOptions(0.5, 1.5, 0.05)
		options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
		Settings.CreateSlider(category, setting, options, "Set the scale of Octant (0.5 to 1.5).")
	end
	
	-- 4. Button Padding Slider
	do
		local setting = Settings.RegisterAddOnSetting(
			category, "OCTANT_PADDING", "Padding", Octant, "number", "Button Padding", 10
		)
		setting:SetValueChangedCallback(function(_, value)
			Octant["Padding"] = floor(value)
			if not InCombatLockdown() then
				OctantTable.UpdatePositions()
			end
		end)

		local options = Settings.CreateSliderOptions(0, 20, 1)
		options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
		Settings.CreateSlider(category, setting, options, "Adjust the spacing between action buttons.")
	end

	-- 5. Toggle Mode Checkbox
	do
		local setting = Settings.RegisterAddOnSetting(
			category, "OCTANT_TOGGLEMODE", "ToggleMode", Octant, "boolean", "Toggle Mode", true
		)
		setting:SetValueChangedCallback(OctantTable.UpdateToggleMode)
		Settings.CreateCheckbox(category, setting, "When disabled, Octant is only visible while the keybind is held down.")
	end

	-- 6. Auto-Hide After Click Checkbox
	do
		local setting = Settings.RegisterAddOnSetting(
			category, "OCTANT_AUTOHIDE", "AutoHide", Octant, "boolean", "Auto-Hide After Click", true
		)
		setting:SetValueChangedCallback(OctantTable.UpdateAutoHide)
		Settings.CreateCheckbox(category, setting, "Automatically hide Octant after clicking a button.")
	end

	-- 7. Subcategory: Button Assignments
	do
		local subCategory = Settings.RegisterVerticalLayoutSubcategory(category, "Button Assignments")

		local guideSetting = Settings.RegisterAddOnSetting(
			subCategory, "OCTANT_GUIDE", "Guide", Octant, "boolean", "Display ID Guide", false
		)
		guideSetting:SetValueChangedCallback(function(_, value)
			OctantTable.UpdateGuideVisibility()

			if value and not OctantHeader:IsVisible() and not InCombatLockdown() then
				OctantHeader:ClearAllPoints()
				OctantHeader:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
				OctantHeader:Show()
			end
		end)
		Settings.CreateCheckbox(subCategory, guideSetting, "Show or hide the button ID guide.")

		local sliderOptions = Settings.CreateSliderOptions(1, 180, 1)
		sliderOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)

		for i = 1, 8 do
			local setting = Settings.RegisterAddOnSetting(
				subCategory, "OCTANT_BTN_ID_" .. i, i, Octant["ButtonIDs"], "number", "Button " .. i .. " Action ID", OctantTable.ButtonIDs[i]
			)
			setting:SetValueChangedCallback(function(_, value)
				local cleanID = floor(value)
				Octant["ButtonIDs"][i] = cleanID
				if not InCombatLockdown() then
					local button = OctantTable.Buttons[i]
					button:SetAttribute("action", cleanID)
					button.actionIDLabel:SetText(cleanID)
				end
			end)
			Settings.CreateSlider(subCategory, setting, sliderOptions, "Blizzard Action ID for Button " .. i)
		end
	end

	Settings.RegisterAddOnCategory(category)
end

function OctantTable.RegisterMasque()
	if not LibStub then return end
	local Masque = LibStub("Masque", true)
	if not Masque then return end

	local group = Masque:Group("Octant", "Buttons")
	for i = 1, 8 do
		group:AddButton(OctantTable.Buttons[i])
	end
end

function OctantTable.SetScale(newScale)
	Octant["Scale"] = newScale
	if InCombatLockdown() then return end

	local oldScale = OctantHeader:GetScale()
	local x, y = OctantHeader:GetCenter()

	OctantHeader:SetScale(newScale)

	if x and y then
		OctantHeader:ClearAllPoints()
		OctantHeader:SetPoint("CENTER", UIParent, "BOTTOMLEFT", (x * oldScale) / newScale, (y * oldScale) / newScale)
	end
end

function OctantTable.UpdateGuideVisibility()
	local show = Octant["Guide"]
	for i = 1, 8 do
		local button = OctantTable.Buttons[i]
		button.buttonNumberLabel:SetShown(show)
		button.actionIDLabel:SetShown(show)
	end
end

function OctantTable.UpdateToggleMode()
	if InCombatLockdown() then return end

	if Octant["ToggleMode"] then
		OctantHeader:RegisterForClicks("AnyDown")
		OctantHeader:SetAttribute("_onclick", [[
			self:SetPoint("CENTER", "$cursor")
			if self:IsVisible() then
				self:Hide()
			else
				self:Show()
			end
		]])
	else
		OctantHeader:Hide()
		OctantHeader:RegisterForClicks("AnyDown", "AnyUp")
		OctantHeader:SetAttribute("_onclick", [[
			self:SetPoint("CENTER", "$cursor")
			if down then
				self:Show()
			else
				self:Hide()
			end
		]])
	end
end

function OctantTable.UpdateAutoHide()
	if InCombatLockdown() then return end
	OctantHeader:SetAttribute("autohide", Octant["AutoHide"] or nil)
end

function OctantTable.HandleSlashCommand()
	if InCombatLockdown() then
		print(ADDON_LABEL .. ": Settings cannot be opened during combat.")
		return
	end
	Settings.OpenToCategory(OctantTable.SettingsCategory:GetID())
end

function OctantTable.OnEvent(self, event, ...)
	if event == "ADDON_LOADED" then
		if ... ~= addonName then return end
		self:UnregisterEvent("ADDON_LOADED")

		SLASH_OCTANT1 = "/octant"
		SLASH_OCTANT2 = "/oct"
		SlashCmdList["OCTANT"] = OctantTable.HandleSlashCommand

		OctantTable.InitializeSavedVariables()
		OctantTable.RegisterSettings()
		OctantTable.CreateFrames()
		OctantTable.SetScale(Octant["Scale"])
		OctantTable.UpdateGuideVisibility()
		OctantTable.UpdateToggleMode()
		OctantTable.UpdateAutoHide()
	elseif event == "PLAYER_LOGIN" then
		self:UnregisterEvent("PLAYER_LOGIN")
		OctantTable.RegisterMasque()
	end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:SetScript("OnEvent", OctantTable.OnEvent)
